import AppKit
import SwiftUI

// Music on the lock screen. While the Mac is locked and Music or Spotify has a song, the music
// card sits on the lock screen, and its buttons work there.
//
// macOS draws the lock screen over every window of every app, whatever the window's level. A
// window shows there only from a space of the window server (SkyLight) that sits above the lock
// screen: the level macOS gives notification banners on a locked screen. The calls for that are
// private and looked up by name, so on a macOS without them the switch does nothing.

/// The private SkyLight calls that put a window above the lock screen.
enum LockScreenSpace {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, UnsafeRawPointer?) -> UInt64
    private typealias SpaceSetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Void
    private typealias MoveWindows = @convention(c) (Int32, UInt64, CFArray, Int32) -> Void
    private typealias SpacesOfWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?

    /// The level of notification banners on a locked screen. The lock screen itself is 300.
    private static let level: Int32 = 400

    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY)

    private static func function<T>(_ name: String, _ type: T.Type) -> T? {
        guard let library, let pointer = dlsym(library, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static let mainConnection = function("SLSMainConnectionID", MainConnection.self)
    private static let spaceCreate = function("SLSSpaceCreate", SpaceCreate.self)
    private static let spaceSetLevel = function("SLSSpaceSetAbsoluteLevel", SpaceSetLevel.self)
    private static let showSpaces = function("SLSShowSpaces", ShowSpaces.self)
    private static let moveWindows = function("SLSSpaceAddWindowsAndRemoveFromSpaces", MoveWindows.self)
    private static let spacesOfWindows = function("SLSCopySpacesForWindows", SpacesOfWindows.self)

    static var available: Bool {
        mainConnection != nil && spaceCreate != nil && spaceSetLevel != nil && showSpaces != nil && moveWindows != nil
    }

    /// Made the first time a window needs it, and kept while Perch runs. An empty space draws
    /// nothing and takes no clicks.
    @MainActor private static var space: (connection: Int32, id: UInt64)?

    /// Moves a window into the space above the lock screen. False when this macOS has no such space.
    @MainActor @discardableResult
    static func adopt(_ window: NSWindow) -> Bool {
        guard let main = mainConnection, let create = spaceCreate, let setLevel = spaceSetLevel,
              let show = showSpaces, let move = moveWindows else { return false }
        if space == nil {
            let connection = main()
            let id = create(connection, 1, nil)
            guard id != 0 else { return false }
            _ = setLevel(connection, id, level)
            show(connection, [NSNumber(value: id)] as CFArray)
            space = (connection, id)
        }
        guard let space else { return false }
        move(space.connection, space.id, [NSNumber(value: window.windowNumber)] as CFArray, 7)
        return true
    }

    /// The spaces a window is in, and the one made here, for the check aid.
    @MainActor
    static func describe(_ window: NSWindow) -> String {
        let made = space.map { String($0.id) } ?? "none"
        let list = spaces(of: window).map { $0.map(String.init).joined(separator: ", ") } ?? "unknown"
        return "space made: " + made + ", window " + String(window.windowNumber) + " in: [" + list + "]"
    }

    @MainActor
    private static func spaces(of window: NSWindow) -> [UInt64]? {
        guard let main = mainConnection, let copy = spacesOfWindows,
              let list = copy(main(), 0x7, [NSNumber(value: window.windowNumber)] as CFArray)?.takeRetainedValue() as? [NSNumber]
        else { return nil }
        return list.map { $0.uint64Value }
    }
}

/// The card on the lock screen: when it shows, where, and in which style.
@MainActor
final class LockScreenMusic: ObservableObject {
    static let shared = LockScreenMusic()

    enum Shape: String, CaseIterable, Identifiable {
        case wide, tall
        var id: String { rawValue }
        var title: String { self == .wide ? "Wide" : "Tall" }
        var size: CGSize { self == .wide ? CGSize(width: 460, height: 136) : CGSize(width: 240, height: 368) }
    }

    enum Place: String, CaseIterable, Identifiable {
        case clock, topLeft, topRight, bottomLeft, bottomRight
        var id: String { rawValue }
        var title: String {
            switch self {
            case .clock: return "Below the Clock"
            case .topLeft: return "Top Left"
            case .topRight: return "Top Right"
            case .bottomLeft: return "Bottom Left"
            case .bottomRight: return "Bottom Right"
            }
        }
    }

    @AppStorage("lockScreen.music") private(set) var enabled = true
    @AppStorage("lockScreen.style") var style = MusicCardStyle.artSide.rawValue
    @AppStorage("lockScreen.shape") var shape = Shape.wide.rawValue
    @AppStorage("lockScreen.place") var place = Place.clock.rawValue

    /// True while the card is shown on an unlocked screen from Settings.
    @Published private(set) var previewing = false

    private var locked = false
    private var screensAsleep = false
    private var saverRunning = false
    /// False while another user is at this Mac (fast user switching).
    private var sessionActive = true
    private var watching = false
    private var previewTask: Task<Void, Never>?
    private var panel: LockScreenPanel?
    /// Set by the check aid, so it never writes to the saved settings.
    fileprivate var shapeOverride: Shape?

    fileprivate var window: NSWindow? { panel }

    var currentShape: Shape { shapeOverride ?? Shape(rawValue: shape) ?? .wide }
    var currentPlace: Place { Place(rawValue: place) ?? .clock }

    /// True while the card is up and the screen is on. The player is read then, although the Mac
    /// is locked (MediaController rests while the screen is locked otherwise).
    var wantsReadings: Bool { panel != nil && !screensAsleep }

    private init() {}

    func setEnabled(_ on: Bool) {
        enabled = on
        apply()
    }

    /// Starts watching for the lock, after launch and after the switch moved.
    func apply() {
        if enabled { watch() }
        update()
    }

    /// Shows the card for five seconds where it sits on the lock screen.
    func preview() {
        previewTask?.cancel()
        previewing = true
        hide()
        update()
        previewTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.previewing = false
            self.update()
        }
    }

    fileprivate func showForCheck() {
        previewing = true
        present()
    }

    private func watch() {
        guard !watching else { return }
        watching = true
        locked = Self.sessionLocked()
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, "com.apple.screenIsLocked") { $0.locked = true }
        observe(distributed, "com.apple.screenIsUnlocked") {
            $0.locked = false
            // A screen saver that ended without its notice must not keep the card away next time.
            $0.saverRunning = false
        }
        // A screen saver runs over the lock screen; the card waits until it stops.
        observe(distributed, "com.apple.screensaver.didstart") { $0.saverRunning = true }
        observe(distributed, "com.apple.screensaver.didstop") { $0.saverRunning = false }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification.rawValue) { $0.screensAsleep = true }
        observe(workspace, NSWorkspace.screensDidWakeNotification.rawValue) {
            $0.screensAsleep = false
            $0.locked = LockScreenMusic.sessionLocked()
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification.rawValue) { $0.sessionActive = false }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification.rawValue) {
            $0.sessionActive = true
            $0.locked = LockScreenMusic.sessionLocked()
        }
        // A display came or went, or changed size: the card moves with the main display.
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification.rawValue) { _ in }
    }

    private func observe(_ center: NotificationCenter, _ name: String, _ change: @escaping @MainActor (LockScreenMusic) -> Void) {
        center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                change(self)
                self.update()
            }
        }
    }

    private func update() {
        let onLockScreen = locked && !saverRunning && sessionActive && LockScreenSpace.available
        let show = enabled && (onLockScreen || previewing)
        if show { present() } else { hide() }
    }

    private func present() {
        // The lock screen draws its clock and the password field on the display with the menu bar.
        guard let screen = NSScreen.screens.first else { return }
        let size = currentShape.size
        let frame = Self.frame(size, place: currentPlace, on: screen.frame)
        if let panel {
            if panel.frame.size == size {
                if panel.frame != frame { panel.setFrame(frame, display: true) }
                return
            }
            hide()
        }
        let panel = LockScreenPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.canBecomeVisibleWithoutLogin = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        let host = FirstClickHostingView(rootView: LockScreenCard(size: size))
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(frame, display: false)
        // Without the space the card could not be seen over the lock screen. A preview shows it anyway.
        guard LockScreenSpace.adopt(panel) || previewing else {
            panel.close()
            return
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panel.animator().alphaValue = 1
        }
        self.panel = panel
        MediaController.shared.hold("lockScreen", true)
    }

    private func hide() {
        guard let panel else { return }
        self.panel = nil
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
        MediaController.shared.hold("lockScreen", false)
    }

    private static func frame(_ size: CGSize, place: Place, on screen: CGRect) -> CGRect {
        let margin: CGFloat = 48
        // Below the row of status icons at the top of the lock screen.
        let top = screen.maxY - 72
        let origin: CGPoint
        switch place {
        case .clock:
            // The date and the clock take about the top quarter of the lock screen.
            origin = CGPoint(x: screen.midX - size.width / 2, y: screen.maxY - screen.height * 0.3 - size.height)
        case .topLeft:
            origin = CGPoint(x: screen.minX + margin, y: top - size.height)
        case .topRight:
            origin = CGPoint(x: screen.maxX - margin - size.width, y: top - size.height)
        case .bottomLeft:
            origin = CGPoint(x: screen.minX + margin, y: screen.minY + margin)
        case .bottomRight:
            origin = CGPoint(x: screen.maxX - margin - size.width, y: screen.minY + margin)
        }
        return CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
    }

    fileprivate static func sessionLocked() -> Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (info["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }
}

/// Never key, so the keys typed on the lock screen always go to the password field.
private final class LockScreenPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Perch is never the app in front while the Mac is locked, so the first click must count.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct LockScreenCard: View {
    let size: CGSize
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var lock = LockScreenMusic.shared

    private var style: MusicCardStyle { MusicCardStyle(rawValue: lock.style) ?? .artSide }

    var body: some View {
        // The film's pane: the card on its own ground, with rounded corners and a hairline edge.
        let shape = Film.shape(Film.Radius.xl)
        ZStack {
            if let now = media.now {
                MusicCard(style: style, now: now, radius: Film.Radius.xl)
                    .environment(\.lockScreenCard, true)
                    .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
                    .transition(.opacity)
            } else if lock.previewing {
                Text("Nothing playing")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Film.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .filmPane(Film.ground, radius: Film.Radius.xl)
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.25), value: media.now == nil)
    }
}

/// The lock screen section of the Music pane.
struct LockScreenMusicSettings: View {
    @ObservedObject private var lock = LockScreenMusic.shared

    var body: some View {
        SettingsSection("Lock screen") {
            FeatureToggle("music.lockScreen")
            if lock.enabled {
                PickerRow("Style", selection: $lock.style) {
                    ForEach(MusicCardStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                PickerRow("Shape", selection: $lock.shape) {
                    ForEach(LockScreenMusic.Shape.allCases) { Text($0.title).tag($0.rawValue) }
                }
                PickerRow("Place", selection: $lock.place) {
                    ForEach(LockScreenMusic.Place.allCases) { Text($0.title).tag($0.rawValue) }
                }
                SettingsRow("Preview") {
                    Button("Show for 5 Seconds") { lock.preview() }
                }
            }
        }
    }
}

/// --lockscreen-test <dir> [--shape tall]: the card with a made-up song, shown for a moment where
/// it sits on the lock screen (and above every window, as its space is above the lock screen),
/// with a picture of it and what macOS answered.
@MainActor
enum LockScreenCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--lockscreen-test") else { return false }
        let directory = args.indices.contains(index + 1) && !args[index + 1].hasPrefix("--") ? args[index + 1] : nil
        let lock = LockScreenMusic.shared
        if let at = args.firstIndex(of: "--shape"), args.indices.contains(at + 1) {
            lock.shapeOverride = LockScreenMusic.Shape(rawValue: args[at + 1])
        }
        MediaController.shared.showDemoTrack()
        print("SkyLight calls " + (LockScreenSpace.available ? "found" : "missing"))
        print("screen locked now: " + String(LockScreenMusic.sessionLocked()))
        lock.showForCheck()
        // An ordinary window at the same level over the card, nearly clear. It is brought forward
        // after the card below; in an ordinary space it would then cover the card.
        let plain = NSWindow(contentRect: lock.window?.frame ?? .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        plain.isReleasedWhenClosed = false
        plain.level = lock.window?.level ?? .screenSaver
        plain.alphaValue = 0.01
        plain.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            MainActor.assumeIsolated { plain.orderFrontRegardless() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            MainActor.assumeIsolated {
                guard let card = lock.window else {
                    print("no window")
                    exit(1)
                }
                print("frame " + NSStringFromRect(card.frame) + " on screen " + NSStringFromRect(NSScreen.screens.first?.frame ?? .zero))
                print("card " + LockScreenSpace.describe(card))
                print("ordinary window " + LockScreenSpace.describe(plain))
                let first = frontmost(of: [card.windowNumber, plain.windowNumber])
                print("card in front of it: " + (first == nil ? "neither listed" : String(first == card.windowNumber)))
                if let directory {
                    AppDelegate.captureWindow(card, to: directory + "/lockscreen-" + lock.currentShape.rawValue + ".png")
                }
                exit(0)
            }
        }
        return true
    }

    /// Which of these windows comes first in the window server's front-to-back order.
    private static func frontmost(of numbers: [Int]) -> Int? {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        for entry in info {
            guard let number = entry[kCGWindowNumber as String] as? Int else { continue }
            if numbers.contains(number) { return number }
        }
        return nil
    }
}

private struct LockScreenCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside the card on the lock screen, where menus, popovers and other windows cannot show.
    var lockScreenCard: Bool {
        get { self[LockScreenCardKey.self] }
        set { self[LockScreenCardKey.self] = newValue }
    }
}
