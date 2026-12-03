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

    /// The value that follows a flag on the command line.
    private func argument(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        let args = CommandLine.arguments
        let prefs = Prefs.shared

        // Development aids that draw nothing: print the sensors, or write sample wallpapers.
        if args.contains("--probe") {
            runProbe()
            return
        }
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

        installSignalHandlers()
        setupStatusItem()
        MediaController.shared.start()
        Hotkeys.shared.enabled = true
        Hotkeys.shared.apply(prefs.spaceKeys)
        NotchController.shared.apply()
        NoticeCenter.shared.apply()
        ClipboardService.shared.apply()
        FolderOverlay.shared.warm()
        Phase12.start()
        WindowSwitcher.shared.apply()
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
        if !UserDefaults.standard.bool(forKey: "didFirstRun") {
            UserDefaults.standard.set(true, forKey: "didFirstRun")
            showSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        LayoutStore.shared.saveNow()
        ClipboardService.shared.saveNow(wait: true)
        ClipboardService.shared.removeScratch()
        Phase12.stop()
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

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

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Perch")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(ActionItem("Settings…") { [weak self] in self?.showSettings() })
        menu.addItem(ActionItem("Widget Library…") { Library.shared.show() })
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
            NotchController.shared.apply()
            NoticeCenter.shared.apply()
            ClipboardService.shared.apply()
        })
        menu.addItem(ActionItem("Windows on ⌘ Tab", checked: Prefs.shared.switcher) {
            Prefs.shared.switcher.toggle()
            WindowSwitcher.shared.apply()
        })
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

    func showSettings(pane: SettingsPane? = nil) {
        if let pane { SettingsRouter.shared.pane = pane }
        Wallpaper.shared.load()
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView())
            // The window has one fixed size; without this the hosting view adds the title bar height.
            hosting.sizingOptions = []
            let window = NSWindow(contentViewController: hosting)
            window.title = "Perch Settings"
            // The content runs under the title bar, so the sidebar reaches the top edge.
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.setContentSize(SettingsMetrics.window)
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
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
                return TileSpec(kind, parts.count > 1 ? TileSize(rawValue: parts[1]) : nil, path: parts.count > 2 ? parts[2] : nil)
            }
            store.update { $0.tiles = tiles }
        }
        if let list = argument(after: "--notch-tiles") {
            NotchStore.shared.set(list.split(separator: ",").compactMap { entry in
                let parts = entry.split(separator: ":").map(String.init)
                guard let kind = parts.first.flatMap({ TileKind(rawValue: $0) }) else { return nil }
                return TileSpec(kind, parts.count > 1 ? TileSize(rawValue: parts[1]) : nil, label: parts.count > 2 ? parts[2] : nil)
            })
        }
        if let name = argument(after: "--palette") { store.apply(Palette.named(name)) }
        if args.contains("--demo") || args.contains("--demo-media") { MediaController.shared.showDemoTrack() }
        if args.contains("--demo") {
            SystemStats.shared.showDemo()
            CalendarService.shared.showDemo()
            WeatherService.shared.showDemo()
            ClipboardService.shared.showDemo()
            Lyrics.shared.showDemo()
            Countdown.shared.showDemo()
        }
        if args.contains("--demo-focus") { FocusSession.shared.showDemo() }
        if args.contains("--edit") { DockUI.shared.editing = true }
    }

    /// Writes dock.png, library.png and one settings-<pane>.png per settings pane.
    private func runSnapshot(directory: String) {
        after(2.6) {
            // With --shots only the extra shots are taken, and only the ones asked for.
            if self.argument(after: "--shots") != nil {
                self.snapshotExtras(directory: directory)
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
            settingsWindow?.orderOut(nil)
            snapshotExtras(directory: directory)
            return
        }
        SettingsRouter.shared.pane = pane
        after(0.8) {
            Self.writePNG(self.settingsWindow?.contentView, to: directory + "/settings-\(pane.rawValue).png")
            self.snapshot(panes: Array(panes.dropFirst()), directory: directory)
        }
    }

    /// The notch panel, the music views and an open folder, each drawn in a window of its own.
    private func snapshotExtras(directory: String) {
        typealias Shot = (name: String, size: CGSize, view: () -> AnyView)
        var shots: [Shot] = []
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
            shots.append(("music-cards-tall", CGSize(width: 1580, height: 370), {
                AnyView(HStack(spacing: 14) {
                    ForEach(MusicCardStyle.allCases) { MusicCard(style: $0, now: now, radius: 24).frame(width: 240, height: 330) }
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
    private static func captureWindow(_ window: NSWindow, to path: String) {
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
