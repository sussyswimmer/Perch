import AppKit
import SwiftUI

// Tally's window: the sheets down the left, the open sheet on the right. It floats like Perch's
// other note windows, on every Space and over full-screen apps, and it can be kept above other
// windows. It takes keys without making Perch the active app, so it opens over whatever is in
// front and gives the keys back when it closes.
//
// The same window has a compact form that took Scratchpad's place: Scratchpad's size, always
// above other windows, the sheets as numbered chips along the top. The Scratchpad tool in the
// menu bar panel and the launcher opens it (ToolBox.swift).

enum TallyMetrics {
    static let sidebar: CGFloat = 212
    static let header: CGFloat = 40
    /// Room for the close button of the window at the left of the top row.
    static let lights: CGFloat = 64
    static let compactLights: CGFloat = 40
    /// Room between the edge of the sidebar and its rounded rows.
    static let rowInset: CGFloat = 8
    /// Scratchpad's size.
    static let compactSize = NSSize(width: 340, height: 300)
    static let fullSize = NSSize(width: 780, height: 500)
}

final class TallyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// To the front, with the keys. Perch is mostly not the active app here, and then
    /// makeKeyAndOrderFront leaves a window behind those of the app in front.
    func comeForward() {
        orderFrontRegardless()
        makeKey()
    }

    /// The same after a drag, when the keys go to another app although this window can still count
    /// itself as the one that has them. It gives them up first, so makeKey asks for them anew.
    func takeKeysBack() {
        if isKeyWindow { resignKey() }
        comeForward()
    }

    // The window's own keys, and ⌘V and the other editing keys while Perch is not the active app.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if flags == .command {
            // ⌘1 to ⌘9 choose the numbered sheets of the compact window.
            if TallyWindow.shared.compact, let key = event.charactersIgnoringModifiers, let number = Int(key), (1...9).contains(number) {
                TallyWindow.shared.chooseNumbered(number - 1)
                return true
            }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "n":
                TallyWindow.shared.newSheet()
                return true
            case "w":
                TallyWindow.shared.close()
                return true
            case "t":
                guard let editor = TallyEditorView.active else { break }
                editor.insertSubtotal()
                return true
            case "\\":
                guard let editor = TallyEditorView.active else { break }
                editor.referencePreviousLine()
                return true
            default:
                break
            }
        }
        // ⇧⌘C copies the selected lines, or the sheet, with their answers.
        if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "c", let editor = TallyEditorView.active {
            editor.copyWithAnswers()
            return true
        }
        return EditMenu.perform(event) || super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class TallyWindow: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = TallyWindow()

    @Published private(set) var isOpen = false
    /// The compact form, which took Scratchpad's place.
    @Published private(set) var compact = false
    private var panel: TallyPanel?
    /// True for the screenshots: the window keeps no frame and the sheets are not saved.
    private var demo = false

    static var enabled: Bool { ToolPrefs.shared.tally }

    /// Takes or gives back the key, puts the window away when Tally is switched off, and sets
    /// how high the window floats.
    func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("tally", title: "Calculator", on: prefs.tally && prefs.tallyKey) { TallyWindow.shared.toggle() }
        if !Self.enabled, isOpen { close() }
        if let panel { applyLevel(panel) }
        // Scratchpad's pads, the first time Perch runs with Tally on; never while Perch quits.
        if Self.enabled, Tools.running, FileManager.default.fileExists(atPath: TallyStore.scratchURL.path) {
            TallyStore.shared.adoptScratchpad()
        }
    }

    /// The full window. A window that is open but behind others comes forward rather than
    /// closing, and the compact one grows into the full one.
    func toggle() {
        if let panel, panel.isVisible, panel.isKeyWindow, !compact { close() } else { show(compact: false) }
    }

    /// The compact window, for the Scratchpad tool.
    func toggleCompact() {
        if let panel, panel.isVisible, panel.isKeyWindow, compact { close() } else { show(compact: true) }
    }

    /// Opens the window as it was, or in the form asked for.
    func show(compact wanted: Bool? = nil) {
        guard Self.enabled || demo else { return }
        let store = TallyStore.shared
        if store.shown == nil { store.add() }
        ensurePanel()
        guard let panel else { return }
        if let wanted { setCompact(wanted, panel) }
        panel.comeForward()
        isOpen = true
        TallyEditorView.active?.windowShown()
    }

    /// The sheet of a number in the compact window.
    func chooseNumbered(_ index: Int) {
        let list = TallyStore.shared.byCreation
        guard index < list.count else { return }
        TallyStore.shared.choose(list[index].id)
        TallyEditorView.active?.focus()
    }

    private var frameName: String { compact ? "PerchTallyCompact" : "PerchTally" }

    /// Each form keeps its own place and size. The compact window first opens where Scratchpad
    /// last stood, or at the top right of the screen as Scratchpad did.
    private func setCompact(_ on: Bool, _ panel: TallyPanel) {
        guard on != compact else { return }
        if !demo { panel.saveFrame(usingName: frameName) }
        panel.setFrameAutosaveName("")
        compact = on
        place(panel)
        applyLevel(panel)
        panel.setAccessibilityTitle(on ? "Calculator Scratchpad" : "Calculator")
    }

    /// The smallest size of each form. Below it neither a sheet nor the words over it have room.
    private var smallest: NSSize { compact ? NSSize(width: 280, height: 200) : NSSize(width: 460, height: 280) }

    /// minSize alone does not stop a drag at the corner: the view in the window sets its own.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        NSSize(width: max(frameSize.width, smallest.width), height: max(frameSize.height, smallest.height))
    }

    private func place(_ panel: TallyPanel) {
        // No limits while the kept frame is read: macOS would make a smaller one larger where it lies, even out of view.
        panel.delegate = nil
        panel.minSize = .zero
        let area = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        if demo || !(panel.setFrameUsingName(frameName) || (compact && panel.setFrameUsingName("PerchScratchpad"))) {
            let size = compact ? TallyMetrics.compactSize : TallyMetrics.fullSize
            let origin = compact
                ? NSPoint(x: area.maxX - size.width - 28, y: area.maxY - size.height - 40)
                : NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        }
        // Earlier versions let the window be drawn smaller and kept it so. It grows to the right and down, but stays in view.
        let kept = panel.frame
        panel.minSize = smallest
        panel.delegate = self
        let size = windowWillResize(panel, to: kept.size)
        if size != kept.size {
            let seen = NSScreen.screens.first { $0.frame.intersects(kept) }?.visibleFrame ?? area
            panel.setFrame(NSRect(x: min(kept.minX, seen.maxX - size.width), y: max(kept.maxY - size.height, seen.minY), width: size.width, height: size.height), display: true)
            // The name for keeping it reads the kept frame once more.
            if !demo { panel.saveFrame(usingName: frameName) }
        }
        if !demo { panel.setFrameAutosaveName(frameName) }
    }

    /// The compact window always floats, as Scratchpad did; the full one floats when asked to.
    private func applyLevel(_ panel: TallyPanel) {
        let floats = compact || ToolPrefs.shared.tallyFloating
        panel.isFloatingPanel = floats
        panel.level = floats ? .floating : .normal
    }

    func newSheet() {
        TallyStore.shared.add()
        show()
    }

    /// Opens the window on one sheet, for the Dock tile and the Launcher.
    func open(_ id: UUID) {
        TallyStore.shared.choose(id)
        show()
    }

    func close() {
        TallyStore.shared.save()
        panel?.orderOut(nil)
        isOpen = false
    }

    /// Saves the sheets when Perch quits, if they were ever read.
    func stop() {
        if TallyStore.loaded { TallyStore.shared.saveIfNeeded() }
    }

    func confirmDelete(_ sheet: TallySheet) {
        guard !sheet.isBlank, let panel else {
            TallyStore.shared.delete(sheet.id)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Delete \u{201C}" + sheet.title + "\u{201D}?"
        alert.informativeText = "The sheet cannot be brought back."
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: panel) { response in
            guard response == .alertFirstButtonReturn else { return }
            MainActor.assumeIsolated { TallyStore.shared.delete(sheet.id) }
        }
    }

    func windowWillClose(_ notification: Notification) {
        TallyStore.shared.save()
        isOpen = false
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let made = TallyPanel(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 500),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false
        )
        made.titleVisibility = .hidden
        made.titlebarAppearsTransparent = true
        made.standardWindowButton(.miniaturizeButton)?.isHidden = true
        made.standardWindowButton(.zoomButton)?.isHidden = true
        made.hidesOnDeactivate = false
        made.isReleasedWhenClosed = false
        made.backgroundColor = Film.groundNS
        made.isOpaque = false
        made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        made.appearance = NSAppearance(named: .darkAqua)
        made.title = "Calculator"
        made.setAccessibilityTitle(compact ? "Calculator Scratchpad" : "Calculator")
        made.delegate = self
        made.contentView = NSHostingView(rootView: TallyView())
        place(made)
        applyLevel(made)
        panel = made
    }

    // MARK: Screenshots

    /// A picture of a window from its own views. The window is opaque, so they are the whole of it,
    /// and nothing of the desktop or of another window gets into a picture. The frame around the
    /// content is drawn too, so the close button is in the picture.
    private static func draw(_ window: NSWindow, to path: String) {
        guard let view = window.contentView?.superview ?? window.contentView, let drawn = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: drawn)
        guard let out = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: drawn.pixelsWide, pixelsHigh: drawn.pixelsHigh, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: out) else { return }
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = context
        // Drawn pixel for pixel, so a Retina window keeps its sharpness.
        let whole = NSRect(x: 0, y: 0, width: drawn.pixelsWide, height: drawn.pixelsHigh)
        Film.groundNS.setFill()
        whole.fill()
        drawn.draw(in: whole, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.current = before
        try? out.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("drew " + path)
    }

    /// The open sheet in each form it can be saved or copied in, and the Dock tile in its three
    /// sizes, written beside the pictures of the window.
    private func writeForms(to directory: String) {
        guard let sheet = TallyStore.shared.shown else { return }
        let read = TallyReading.read(sheet)
        for kind in TallyExport.Kind.allCases {
            let name = "tally-sheet." + kind.ending
            let written = (try? TallyExport.data(read, as: kind)?.write(to: URL(fileURLWithPath: directory + "/" + name))) != nil
            print(name + (written ? ": written" : ": not written"))
        }
        let pictures: [(String, NSBitmapImageRep?)] = [
            ("tally-lines.png", TallyExport.image(read)),
            ("tally-lines-some.png", TallyExport.image(read, lines: 1..<min(7, read.rows.count))),
        ]
        for (name, picture) in pictures {
            let written = (try? picture?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: directory + "/" + name))) != nil
            print(name + (written ? ": written" : ": not written"))
        }
        let tiles = HStack(spacing: 8) {
            ForEach(TileSize.allCases) { size in TallyTile(spec: TileSpec(.tally, size)) }
        }
        .padding(12)
        .background(Film.ground)
        .environment(\.tile, TileStyle(h: 56))
        .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: tiles)
        renderer.scale = 3
        if let image = renderer.cgImage {
            let written = (try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: directory + "/tally-tiles.png"))) != nil
            print("tally-tiles.png" + (written ? ": written" : ": not written"))
        }
    }

    /// Draws the window with fixed sheets and writes pictures of it to a folder: as it opens,
    /// right after a line is typed above the others (before the answers are worked out again),
    /// once they are, narrower, without the sidebar, with a long sheet scrolled, and with a wider
    /// answer column. Prints how far each answer sits from its line's baseline. Then quits.
    /// With "--press" it writes only the pictures the website and the What's New page use.
    func snapshot(to directory: String) {
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        demo = true
        // Fixed rates: the pictures come out the same on any day, and nothing is asked of the rates service.
        TallyEngine.fixedRates = TallyCheck.rates
        TallyStore.startsEmpty = true
        TallyStore.shared.showDemo()
        let defaults = UserDefaults.standard
        let hadSidebar = defaults.object(forKey: "tally.sidebar")
        defaults.set(true, forKey: "tally.sidebar")
        show()
        // The pointer of whoever sits at the Mac must not leave a hover in a picture.
        panel?.ignoresMouseEvents = true
        panel?.setFrame(NSRect(x: 140, y: 160, width: 820, height: 520), display: true)

        // Every picture is drawn from the window's own views, so it comes out the same with the
        // screen locked, asleep or full of other windows. "--press" writes only the pictures the
        // website and the What's New page use.
        let forPress = CommandLine.arguments.contains("--press")
        func shot(_ name: String) {
            guard let panel else { return }
            panel.displayIfNeeded()
            Self.draw(panel, to: directory + "/" + name + ".png")
            if let editor = TallyEditorView.active {
                let report = editor.alignmentReport()
                let worst = report.map { abs($0.offBy) }.max() ?? 0
                print(name + ": " + String(report.count) + " answers, baseline off by at most " + String(format: "%.1f", worst) + " pt")
                for row in report where abs(row.offBy) > 1 {
                    print("  line " + String(row.line + 1) + " \"" + row.answer + "\" off by " + String(format: "%.1f", row.offBy))
                }
            }
        }
        // Each key press or click is an event, and Undo takes back what one event changed. The
        // steps below come from timers, so each is followed by an event of no kind of its own, as a
        // key press would follow it.
        func boundary() {
            guard let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) else { return }
            NSApp.postEvent(event, atStart: false)
        }
        // A last line that uses the subtotal by reference, as a double click on its answer would.
        func addReferenceLine(_ before: String = "\nEach of us: ", _ after: String = " / 2") {
            guard let editor = TallyEditorView.active else { return }
            let rows = editor.textView.string.components(separatedBy: "\n")
            guard let subtotal = rows.firstIndex(of: "subtotal") else {
                print("tally-reference: the demo sheet has no subtotal line")
                return
            }
            let end = (editor.textView.string as NSString).length
            editor.textView.setSelectedRange(NSRange(location: end, length: 0))
            editor.textView.insertText(before, replacementRange: editor.textView.selectedRange())
            editor.referenceAnswer(atLine: subtotal)
            if !after.isEmpty { editor.textView.insertText(after, replacementRange: editor.textView.selectedRange()) }
        }
        // What a name stands for, as when the pointer rests on it. Shown and pictured in one step:
        // new rates or a scroll would take the value away again.
        func shootValue() {
            guard let editor = TallyEditorView.active else { return }
            let rows = editor.textView.string.components(separatedBy: "\n")
            guard let line = rows.firstIndex(where: { $0.hasPrefix("hotel") }) else {
                print("tally-value: the demo sheet has no hotel line")
                return
            }
            print("tally-value: " + (editor.showValue(onLine: line) ?? "no name on the line"))
            print("  names to complete: " + editor.completionNames().joined(separator: ", "))
            shot("tally-value")
            editor.hideValue()
        }
        let press: [(Double, () -> Void)] = [
            (0.1, { self.panel?.setFrame(NSRect(x: 140, y: 100, width: 820, height: 600), display: true) }),
            (1.0, { shot("tally") }),
            // A cost worked out from the subtotal, so the total of the sheet still reads as the trip's.
            (0.1, { addReferenceLine("\nInsurance: 4% of ", "") }),
            (0.6, { shot("tally-reference") }),
            (0.1, { shootValue() }),
            (0.1, { self.show(compact: true) }),
            (0.8, { shot("tally-compact") }),
            (0.1, { self.show(compact: false) }),
            (0.6, { self.writeForms(to: directory) }),
        ]
        let steps: [(Double, () -> Void)] = [
            (1.0, { shot("tally") }),
            (0.1, {
                // A new line above the others, with nothing worked out again yet: the answers below
                // must already stand beside their own lines.
                guard let editor = TallyEditorView.active else { return }
                editor.holdEvaluation = true
                let second = (editor.textView.string as NSString).range(of: "\n").location + 1
                editor.textView.setSelectedRange(NSRange(location: second, length: 0))
                editor.textView.insertText("Deposit: $300\n", replacementRange: editor.textView.selectedRange())
            }),
            (0.4, { shot("tally-typing") }),
            (0.1, {
                TallyEditorView.active?.holdEvaluation = false
                TallyEditorView.active?.evaluate()
            }),
            (0.4, { shot("tally-typed") }),
            (0.1, { self.panel?.setFrame(NSRect(x: 140, y: 160, width: 560, height: 520), display: true) }),
            (0.5, { shot("tally-narrow") }),
            (0.1, {
                defaults.set(false, forKey: "tally.sidebar")
                self.panel?.setFrame(NSRect(x: 140, y: 160, width: 680, height: 520), display: true)
            }),
            (0.6, { shot("tally-no-sidebar") }),
            (0.1, {
                defaults.set(true, forKey: "tally.sidebar")
                self.panel?.setFrame(NSRect(x: 140, y: 160, width: 820, height: 520), display: true)
                TallyStore.shared.chooseDemo(2)
            }),
            (0.6, {
                guard let editor = TallyEditorView.active else { return }
                editor.textView.scroll(NSPoint(x: 0, y: 420))
            }),
            (0.4, { shot("tally-scrolled") }),
            (0.1, {
                TallyStore.shared.chooseDemo(0)
                // As if the rule were dragged to the left, leaving 300 points for the answers.
                if let editor = TallyEditorView.active { editor.dragDivider(to: editor.bounds.width - 300) }
            }),
            (0.6, { shot("tally-wide-answers") }),
            (0.1, {
                // Back to the standard width for the pictures that follow.
                if let editor = TallyEditorView.active { editor.dragDivider(to: editor.bounds.width - TallyEditorView.defaultAnswerWidth) }
                self.panel?.setFrame(NSRect(x: 140, y: 100, width: 820, height: 640), display: true)
                TallyStore.shared.chooseDemo(1)
                TallyStore.shared.chooseDemo(0)
            }),
            (0.5, { addReferenceLine() }),
            (0.5, {
                shot("tally-reference")
                TallyEditorView.active?.referenceReport().forEach { print("  " + $0) }
            }),
            (0.1, {
                // Five lines put in at the top: the reference must still show the subtotal.
                guard let editor = TallyEditorView.active else { return }
                let second = (editor.textView.string as NSString).range(of: "\n").location + 1
                editor.textView.setSelectedRange(NSRange(location: second, length: 0))
                editor.textView.insertText("1\n2\n3\n4\n5\n", replacementRange: editor.textView.selectedRange())
            }),
            (0.5, {
                shot("tally-reference-moved")
                TallyEditorView.active?.referenceReport().forEach { print("  " + $0) }
            }),
            (0.1, {
                // Unlink, then Undo: the figure becomes text, and Undo brings the reference back.
                guard let editor = TallyEditorView.active else { return }
                let rows = editor.textView.string.components(separatedBy: "\n")
                editor.unlinkLine(rows.count - 1)
            }),
            (0.5, {
                shot("tally-unlinked")
                guard let editor = TallyEditorView.active else { return }
                let last = editor.textView.string.components(separatedBy: "\n").last ?? ""
                print("  unlinked: \"" + last + "\", references left: " + String(editor.referenceReport().count))
                editor.textView.undoManager?.undo()
            }),
            (0.5, {
                guard let editor = TallyEditorView.active else { return }
                let report = editor.referenceReport()
                print("  after Undo: " + (report.isEmpty ? "no reference" : report.joined(separator: "; ")))
                // The compact window, as the Scratchpad tool opens it.
                self.show(compact: true)
            }),
            (0.8, { shot("tally-compact") }),
            (0.1, { self.chooseNumbered(1) }),
            (0.6, { shot("tally-compact-second") }),
            (0.1, { self.show(compact: false) }),
            (0.8, { shot("tally-full-again") }),
            (0.1, {
                // The first sheet again, as the definition sheet and the sheet of the Dock tile.
                TallyStore.shared.chooseDemo(0)
                if let sheet = TallyStore.shared.shown {
                    TallyStore.shared.setDefines(true, of: sheet.id)
                    TallyStore.shared.setPinned(true, of: sheet.id)
                }
            }),
            (0.6, { shootValue() }),
            (0.2, { self.writeForms(to: directory) }),
        ]
        let plan = forPress ? press : steps
        func run(_ index: Int) {
            guard index < plan.count else {
                if let hadSidebar { defaults.set(hadSidebar, forKey: "tally.sidebar") } else { defaults.removeObject(forKey: "tally.sidebar") }
                exit(0)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + plan[index].0) {
                MainActor.assumeIsolated {
                    plan[index].1()
                    boundary()
                    run(index + 1)
                }
            }
        }
        run(0)
    }
}

// MARK: Views

struct TallyView: View {
    @ObservedObject private var store = TallyStore.shared
    @ObservedObject private var window = TallyWindow.shared
    @AppStorage("tally.sidebar") private var sidebar = true

    var body: some View {
        HStack(spacing: 0) {
            if sidebar && !window.compact {
                TallySidebar(store: store) { sidebar = false }
                    .frame(width: TallyMetrics.sidebar)
                TallyRule(upright: true)
            }
            VStack(spacing: 0) {
                if window.compact {
                    TallyNumberRow(store: store)
                } else {
                    header
                }
                if let trouble = store.trouble { TallyTroubleRow(text: trouble.text) }
                if let id = store.current {
                    TallyEditor(sheetID: id, compact: window.compact)
                } else {
                    Spacer(minLength: 0)
                }
            }
        }
        // The film's graphite ground: no glass and no blur behind a sheet.
        .background(Film.ground.ignoresSafeArea())
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 2) {
            if !sidebar {
                Color.clear.frame(width: TallyMetrics.lights, height: 1)
                TallyIconButton(symbol: "sidebar.left", label: "Show Sidebar") { sidebar = true }
            }
            Spacer(minLength: 0)
            if !sidebar {
                TallyIconButton(symbol: "square.and.pencil", label: "New Sheet") { TallyWindow.shared.newSheet() }
            }
            TallyIconButton(symbol: "ellipsis", label: "Sheet Options") { TallySheetMenu.popUp(for: store.shown) }
            TallyIconButton(symbol: "arrow.down.right.and.arrow.up.left", label: "Open as Scratchpad") { TallyWindow.shared.show(compact: true) }
        }
        .padding(.horizontal, 8)
        .frame(height: TallyMetrics.header)
        .background(TallyDragArea())
    }
}

/// A line over the sheet for as long as what is on it cannot be saved.
struct TallyTroubleRow: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
            // It wraps by itself. With fixedSize the smallest size of the window has room for one
            // letter to a line, and the window grows down to the edge of the screen.
            Text(text)
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .foregroundStyle(Film.ink)
        .padding(.horizontal, TallyEditorView.leftInset)
        .padding(.vertical, 8)
        .background(Film.control)
        .overlay(alignment: .bottom) { TallyRule() }
        .accessibilityElement(children: .combine)
    }
}

/// The top row of the compact window: a numbered chip for each sheet, oldest first, as
/// Scratchpad numbered its pads; then a new sheet, deleting the open one, the sheet's menu and
/// the full window.
struct TallyNumberRow: View {
    @ObservedObject var store: TallyStore

    var body: some View {
        HStack(spacing: 2) {
            Color.clear.frame(width: TallyMetrics.compactLights, height: 1)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(store.byCreation.enumerated()), id: \.element.id) { index, sheet in
                            number(index, sheet).id(sheet.id)
                        }
                    }
                    .padding(.trailing, 4)
                }
                .frame(height: 26)
                .onAppear { if let id = store.current { reader.scrollTo(id) } }
                .onChange(of: store.current) { _, id in
                    if let id { reader.scrollTo(id) }
                }
            }
            TallyIconButton(symbol: "plus", label: "New Sheet") { TallyWindow.shared.newSheet() }
            TallyIconButton(symbol: "trash", label: "Delete Sheet") {
                if let sheet = store.shown { TallyWindow.shared.confirmDelete(sheet) }
            }
            TallyIconButton(symbol: "ellipsis", label: "Sheet Options") { TallySheetMenu.popUp(for: store.shown) }
            TallyIconButton(symbol: "arrow.up.left.and.arrow.down.right", label: "Open in Full Window") { TallyWindow.shared.show(compact: false) }
        }
        .padding(.horizontal, 8)
        .frame(height: TallyMetrics.header)
        .background(TallyDragArea())
        .overlay(alignment: .bottom) { TallyRule() }
    }

    private func number(_ index: Int, _ sheet: TallySheet) -> some View {
        let selected = sheet.id == store.current
        return Button {
            store.choose(sheet.id)
            TallyEditorView.active?.focus()
        } label: {
            Text(String(index + 1))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(selected ? Film.ink : Film.secondary)
                .padding(.horizontal, 5)
        }
        .buttonStyle(TallyChipStyle(selected: selected))
        .help(index < 9 ? sheet.title + "  \u{2318}" + String(index + 1) : sheet.title)
        .accessibilityLabel("Sheet " + String(index + 1) + ", " + sheet.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            Button("Delete Sheet") { TallyWindow.shared.confirmDelete(sheet) }
        }
    }
}

struct TallySidebar: View {
    @ObservedObject var store: TallyStore
    let hide: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                TallyIconButton(symbol: "sidebar.left", label: "Hide Sidebar", action: hide)
            }
            .padding(.horizontal, 8)
            .frame(height: TallyMetrics.header)
            .background(TallyDragArea())
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(store.ordered) { sheet in
                        TallySheetRow(sheet: sheet, selected: sheet.id == store.current) {
                            store.choose(sheet.id)
                            TallyEditorView.active?.focus()
                        }
                        .contextMenu {
                            Button("Copy with Answers") { TallyExport.copyText(sheet) }.disabled(sheet.isBlank)
                            Button("Copy as Image") { TallyExport.copyImage(sheet) }.disabled(sheet.isBlank)
                            Menu("Export") {
                                ForEach(TallyExport.Kind.allCases, id: \.self) { kind in
                                    Button(kind.title) { TallyExport.save(sheet, as: kind) }
                                }
                            }
                            .disabled(sheet.isBlank)
                            Divider()
                            Toggle("Shorten Large Numbers", isOn: Binding(get: { sheet.notation }, set: { TallySheetMenu.setNotation($0, of: sheet.id) }))
                            Toggle("Definition Sheet", isOn: Binding(get: { sheet.defines }, set: { TallySheetMenu.setDefines($0, of: sheet.id) }))
                            Toggle("Show on Dock Tile", isOn: Binding(get: { sheet.pinned }, set: { store.setPinned($0, of: sheet.id) }))
                            Divider()
                            Button("Delete Sheet") { TallyWindow.shared.confirmDelete(sheet) }
                        }
                    }
                }
                .padding(.horizontal, TallyMetrics.rowInset)
                .padding(.bottom, TallyMetrics.rowInset)
            }
            TallyRule()
            // As tall as the foot of the sheet beside it, so the two rules meet.
            Button { TallyWindow.shared.newSheet() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                    Text("New Sheet").font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Film.secondary)
                .padding(.horizontal, 10)
                .frame(height: TallyFootView.height - 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(TallyButtonStyle(radius: Film.Radius.m))
            .padding(.horizontal, TallyMetrics.rowInset)
            .frame(height: TallyFootView.height - 1)
            .help("New Sheet (\u{2318}N)")
        }
    }
}

/// One sheet in the sidebar: a rounded row, filled when it is the open one.
struct TallySheetRow: View {
    let sheet: TallySheet
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let count = sheet.filledLines
        let when = TallyWhen.text(sheet.edited)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(sheet.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Film.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    // What the sheet is to the others and to the Dock, as small marks.
                    if sheet.defines { mark("function") }
                    if sheet.pinned { mark("pin.fill") }
                    Text(String(count))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Film.label)
                }
                Text(when)
                    .font(.system(size: 11))
                    .foregroundStyle(Film.label)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(TallyButtonStyle(selected: selected, radius: Film.Radius.m))
        .accessibilityLabel(spoken(count, when))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func spoken(_ count: Int, _ when: String) -> String {
        var out: String = sheet.title + ", " + String(count)
        out += count == 1 ? " line, " : " lines, "
        out += when
        if sheet.defines { out += ", definition sheet" }
        if sheet.pinned { out += ", on the Dock tile" }
        return out
    }

    private func mark(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Film.label)
            .accessibilityHidden(true)
    }
}

struct TallyIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(Film.secondary)
                .frame(width: 28, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(TallyButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A hairline of the window, one point thick as the rules of the editor are, so that they meet.
struct TallyRule: View {
    var upright = false

    var body: some View {
        Rectangle()
            .fill(Film.hairline)
            .frame(width: upright ? 1 : nil, height: upright ? nil : 1)
            .accessibilityHidden(true)
    }
}

/// Flat buttons with the film's corners: a wash under the pointer, a stronger one while pressed
/// or chosen.
struct TallyButtonStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat = Film.Radius.s

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, selected: selected, radius: radius)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let radius: CGFloat
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .background(configuration.isPressed || selected ? Film.selected : hover ? Film.hover : Color.clear, in: Film.shape(radius))
                .opacity(enabled ? 1 : 0.4)
                .onHover { hover = $0 }
                .animation(Film.ease, value: hover)
        }
    }
}

/// A numbered chip of the compact window: a small rounded box with a hairline edge, filled and
/// edged more strongly when its sheet is the open one.
struct TallyChipStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, selected: selected)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        @State private var hover = false

        var body: some View {
            let shape = Film.shape(Film.Radius.s)
            configuration.label
                .frame(minWidth: 24, minHeight: 20)
                .background(configuration.isPressed || selected ? Film.selected : hover ? Film.hover : Film.control, in: shape)
                .overlay { shape.strokeBorder(selected ? Film.strong : Film.hairline, lineWidth: 1) }
                // The row is taller than the chip, so the chip is easy to hit.
                .frame(height: 26)
                .contentShape(Rectangle())
                .onHover { hover = $0 }
                .animation(Film.ease, value: hover)
        }
    }
}

/// A stretch of the top row that moves the window, as a title bar does.
struct TallyDragArea: NSViewRepresentable {
    final class Area: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }

    func makeNSView(context: Context) -> NSView { Area() }
    func updateNSView(_ view: NSView, context: Context) {}
}

/// When a sheet was last changed, as short as it can be said.
enum TallyWhen {
    static func text(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
        if days < 7 { return date.formatted(.dateTime.weekday(.wide)) }
        if calendar.isDate(date, equalTo: now, toGranularity: .year) { return date.formatted(.dateTime.month(.abbreviated).day()) }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
