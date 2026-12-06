// From Rimlight 1.0.4 (github.com/sussyswimmer/bordervisualizer, MIT): mac/Sources/RimlightKit/SystemWatcher.swift.
// In Perch its types carry a Glow prefix. The docs its comments name are in that repository.
import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import os

/// The system events the glow follows (doc 02 "Lifetime events", docs/10-MACOS.md §5), on the main thread:
/// - sleep and wake, the displays sleeping, the screen locking and another user switching in: the glow pauses;
/// - on battery or in Low Power Mode: the `OnBattery` setting applies (Reduce: 30 fps at half scale; Pause);
/// - a full-screen video, game or slideshow on a display: the glow there fades out ("Pause in fullscreen apps",
///   doc 04 §4), checked when another app comes to the front and every 2 s, which also notices the Dock moving when
///   the glow leaves it room.
@MainActor
final class GlowWatcher {
    /// One overlaid display for the full-screen check.
    struct Display {
        let id: String
        let frame: NSRect       // NSScreen.frame
        let topInset: CGFloat   // the notch: a full-screen window starts below it
    }

    struct Callbacks {
        var paused: @MainActor (Bool) -> Void           // the glow should pause everywhere
        var power: @MainActor (_ onBattery: Bool, _ lowPower: Bool) -> Void
        var fullscreen: @MainActor (Set<String>) -> Void // display UUIDs covered by a full-screen window
        var woke: @MainActor () -> Void
        var tick: @MainActor () -> Void                 // every 2 s while running
    }

    static let checkSeconds: TimeInterval = 2

    private let callbacks: Callbacks
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "system")
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var powerSource: CFRunLoopSource?
    private var timer: Timer?
    private var reasons: Set<String> = []  // why the glow is paused: "sleep", "displays", "locked", "session"
    private var battery = false
    private var lowPower = false
    private let screens: @MainActor () -> [Display]
    private let checksFullscreen: @MainActor () -> Bool

    /// `screens`: the overlaid displays with their frames; `checksFullscreen`: whether "Pause in fullscreen apps" is on
    /// and the glow could show.
    init(callbacks: Callbacks, screens: @escaping @MainActor () -> [Display],
         checksFullscreen: @escaping @MainActor () -> Bool) {
        self.callbacks = callbacks
        self.screens = screens
        self.checksFullscreen = checksFullscreen
    }

    func start() {
        guard timer == nil else { return } // already following
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.willSleepNotification) { $0.set("sleep", true) }
        observe(workspace, NSWorkspace.didWakeNotification) {
            $0.set("sleep", false)
            // A missed screensDidWake must not leave the glow paused for good (Windows' PowerWatcher has the same).
            if CGDisplayIsAsleep(CGMainDisplayID()) == 0 { $0.set("displays", false) }
            $0.callbacks.woke()
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.set("displays", true) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.set("displays", false) }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.set("session", true) }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.set("session", false) }
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { $0.checkFullscreen() }
        // Locking is announced only by these undocumented distributed notifications (used by Chromium too).
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.set("locked", true) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { $0.set("locked", false) }
        observe(NotificationCenter.default, Notification.Name.NSProcessInfoPowerStateDidChange) { $0.checkPower() }

        // Battery: IOKit's power-source notification, on the main run loop.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<GlowWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.checkPower() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSource = source
        } else {
            log.error("Can't follow the power source; the battery setting won't apply")
        }

        let timer = Timer(timeInterval: Self.checkSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkFullscreen()
                self?.callbacks.tick()
            }
        }
        timer.tolerance = 0.5 // wakes coalesce with the system's: the check costs almost nothing
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        checkPower()
        checkFullscreen()
    }

    /// Lets every notification and the timer go (Perch: the glow was switched off). `start()` follows them again.
    func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
        powerSource = nil
        timer?.invalidate()
        timer = nil
        reasons = []
    }

    // MARK: - State

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handle: @escaping @MainActor (GlowWatcher) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { handle(self) }
            }
        }
        observers.append((center, token))
    }

    private func set(_ reason: String, _ on: Bool) {
        let before = !reasons.isEmpty
        if on { reasons.insert(reason) } else { reasons.remove(reason) }
        if before != !reasons.isEmpty {
            log.info("Glow \(on ? "paused" : "resumed", privacy: .public): \(reason, privacy: .public)")
            callbacks.paused(!reasons.isEmpty)
        }
    }

    private func checkPower() {
        let battery = Self.onBattery()
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard battery != self.battery || lowPower != self.lowPower else { return }
        self.battery = battery
        self.lowPower = lowPower
        callbacks.power(battery, lowPower)
    }

    /// Checks the full-screen state now (the setting changed).
    func recheck() {
        checkFullscreen()
    }

    /// Whether the Mac runs on its battery (IOPSGetProvidingPowerSourceType).
    static func onBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPMBatteryPowerKey
    }

    private func checkFullscreen() {
        // Nothing can show while paused (asleep, locked): the window list isn't worth reading.
        guard checksFullscreen(), reasons.isEmpty else { return callbacks.fullscreen([]) }
        callbacks.fullscreen(Self.coveredDisplays(screens()))
    }

    /// The displays whose top window covers them exactly (doc 04 §4: borderless games, full-screen video, macOS
    /// full-screen Spaces) while its app keeps the display awake (`pauses(bundleID:keepsDisplayAwake:)`), whichever
    /// app is in front, as Windows keeps a video's monitor paused while you work on another. The window list runs
    /// front to back: for each display, the first app window that reaches it decides. Window bounds and owners need no
    /// permission; only names would need Screen Recording (Apple DTS, forums 839069).
    static func coveredDisplays(_ screens: [Display]) -> Set<String> {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return [] }
        let own = getpid()
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let frames = screens.map { windowFrame(of: $0.frame, primaryHeight: primaryHeight) }
        var decided = Set<Int>()
        var owners: [Int: pid_t] = [:] // display index: the app whose window covers it
        for window in windows where decided.count < screens.count {
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let owner = window[kCGWindowOwnerPID as String] as? pid_t, owner != own,
                  let boundsInfo = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary) else { continue }
            for (index, screen) in screens.enumerated() where !decided.contains(index) {
                guard bounds.intersects(frames[index]) else { continue }
                decided.insert(index)
                if covers(bounds, frames[index], topInset: screen.topInset) { owners[index] = owner }
            }
        }
        guard !owners.isEmpty else { return [] }
        let awake = displayAwakeProcesses()
        var covered: Set<String> = []
        for (index, owner) in owners {
            let bundleID = NSRunningApplication(processIdentifier: owner)?.bundleIdentifier
            if pauses(bundleID: bundleID, keepsDisplayAwake: awake.contains(owner)) {
                covered.insert(screens[index].id)
            }
        }
        return covered
    }

    /// Whether a window that covers its display pauses the glow there. Only when its app keeps the display awake, as
    /// a playing video, a game or a slideshow does: on a Mac, everyday apps run in full-screen Spaces, and a window
    /// filling the screen below the notch has a full-screen window's bounds. Never for the music player itself, whose
    /// music the glow is for. *Maxwell's feedback:* with Spotify minimized, hidden or behind another app, or full
    /// screen itself, the glow turned off, because whatever filled the screen counted as full screen.
    nonisolated static func pauses(bundleID: String?, keepsDisplayAwake: Bool) -> Bool {
        // The players whose covers color the glow (GlowNowPlaying).
        if bundleID == GlowNowPlaying.musicID || bundleID == GlowNowPlaying.spotifyID { return false }
        return keepsDisplayAwake
    }

    /// The processes holding an assertion that keeps the display awake (what `pmset -g assertions` lists as
    /// PreventUserIdleDisplaySleep, or the older NoDisplaySleepAssertion): video players and browsers while a video
    /// plays, games, and slideshows. Needs no permission.
    nonisolated static func displayAwakeProcesses() -> Set<pid_t> {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let assertionsByProcess = result?.takeRetainedValue() else { return [] }
        // IOPMLib.h's keys and values, spelled out: the older type's constant is deprecated.
        let displayTypes: Set<String> = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"]
        let levelOn = 255 // kIOPMAssertionLevelOn
        var processes = Set<pid_t>()
        for case let (pid as NSNumber, assertions as [NSDictionary]) in assertionsByProcess as NSDictionary {
            let keepsAwake = assertions.contains { assertion in
                guard let type = assertion["AssertType"] as? String, displayTypes.contains(type) else { return false }
                return ((assertion["AssertLevel"] as? NSNumber)?.intValue ?? levelOn) == levelOn
            }
            if keepsAwake { processes.insert(pid.int32Value) }
        }
        return processes
    }

    /// Whether window bounds fill a display: exactly, or below the notch (a full-screen window on a notched MacBook
    /// starts under the camera housing).
    nonisolated static func covers(_ bounds: CGRect, _ frame: CGRect, topInset: CGFloat) -> Bool {
        if bounds.equalTo(frame) { return true }
        guard topInset > 0 else { return false }
        let belowNotch = CGRect(x: frame.minX, y: frame.minY + topInset, width: frame.width,
                                height: frame.height - topInset)
        return bounds.equalTo(belowNotch)
    }

    /// A screen's frame in window-list coordinates: global, from the primary screen's top-left (NSScreen's are from
    /// its bottom-left).
    nonisolated static func windowFrame(of screenFrame: NSRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: screenFrame.minX, y: primaryHeight - screenFrame.maxY, width: screenFrame.width,
               height: screenFrame.height)
    }
}
