import AppKit
import SwiftUI

// Temporary: real clicks on app folders in the real dock, and the widget cards beside them.
@MainActor
final class ClickDelegate: NSObject, NSApplicationDelegate {
    private let out = URL(fileURLWithPath: CommandLine.value(after: "--clicks")!)
    private var direct = false
    private var second: DockPanel?
    private var failed = 0
    private let calculator = "/System/Applications/Calculator.app", chess = "/System/Applications/Chess.app"
    private let stickies = "/System/Applications/Stickies.app", thief = "/System/Applications/Dictionary.app"

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            await run()
            print(failed == 0 ? "ALL PASS" : "\(failed) FAILED")
            exit(0)
        }
    }

    private func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    private func say(_ ok: Bool, _ name: String, _ note: String = "") {
        if !ok { failed += 1 }
        print((ok ? "PASS " : "FAIL ") + name + (note.isEmpty ? "" : " [" + note + "]"))
    }

    private var overlay: OverlayPanel? { NSApp.windows.compactMap { $0 as? OverlayPanel }.first }
    private var open: Bool { FolderOverlay.shared.isOpen }

    private func probe(_ panel: NSPanel) -> CGRect? {
        var queue: [NSView] = [panel.contentView].compactMap { $0 }
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if view is AnchorView.Probe { return panel.convertToScreen(view.convert(view.bounds, to: nil)) }
            queue += view.subviews
        }
        return nil
    }

    /// Clicks as a mouse does: through the window server, or into the window under the point when that is not allowed.
    private func click(_ p: CGPoint, times: Int = 1) async {
        for n in 1...times {
            if n > 1 { await pause(0.09) }
            if direct {
                let number = NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0)
                guard let window = NSApp.window(withWindowNumber: number) else { print("  no window of ours at \(p)"); return }
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let event = NSEvent.mouseEvent(with: type, location: window.convertPoint(fromScreen: p), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: number, context: nil, eventNumber: 0, clickCount: n, pressure: type == .leftMouseDown ? 1 : 0) {
                        NSApp.postEvent(event, atStart: false)
                    }
                    await pause(0.03)
                }
            } else {
                let at = CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - p.y)
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: at, mouseButton: .left)?.post(tap: .cghidEventTap)
                await pause(0.03)
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: at, mouseButton: .left)
                    event?.setIntegerValueField(.mouseEventClickState, value: Int64(n))
                    event?.post(tap: .cghidEventTap)
                    await pause(0.03)
                }
            }
        }
    }

    /// A click whose pointer moves a little between down and up, as a hand does, or that is held for a moment.
    private func slip(_ p: CGPoint, by d: CGFloat, hold: Double = 0.05) async {
        let y = (NSScreen.screens.first?.frame.maxY ?? 0) - p.y
        func post(_ type: CGEventType, _ dx: CGFloat) {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: p.x + dx, y: y), mouseButton: .left)
            if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: 1) }
            event?.post(tap: .cghidEventTap)
        }
        post(.mouseMoved, 0)
        await pause(0.03)
        post(.leftMouseDown, 0)
        await pause(hold)
        if d > 0 {
            for step in 1...4 { post(.leftMouseDragged, d * CGFloat(step) / 4); await pause(0.012) }
        }
        post(.leftMouseUp, d)
        await pause(0.03)
    }

    /// A drag, as slow as a hand's.
    private func pull(_ from: CGPoint, to: CGPoint) async {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        func post(_ type: CGEventType, _ k: CGFloat) {
            let at = CGPoint(x: from.x + (to.x - from.x) * k, y: top - (from.y + (to.y - from.y) * k))
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: at, mouseButton: .left)
            if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: 1) }
            event?.post(tap: .cghidEventTap)
        }
        post(.mouseMoved, 0); await pause(0.1)
        post(.leftMouseDown, 0); await pause(0.2)
        for step in 1...40 { post(.leftMouseDragged, CGFloat(step) / 40); await pause(0.03) }
        await pause(0.5)
        post(.leftMouseUp, 1)
    }

    private func shot(_ name: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", out.appendingPathComponent(name + ".png").path]
        try? process.run()
        process.waitUntilExit()
    }

    private func running(_ path: String) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == path } }
    private func quit(_ path: String) async {
        running(path)?.forceTerminate()
        for _ in 0..<30 where running(path) != nil { await pause(0.1) }
    }

    /// The middle of an app's icon in an open folder of up to six apps, worked out as FolderSheet lays it out.
    private func cell(_ index: Int, of count: Int, tile: CGRect) -> CGPoint {
        let screen = NSScreen.screens[0].frame
        let columns = CGFloat(min(max(count, 3), 6))
        let width = columns * 104 + 44, height: CGFloat = 58 + 104 + 16
        let x = min(max(tile.midX - width / 2, 16), max(screen.width - width - 16, 16))
        let top = max(screen.maxY - tile.maxY - 22 - height, 40)
        return CGPoint(x: x + 22 + CGFloat(index) * 104 + 52, y: screen.maxY - (top + 58 + 4 + 32))
    }

    private func shut() async {
        FolderOverlay.shared.close()
        await pause(0.8)
    }

    private func run() async {
        print("macOS", ProcessInfo.processInfo.operatingSystemVersionString, "screen", NSScreen.screens.map(\.frame), "double click", NSEvent.doubleClickInterval, "may post", CGPreflightPostEventAccess())
        for path in [calculator, chess, stickies, thief] where !FileManager.default.fileExists(atPath: path) { print("missing", path) }
        let store = LayoutStore.shared
        store.persists = false
        NotchStore.shared.persists = false
        let apps = [calculator, chess, stickies]
        store.update { $0.tiles = [TileSpec(.app, path: thief), TileSpec(.appGroup, paths: apps), TileSpec(.digitalClock), TileSpec(.trash)] }
        store.ensureSpace(forDisplay: "check")
        store.showSpaces(onDisplays: ["check"])
        DockController.shared.show()
        // The dock of a second display, in a window made as Displays.swift makes it, higher up on the one display there is.
        let panel = DockPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 110), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        let host = SizingHostingView(rootView: SecondaryDockView(displayKey: "check").fixedSize())
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        let size = host.intrinsicContentSize
        let screen = NSScreen.screens[0].frame
        panel.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.midY + 40, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        second = panel
        await pause(2)
        guard let tile = probe(DockController.shared.panel), let other = probe(panel) else {
            say(false, "the group tiles are on the screen")
            return
        }
        let middle = CGPoint(x: tile.midX, y: tile.midY)
        shot("0-docks")

        await click(middle)
        await pause(0.8)
        if !open {
            print("  the posted click did not arrive, so clicks go straight to the window")
            direct = true
            await click(middle)
            await pause(0.8)
        }
        say(open, "one click opens the group", direct ? "direct" : "posted")
        shot("1-open")
        await click(middle)
        await pause(0.8)
        say(!open, "a later click closes it")

        await click(middle, times: 2)
        await pause(0.8)
        say(open, "a double click leaves it open")
        shot("2-double")
        await shut()
        await click(middle)
        await pause(0.9)
        await click(middle, times: 2)
        await pause(0.8)
        say(!open, "a double click on an open group closes it")
        await shut()

        await click(middle)
        await pause(0.2)
        await click(CGPoint(x: screen.minX + 60, y: screen.midY - 60))
        let closed = !open
        await click(middle)
        await pause(0.8)
        say(closed && open, "closed by a click outside, it opens again at once", "closed \(closed) open \(open)")
        await shut()

        await click(middle)
        await pause(0.9)
        await quit(calculator)
        await click(cell(0, of: 3, tile: tile))
        await pause(3)
        say(running(calculator) != nil && !open, "an app in the group opens", "running \(running(calculator) != nil) open \(open)")
        await quit(calculator)
        await shut()

        // The group on the other display.
        await click(CGPoint(x: other.midX, y: other.midY))
        await pause(0.9)
        shot("3-second-display")
        say(open, "a group on another display opens")
        await click(cell(0, of: 3, tile: other))
        await pause(3)
        say(running(calculator) != nil, "and its apps are there to click")
        await quit(calculator)
        await shut()

        // Another app comes to the front while the group is open, then one click on an app in the group.
        await quit(thief)
        await click(middle)
        await pause(0.9)
        let before = overlay?.isKeyWindow == true
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        _ = try? await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: thief), configuration: config)
        await pause(4)
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"
        let after = overlay?.isKeyWindow == true
        shot("4-other-app-in-front")
        print("  the folder had the keys before: \(before), after another app came forward: \(after), in front: \(front), still open: \(open)")
        await quit(chess)
        await click(cell(1, of: 3, tile: tile))
        await pause(3)
        say(running(chess) != nil, "one click opens an app while another app has the keys")
        await quit(chess)
        await quit(thief)
        await shut()

        // The same, with the keys taken by another window of Perch.
        await click(middle)
        await pause(0.9)
        let window = OverlayPanel(contentRect: NSRect(x: 0, y: screen.maxY - 200, width: 80, height: 60), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.orderFrontRegardless()
        window.makeKey()
        await pause(0.3)
        let folder = NSApp.windows.first { $0 is OverlayPanel && $0 !== window }
        print("  the folder has the keys: \(folder?.isKeyWindow == true), the other window: \(window.isKeyWindow)")
        await click(cell(1, of: 3, tile: tile))
        await pause(3)
        say(running(chess) != nil, "one click opens an app while another window has the keys")
        window.orderOut(nil)
        await quit(chess)
        await shut()
        // Many plain clicks, then clicks that slip or are held: does any of them get lost?
        var opened = 0, shutAgain = 0
        for _ in 0..<12 {
            await click(middle); await pause(0.65)
            if open { opened += 1 }
            await click(middle); await pause(0.65)
            if !open { shutAgain += 1 }
            await shut()
        }
        say(opened == 12 && shutAgain == 12, "12 rounds of plain clicks", "opened \(opened) closed \(shutAgain)")
        for (d, hold) in [(CGFloat(2), 0.05), (4, 0.05), (7, 0.05), (12, 0.05), (0, 0.6)] {
            await slip(middle, by: d, hold: hold)
            await pause(0.6)
            say(open, "a click on the tile that slips \(Int(d)) pt, held \(hold) s")
            await shut()
        }
        for (d, hold) in [(CGFloat(2), 0.05), (4, 0.05), (7, 0.05), (12, 0.05), (0, 0.6)] {
            await quit(chess)
            await click(middle)
            await pause(0.9)
            await slip(cell(1, of: 3, tile: tile), by: d, hold: hold)
            await pause(2.5)
            say(running(chess) != nil, "a click on an app in the group that slips \(Int(d)) pt, held \(hold) s", "open \(open)")
            await shut()
        }
        // A real drag still takes an app out of the group.
        if let id = store.tiles.first(where: { $0.kind == .appGroup })?.id {
            await click(middle)
            await pause(0.9)
            await pull(cell(2, of: 3, tile: tile), to: CGPoint(x: screen.minX + 90, y: screen.midY - 90))
            await pause(1.5)
            let left = store.tiles.first { $0.id == id }?.paths ?? []
            say(left == [calculator, chess], "an app dragged out of the open group leaves it", left.map { ($0 as NSString).lastPathComponent }.joined(separator: " "))
            shot("5-dragged-out")
            store.edit(id) { $0.paths = apps }
            await shut()
        }
        await quit(chess)
        if let id = store.space(onDisplay: "check")?.tiles.first(where: { $0.kind == .appGroup })?.id {
            store.ungroup(chess, from: id)
            let there = store.space(onDisplay: "check")?.tiles ?? []
            say(there.contains { $0.kind == .app && $0.path == chess } && !store.tiles.contains { $0.path == chess }, "Move Back to the Dock keeps the app on its display")
            await pause(1)
            shot("5-moved-back")
        }
        await cards(middle, tile)
    }

    /// Moves the pointer somewhere and leaves it there.
    private func rest(_ p: CGPoint) async {
        let at = CGPoint(x: p.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - p.y)
        for d in [CGFloat(6), 3, 0] {
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: at.x + d, y: at.y), mouseButton: .left)?.post(tap: .cghidEventTap)
            await pause(0.05)
        }
    }

    private func cards(_ group: CGPoint, _ tile: CGRect) async {
        let cards = HoverCards.shared, store = LayoutStore.shared
        let away = CGPoint(x: 40, y: NSScreen.screens[0].frame.midY)
        let clock = CGPoint(x: tile.maxX + 48, y: tile.midY), above = CGPoint(x: clock.x, y: tile.maxY + 120)
        print("CARDS")
        await rest(away); await pause(1)
        await rest(clock); await pause(1.2)
        say(cards.open && cards.card?.kind == .clock, "a card opens over the clock")
        shot("6-card")
        await rest(above); await pause(1.2)
        say(cards.open, "it stays while the pointer is on it")

        store.apply(Palette.named("Sky")); await pause(0.8)
        say(cards.open && cards.card?.look == store.look, "it takes the new colors of the bar")
        shot("7-card-sky")

        await rest(group); await click(group); await pause(1)
        say(open && !cards.open, "opening a folder closes the card", "folder \(open) card \(cards.open)")
        await rest(clock); await pause(1.5)
        say(open && !cards.open, "no card opens over an open folder", "folder \(open) card \(cards.open)")
        shot("8-folder-and-clock")
        FolderOverlay.shared.close(); await pause(1.8)
        say(!open && cards.open, "the card comes once the folder is closed", "folder \(open) card \(cards.open)")

        await rest(above); await pause(0.6)
        store.update { $0.tiles.removeAll { $0.kind == .digitalClock } }
        await pause(1.2)
        say(!cards.open, "the card goes with its widget")

        store.update { $0.tiles.insert(TileSpec(.digitalClock), at: 2) }
        await rest(away); await pause(1.2)
        await rest(clock); await pause(1.4)
        await rest(above); await pause(0.4)
        let up = cards.open
        store.cycle(by: 1); await pause(1)
        say(up && !cards.open, "the card goes when the Space changes", "it was open: \(up)")

        await rest(away); await pause(1)
        Shelf.shared.popoverOpen = true
        say(Shelf.shared.popoverOpen, "the shelf says that it is open")
        Shelf.shared.popoverOpen = false
    }
}
