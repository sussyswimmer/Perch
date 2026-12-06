import AppKit
import Carbon.HIToolbox
import Metal
import SwiftUI

// Screen Glow: light round the edges of the screen that moves with what the Mac plays. The
// colors come from the album art, the movement from the beat.
//
// This is Rimlight (github.com/sussyswimmer/bordervisualizer) taken into Perch. The other
// Glow*.swift files are its Mac sources, and libRimlightCore, in Contents/Frameworks, is its
// engine. What Rimlight did as an app of its own (an icon in the menu bar, a settings window,
// updates, opening at login, a hot key of its own) Perch does itself: the switch is in the
// Features list, the settings are the Screen Glow pane, and the key goes through HotkeyCenter.

/// The switch of the glow, and the glow itself while the switch is on.
@MainActor
final class ScreenGlow: ObservableObject {
    static let shared = ScreenGlow()

    static let hotkeyID = "glow.toggle"
    static let defaultCombo = KeyCombo(kVK_ANSI_L, KeyCombo.control | KeyCombo.option)
    /// Rimlight as an app of its own. Two glows on one screen help nobody, so Perch quits that
    /// app while its own glow is on.
    nonisolated static let standaloneID = "io.github.sussyswimmer.rimlight"

    /// Off until the user turns it on. While it is off nothing listens and nothing is drawn.
    @AppStorage("glow.enabled") private(set) var enabled: Bool = false
    /// The settings of the glow. Nil while the switch is off.
    @Published private(set) var model: GlowModel?
    /// Why the glow cannot run, in words for Settings.
    @Published private(set) var problem: String?
    /// The key that shows and hides the glow while the switch is on.
    @Published private(set) var combo: KeyCombo?

    /// Everything that draws and listens. Made the first time the switch goes on and kept after
    /// that: switching off puts it to sleep (no window on screen, the sound tap closed, the
    /// render thread asleep in its run loop), it does not take it apart.
    private struct Engine {
        let loop: GlowLoop
        let tap: GlowAudioTap?
        let overlays: GlowOverlays
        let model: GlowModel
        let media: GlowNowPlaying
        let watcher: GlowWatcher
    }

    private static let noEngine = "This copy of Perch has no engine for the glow, or one of another version. Install Perch again."

    private var engine: Engine?
    private var running = false
    /// True in the development check, which leaves the players and Rimlight itself alone.
    private var checking = false
    private var launchWatch: NSObjectProtocol?

    private init() {
        combo = Self.savedCombo()
    }

    // MARK: The switch

    /// Starts or stops the glow to match the switch. Called once when Perch opens.
    func apply() {
        if enabled { start() } else { halt() }
        applyKey()
    }

    /// The switch, moved by the user. The first time, one line says why macOS is about to ask
    /// for System Audio Recording.
    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        // A copy of Perch without the engine: say so, and ask macOS for nothing.
        if on, !GlowCore.abiMatches {
            problem = Self.noEngine
            return
        }
        if on, !UserDefaults.standard.bool(forKey: "glow.explained") {
            let why = "To move with the music, the glow listens to the sound this Mac plays, so macOS asks once to allow System Audio Recording. Perch never opens the microphone, and no sound is recorded or kept."
            guard PermissionAsk.systemAudio(why) else {
                objectWillChange.send() // the switch in Settings goes back to off
                return
            }
            UserDefaults.standard.set(true, forKey: "glow.explained")
        }
        enabled = on
        apply()
        if on, !running {
            // It could not start, and the pane says why. The switch does not stay on for a glow
            // that is not there.
            enabled = false
            return
        }
        if !on { problem = nil }
        // Switching the feature on always shows the glow, also when its key hid it last time.
        if on, let model, !model.settings.enabled { model.settings.enabled = true }
    }

    /// The hot key: hides the glow, or shows it again. The switch stays on.
    func toggleShown() {
        model?.settings.enabled.toggle()
    }

    /// Writes a change that is still waiting. Called when Perch quits.
    func quit() {
        engine?.model.saveNow()
    }

    // MARK: The key

    func setCombo(_ combo: KeyCombo?) {
        let defaults = UserDefaults.standard
        defaults.set(combo == nil, forKey: "glow.keyOff")
        if let combo, let data = try? JSONEncoder().encode(combo) { defaults.set(data, forKey: "glow.key") }
        self.combo = combo
        applyKey()
    }

    private static func savedCombo() -> KeyCombo? {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "glow.keyOff") { return nil }
        return defaults.data(forKey: "glow.key").flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? defaultCombo
    }

    /// The key belongs to the feature: with the switch off it goes back to every app.
    private func applyKey() {
        guard running, !checking else {
            HotkeyCenter.shared.clear(Self.hotkeyID)
            return
        }
        HotkeyCenter.shared.set(Self.hotkeyID, combo, title: "Show or hide the screen glow") { [weak self] in
            self?.toggleShown()
        }
    }

    // MARK: Start and stop

    private func start() {
        guard !running else { return }
        guard let engine = engine ?? makeEngine(settings: Self.settingsDirectory(), demo: false, listens: true) else { return }
        self.engine = engine
        running = true
        if !checking {
            quitStandalone()
            launchWatch = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                if app?.bundleIdentifier == ScreenGlow.standaloneID { app?.terminate() }
            }
            engine.media.start()
            engine.media.setAlbumColorsWanted(engine.model.usesAlbumColors)
        }
        engine.loop.setPaused(false)
        engine.watcher.start()
        engine.overlays.settingsChanged()
        model = engine.model
    }

    /// The glow fades out and its windows leave the screen; the sound tap closes with the next
    /// frame, because a paused loop does not listen.
    private func halt() {
        guard running, let engine else { return }
        running = false
        if let launchWatch { NSWorkspace.shared.notificationCenter.removeObserver(launchWatch) }
        launchWatch = nil
        engine.model.saveNow()
        engine.watcher.stop()
        engine.media.stop()
        engine.model.mediaChanged(nil, automationDenied: false)
        engine.loop.setPaused(true)
        engine.overlays.settingsChanged()
        model = nil
    }

    private func quitStandalone() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Self.standaloneID) { app.terminate() }
    }

    private func makeEngine(settings directory: URL, demo: Bool, listens: Bool) -> Engine? {
        guard GlowCore.abiMatches else {
            problem = Self.noEngine
            return nil
        }
        guard let loop = GlowLoop(settingsDirectory: directory.path, demo: demo) else {
            problem = "The settings of the glow could not be read."
            return nil
        }
        guard let device = MTLCreateSystemDefaultDevice() else {
            problem = "This Mac has no Metal graphics, and the glow is drawn with Metal."
            return nil
        }
        let metal: GlowMetal
        do {
            metal = try GlowMetal(device: device)
        } catch {
            problem = "The glow could not be made ready to draw: " + error.localizedDescription
            return nil
        }
        // Nil only when memory is short; the glow then shows without following the sound.
        let tap = listens ? GlowAudioTap() : nil
        let overlays = GlowOverlays(loop: loop, metal: metal, tap: tap)
        let model = GlowModel(loop: loop, device: device, tap: tap) { [weak self] in
            self?.settingsChanged()
        }
        // What is playing, and the colors of its cover.
        let media = GlowNowPlaying(loop: loop) { [weak self] track, denied in
            guard let self, self.running else { return }
            self.engine?.model.mediaChanged(track, automationDenied: denied)
        }
        // Sleep, lock, battery and full-screen windows.
        let watcher = GlowWatcher(
            callbacks: .init(
                paused: { [weak self] paused in
                    guard let self, self.running, let engine = self.engine else { return }
                    engine.loop.setPaused(paused)
                    engine.overlays.settingsChanged()
                },
                power: { [weak self] battery, lowPower in
                    self?.engine?.overlays.setPower(onBattery: battery, lowPower: lowPower)
                },
                fullscreen: { [weak self] displays in self?.engine?.overlays.setFullscreen(displays) },
                woke: { [weak self] in
                    self?.engine?.overlays.wake()
                    self?.engine?.tap?.restartAfterWake()
                },
                tick: { [weak self] in self?.engine?.overlays.checkLayout() }),
            screens: { [weak self] in self?.engine?.overlays.overlaidScreens ?? [] },
            checksFullscreen: { [weak self] in
                guard let settings = self?.engine?.model.settings else { return false }
                return settings.pauseInFullscreen && settings.enabled && settings.animation != "Off"
            })
        problem = nil
        return Engine(loop: loop, tap: tap, overlays: overlays, model: model, media: media, watcher: watcher)
    }

    private func settingsChanged() {
        guard let engine else { return }
        engine.overlays.settingsChanged()
        guard running, !checking else { return }
        engine.media.setAlbumColorsWanted(engine.model.usesAlbumColors)
        engine.watcher.recheck() // "Pause for full-screen videos" applies at once
    }

    // MARK: Files

    /// Application Support/Perch/Glow, where settings.json is (Rimlight's own format). The first
    /// time, the settings of Rimlight as an app of its own are copied in, so the glow looks the
    /// way it did there.
    static func settingsDirectory() -> URL {
        let files = FileManager.default
        let base = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        let directory = base.appendingPathComponent("Perch/Glow", isDirectory: true)
        let file = directory.appendingPathComponent("settings.json")
        let old = base.appendingPathComponent("Rimlight/settings.json")
        if !files.fileExists(atPath: file.path), files.fileExists(atPath: old.path) {
            try? files.createDirectory(at: directory, withIntermediateDirectories: true)
            try? files.copyItem(at: old, to: file)
        }
        return directory
    }

    // MARK: Development aids

    /// For the pictures of Settings: the settings with the glow's defaults, tied to no screen,
    /// no sound and no saved file.
    private(set) lazy var demoModel: GlowModel? = {
        guard GlowCore.abiMatches, let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("perch-glow-demo", isDirectory: true)
        guard let loop = GlowLoop(settingsDirectory: scratch.path, demo: true) else { return nil }
        return GlowModel(loop: loop, device: device, tap: nil) {}
    }()

    /// --glow-test <dir>: lights the real screens from the engine's demo beat for a few seconds,
    /// saves a picture of the first overlay, switches the glow off and on again, and prints what
    /// it saw. It opens no sound tap, asks no player for a cover, saves no setting, takes no key
    /// and leaves Rimlight alone.
    func runCheck(directory: String) {
        checking = true
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("perch-glow-check-" + String(ProcessInfo.processInfo.processIdentifier), isDirectory: true)
        guard let made = makeEngine(settings: scratch, demo: true, listens: false) else {
            print("glow: " + (problem ?? "could not start"))
            exit(1)
        }
        engine = made
        print("engine " + GlowCore.appName + " " + GlowCore.version)
        start()
        after(2.5) {
            self.report("on")
            if let window = made.overlays.windows.first { AppDelegate.captureWindow(window, to: directory + "/glow-on.png") }
            let began = Self.cpuSeconds()
            self.after(3) {
                print(String(format: "cpu %.2f%% of one core over 3 s", (Self.cpuSeconds() - began) / 3 * 100))
                self.halt()
                // The glow fades out first; after that, off has to cost nothing.
                self.after(1.5) {
                    let idle = Self.cpuSeconds()
                    self.after(2) {
                    self.report("off")
                    print(String(format: "cpu %.2f%% of one core over 2 s while off", (Self.cpuSeconds() - idle) / 2 * 100))
                    self.start()
                    self.after(1.5) {
                        self.report("on again")
                        try? FileManager.default.removeItem(at: scratch)
                        exit(0)
                    }
                    }
                }
            }
        }
    }

    private func report(_ label: String) {
        let windows = engine?.overlays.windows ?? []
        let shown = windows.filter { $0.isVisible }.count
        let first = windows.first.map { ", first " + NSStringFromRect($0.frame) } ?? ""
        print(label + ": " + String(windows.count) + " overlays, " + String(shown) + " on screen" + first)
    }

    private func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            MainActor.assumeIsolated { work() }
        }
    }

    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
            + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
    }
}

/// The command-line check of the glow (see ScreenGlow.runCheck).
@MainActor
enum GlowCheck {
    /// True when the command line asked for the check, which then runs and ends the app.
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--glow-test"), args.indices.contains(index + 1) else { return false }
        ScreenGlow.shared.runCheck(directory: args[index + 1])
        return true
    }
}
