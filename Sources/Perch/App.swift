import AppKit
import SwiftUI

@main
@MainActor
struct PerchMain {
    static func main() {
        // Started by an assistant and not by a person: no app, only answers on standard output.
        if CommandLine.arguments.contains("--mcp") { AssistantDesk.run() }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // NSApplication holds its delegate weakly; keep it alive for the whole run loop.
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static private(set) var shared: AppDelegate?

    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var signalSources: [DispatchSourceSignal] = []
    private var dockWatch: Timer?
    private var relaunching = false
    /// False while only the license window is up: nothing was started, so nothing needs stopping.
    private var started = false

    /// The value that follows a flag on the command line.
    private func argument(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // The event that opened Perch is only at hand until launching is over.
        LaunchContext.read()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        // Opened by an update: the copy it replaces is still quitting. Start once it is gone.
        if let previous = AfterUpdate.previous {
            AfterUpdate.wait(for: previous) { [weak self] in
                if AfterUpdate.probe() { return }
                self?.launch()
            }
            return
        }
        launch()
    }

    private func launch() {
        // Without it ⌘V and the other editing keys do nothing in any text field (License.swift).
        EditMenu.install()
        // The license comes before everything else, the development aids included (License.swift).
        if LicenseCheck.run() { return }
        guard License.shared.unlocked else {
            // A locked Perch draws no dock, so the system Dock must not stay hidden from an earlier run.
            NativeDock.restore()
            LicenseGate.shared.show { [weak self] in self?.start() }
            return
        }
        start()
    }

    /// Everything Perch does at launch, once this Mac holds a license.
    private func start() {
        started = true
        let args = CommandLine.arguments
        let prefs = Prefs.shared

        // A development aid that draws nothing: print the sensors.
        if args.contains("--probe") {
            runProbe()
            return
        }
        // The cleanup's rules, or the uninstaller's finder, on this Mac or a made-up home; nothing moves.
        if CleanupCheck.run() { return }

        if args.contains("--sound-test") {
            print(Ambience.describe())
            exit(0)
        }
        // Prints the cards the window switcher would show now. Titles are counted, not printed.
        if args.contains("--switcher-list") {
            print(WindowSwitcher.describe())
            exit(0)
        }
        // Goes to one window as a chosen card does, and says what ended in front.
        if args.contains("--switcher-go") {
            // Without a number Perch must not start as if no check had been asked for.
            WindowSwitcher.goCheck(argument(after: "--switcher-go") ?? "", back: args.contains("--back"))
            return
        }
        // Carrier checks: pictures of the arrival, or its server alone with a test key.
        if CarrierCheck.run() { return }
        // The lock screen music card for a moment, with a made-up song.
        if LockScreenCheck.run() { return }
        // Icons: the folder maker and the picker.
        if IconCheck.run() { return }
        // Icons that move, made and read back, and the assistant's server asked every question.
        if IconFilmCheck.run() { return }
        // Updates: ask GitHub, check a Perch.app as a download is checked, or install from a local release.
        if UpdateCheck.run() { return }
        // Pictures of the What's New pages.
        if WhatsNewCheck.run() { return }
        // Tally's engine against its examples, then quits (TallyCheck.swift).
        if TallyCheck.run() { return }
        // Saved layouts that hold retired and made-up tile kinds, read as Perch reads them (Migrations.swift).
        if LayoutCheck.run() { return }
        // The frozen screen of the screenshot tool: stills, a cut, and the cover drawn (Screenshot.swift).
        if FreezeCheck.run() { return }
        // Dictation: the helper hears a file as it hears a take, or the speech model is fetched into a folder (Dictation.swift).
        if DictationCheck.run() { return }
        // Starts the wheel's helper for three seconds, stops it, and prints what happened.
        if args.contains("--wheel-check") {
            Wheel.shared.check()
            return
        }
        // Prints what Swoop has and lacks, and takes one picture it neither keeps nor sends.
        if args.contains("--swoop-check") {
            Swoop.shared.check()
            return
        }
        // Runs the Daylight engine on fixed dates and prints PASS or FAIL for each case.
        if args.contains("--daylight-check") {
            DaylightCheck.run()
        }

        // Shows only the notch panels for some seconds: nothing is saved, the system Dock is not touched.
        // Prints what Perch measured on each display, and the share of one core it used.
        if let seconds = argument(after: "--notch-test").flatMap({ Double($0) }) {
            prepareSnapshot()
            _ = Power.shared
            NotchController.shared.apply()
            NoticeCenter.shared.apply()
            after(2) {
                for surface in NotchController.shared.surfaces {
                    let g = surface.geometry
                    print("display \(surface.screenID): \(g.hasNotch ? "notch" : "pill") \(Int(g.pill.width))x\(Int(g.pill.height)), gap \(Int(g.gap)), window \(surface.panel.frame)")
                }
                // --open home (or shelf, clips, timer) measures the open panel instead of the closed one.
                if let tab = self.argument(after: "--open").flatMap({ NotchTab(rawValue: $0) }), let surface = NotchController.shared.surfaces.first {
                    NotchController.shared.pinnedOpen = true
                    NotchController.shared.expand(surface, tab: tab)
                }
                let start = processCPUSeconds()
                after(seconds) {
                    print(String(format: "cpu %.2f%% of one core over %.0f s", (processCPUSeconds() - start) / seconds * 100, seconds))
                    exit(0)
                }
            }
            return
        }

        let snapshot = argument(after: "--snapshot")
        if snapshot != nil { prepareSnapshot() }

        // Shows the dock for some seconds without touching the system Dock or the saved layout,
        // then prints the share of one core Perch used.
        if let seconds = argument(after: "--idle-test").flatMap({ Double($0) }) {
            prepareSnapshot()
            _ = Power.shared
            SystemStats.shared.start()
            DockController.shared.show()
            after(4) {
                let start = processCPUSeconds()
                after(seconds) {
                    print(String(format: "idle cpu %.2f%% of one core over %.0f s", (processCPUSeconds() - start) / seconds * 100, seconds))
                    exit(0)
                }
            }
            return
        }

        _ = Power.shared
        SystemStats.shared.start()
        if let snapshot {
            DockController.shared.show()
            runSnapshot(directory: snapshot)
            return
        }

        // Once, after the trim: puts back what removed features changed in Finder and the Keychain,
        // moves their settings, and moves the drawer's apps into the dock (Migrations.swift).
        Migrations.healOnce()
        MusicCardStyle.renameSaved()
        installSignalHandlers()
        License.shared.startChecks()
        Updater.shared.start()
        applyStatusItem()
        MediaController.shared.start()
        Hotkeys.shared.enabled = true
        Hotkeys.shared.apply(prefs.spaceKeys)
        NotchController.shared.apply()
        NoticeCenter.shared.apply()
        ClipboardService.shared.apply()
        AppUpdater.shared.applyWeekly()
        FolderOverlay.shared.warm()
        LineFieldRenderer.warm()
        Phase12.start()
        Daylight.shared.start()
        WindowSwitcher.shared.apply()
        Phase13.start()
        Tools.start()
        ToolBox.joinLauncher()
        Carrier.shared.apply()
        Wheel.shared.apply()
        LockScreenMusic.shared.apply()
        AssistantDoor.shared.apply()
        if prefs.dockEnabled {
            DockController.shared.show()
            SecondaryDocks.shared.apply()
        }
        if prefs.dockEnabled, prefs.hideNativeDock {
            NativeDock.hide()
        } else {
            // The system Dock is to show. If an earlier run ended without putting it back (a crash,
            // a power cut), put it back now.
            NativeDock.restore()
        }
        // The Dock's own shortcut, or another app, can bring the system Dock back. Put it away again.
        dockWatch = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard Prefs.shared.dockEnabled, Prefs.shared.hideNativeDock else { return }
                NativeDock.enforce()
                NativeDock.noteIfShowing(dragging: DockModel.shared.draggingID != nil)
            }
        }
        let firstRun = !UserDefaults.standard.bool(forKey: "didFirstRun")
        UserDefaults.standard.set(true, forKey: "didFirstRun")
        let updated = Updater.shared.justUpdated || AfterUpdate.previous != nil
        // The Perch film plays on the first run and after an update, and the rest waits for it
        // (IntroFilm.swift). Any other launch, login included, goes straight on.
        guard firstRun || updated, WhatsNew.shared.film, IntroFilm.shared.available else {
            welcome(firstRun: firstRun, updated: updated)
            return
        }
        IntroFilm.shared.play { [weak self] in
            self?.welcome(firstRun: firstRun, updated: updated)
        }
    }

    /// What comes up once Perch has started.
    private func welcome(firstRun: Bool, updated: Bool) {
        if WhatsNew.shared.launched(updated: updated && !firstRun) {
            // An update opened this copy: the page about it comes up instead of Settings.
        } else if updated && !firstRun {
            // An update with no page: back to work without a window.
        } else if firstRun {
            // The first run is three short steps, not all of Settings.
            FirstRun.shared.show()
        } else if !LaunchContext.atLogin {
            // Opening Perch opens Settings at once. At login Perch starts without a window.
            // Shortcuts pressed while Perch was starting have waited until now. They are meant for the
            // window that is in front, so they go first: the first wait lets a long start come to its
            // end, the second one lets the keys through.
            after(0.05) { after(0.1) { self.showSettings() } }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard started else { return }
        // From here on nothing may put the system Dock away again.
        dockWatch?.invalidate()
        dockWatch = nil
        LayoutStore.shared.saveNow()
        ClipboardService.shared.saveNow(wait: true)
        ClipboardService.shared.removeScratch()
        Phase12.stop()
        Phase13.stop()
        Tools.stop()
        Wheel.shared.stop()
        Carrier.shared.quit()
        // A restart keeps the system Dock hidden; putting it back would only make it flash.
        if !relaunching { NativeDock.restore() }
    }

    /// Quits and opens Perch again. macOS shows a new Screen Recording grant only to a fresh process.
    func relaunch() {
        guard let reopen = openOnceGone() else { return }
        relaunching = true
        // The Dock stays hidden across the restart. If no new copy comes up, the helper puts it back.
        NativeDock.restarting(true)
        NSApp.terminate(nil)
        // Still here: something held the quit back, so there is no restart. A later quit is a plain one.
        relaunching = false
        NativeDock.restarting(false)
        kill(reopen.processIdentifier, SIGKILL)
    }

    /// Quits for an update whose new copy is already open and waiting for this one to go
    /// (Updates.swift). The system Dock stays hidden: the new copy hides it again at once and
    /// takes it over. If it never gets that far, this copy's helper puts the Dock back.
    func quitForUpdate() {
        relaunching = true
        NativeDock.restarting(true)
        NSApp.terminate(nil)
    }

    /// Quits the normal way, so the system Dock comes back, and opens Perch again. Used when the
    /// license stops holding: the new copy starts at the license window.
    func restartLocked() {
        _ = openOnceGone()
        NSApp.terminate(nil)
    }

    /// A helper that opens Perch again once this copy is gone, however long quitting takes: before
    /// that, open would only bring this copy forward. macOS can take a moment to see that it is
    /// gone, so open gets three tries.
    private func openOnceGone() -> Process? {
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        reopen.arguments = [
            "-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; for n in 1 2 3; do /usr/bin/open \"$0\" && exit; sleep 1; done",
            Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier),
        ]
        do { try reopen.run() } catch { return nil }
        return reopen
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening Perch while it runs brings up Settings. With the menu bar icon switched off,
    /// this is the way back to them.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard License.shared.unlocked else {
            LicenseGate.shared.show { [weak self] in self?.start() }
            return true
        }
        showSettings()
        return true
    }

    /// Routes kill/interrupt signals through a normal quit, so the system Dock is restored.
    private func installSignalHandlers() {
        for number in [SIGTERM, SIGINT, SIGHUP, SIGQUIT] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    // MARK: Menu bar

    /// Shows the menu bar icon while its switch in Settings is on, and takes it away when it is off.
    func applyStatusItem() {
        if Prefs.shared.menuBarIcon {
            if statusItem == nil { setupStatusItem() }
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = PerchMark.menuBarImage()
        let menu = NSMenu()
        menu.delegate = self
        statusItem = item
        // A click opens the panel. The menu stays, for a right click.
        MenuPanel.shared.attach(item, menu: menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(ActionItem("Settings…") { [weak self] in self?.showSettings() })
        menu.addItem(ActionItem(Updater.shared.menuTitle) { Updater.shared.menuAction() })
        if WhatsNew.shared.hasPages {
            menu.addItem(ActionItem("What's New in Perch") { WhatsNew.shared.show() })
        }
        menu.addItem(ActionItem("Widget Library…") { Library.shared.show() })
        menu.addItem(ActionItem("Perch Cleaner…") { CleanupWindow.shared.show() })
        menu.addItem(ActionItem("Edit Dock", checked: DockUI.shared.editing) { DockUI.shared.editing.toggle() })
        menu.addItem(.separator())
        let enabled = Prefs.shared.dockEnabled
        menu.addItem(ActionItem("Perch Dock", checked: enabled) { [weak self] in self?.setDockEnabled(!enabled) })
        let hidden = Prefs.shared.hideNativeDock
        menu.addItem(ActionItem("Hide System Dock", checked: hidden) { [weak self] in
            self?.setNativeDockHidden(!hidden)
        })
        menu.addItem(ActionItem("Auto-hide Perch", checked: Prefs.shared.autohide) {
            Prefs.shared.autohide.toggle()
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Notch Panel", checked: NotchPrefs.shared.enabled) {
            NotchPrefs.shared.enabled.toggle()
            FeatureEffects.notch()
        })
        menu.addItem(ActionItem("Windows on ⌘ Tab", checked: Prefs.shared.switcher) {
            Prefs.shared.switcher.toggle()
            WindowSwitcher.shared.apply()
        })
        menu.addItem(ActionItem("Wheel on File Drags", checked: Wheel.shared.enabled) {
            Wheel.shared.enabled.toggle()
            Wheel.shared.apply()
        })
        menu.addItem(ActionItem("Dictation", checked: SystemPrefs.shared.dictation) {
            let on = !SystemPrefs.shared.dictation
            SystemPrefs.shared.dictation = on
            Dictation.shared.switched(on)
        })
        if SystemPrefs.shared.shots {
            let capture = NSMenuItem(title: "Screenshot", action: nil, keyEquivalent: "")
            let modes = NSMenu()
            for mode in ShotMode.allCases {
                modes.addItem(ActionItem(mode.title) {
                    // After the menu has closed, so it is not in the picture.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Screenshotter.shared.start(mode) }
                })
            }
            modes.addItem(.separator())
            modes.addItem(ActionItem("Pin Last Screenshot") { Screenshotter.shared.pinLast() })
            capture.submenu = modes
            menu.addItem(capture)
        }
        if SystemPrefs.shared.launcher {
            menu.addItem(ActionItem("Launcher") { Launcher.shared.show() })
        }
        if Swoop.shared.working {
            menu.addItem(ActionItem("Stop Swoop") { Swoop.shared.stop() })
        } else if Swoop.shared.enabled {
            menu.addItem(ActionItem("Ask Swoop") { Swoop.shared.open() })
        }
        menu.addItem(ActionItem("Full-Screen Player") { PlayerWindow.shared.open() })
        menu.addItem(ActionItem("Floating Player", checked: FloatingPlayer.shared.isOpen) {
            FloatingPlayer.shared.isOpen ? FloatingPlayer.shared.close() : FloatingPlayer.shared.show()
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit Perch") { NSApp.terminate(nil) })
    }

    // MARK: Actions

    /// The one switch: on shows Perch and puts the system Dock away, off does the reverse.
    func setDockEnabled(_ enabled: Bool) {
        guard enabled != Prefs.shared.dockEnabled else { return }
        Prefs.shared.dockEnabled = enabled
        SecondaryDocks.shared.apply()
        if enabled {
            DockController.shared.show()
            if Prefs.shared.hideNativeDock { NativeDock.hide() }
        } else {
            DockController.shared.hide()
            NativeDock.restore(userInitiated: true)
        }
    }

    func setNativeDockHidden(_ hidden: Bool) {
        guard hidden != Prefs.shared.hideNativeDock else { return }
        Prefs.shared.hideNativeDock = hidden
        guard Prefs.shared.dockEnabled else { return }
        if hidden {
            NativeDock.hide()
        } else {
            NativeDock.restore(userInitiated: true)
        }
    }

    /// True while the settings window is on screen. Lets its panes stop polling when it is closed.
    var settingsVisible: Bool { settingsWindow?.isVisible ?? false }

    /// Brings up Settings at once.
    func showSettings(pane: SettingsPane? = nil) {
        if let pane { SettingsRouter.shared.pane = pane }
        // A search left in the field would keep the sidebar on old results.
        if pane != nil || !settingsVisible { SettingsRouter.shared.query = "" }
        Wallpaper.shared.load()
        let window = settingsWindow ?? makeSettingsWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// The settings window: dark from edge to edge, whatever the system's appearance, so it
    /// reads as one piece with the notch and the dock.
    private func makeSettingsWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView())
        // The window sets its own size; without this the hosting view adds the title bar height.
        hosting.sizingOptions = []
        // The window keeps the toolbar it is given below.
        hosting.sceneBridgingOptions = []
        let window = NSWindow(contentViewController: hosting)
        window.title = "Perch Settings"
        // The content runs under the title bar, so the sidebar reaches the top edge.
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        // The film's graphite ground, solid: nothing shows the desktop through it.
        window.isOpaque = true
        window.backgroundColor = Film.groundNS
        // An empty toolbar makes the title bar as tall as the one of System Settings.
        let toolbar = NSToolbar(identifier: "PerchSettings")
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        // One width, any height.
        window.setContentSize(SettingsMetrics.window)
        window.contentMinSize = CGSize(width: SettingsMetrics.window.width, height: SettingsMetrics.minHeight)
        window.contentMaxSize = CGSize(width: SettingsMetrics.window.width, height: 4000)
        window.center()
        settingsWindow = window
        return window
    }

    // MARK: Snapshot (development aid: renders the UI to PNG files, then exits)

    /// Sets up what a snapshot run shows. Nothing here is saved.
    ///   --preset <name>     one of the library presets
    ///   --tiles a:size,b    a tile list, for example cpu:wide,ram,dotClock:medium,apps
    ///   --palette <name>    one of the palettes
    ///   --demo              fixed readings, track, events and weather instead of live ones
    ///   --edit              edit mode
    private func prepareSnapshot() {
        let args = CommandLine.arguments
        let store = LayoutStore.shared
        store.persists = false
        NotchStore.shared.persists = false
        if let name = argument(after: "--preset"), let preset = Preset.all.first(where: { $0.name == name }) {
            store.apply(preset)
        }
        if let list = argument(after: "--tiles") {
            // kind[:size[:path[:label]]], so "numeralClock:medium::round" gives the round face.
            let tiles: [TileSpec] = list.split(separator: ",").compactMap { entry in
                let parts = entry.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                guard let kind = parts.first.flatMap({ TileKind(rawValue: $0) }) else { return nil }
                func part(_ i: Int) -> String? { parts.count > i && !parts[i].isEmpty ? parts[i] : nil }
                return TileSpec(kind, part(1).flatMap(TileSize.init(rawValue:)), path: part(2), label: part(3))
            }
            store.update { $0.tiles = tiles }
        }
        if let list = argument(after: "--notch-tiles") {
            NotchStore.shared.set(list.split(separator: ",").compactMap { (entry: Substring) -> TileSpec? in
                let parts = entry.split(separator: ":").map(String.init)
                guard let kind = parts.first.flatMap({ TileKind(rawValue: $0) }) else { return nil }
                let size = parts.count > 1 ? TileSize(rawValue: parts[1]) : nil
                return TileSpec(kind, size, label: parts.count > 2 ? parts[2] : nil)
            })
        }
        if let name = argument(after: "--palette") { store.apply(Palette.named(name)) }
        if args.contains("--demo") || args.contains("--demo-media") { MediaController.shared.showDemoTrack() }
        if args.contains("--demo") {
            SystemPrefs.demo = true
            SystemStats.shared.showDemo()
            CalendarService.shared.showDemo()
            WeatherService.shared.showDemo()
            ClipboardService.shared.showDemo()
            Lyrics.shared.showDemo()
            Countdown.shared.showDemo()
            Daylight.shared.showDemo()
            Monitor.shared.showDemo()
            AppVolumes.shared.showDemo()
            ProcessTools.shared.showDemo()
            CleanupScanner.shared.showDemo()
            Cleaner.shared.showDemo()
            AppCenter.shared.showDemo()
            AppUpdater.shared.showDemo()
            MediaTools.shared.showDemo()
        }
        if args.contains("--demo-focus") { FocusSession.shared.showDemo() }
        if args.contains("--edit") { DockUI.shared.editing = true }
    }

    /// Writes dock.png, library.png and one settings-<pane>.png per settings pane.
    private func runSnapshot(directory: String) {
        after(2.6) {
            // With --shots only the extra shots are taken, and only the ones asked for.
            if let wanted = self.argument(after: "--shots") {
                // "--shots settings" takes the settings panes alone; "settings-dock" only that one.
                if wanted.hasPrefix("settings") {
                    self.showSettings()
                    // --tall draws each pane to its full length.
                    if CommandLine.arguments.contains("--tall") {
                        self.settingsWindow?.setContentSize(CGSize(width: SettingsMetrics.window.width, height: 1500))
                    }
                    self.snapshot(panes: SettingsPane.allCases.filter { ("settings-" + $0.rawValue).contains(wanted) }, directory: directory)
                } else {
                    self.snapshotExtras(directory: directory)
                }
                return
            }
            Self.writePNG(DockController.shared.panel.contentView, to: directory + "/dock.png")
            if CommandLine.arguments.contains("--dock-only") { exit(0) }
            Library.shared.show(section: .presets)
            after(1.2) {
                Self.writePNG(Library.shared.window?.contentView, to: directory + "/library-presets.png")
                LibraryRouter.shared.section = .all
                after(1.0) {
                    Self.writePNG(Library.shared.window?.contentView, to: directory + "/library-all.png")
                    Library.shared.window?.close()
                    self.showSettings()
                    self.snapshot(panes: SettingsPane.allCases, directory: directory)
                }
            }
        }
    }

    private func snapshot(panes: [SettingsPane], directory: String) {
        guard let pane = panes.first else {
            let wanted = argument(after: "--shots")
            // One pane was asked for by name: there is nothing more to draw.
            if let wanted, wanted != "settings" { exit(0) }
            // Last, the sidebar with search results in it.
            SettingsRouter.shared.query = "clipboard"
            after(0.8) {
                if let window = self.settingsWindow { Self.captureWithBackdrop(window, to: directory + "/settings-search.png") }
                SettingsRouter.shared.query = ""
                self.settingsWindow?.orderOut(nil)
                if wanted == nil { self.snapshotExtras(directory: directory) } else { exit(0) }
            }
            return
        }
        SettingsRouter.shared.pane = pane
        after(0.8) {
            // The window server draws the Portal pane's scenes, stopped in mid-animation, so
            // the pictures come from it. A tall window does not fit on the screen, so it is
            // drawn without the desktop under it.
            if let window = self.settingsWindow {
                let path = directory + "/settings-\(pane.rawValue).png"
                if CommandLine.arguments.contains("--drawn") {
                    // Drawn by the window itself, for when the window server gives no picture.
                    Self.writePNG(window.contentView, to: path)
                } else if CommandLine.arguments.contains("--tall") {
                    Self.captureWindow(window, to: path)
                } else {
                    Self.captureWithBackdrop(window, to: path)
                }
            }
            self.snapshot(panes: Array(panes.dropFirst()), directory: directory)
        }
    }

    /// The notch panel, the music views and an open folder, each drawn in a window of its own.
    private func snapshotExtras(directory: String) {
        typealias Shot = (name: String, size: CGSize, view: () -> AnyView)
        var shots: [Shot] = []
        // The three steps of the first run.
        for step in 0..<3 {
            shots.append(("first-run-" + String(step + 1), FirstRunView.size, { AnyView(FirstRunView(step: step) {}) }))
        }
        let notices = NoticeCenter.shared
        for hasNotch in [true, false] {
            let surface = NotchController.shared.previewSurface(hasNotch: hasNotch)
            let size = surface.geometry.canvas
            let tag = hasNotch ? "notch" : "island"
            shots.append((tag + "-rest", size, {
                surface.expanded = false
                notices.showDemo(nil)
                return AnyView(NotchRoot(surface: surface))
            }))
            shots.append((tag + "-notice", size, {
                notices.showDemo(.charging(72))
                return AnyView(NotchRoot(surface: surface))
            }))
            for tab in hasNotch ? NotchTab.allCases : [NotchTab.home] {
                shots.append((tag + "-open-" + tab.rawValue, size, {
                    notices.showDemo(nil)
                    NotchStore.shared.tab = tab
                    NotchStore.shared.visible = true
                    surface.expanded = true
                    return AnyView(NotchRoot(surface: surface))
                }))
            }
        }
        if let now = MediaController.shared.now {
            shots.append(("music-cards-wide", CGSize(width: 1160, height: 470), {
                AnyView(VStack(spacing: 14) {
                    ForEach([[MusicCardStyle.fullArt, .artSide], [.light, .vinyl], [.sleeve]], id: \.self) { row in
                        HStack(spacing: 14) {
                            ForEach(row) { MusicCard(style: $0, now: now).frame(width: 554, height: 132) }
                        }
                    }
                }.padding(20))
            }))
            shots.append(("music-cards-tall", CGSize(width: 1700, height: 408), {
                AnyView(HStack(spacing: 14) {
                    ForEach(MusicCardStyle.allCases) { MusicCard(style: $0, now: now, radius: 24).frame(width: 240, height: 368) }
                    MusicCard(style: .vinyl, now: now).frame(width: 132, height: 132)
                }.padding(20))
            }))
        }
        // The cards that widgets open into: in the middle of the bar, at its ends, and over a short bar.
        let cards: [(String, TileKind, String, Int, Bool)] = [
            ("weather", .weather, "Plum", 2, false), ("calendar", .date, "Plum", 4, false), ("clock", .timeConverter, "Plum", 0, false),
            ("system", .cpu, "Plum", 3, false), ("music", .music, "Plum", 5, false),
            ("clock-sky", .timeConverter, "Sky", 2, false), ("weather-dark", .weather, "Dark", 2, false), ("clock-dark", .timeConverter, "Dark", 5, false),
            ("calendar-light", .date, "Light", 0, false), ("system-mint", .cpu, "Mint", 2, false), ("music-ember", .music, "Ember", 2, false),
            ("calendar-blossom", .date, "Blossom", 0, true),
        ]
        for (name, kind, palette, slot, short) in cards {
            shots.append(("card-" + name, CGSize(width: 1100, height: 420), {
                LayoutStore.shared.apply(Palette.named(palette))
                return AnyView(HoverCardDemo(kind: kind, look: LayoutStore.shared.look, slot: slot, short: short))
            }))
        }
        for palette in Palette.all {
            shots.append(("look-" + palette.name.lowercased(), CGSize(width: 1100, height: 100), {
                LayoutStore.shared.apply(palette)
                return AnyView(HoverCardDemo(kind: nil, look: LayoutStore.shared.look, slot: 0, short: false))
            }))
        }
        for style in PlayerStyle.allCases {
            shots.append(("player-" + style.rawValue, CGSize(width: 1280, height: 800), {
                AnyView(PlayerView(fixedStyle: style, lyrics: style == .glow))
            }))
        }
        shots.append(("dock-second-display", CGSize(width: 1100, height: 150), {
            LayoutStore.shared.ensureSpace(forDisplay: "demo")
            return AnyView(SecondaryDockView(displayKey: "demo"))
        }))
        shots.append(("folder-open", CGSize(width: 1280, height: 800), {
            let apps = ["Notes", "Calendar", "Maps", "Music", "Photos", "Mail", "Weather"].map { "/System/Applications/" + $0 + ".app" }
            NotchStore.shared.set([TileSpec(.appGroup, paths: apps, label: "Everyday")])
            let id = NotchStore.shared.tiles[0].id
            FolderOverlay.shared.showDemo(
                FolderOverlay.Request(id: id, source: .group(id), origin: CGRect(x: 760, y: 18, width: 56, height: 56), aboveDock: true, radius: 14),
                screen: CGRect(x: 0, y: 0, width: 1280, height: 800)
            )
            return AnyView(FolderOverlayView())
        }))
        for pictures in [true, false] {
            shots.append((pictures ? "switcher" : "switcher-icons", CGSize(width: 1280, height: 800), {
                WindowSwitcher.shared.showDemo(pictures: pictures)
                return AnyView(SwitcherView())
            }))
        }
        // Two windows of one app that look alike, the second one marked.
        shots.append(("switcher-twins", CGSize(width: 1280, height: 800), {
            WindowSwitcher.shared.showDemo(twins: true)
            return AnyView(SwitcherView())
        }))
        shots.append(("launcher", CGSize(width: 800, height: 620), {
            Launcher.shared.showDemo(chat: false)
            return AnyView(LauncherView())
        }))
        shots.append(("launcher-ai", CGSize(width: 800, height: 620), {
            Launcher.shared.showDemo(chat: true)
            return AnyView(LauncherView())
        }))
        for view in ["home", "actions", "clipboard", "emoji", "schedule", "notes", "form"] {
            shots.append(("launcher-" + view, CGSize(width: 800, height: 620), {
                Launcher.shared.showDemo(view: view)
                return AnyView(LauncherView())
            }))
        }
        shots.append(("launcher-notes-window", CGSize(width: 360, height: 420), {
            FloatingNotes.shared.showDemo()
            return AnyView(FloatingNotesView())
        }))
        let ringShots: [(String, WindowAction?, Double?)] = [
            ("ring-middle", .maximize, nil), ("ring-left", .left, Double.pi * 0.98),
            ("ring-top-right", .topRight, Double.pi / 4), ("ring-two-thirds", .firstTwoThirds, Double.pi * 1.03),
        ]
        for (name, action, angle) in ringShots {
            shots.append((name, CGSize(width: WindowRing.side, height: WindowRing.side), {
                WindowRing.shared.showDemo(action, angle: angle)
                return AnyView(RingView())
            }))
        }
        shots.append(("ring-preview", CGSize(width: 1280, height: 800), {
            WindowPreview.shared.showDemo(WindowAction.left.frame(in: CGRect(x: 0, y: 0, width: 1280, height: 800), gap: 10) ?? .zero)
            return AnyView(WindowPreviewView())
        }))
        shots.append(("shot-hud", ShotHUD.size, {
            ShotHUD.shared.showDemo()
            return AnyView(ShotHUDView())
        }))
        shots.append(("shot-picker", CGSize(width: 520, height: 150), { AnyView(ShotPickerView()) }))
        ShotHUD.shared.showDemo()
        if let shot = ShotHUD.shared.shot {
            let model = AnnotateModel(shot)
            model.showDemo()
            let view = AnnotateView(model: model, close: {})
            shots.append(("shot-annotate", CGSize(width: 1100, height: 760), { AnyView(view) }))
            // The window at its narrowest: every toolbar button keeps its words.
            let narrowest = Annotator.narrowest(NSHostingController(rootView: view))
            shots.append(("shot-annotate-narrowest", CGSize(width: narrowest, height: 560), { AnyView(view) }))
        }
        // The focus session last: it takes the place of the demo countdown.
        for hasNotch in [true, false] {
            let surface = NotchController.shared.previewSurface(hasNotch: hasNotch)
            let size = surface.geometry.canvas
            let tag = hasNotch ? "notch" : "island"
            shots.append((tag + "-focus", size, {
                Countdown.shared.cancel()
                FocusSession.shared.showDemo()
                notices.showDemo(nil)
                surface.expanded = false
                return AnyView(NotchRoot(surface: surface))
            }))
            shots.append((tag + "-focus-blocked", size, {
                notices.showDemo(.blocked("Discord"))
                return AnyView(NotchRoot(surface: surface))
            }))
            if hasNotch {
                shots.append((tag + "-focus-open", size, {
                    notices.showDemo(nil)
                    NotchStore.shared.tab = .live
                    NotchStore.shared.visible = true
                    surface.expanded = true
                    return AnyView(NotchRoot(surface: surface))
                }))
            }
        }
        // The menu bar panel: every tab and every screen below Tools.
        for tab in PanelTab.allCases {
            shots.append(("panel-" + tab.rawValue, CGSize(width: 400, height: tab == .tools || tab == .controls ? 1640 : 980), {
                MenuPanel.shared.plain = true
                MenuPanel.shared.page = nil
                MenuPanel.shared.tab = tab
                return AnyView(PanelRoot().padding(.top, 20).frame(maxHeight: .infinity, alignment: .top))
            }))
        }
        for page in PanelPage.allCases {
            shots.append(("panel-page-" + page.rawValue, CGSize(width: 400, height: 760), {
                MenuPanel.shared.plain = true
                MenuPanel.shared.tab = .tools
                MenuPanel.shared.page = page
                return AnyView(PanelRoot().padding(.top, 20).frame(maxHeight: .infinity, alignment: .top))
            }))
        }
        // Perch Cleaner: each module's first screen, its summary and its lists.
        func cleaner(_ name: String, _ section: CleanupSection, height: CGFloat = 720, start: Bool = false, set: @escaping () -> Void = {}) {
            shots.append(("cleanup-" + name, CGSize(width: 1040, height: height), {
                CleanupRouter.shared.section = section
                set()
                return AnyView(CleanupWindowView(plain: true, start: start))
            }))
        }
        cleaner("start", .cleanup, start: true)
        cleaner("summary", .cleanup) { CleanupRouter.shared.cleanupReviewing = false }
        cleaner("window", .cleanup, height: 1240) { CleanupRouter.shared.cleanupReviewing = true }
        cleaner("apps-start", .applications, start: true)
        cleaner("apps-summary", .applications) { AppCenter.shared.reviewing = false }
        cleaner("apps", .applications, height: 820) {
            AppCenter.shared.reviewing = true
            AppCenter.shared.tab = .apps
        }
        cleaner("apps-leftovers", .applications) {
            AppCenter.shared.reviewing = true
            AppCenter.shared.tab = .leftovers
        }
        cleaner("apps-updates", .applications) {
            AppCenter.shared.reviewing = true
            AppCenter.shared.tab = .updates
        }
        shots.append(("cleanup-review", CGSize(width: 580, height: 420), {
            let rows = CleanupScanner.shared.items.filter { $0.chosen && $0.selectable }
            let context = CleanupContext.fake(home: URL(fileURLWithPath: "/Users/you"), root: URL(fileURLWithPath: "/"))
            return AnyView(CleanupReviewSheet(rows: rows, context: context, cancel: {}, move: {}).background(Color(white: 0.14)))
        }))
        // --shots <text> keeps the shots whose name has that text in it.
        if let wanted = argument(after: "--shots") { shots = shots.filter { $0.name.contains(wanted) } }
        shoot(shots, directory: directory)
    }

    private func shoot(_ shots: [(name: String, size: CGSize, view: () -> AnyView)], directory: String) {
        guard let shot = shots.first else { exit(0) }
        let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: 40, y: 40), size: shot.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(calibratedWhite: 0.42, alpha: 1)
        let host = NSHostingView(rootView: shot.view().frame(width: shot.size.width, height: shot.size.height))
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        after(1.1) {
            Self.writePNG(host, to: directory + "/" + shot.name + ".png")
            window.orderOut(nil)
            self.shoot(Array(shots.dropFirst()), directory: directory)
        }
    }

    /// A picture of one of Perch's own windows as the window server draws it.
    /// The function is looked up by name because this kit no longer declares it.
    static func captureWindow(_ window: NSWindow, to path: String) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            print("no window capture on this macOS")
            return
        }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        // Only this window (option 8), without its shadow (1), at full resolution (8).
        guard let image = capture(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue() else {
            print("the capture gave no picture")
            return
        }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("wrote " + path)
    }

    /// A picture of one of Perch's windows as it stands on the screen: the window and the desktop
    /// under it. Without the Screen Recording permission the system leaves other apps' windows out.
    static func captureWithBackdrop(_ window: NSWindow, to path: String) {
        guard let main = NSScreen.screens.first else { return }
        let frame = window.frame
        // The window server counts y down from the top of the main display.
        let rect = CGRect(x: frame.minX, y: main.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        // The window and everything below it (4 | 8), at full resolution (8).
        capture(rect, list: 4 | 8, window: UInt32(window.windowNumber), image: 8, to: path)
    }

    private static func capture(_ rect: CGRect, list: UInt32, window: UInt32, image: UInt32, to path: String) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            print("no window capture on this macOS")
            return
        }
        let create = unsafeBitCast(symbol, to: Capture.self)
        guard let picture = create(rect, list, window, image)?.takeRetainedValue() else {
            print("the capture gave no picture")
            return
        }
        try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("wrote " + path)
    }

    /// Prints what the sensors read on this Mac, then exits.
    private func runProbe() {
        let s = SystemStats.shared.probe()
        print(String(format: "cpu %.1f%%  cores %d", s.cpu * 100, s.cores.count))
        print("memory " + Fmt.bytes(Double(s.memUsed)) + " of " + Fmt.bytes(Double(s.memTotal)))
        print("gpu " + (s.gpu.map { String(format: "%.1f%%", $0 * 100) } ?? "not reported"))
        print("temperature " + (s.temp.map { String(format: "%.1f C", $0) } ?? "not reported") + "  thermal state \(s.thermal.rawValue)")
        print("fans " + (s.fans.isEmpty ? "none" : s.fans.map { String(Int($0)) }.joined(separator: ", ") + " rpm, max \(Int(s.fanMax))"))
        print("disk " + Fmt.disk(s.diskFree) + " free of " + Fmt.disk(s.diskTotal))
        print("battery " + (s.battery.map { Fmt.percent($0) + (s.charging ? " charging" : "") } ?? "none"))
        print("network down " + Fmt.rate(s.down) + "  up " + Fmt.rate(s.up))
        print("top memory " + s.topMemory.map { $0.name + " " + Fmt.bytes($0.value) }.joined(separator: ", "))
        print("top cpu " + s.topCPU.map { $0.name + " " + Fmt.percent($0.value) }.joined(separator: ", "))
        exit(0)
    }

    private static func writePNG(_ view: NSView?, to path: String) {
        guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

/// How Perch was started. At login it starts quietly; opened by someone, it opens Settings.
@MainActor
enum LaunchContext {
    /// True when macOS started Perch as a login item rather than someone opening it.
    private(set) static var atLogin = false

    static func read() {
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            atLogin = true
            return
        }
        // A login item added with SMAppService is started without that mark. A start in the first
        // two minutes of the session counts as one.
        if let since = sessionStart() {
            atLogin = Date().timeIntervalSince(since) < 120
        }
    }

    /// When the person now at the Mac logged in, from the login records.
    private static func sessionStart() -> Date? {
        setutxent()
        defer { endutxent() }
        var latest: Date?
        while let entry = getutxent() {
            var record = entry.pointee
            guard record.ut_type == USER_PROCESS else { continue }
            let line = withUnsafeBytes(of: &record.ut_line) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            guard line == "console" else { continue }
            let when = Date(timeIntervalSince1970: TimeInterval(record.ut_tv.tv_sec))
            if latest.map({ when > $0 }) ?? true { latest = when }
        }
        return latest
    }
}
