import AppKit
import SwiftUI

@main
@MainActor
struct PerchMain {
    static func main() {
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

        // Development aids that draw nothing: print the sensors, or write sample wallpapers.
        if args.contains("--probe") {
            runProbe()
            return
        }
        // The cleanup's rules, or the uninstaller's finder, on this Mac or a made-up home; nothing moves.
        if CleanupCheck.run() { return }
        if let directory = argument(after: "--wallpaper-test") {
            WallpaperStudio.shared.writeSamples(to: directory, picture: argument(after: "--picture").map { URL(fileURLWithPath: $0) })
            exit(0)
        }

        if args.contains("--sound-test") {
            print(Ambience.describe())
            exit(0)
        }
        // Prints the cards the window switcher would show now. Titles are counted, not printed.
        if args.contains("--switcher-list") {
            print(WindowSwitcher.describe())
            exit(0)
        }
        // Carrier checks: pictures of the arrival, or its server alone with a test key.
        if CarrierCheck.run() { return }
        // The lyrics on the desktop alone, with a made-up song.
        if LyricsCheck.run() { return }
        // The screen glow on the real screens for a few seconds, from the engine's own demo beat.
        if GlowCheck.run() { return }
        // The opening animation alone, with pictures of it along the way.
        if OpeningCheck.run() { return }
        // The lock screen music card for a moment, with a made-up song.
        if LockScreenCheck.run() { return }
        // Icons: the packs, the folder maker, a Finder write on scratch copies, and the picker.
        if IconCheck.run() { return }
        // Updates: ask GitHub, check a Perch.app as a download is checked, or install from a local release.
        if UpdateCheck.run() { return }
        // Pictures of the What's New pages.
        if WhatsNewCheck.run() { return }
        // Tally's engine against its examples, then quits (TallyCheck.swift).
        if TallyCheck.run() { return }
        // Saved layouts that hold retired and made-up tile kinds, read as Perch reads them (Migrations.swift).
        if LayoutCheck.run() { return }
        // Starts the wheel's helper for three seconds, stops it, and prints what happened.
        if args.contains("--wheel-check") {
            Wheel.shared.check()
            return
        }
        // Runs the Daylight engine on fixed dates and prints PASS or FAIL for each case.
        if args.contains("--daylight-check") {
            DaylightCheck.run()
        }

        // Shows a pane of glass over stripes and saves a picture of that window, to see whether
        // this macOS draws Liquid Glass for Perch.
        if let directory = argument(after: "--glass-test") {
            let size = CGSize(width: 520, height: 240)
            let window = NSWindow(contentRect: NSRect(x: 200, y: 300, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: GlassTestView().frame(width: size.width, height: size.height))
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            print("NSGlassEffectView " + (Glass.exists ? "found" : "not found"))
            after(1.5) {
                Self.captureWindow(window, to: directory + "/glass.png")
                exit(0)
            }
            return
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
                let start = Self.cpuSeconds()
                self.after(seconds) {
                    print(String(format: "cpu %.2f%% of one core over %.0f s", (Self.cpuSeconds() - start) / seconds * 100, seconds))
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
                let start = Self.cpuSeconds()
                self.after(seconds) {
                    print(String(format: "idle cpu %.2f%% of one core over %.0f s", (Self.cpuSeconds() - start) / seconds * 100, seconds))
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
        // and moves their settings (Migrations.swift).
        Migrations.healOnce()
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
        Phase12.start()
        Daylight.shared.start()
        WindowSwitcher.shared.apply()
        Phase13.start()
        Tools.start()
        ToolBox.joinLauncher()
        Carrier.shared.apply()
        DesktopLyrics.shared.apply()
        Wheel.shared.apply()
        ScreenGlow.shared.apply()
        LockScreenMusic.shared.apply()
        IconStudio.shared.startLater()
        if prefs.dockEnabled {
            DockController.shared.show()
            SecondaryDocks.shared.apply()
            if prefs.hideNativeDock { NativeDock.hide() }
        } else {
            // Perch's dock is switched off. If an earlier run ended without putting the system
            // Dock back (a crash, a power cut), put it back now.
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
        // The Perch film plays each time Perch opens, and the rest waits for it (IntroFilm.swift).
        guard WhatsNew.shared.film, IntroFilm.shared.available else {
            welcome(firstRun: firstRun, updated: updated, filmed: false)
            return
        }
        IntroFilm.shared.play { [weak self] in
            self?.welcome(firstRun: firstRun, updated: updated, filmed: true)
        }
    }

    /// What comes up once Perch has started. After the film the opening card stays away: the film
    /// has already ended on the mark.
    private func welcome(firstRun: Bool, updated: Bool, filmed: Bool) {
        let opening = Prefs.shared.openingAnimation && !filmed
        if WhatsNew.shared.launched(updated: updated && !firstRun) {
            // An update opened this copy: the page about it comes up instead of Settings.
        } else if updated && !firstRun {
            // An update with no page: back to work without a window.
        } else if firstRun {
            // The first run is three short steps, not all of Settings. The opening animation
            // plays once, into that window.
            FirstRun.shared.show()
        } else if !LaunchContext.atLogin {
            // Opening Perch opens Settings.
            showSettings(opening: opening)
        } else if opening {
            // At login Perch starts without a window: the card plays and fades.
            OpeningAnimation.shared.play()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard started else { return }
        LayoutStore.shared.saveNow()
        ClipboardService.shared.saveNow(wait: true)
        ClipboardService.shared.removeScratch()
        Phase12.stop()
        Phase13.stop()
        Tools.stop()
        Wheel.shared.stop()
        ScreenGlow.shared.quit()
        // A restart keeps the system Dock hidden; putting it back would only make it flash.
        if Prefs.shared.hideNativeDock, !relaunching { NativeDock.restore() }
    }

    /// Quits and opens Perch again. macOS shows a new Screen Recording grant only to a fresh process.
    func relaunch() {
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        reopen.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        do {
            try reopen.run()
        } catch {
            return
        }
        relaunching = true
        // The Dock stays hidden across the restart, so the crash helper must not put it back.
        NativeDock.disarmWatchdog()
        NSApp.terminate(nil)
    }

    /// Quits for an update whose new copy is already open and waiting for this one to go
    /// (Updates.swift). The system Dock stays hidden: the new copy hides it again at once and
    /// takes over the watchdog's ticket. If it never gets that far, this copy's watchdog puts
    /// the Dock back.
    func quitForUpdate() {
        relaunching = true
        NSApp.terminate(nil)
    }

    /// Quits the normal way, so the system Dock comes back, and opens Perch again. Used when the
    /// license stops holding: the new copy starts at the license window.
    func restartLocked() {
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        // open only starts a new copy once this one is gone, however long quitting takes.
        reopen.arguments = [
            "-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; /usr/bin/open \"$0\"",
            Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier),
        ]
        try? reopen.run()
        NSApp.terminate(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening Perch while it runs brings up Settings. With the menu bar icon switched off,
    /// this is the way back to them.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard License.shared.unlocked else {
            LicenseGate.shared.show { [weak self] in self?.start() }
            return true
        }
        showSettings(opening: Prefs.shared.openingAnimation)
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
        menu.addItem(ActionItem("Lyrics on the Desktop", checked: DesktopLyrics.shared.enabled) {
            DesktopLyrics.shared.setEnabled(!DesktopLyrics.shared.enabled)
        })
        menu.addItem(ActionItem("Screen Glow", checked: ScreenGlow.shared.enabled) {
            ScreenGlow.shared.setEnabled(!ScreenGlow.shared.enabled)
        })
        menu.addItem(ActionItem("Wheel on File Drags", checked: Wheel.shared.enabled) {
            Wheel.shared.enabled.toggle()
            Wheel.shared.apply()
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
    /// True while the settings window can be seen: open, not minimized and not covered.
    var settingsOnScreen: Bool { settingsWindow?.occlusionState.contains(.visible) ?? false }

    /// Brings up Settings. With `opening`, and the window not already up, Perch's icon opens out into
    /// it (OpeningAnimation).
    func showSettings(pane: SettingsPane? = nil, opening: Bool = false) {
        if let pane { SettingsRouter.shared.pane = pane }
        // A search left in the field would keep the sidebar on old results.
        if pane != nil || !settingsVisible { SettingsRouter.shared.query = "" }
        Wallpaper.shared.load()
        let wasVisible = settingsVisible
        let window = settingsWindow ?? makeSettingsWindow()
        NSApp.activate(ignoringOtherApps: true)
        if opening, !wasVisible {
            OpeningAnimation.shared.play(into: window)
        } else {
            window.alphaValue = 1
            window.makeKeyAndOrderFront(nil)
        }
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
            let tiles: [TileSpec] = list.split(separator: ",").compactMap { entry in
                let parts = entry.split(separator: ":").map(String.init)
                guard let kind = parts.first.flatMap({ TileKind(rawValue: $0) }) else { return nil }
                return TileSpec(kind, parts.count > 1 ? TileSize(rawValue: parts[1]) : nil, path: parts.count > 2 ? (kind == .gif ? Stickers.path(parts[2]) : parts[2]) : nil)
            }
            store.update { $0.tiles = tiles }
        }
        if let list = argument(after: "--notch-tiles") {
            NotchStore.shared.set(list.split(separator: ",").compactMap { (entry: Substring) -> TileSpec? in
                let parts = entry.split(separator: ":").map(String.init)
                guard let kind = parts.first.flatMap({ TileKind(rawValue: $0) }) else { return nil }
                let size = parts.count > 1 ? TileSize(rawValue: parts[1]) : nil
                // A GIF tile named by one of the stickers: gif:compact:cat.
                if kind == .gif, parts.count > 2 { return TileSpec(kind, size, path: Stickers.path(parts[2])) }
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
            Uninstaller.shared.showDemo()
            AppCenter.shared.showDemo()
            SpaceLens.shared.showDemo()
            AppUpdater.shared.showDemo()
            StartupCenter.shared.showDemo()
            ScanEverything.shared.showDemo()
            Brew.shared.showDemo()
            MediaTools.shared.showDemo()
        }
        if args.contains("--demo-focus") { FocusSession.shared.showDemo() }
        if args.contains("--edit") { DockUI.shared.editing = true }
        // --drawer emoji (or controls, apps, shortcuts) opens the drawer above the dock on that section.
        if let name = argument(after: "--drawer"), let section = DrawerSection(rawValue: name) {
            DrawerStore.shared.section = section
            DrawerStore.shared.open = true
        }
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
            self.after(1.2) {
                Self.writePNG(Library.shared.window?.contentView, to: directory + "/library-presets.png")
                LibraryRouter.shared.section = .all
                self.after(1.0) {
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
            SettingsRouter.shared.query = "glass"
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
            // The Portal pane shows scenes stopped in mid-animation, and the Screen Glow pane a
            // Metal layer. Only the window server draws those.
            // The window server draws the glass, the Portal pane's scenes and the Screen Glow
            // pane's Metal layer, so the pictures come from it. A tall window does not fit on the
            // screen, so it is drawn without the desktop under it.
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
            if hasNotch {
                shots.append((tag + "-open-search", size, {
                    NotchSearch.shared.showDemo()
                    return AnyView(NotchRoot(surface: surface))
                }))
            }
        }
        if let now = MediaController.shared.now {
            shots.append(("music-cards-wide", CGSize(width: 1160, height: 470), {
                AnyView(VStack(spacing: 14) {
                    ForEach([[MusicCardStyle.fullArt, .artSide], [.light, .vinyl], [.sleeve, .glow]], id: \.self) { row in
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
        // The menu bar panel: every tab, every screen below Tools, the quick panel and the ring.
        for tab in PanelTab.allCases {
            shots.append(("panel-" + tab.rawValue, CGSize(width: 400, height: tab == .tools || tab == .controls ? 1640 : 980), {
                MenuPanel.shared.plain = true
                MenuPanel.shared.page = nil
                MenuPanel.shared.tab = tab
                return AnyView(PanelRoot().padding(.top, 20).frame(maxHeight: .infinity, alignment: .top))
            }))
        }
        for page in PanelPage.allCases {
            // The cleaner lists a group of each kind, so its page is drawn taller.
            shots.append(("panel-page-" + page.rawValue, CGSize(width: 400, height: page == .cleaner ? 1500 : 760), {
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
        cleaner("everything-start", .everything, start: true)
        cleaner("everything", .everything)
        cleaner("start", .cleanup, start: true)
        cleaner("summary", .cleanup) { CleanupRouter.shared.cleanupReviewing = false }
        cleaner("window", .cleanup, height: 1240) { CleanupRouter.shared.cleanupReviewing = true }
        cleaner("lens-start", .lens, start: true)
        cleaner("lens", .lens, height: 760) { SpaceLens.shared.largest = false }
        cleaner("lens-largest", .lens) { SpaceLens.shared.largest = true }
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
        cleaner("startup-start", .startup, start: true)
        cleaner("startup-summary", .startup) { StartupCenter.shared.reviewing = false }
        cleaner("startup", .startup, height: 1000) { StartupCenter.shared.reviewing = true }
        shots.append(("cleanup-review", CGSize(width: 580, height: 420), {
            let rows = CleanupScanner.shared.items.filter { $0.chosen && $0.selectable }
            let context = CleanupContext.fake(home: URL(fileURLWithPath: "/Users/you"), root: URL(fileURLWithPath: "/"))
            return AnyView(CleanupReviewSheet(rows: rows, context: context, cancel: {}, move: {}).background(Color(white: 0.14)))
        }))
        shots.append(("panel-quick", CGSize(width: 390, height: 210), { AnyView(QuickPanelView(plain: true, shape: .grid)) }))
        shots.append(("panel-ring", CGSize(width: 340, height: 340), { AnyView(QuickPanelView(plain: true, shape: .ring)) }))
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

    /// A picture of one of Perch's own windows as the window server draws it, glass included.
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

    /// A picture of the main screen with only Perch's own windows on it, nothing of other apps
    /// and not the desktop, at one pixel a point.
    static func captureOwnWindows(to path: String) {
        typealias Capture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
        guard let main = NSScreen.screens.first,
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray")
        else { return }
        let ids = NSApp.windows.filter(\.isVisible).map { UnsafeRawPointer(bitPattern: UInt(UInt32($0.windowNumber))) }
        var values = ids
        guard let list = CFArrayCreate(nil, &values, values.count, nil) else { return }
        let create = unsafeBitCast(symbol, to: Capture.self)
        guard let picture = create(CGRect(origin: .zero, size: main.frame.size), list, 16)?.takeRetainedValue() else { return }
        try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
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

    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
            + Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
    }

    /// Prints what the sensors read on this Mac, then exits.
    private func runProbe() {
        let s = SystemStats.shared.probe()
        print(String(format: "cpu %.1f%%  cores %d", s.cpu * 100, s.cores.count))
        print("memory " + Fmt.bytes(Double(s.memUsed)) + " of " + Fmt.bytes(Double(s.memTotal)))
        print("gpu " + (s.gpu.map { String(format: "%.1f%%", $0 * 100) } ?? "not reported"))
        print("temperature " + (s.temp.map { String(format: "%.1f C", $0) } ?? "not reported") + "  thermal state \(s.thermal.rawValue)")
        print("fans " + (s.fans.isEmpty ? "none" : s.fans.map { String(Int($0)) }.joined(separator: ", ") + " rpm, max \(Int(s.fanMax))"))
        print("disk " + Fmt.bytes(Double(s.diskFree)) + " free of " + Fmt.bytes(Double(s.diskTotal)))
        print("battery " + (s.battery.map { Fmt.percent($0) + (s.charging ? " charging" : "") } ?? "none"))
        print("network down " + Fmt.rate(s.down) + "  up " + Fmt.rate(s.up))
        print("top memory " + s.topMemory.map { $0.name + " " + Fmt.bytes($0.value) }.joined(separator: ", "))
        print("top cpu " + s.topCPU.map { $0.name + " " + Fmt.percent($0.value) }.joined(separator: ", "))
        exit(0)
    }

    private func after(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            MainActor.assumeIsolated { work() }
        }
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
