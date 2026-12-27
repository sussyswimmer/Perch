import AppKit
import Combine
import SwiftUI

// The editor of a sheet: the text on the left and, right of a thin rule, the answer of each line
// beside its first row. The text view is the system's own (TextKit 2), so typing, input methods,
// undo and the editing keys behave as in any Mac app. The answers sit inside the text view, so
// they scroll with the text, and they are placed again after every change of text, width or face.

/// Colours and faces of a sheet, from the film's kit (Film.swift): the white of the mark on
/// graphite, and no hue. What a word is to the sum is told by brightness and weight: figures and
/// names in the full white, labels heavier, the other words a step back.
enum TallyPalette {
    static let fg = Film.inkNS
    /// Words and tags, a step back from the figures.
    static let secondary = NSColor(Film.secondary)
    /// Operators, the small words of a sum, comments, small labels.
    static let dim = NSColor(Film.label)
    static let faint = Film.strongNS
    static let rule = Film.hairlineNS
    /// Under the pointer.
    static let hover = NSColor(Film.hover)
    /// Chosen text, a chip, a row held down.
    static let selected = NSColor(Film.selected)
    static let control = NSColor(Film.control)
    /// What floats over the sheet.
    static let lifted = NSColor(Film.lifted)

    static let size: CGFloat = 15
    static let headingSize: CGFloat = 19
    static let body = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
    static let label = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    static let heading = NSFont.systemFont(ofSize: headingSize, weight: .semibold)
    static let answer = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
    static let total = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    /// A few words where an answer would stand.
    static let note = NSFont.systemFont(ofSize: 12, weight: .regular)
    /// The small label of the foot: the film's mono capitals.
    static let caption = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)

    static let paragraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 8
        return style
    }()

    /// A divider stays on one row however many dashes it has: its rule is drawn on the first row.
    static let dividerParagraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 8
        style.lineBreakMode = .byClipping
        return style
    }()

    static let headingParagraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacingBefore = 4
        style.paragraphSpacing = 10
        return style
    }()

    static let base: [NSAttributedString.Key: Any] = [.font: body, .foregroundColor: fg, .paragraphStyle: paragraph]
    /// A heading is tracked in, as the film's headings are.
    static let headingBase: [NSAttributedString.Key: Any] = [
        .font: heading, .foregroundColor: fg, .paragraphStyle: headingParagraph, .kern: Film.tracking(headingSize),
    ]

    static func attributes(_ kind: TokenKind) -> [NSAttributedString.Key: Any] {
        switch kind {
        // What the sum reads stays in the full white: figures, units, and names, which stand for figures.
        case .number, .unit, .variable: return [:]
        // Words step back from the figures.
        case .word: return [.foregroundColor: secondary]
        case .op, .note: return [.foregroundColor: dim]
        case .label: return [.font: label]
        case .heading: return headingBase
        // The dashes of a divider give way to the rule drawn in their place.
        case .divider: return [.foregroundColor: NSColor.clear, .paragraphStyle: dividerParagraph]
        case .tag: return [.foregroundColor: secondary]
        // A reference draws itself.
        case .reference: return [:]
        }
    }
}

/// The sheet in the window, as SwiftUI places it.
struct TallyEditor: NSViewRepresentable {
    let sheetID: UUID
    var compact = false

    func makeNSView(context: Context) -> TallyEditorView {
        TallyEditorView(frame: .zero)
    }

    func updateNSView(_ view: TallyEditorView, context: Context) {
        view.setCompact(compact)
        if view.sheetID != sheetID { view.load(sheetID) }
    }
}

final class TallyTextView: NSTextView {
    /// Called when the text view takes another width, so the text and the answers can follow.
    var onWidth: (() -> Void)?
    /// Called after each layout pass of the text view. TextKit 2 settles where its lines stand
    /// in that pass, so answers placed after it stand where the lines are drawn.
    var onLayout: (() -> Void)?

    override func layout() {
        super.layout()
        onLayout?()
    }

    /// A double click right of the text, where the answers stand. True when it was used.
    var onAnswerDoubleClick: ((NSPoint) -> Bool)?
    /// Adds the sheet's own commands to the text menu, for a click at a point.
    var extendMenu: ((NSMenu, NSPoint) -> Void)?
    /// A selection with references in it: as shown, for other apps, and as stored, for Tally, with
    /// the lines behind it.
    var copyText: ((NSRange) -> (shown: String, stored: String, copied: TallyCopied)?)?
    /// Puts copied or dropped Tally text in at a range. True when it was used.
    var pasteStored: ((String, TallyCopied?, NSRange) -> Bool)?
    /// The pointer moved over the text, or left it (nil): a name shows what it stands for.
    var onHover: ((NSPoint?) -> Void)?
    /// The stretch before the caret that completing replaces; nil leaves it to the text view.
    var completionRange: (() -> NSRange?)?
    /// The answers on the sheet, from the top. A text view does not name its subviews to VoiceOver.
    var answers: (() -> [NSView])?

    override func accessibilityChildren() -> [Any]? {
        let rows: [Any] = answers?() ?? []
        return (super.accessibilityChildren() ?? []) + rows
    }

    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        let rows = answers?() ?? []
        if let found = rows.first(where: { $0.accessibilityFrame().contains(point) }) { return found }
        return super.accessibilityHitTest(point)
    }
    private var hoverArea: NSTrackingArea?

    override var rangeForUserCompletion: NSRange { completionRange?() ?? super.rangeForUserCompletion }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // One is enough: it follows the visible part of the view by itself.
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onHover?(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(nil)
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [TallyRefs.pasteboardType] + super.readablePasteboardTypes
    }

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        [TallyRefs.pasteboardType] + super.acceptableDragTypes
    }

    /// An answer dragged from the answer column goes in where it is dropped.
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let done = takeDrop(sender)
        // The drag leaves the keys with the app in front. When it began in this sheet they come
        // back once it is over, so what is typed next goes on in the sheet.
        if done, sender.draggingSource is TallyAnswerView || sender.draggingSource as? TallyTextView === self {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                MainActor.assumeIsolated {
                    guard let panel = self?.window as? TallyPanel, panel.isVisible else { return }
                    panel.takeKeysBack()
                }
            }
        }
        return done
    }

    private func takeDrop(_ sender: NSDraggingInfo) -> Bool {
        if sender.draggingSource is TallyAnswerView, let text = sender.draggingPasteboard.string(forType: TallyRefs.pasteboardType), let pasteStored {
            let at = characterIndexForInsertion(at: convert(sender.draggingLocation, from: nil))
            return pasteStored(text, nil, NSRange(location: at, length: 0))
        }
        return super.performDragOperation(sender)
    }

    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        if let found = copyText?(selectedRange()) {
            pboard.declareTypes([TallyRefs.pasteboardType, TallyRefs.copiedType, .string], owner: nil)
            pboard.setString(found.stored, forType: TallyRefs.pasteboardType)
            if let data = try? JSONEncoder().encode(found.copied) { pboard.setData(data, forType: TallyRefs.copiedType) }
            pboard.setString(found.shown, forType: .string)
            return true
        }
        return super.writeSelection(to: pboard, types: types)
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        if type == TallyRefs.pasteboardType, let text = pboard.string(forType: type), let pasteStored {
            let copied = pboard.data(forType: TallyRefs.copiedType).flatMap { try? JSONDecoder().decode(TallyCopied.self, from: $0) }
            return pasteStored(text, copied, rangeForUserTextChange)
        }
        return super.readSelection(from: pboard, type: type)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        if changed { onWidth?() }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, let handler = onAnswerDoubleClick, handler(convert(event.locationInWindow, from: nil)) { return }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        extendMenu?(menu, convert(event.locationInWindow, from: nil))
        return menu
    }
}

/// Text from other apps can break its lines with a carriage return or another separator. A sheet
/// is one line to a row, broken only by a newline, so the lines of the text and of the sheet agree.
enum TallyLines {
    private static let breaks: [String] = ["\r\n", "\r", "\u{2028}", "\u{2029}", "\u{0085}"]

    /// Also true for a stray reference mark: a reference only goes in through the editor.
    static func needsCleaning(_ text: String) -> Bool { text.contains(TallyRefs.mark) || breaks.contains { text.contains($0) } }

    static func clean(_ text: String) -> String {
        guard needsCleaning(text) else { return text }
        return breaks.reduce(text.replacingOccurrences(of: TallyRefs.mark, with: "")) { $0.replacingOccurrences(of: $1, with: "\n") }
    }
}

@MainActor
final class TallyEditorView: NSView, NSTextViewDelegate {
    /// The editor in the open window, for the window's keys and the screenshots.
    static weak var active: TallyEditorView?

    static let leftInset: CGFloat = 22
    static let gap: CGFloat = 18
    static let rightInset: CGFloat = 18
    static let defaultAnswerWidth: CGFloat = 180
    static let minAnswerWidth: CGFloat = 96
    static let minTextWidth: CGFloat = 160

    let scroll = NSScrollView()
    let textView = TallyTextView(usingTextLayoutManager: true)
    private let rule = NSView()
    private let handle = TallyDividerHandle()
    private let foot = TallyFootView()
    private var answers: [TallyAnswerView] = []
    private var rules: [NSView] = []

    private(set) var sheetID: UUID?
    private var lines: [TallyLine] = []
    /// Where each line starts, in UTF-16 units of the text.
    private var lineStarts: [Int] = [0]
    /// The length of that text.
    private var lineLength = 0
    /// The changes the text view has announced since the sheet was last read from it: where, and
    /// how much text took the place of what stood there.
    private var announced: [(range: NSRange, length: Int)] = []
    /// The lines a paste is about to put in, with the ids they take.
    private var bringing: [TallyLine] = []
    private var results: [UUID: LineResult] = [:]
    /// The results in the order of the lines, for the total at the foot.
    private var ordered: [LineResult] = []
    /// What each line was last coloured for, so only lines that changed are coloured again.
    private var styled: [UUID: Int] = [:]
    private(set) var answerWidth: CGFloat = TallyEditorView.defaultAnswerWidth
    /// In the compact window the answers take a narrower column, kept apart from the full one's.
    private(set) var compact = false
    private var answerKey: String { compact ? "tally.compactAnswerWidth" : "tally.answerWidth" }
    private var standardAnswerWidth: CGFloat { compact ? 120 : Self.defaultAnswerWidth }
    private var minText: CGFloat { compact ? 120 : Self.minTextWidth }
    private var pendingEvaluation: DispatchWorkItem?
    private var placeQueued = false
    /// True while the editor puts a reference in, so the mark is not taken for a stray one.
    private var placingReference = false
    /// Keeps the answers from being worked out again, so the screenshots can show them right after typing.
    var holdEvaluation = false
    private var rates: AnyCancellable?
    /// True while a line needs exchange rates, held or not.
    private var needsRates = false
    /// The lines with no answer because a rate is missing.
    private var waiting: Set<UUID> = []
    /// True when a rate is missing for a line, or for adding up the sheet.
    private var ratesMissing = false
    /// True when Perch held no rates at all the last time the answers were worked out.
    private var noRates = false
    private var pendingRates: DispatchWorkItem?
    private var scrolled: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // The made-up sheets of the pictures take the standard width, not one dragged on this Mac.
        let saved = TallyStore.startsEmpty ? 0 : UserDefaults.standard.double(forKey: "tally.answerWidth")
        if saved > 0 { answerWidth = CGFloat(saved) }
        setUpText()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = textView
        scroll.contentView.postsBoundsChangedNotifications = true
        addSubview(scroll)
        rule.wantsLayer = true
        rule.layer?.backgroundColor = TallyPalette.rule.cgColor
        addSubview(rule)
        handle.onDrag = { [weak self] x in self?.dragDivider(to: x) }
        handle.onEnd = { [weak self] in self?.keepAnswerWidth() }
        handle.onReset = { [weak self] in
            guard let self else { return }
            self.answerWidth = self.standardAnswerWidth
            self.keepAnswerWidth()
            self.needsLayout = true
        }
        handle.onHover = { [weak self] on in
            self?.rule.layer?.backgroundColor = (on ? TallyPalette.faint : TallyPalette.rule).cgColor
        }
        addSubview(handle)
        foot.editor = self
        addSubview(foot)
        // Rates that arrive later turn waiting lines into answers.
        rates = CurrencyRates.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.evaluateSoon() } }
        }
        scrolled = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: scroll.contentView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hideValue()
                self?.placeAnswersSoon()
            }
        }
        Self.active = self
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let scrolled { NotificationCenter.default.removeObserver(scrolled) }
    }

    private func setUpText() {
        let view = textView
        view.delegate = self
        view.isRichText = false
        view.updateDragTypeRegistration()
        view.importsGraphics = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        // "---" must stay three hyphens and quotes must stay straight: both mean something here.
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.drawsBackground = false
        view.font = TallyPalette.body
        view.textColor = TallyPalette.fg
        view.defaultParagraphStyle = TallyPalette.paragraph
        view.typingAttributes = TallyPalette.base
        view.selectedTextAttributes = [.backgroundColor: TallyPalette.selected]
        view.insertionPointColor = TallyPalette.fg
        view.textContainerInset = NSSize(width: Self.leftInset, height: 16)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.setAccessibilityLabel("Sheet")
        view.onWidth = { [weak self] in self?.updateContainer() }
        view.onLayout = { [weak self] in self?.placeAnswers() }
        view.onAnswerDoubleClick = { [weak self] point in self?.answerAreaDoubleClick(at: point) ?? false }
        view.extendMenu = { [weak self] menu, point in self?.extend(menu, at: point) }
        view.copyText = { [weak self] range in self?.copyText(range) }
        view.pasteStored = { [weak self] text, copied, range in self?.pasteStored(text, copied: copied, at: range) ?? false }
        view.onHover = { [weak self] point in
            self?.hover(at: point)
            if point == nil { self?.syncHover() }
        }
        view.completionRange = { [weak self] in self?.completionRange() }
        view.answers = { [weak self] in self?.answers.filter { !$0.isHidden } ?? [] }
    }

    // MARK: Sheet

    func load(_ id: UUID) {
        guard let sheet = TallyStore.shared.sheet(id) else { return }
        sheetID = id
        lines = sheet.lines
        results = [:]
        ordered = []
        styled = [:]
        pendingEvaluation?.cancel()
        hideValue()
        if textView.hasMarkedText() { textView.unmarkText() }
        let text = TallyLines.clean(sheet.text)
        if text != sheet.text || sheet.lines.contains(where: { $0.text.contains("\n") }) {
            lines = TallySheet.lines(for: text, keeping: sheet.lines)
        }
        textView.textStorage?.setAttributedString(TallyRefs.attributed(text, attributes: TallyPalette.base) {
            referenceToken($0, shown: TallyReferenceAttachment.missing)
        })
        textView.undoManager?.removeAllActions()
        announced = []
        updateLineStarts(textView.string)
        let end = (textView.string as NSString).length
        textView.setSelectedRange(NSRange(location: end, length: 0))
        evaluate()
        textView.scrollRangeToVisible(NSRange(location: end, length: 0))
        focus()
    }

    func focus() {
        guard let window, window.isVisible else { return }
        window.makeFirstResponder(textView)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            Self.active = self
            focus()
        }
    }

    // MARK: Typing

    func textDidChange(_ notification: Notification) {
        guard let id = sheetID else { return }
        hideValue()
        let shown = textView.string
        let text = textView.textStorage.map { TallyRefs.stored($0) } ?? shown
        let store = TallyStore.shared
        store.setText(text, of: id, edit: lastEdit(length: (shown as NSString).length), back: bringing)
        lines = store.sheet(id)?.lines ?? TallySheet.lines(for: text, keeping: lines)
        updateLineStarts(shown)
        // The answers move with their lines at once, and again once the text view has finished its
        // own layout; they are worked out again once typing pauses.
        placeAnswers()
        placeAnswersSoon()
        evaluateSoon()
    }

    /// Where the text was changed, when it was one change and it is known which.
    private func lastEdit(length: Int) -> TallyEdit? {
        defer { announced = [] }
        guard announced.count == 1, let change = announced.first, NSMaxRange(change.range) <= lineLength,
              lineLength - change.range.length + change.length == length else { return nil }
        return TallyEdit(of: change.range, starts: lineStarts, length: lineLength)
    }

    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool {
        let goes = mayChange(textView, in: range, to: text)
        if goes, let text { announced.append((range, (text as NSString).length)) }
        return goes
    }

    private func mayChange(_ textView: NSTextView, in range: NSRange, to text: String?) -> Bool {
        guard !placingReference, let text else { return true }
        // Undo and redo put back what was there, references included.
        if let undo = textView.undoManager, undo.isUndoing || undo.isRedoing { return true }
        // Text with {ref:<id>} in it, from the sheets' file or another app, goes in as references
        // or as the answers they stood for, never as text the engine would read as a reference.
        if text.contains("{ref:"), !TallyRefs.split(text).refs.isEmpty { return !pasteStored(text, copied: nil, at: range) }
        // Pasted, dropped or served text with other line breaks goes in with newlines instead.
        guard TallyLines.needsCleaning(text) else { return true }
        textView.insertText(TallyLines.clean(text), replacementRange: range)
        return false
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        // New text starts plain, or as a heading on a heading line, until the colours are set again.
        guard !textView.hasMarkedText() else { return }
        let ns = textView.string as NSString
        let caret = min(textView.selectedRange().location, ns.length)
        let line = ns.lineRange(for: NSRange(location: caret, length: 0))
        let start = ns.substring(with: line).trimmingCharacters(in: .whitespaces)
        textView.typingAttributes = start.hasPrefix("# ") || start == "#" ? TallyPalette.headingBase : TallyPalette.base
    }

    private func updateLineStarts(_ text: String) {
        var starts = [0]
        var offset = 0
        for unit in text.utf16 {
            offset += 1
            if unit == 10 { starts.append(offset) }
        }
        lineStarts = starts
        lineLength = offset
    }

    /// The line a character offset falls on.
    private func lineIndex(at offset: Int) -> Int { TallyEdit.line(at: offset, starts: lineStarts) }

    /// Puts the caret at the end of a line, as a click on its answer does.
    func moveCaret(toLine index: Int) {
        guard index < lineStarts.count else { return }
        let length = (textView.string as NSString).length
        let end = index + 1 < lineStarts.count ? lineStarts[index + 1] - 1 : length
        window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: min(end, length), length: 0))
    }

    // MARK: Subtotals

    /// ⌘T: an empty line becomes a subtotal; on any other line a subtotal goes in below it.
    func insertSubtotal() {
        guard !textView.hasMarkedText() else { return }
        let ns = textView.string as NSString
        let caret = min(textView.selectedRange().location, ns.length)
        var line = ns.lineRange(for: NSRange(location: caret, length: 0))
        if line.length > 0, ns.character(at: NSMaxRange(line) - 1) == 10 { line.length -= 1 }
        let blank = ns.substring(with: line).trimmingCharacters(in: .whitespaces).isEmpty
        let range = blank ? line : NSRange(location: NSMaxRange(line), length: 0)
        let text = blank ? "subtotal" : "\nsubtotal"
        window?.makeFirstResponder(textView)
        textView.typingAttributes = TallyPalette.base
        // Its own step in Undo, apart from the typing before it.
        textView.breakUndoCoalescing()
        textView.insertText(text, replacementRange: range)
        textView.breakUndoCoalescing()
    }

    /// A double click where an empty line's answer would be makes that line a subtotal.
    private func answerAreaDoubleClick(at point: NSPoint) -> Bool {
        guard point.x >= dividerX, let manager = textView.textLayoutManager, let content = manager.textContentManager else { return false }
        let origin = textView.textContainerOrigin
        guard let fragment = manager.textLayoutFragment(for: CGPoint(x: 0, y: point.y - origin.y)) else { return false }
        let index = lineIndex(at: content.offset(from: manager.documentRange.location, to: fragment.rangeInElement.location))
        guard index < lines.count, lines[index].text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        moveCaret(toLine: index)
        insertSubtotal()
        return true
    }

    private func extend(_ menu: NSMenu, at point: NSPoint) {
        var at = 0
        if let range = referenceRange(at: point) {
            let unlink = NSMenuItem(title: "Unlink Reference", action: #selector(unlinkFromMenu(_:)), keyEquivalent: "")
            unlink.target = self
            unlink.representedObject = NSValue(range: range)
            menu.insertItem(unlink, at: at)
            at += 1
        }
        let subtotal = NSMenuItem(title: "Add Subtotal", action: #selector(addSubtotalFromMenu), keyEquivalent: "t")
        subtotal.target = self
        menu.insertItem(subtotal, at: at)
        at += 1
        let previous = NSMenuItem(title: "Reference Line Above", action: #selector(referencePreviousFromMenu), keyEquivalent: "\\")
        previous.target = self
        menu.insertItem(previous, at: at)
        at += 1
        if !ToolPrefs.shared.tallyTotal {
            let total = NSMenuItem(title: "Show Total", action: #selector(showTotalFromMenu), keyEquivalent: "")
            total.target = self
            menu.insertItem(total, at: at)
            at += 1
        }
        menu.insertItem(.separator(), at: at)
        at += 1
        let answers = NSMenuItem(title: "Copy with Answers", action: #selector(copyWithAnswersFromMenu), keyEquivalent: "C")
        answers.target = self
        menu.insertItem(answers, at: at)
        at += 1
        let picture = NSMenuItem(title: "Copy as Image", action: #selector(copyAsImageFromMenu), keyEquivalent: "")
        picture.target = self
        menu.insertItem(picture, at: at)
        at += 1
        menu.insertItem(.separator(), at: at)
    }

    @objc private func addSubtotalFromMenu() { insertSubtotal() }
    @objc private func referencePreviousFromMenu() { referencePreviousLine() }
    @objc private func copyWithAnswersFromMenu() { copyWithAnswers() }
    @objc private func copyAsImageFromMenu() { copyAsImage() }

    // MARK: Copying lines

    /// The lines the selection touches. Nil when nothing is selected, which stands for the sheet.
    var selectedLines: Range<Int>? {
        let range = textView.selectedRange()
        guard range.length > 0 else { return nil }
        let first = lineIndex(at: range.location)
        return first..<(max(first, lineIndex(at: NSMaxRange(range) - 1)) + 1)
    }

    /// The selected lines, or the sheet, with their answers beside them.
    func copyWithAnswers() {
        guard let id = sheetID, let sheet = TallyStore.shared.sheet(id) else { return }
        TallyExport.copyText(sheet, lines: selectedLines)
    }

    func copyAsImage() {
        guard let id = sheetID, let sheet = TallyStore.shared.sheet(id) else { return }
        TallyExport.copyImage(sheet, lines: selectedLines)
    }

    // MARK: Decimal places

    func decimals(ofLine index: Int) -> Int? { index < lines.count ? lines[index].decimals : nil }

    /// The decimal places of one line's answer; nil leaves them to Tally.
    func setDecimals(_ places: Int?, ofLine index: Int) {
        guard let id = sheetID, index < lines.count else { return }
        TallyStore.shared.setDecimals(places, ofLine: lines[index].id, in: id)
        lines[index].decimals = places
        evaluate()
    }

    // MARK: What a name stands for

    private let chip = TallyValueChip()
    /// The name the pointer rests on.
    private var hovered: (line: Int, range: NSRange)?
    private var pendingValue: DispatchWorkItem?

    /// Where a stretch of the text is drawn, in the text view: one piece for each line it wraps
    /// over. Empty while it is not laid out.
    private func frames(of range: NSRange) -> [NSRect] {
        guard let manager = textView.textLayoutManager, let content = manager.textContentManager,
              let from = content.location(manager.documentRange.location, offsetBy: range.location),
              let to = content.location(from, offsetBy: range.length), let span = NSTextRange(location: from, end: to) else { return [] }
        var found: [NSRect] = []
        manager.enumerateTextSegments(in: span, type: .standard, options: []) { _, frame, _, _ in
            found.append(frame)
            return found.count < 8
        }
        let origin = textView.textContainerOrigin
        return found.map { $0.offsetBy(dx: origin.x, dy: origin.y) }
    }

    /// The name under a point of the text view, with what it stands for and where it is drawn.
    private func value(at point: NSPoint) -> (line: Int, range: NSRange, text: String, frame: NSRect)? {
        guard point.x < dividerX, !lines.isEmpty, !textView.hasMarkedText() else { return nil }
        let index = lineIndex(at: textView.characterIndexForInsertion(at: point))
        guard index < lines.count, index < lineStarts.count, let found = results[lines[index].id]?.values, !found.isEmpty else { return nil }
        let length = (textView.string as NSString).length
        for value in found {
            let range = NSRange(location: lineStarts[index] + value.range.location, length: value.range.length)
            guard NSMaxRange(range) <= length, let frame = frames(of: range).first(where: { $0.insetBy(dx: -1, dy: -2).contains(point) }) else { continue }
            return (index, range, value.text, frame)
        }
        return nil
    }

    private func hover(at point: NSPoint?) {
        guard let point, let found = value(at: point) else {
            hideValue()
            return
        }
        if let hovered, hovered.line == found.line, hovered.range == found.range { return }
        hideValue()
        hovered = (found.line, found.range)
        // Shown once the pointer has rested there for a moment, as a tooltip is.
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pendingValue = nil
                guard let window = self.window,
                      let now = self.value(at: self.textView.convert(window.mouseLocationOutsideOfEventStream, from: nil)),
                      now.line == found.line, now.range == found.range else {
                    self.hovered = nil
                    return
                }
                self.showValue(now.text, over: now.frame)
            }
        }
        pendingValue = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func showValue(_ text: String, over frame: NSRect) {
        if chip.superview == nil { textView.addSubview(chip) }
        let size = chip.show(text)
        let x = min(frame.minX, max(Self.leftInset, dividerX - Self.gap - size.width))
        // Above the name, or under it where there is no room above.
        var y = frame.minY - size.height - 3
        if y < textView.visibleRect.minY + 2 { y = frame.maxY + 3 }
        chip.frame = NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
        chip.isHidden = false
    }

    func hideValue() {
        pendingValue?.cancel()
        pendingValue = nil
        hovered = nil
        if !chip.isHidden { chip.isHidden = true }
    }

    /// For the screenshots: shows what the first name on a line stands for, as the pointer would.
    @discardableResult
    func showValue(onLine index: Int) -> String? {
        guard index < lines.count, index < lineStarts.count, let value = results[lines[index].id]?.values.first else { return nil }
        guard let frame = frames(of: NSRange(location: lineStarts[index] + value.range.location, length: value.range.length)).first else { return nil }
        showValue(value.text, over: frame)
        return value.text
    }

    // MARK: Completing names

    /// The names that can be completed here, as they are written: the ones this sheet gives, the
    /// ones the definition sheet gives, its units, and the sheet's tags with their mark.
    func completionNames() -> [String] {
        guard let id = sheetID else { return [] }
        var seen = Set<String>()
        var out: [String] = []
        func add(_ name: String) {
            if !name.isEmpty, seen.insert(name.lowercased()).inserted { out.append(name) }
        }
        let texts = lines.map { TallyRefs.split($0.text).text }
        for (index, line) in lines.enumerated() where results[line.id]?.kind == .assignment {
            if let name = TallyCompletion.name(in: texts[index]) { add(name) }
        }
        let store = TallyStore.shared
        let global = store.definitions(for: id).names
        let source = store.sheets.first(where: \.defines)?.lines.map { TallyRefs.split($0.text).text } ?? []
        for name in TallyCompletion.written(global.all, in: source) { add(name) }
        for name in global.unitNames.sorted() { add(name) }
        for tag in TallyCompletion.tags(in: texts) { add(tag) }
        return out
    }

    /// The stretch before the caret that a name would take the place of: "monthly re" for
    /// "monthly rent", and a tag with its mark.
    private func completionRange() -> NSRange? {
        let selected = textView.selectedRange()
        let ns = textView.string as NSString
        guard selected.length == 0, selected.location <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: selected.location, length: 0))
        let before = ns.substring(with: NSRange(location: line.location, length: selected.location - line.location))
        guard let start = TallyCompletion.start(in: before, names: completionNames()) else { return nil }
        return NSRange(location: line.location + start, length: selected.location - line.location - start)
    }

    // Escape offers the sheet's names, not the words of the dictionary.
    func textView(_ textView: NSTextView, completions words: [String], forPartialWordRange charRange: NSRange, indexOfSelectedItem index: UnsafeMutablePointer<Int>?) -> [String] {
        let ns = textView.string as NSString
        guard NSMaxRange(charRange) <= ns.length else { return [] }
        let found = TallyCompletion.matches(ns.substring(with: charRange), names: completionNames())
        index?.pointee = found.isEmpty ? -1 : 0
        return found
    }

    @objc private func unlinkFromMenu(_ item: NSMenuItem) {
        guard let range = (item.representedObject as? NSValue)?.rangeValue else { return }
        unlink(in: range)
    }

    // MARK: References

    private func referenceToken(_ id: UUID, shown: String) -> NSAttributedString {
        let token = NSMutableAttributedString(attachment: TallyReferenceAttachment(line: id, shown: shown))
        token.addAttributes(TallyPalette.base, range: NSRange(location: 0, length: token.length))
        return token
    }

    /// Double click on an answer: a reference to it at the caret. Only a line below can use it.
    func referenceAnswer(atLine index: Int) {
        guard index < lines.count else { return }
        insertReference(to: lines[index].id, at: textView.selectedRange())
    }

    /// ⌘\: a reference to the nearest line above the caret's line that has an answer.
    func referencePreviousLine() {
        let range = textView.selectedRange()
        let here = lineIndex(at: range.location)
        guard let target = (0..<min(here, lines.count)).reversed().first(where: { results[lines[$0].id]?.answer != nil }) else {
            NSSound.beep()
            return
        }
        insertReference(to: lines[target].id, at: range)
    }

    private func insertReference(to id: UUID, at range: NSRange) {
        guard !textView.hasMarkedText(), let target = lines.firstIndex(where: { $0.id == id }), lineIndex(at: range.location) > target else {
            NSSound.beep()
            return
        }
        replace(range, with: referenceToken(id, shown: results[id]?.answer ?? TallyReferenceAttachment.missing))
    }

    /// Replaces a range as one step in Undo, then puts the caret after it.
    private func replace(_ range: NSRange, with piece: NSAttributedString) {
        guard let storage = textView.textStorage, NSMaxRange(range) <= storage.length else { return }
        window?.makeFirstResponder(textView)
        placingReference = true
        defer { placingReference = false }
        textView.breakUndoCoalescing()
        guard textView.shouldChangeText(in: range, replacementString: piece.string) else { return }
        storage.replaceCharacters(in: range, with: piece)
        textView.didChangeText()
        textView.breakUndoCoalescing()
        textView.setSelectedRange(NSRange(location: range.location + piece.length, length: 0))
    }

    /// The answer a reference stands for, as text that reads back as the same amount.
    private func literal(for id: UUID) -> String {
        guard let result = results[id] else { return "" }
        guard let amount = result.amount else { return result.answer ?? "" }
        return TallyEngine.shared.literal(amount) ?? result.answer ?? ""
    }

    /// Unlink: the references in a range become the answers they show, as plain text.
    func unlink(in range: NSRange) {
        guard let storage = textView.textStorage, NSMaxRange(range) <= storage.length, TallyRefs.hasReferences(storage, in: range) else { return }
        let piece = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        var found: [(NSRange, TallyReferenceAttachment)] = []
        piece.enumerateAttribute(.attachment, in: NSRange(location: 0, length: piece.length)) { value, run, _ in
            if let ref = value as? TallyReferenceAttachment { found.append((run, ref)) }
        }
        for (run, ref) in found.reversed() {
            let text = ref.shown == TallyReferenceAttachment.missing ? "" : literal(for: ref.line)
            piece.replaceCharacters(in: run, with: NSAttributedString(string: String(repeating: text, count: run.length), attributes: TallyPalette.base))
        }
        replace(range, with: piece)
    }

    /// Unlinks every reference on a line.
    func unlinkLine(_ index: Int) {
        guard index < lineStarts.count, let storage = textView.textStorage else { return }
        unlink(in: NSRange(location: lineStarts[index], length: max(0, lineEnd(index) - lineStarts[index])))
    }

    func lineHasReferences(_ index: Int) -> Bool { index < lines.count && lines[index].text.contains("{ref:") }

    /// What dragging an answer carries: a reference for Tally, the answer for other apps.
    func dragItem(forLine index: Int) -> NSPasteboardItem? {
        guard index < lines.count, let answer = results[lines[index].id]?.answer else { return nil }
        let item = NSPasteboardItem()
        item.setString(TallyRefs.stored(lines[index].id), forType: TallyRefs.pasteboardType)
        item.setString(answer, forType: .string)
        return item
    }

    private func referenceRange(at point: NSPoint) -> NSRange? {
        guard let storage = textView.textStorage, storage.length > 0 else { return nil }
        let index = textView.characterIndexForInsertion(at: point)
        for i in [index, index - 1] where i >= 0 && i < storage.length {
            if storage.attribute(.attachment, at: i, effectiveRange: nil) is TallyReferenceAttachment { return NSRange(location: i, length: 1) }
        }
        return nil
    }

    private func copyText(_ range: NSRange) -> (shown: String, stored: String, copied: TallyCopied)? {
        guard let storage = textView.textStorage, NSMaxRange(range) <= storage.length, TallyRefs.hasReferences(storage, in: range) else { return nil }
        // The lines copied whole, so they can refer to each other where they are pasted.
        let rows = lineIndex(at: range.location)...lineIndex(at: NSMaxRange(range))
        let copied = rows.map { index -> TallyLine? in
            guard index < lines.count, lineStarts[index] >= range.location, lineEnd(index) <= NSMaxRange(range) else { return nil }
            return lines[index]
        }
        var figures: [String: String] = [:]
        storage.enumerateAttribute(.attachment, in: range) { value, _, _ in
            guard let ref = value as? TallyReferenceAttachment, ref.shown != TallyReferenceAttachment.missing else { return }
            let text = literal(for: ref.line)
            figures[ref.line.uuidString] = text.isEmpty ? ref.shown : text
        }
        return (TallyRefs.shown(storage, in: range), TallyRefs.stored(storage, in: range), TallyCopied(lines: copied, figures: figures))
    }

    /// Where a line ends, before its return.
    private func lineEnd(_ index: Int) -> Int { index + 1 < lineStarts.count ? lineStarts[index + 1] - 1 : lineLength }

    /// Copied or dropped Tally text. A reference to a line above where it lands, or to a line
    /// copied with it, stays a reference; any other becomes the answer it showed.
    private func pasteStored(_ stored: String, copied: TallyCopied?, at range: NSRange) -> Bool {
        guard !textView.hasMarkedText(), let id = sheetID, let storage = textView.textStorage, NSMaxRange(range) <= storage.length else { return false }
        let first = lineIndex(at: range.location)
        let last = lineIndex(at: NSMaxRange(range))
        guard last < lines.count else { return false }
        let before = NSRange(location: lineStarts[first], length: range.location - lineStarts[first])
        let after = NSRange(location: NSMaxRange(range), length: lineEnd(last) - NSMaxRange(range))
        let place = TallyPlace(first: first, before: TallyRefs.stored(storage, in: before), last: last, after: TallyRefs.stored(storage, in: after))
        let paste = TallySheet.pasting(TallyLines.clean(stored), copied: copied, into: lines, at: place, memory: TallyStore.shared.memory(of: id),
                                       edit: TallyEdit(of: range, starts: lineStarts, length: lineLength)) { ref in
            // One that showed a dash where it was copied goes on showing one.
            if let copied { return copied.figures[ref.uuidString] }
            let text = literal(for: ref)
            return text.isEmpty ? nil : text
        }
        bringing = paste.back
        defer { bringing = [] }
        replace(range, with: TallyRefs.attributed(paste.text, attributes: TallyPalette.base) { ref in
            referenceToken(ref, shown: results[ref]?.answer ?? TallyReferenceAttachment.missing)
        })
        return true
    }

    /// Each reference shows the answer of its line now, or a dash when that line is gone, is not
    /// above it, or has no answer.
    private func refreshReferences() {
        guard let storage = textView.textStorage, storage.length > 0, !textView.hasMarkedText(),
              (storage.string as NSString).range(of: TallyRefs.mark).location != NSNotFound else { return }
        var index: [UUID: Int] = [:]
        for (i, line) in lines.enumerated() { index[line.id] = i }
        var changes: [(NSRange, TallyReferenceAttachment)] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let old = value as? TallyReferenceAttachment else { return }
            var shown = TallyReferenceAttachment.missing
            if let target = index[old.line], target < lineIndex(at: range.location), let answer = results[old.line]?.answer { shown = answer }
            if old.shown != shown {
                changes.append((range, TallyReferenceAttachment(line: old.line, shown: shown)))
            }
        }
        guard !changes.isEmpty else { return }
        storage.beginEditing()
        for (range, token) in changes { storage.addAttribute(.attachment, value: token, range: range) }
        storage.endEditing()
    }

    /// Each reference, the line it stands in and the answer it shows, for the screenshots.
    func referenceReport() -> [String] {
        guard let storage = textView.textStorage else { return [] }
        var out: [String] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let ref = value as? TallyReferenceAttachment else { return }
            var target = "gone"
            if let found = lines.firstIndex(where: { $0.id == ref.line }) { target = String(found + 1) }
            let here = String(lineIndex(at: range.location) + 1)
            let answer: String = results[ref.line]?.answer ?? "none"
            let row: String = "reference in line \(here) to line \(target) shows \(ref.shown); that line's answer is \(answer)"
            out.append(row)
        }
        return out
    }

    @objc private func showTotalFromMenu() {
        ToolPrefs.shared.tallyTotal = true
        refreshFoot()
    }

    // MARK: The foot

    private var showsFoot: Bool { ToolPrefs.shared.tallyTotal }

    /// Shows or hides the foot after its setting changed.
    func refreshFoot() {
        needsLayout = true
        updateFoot()
    }

    private func updateFoot(_ used: TallyEngine? = nil) {
        guard let id = sheetID, let sheet = TallyStore.shared.sheet(id) else { return }
        var engine = used ?? TallyEngine.shared
        if used == nil { engine.notation = sheet.notation }
        let found = engine.summary(ordered, mode: sheet.totalMode)
        var note: String?
        if ratesMissing { note = noRates ? "no rates yet" : "rate missing" }
        let converted = engine.moneyCodes(ordered.compactMap(\.counts)).count > 1 || ordered.contains(where: \.usesRates)
        foot.show(mode: sheet.totalMode, answer: found?.answer, copy: found?.copy, note: note, detail: converted ? rateDate : nil)
    }

    func setTotalMode(_ mode: TallyTotalMode) {
        guard let id = sheetID else { return }
        TallyStore.shared.setTotalMode(mode, of: id)
        updateFoot()
    }

    func hideTotal() {
        ToolPrefs.shared.tallyTotal = false
        refreshFoot()
    }

    // MARK: Working out

    private func evaluateSoon() {
        pendingEvaluation?.cancel()
        guard !holdEvaluation else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        pendingEvaluation = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: work)
    }

    func evaluate() {
        pendingEvaluation?.cancel()
        pendingEvaluation = nil
        guard let id = sheetID, let sheet = TallyStore.shared.sheet(id) else { return }
        // Colours set in the middle of a composed character would break the composition.
        if textView.hasMarkedText() {
            evaluateSoon()
            return
        }
        var engine = TallyEngine.shared
        engine.notation = sheet.notation
        engine.dividersEndVariables = ToolPrefs.shared.tallyDividers
        let found = engine.evaluate(lines.map { line in
            let split = TallyRefs.split(line.text)
            return LineInput(id: line.id, text: split.text, references: split.refs, decimals: line.decimals)
        }, definitions: TallyStore.shared.definitions(for: id))
        var map: [UUID: LineResult] = [:]
        let counts = found.compactMap(\.counts)
        let addsUp = engine.ratesKnown(for: counts)
        waiting = []
        // Lines in two currencies meet in a subtotal or at the foot, which needs rates as a converting line does.
        needsRates = engine.moneyCodes(counts).count > 1
        for result in found {
            map[result.id] = result
            if result.usesRates || result.waitsForRates { needsRates = true }
            if result.answer == nil, result.waitsForRates || (result.kind == .subtotal && !addsUp) { waiting.insert(result.id) }
        }
        ratesMissing = !waiting.isEmpty || !addsUp
        noRates = engine.rates.isEmpty
        askForRates()
        // A value shown over a name may be an old one now.
        if !chip.isHidden || pendingValue != nil { hideValue() }
        results = map
        ordered = found
        updateFoot(engine)
        restyle()
        refreshReferences()
        placeAnswers()
        // Lines coloured again are laid out again; the answers follow in the text view's next pass.
        textView.needsLayout = true
    }

    /// Asks for rates that are missing or old, and again in a while for as long as the window shows
    /// lines that need them, so they fill in by themselves once the network is back.
    private func askForRates() {
        pendingRates?.cancel()
        pendingRates = nil
        guard needsRates, TallyEngine.fixedRates == nil else { return }
        CurrencyRates.shared.refreshIfOld()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pendingRates = nil
                if self.window?.isVisible == true { self.askForRates() }
            }
        }
        pendingRates = work
        // CurrencyRates asks at most once a minute.
        DispatchQueue.main.asyncAfter(deadline: .now() + (CurrencyRates.shared.rates.isEmpty ? 61 : 900), execute: work)
    }

    /// The window came up: rates may be missing or old, and nothing asked while it was away.
    func windowShown() {
        focus()
        askForRates()
    }

    /// What stands beside a line that has no answer for want of a rate, and more about it.
    private var missingRate: (text: String, detail: String) {
        noRates
            ? ("No rates yet", "Perch has no exchange rates yet. It asks for them every minute.")
            : ("No rate", "There is no exchange rate for one of the currencies here.")
    }

    /// How old the rates behind an answer are.
    private var rateDate: String? {
        guard TallyEngine.fixedRates == nil, !CurrencyRates.shared.rates.isEmpty else { return nil }
        return "Rate as of " + CurrencyRates.shared.time.formatted(date: .abbreviated, time: .shortened)
    }

    /// Colours the lines whose text or reading changed since they were last coloured. Colouring
    /// the whole sheet would lay all of it out again after every pause in typing.
    private func restyle() {
        guard let storage = textView.textStorage, !textView.hasMarkedText() else { return }
        let length = storage.length
        let text = storage.string as NSString
        var began = false
        for (index, line) in lines.enumerated() where index < lineStarts.count {
            guard let result = results[line.id] else { continue }
            var hasher = Hasher()
            hasher.combine(line.text)
            for (range, kind) in result.tokens {
                hasher.combine(range.location)
                hasher.combine(range.length)
                hasher.combine(kind)
            }
            let key = hasher.finalize()
            if styled[line.id] == key { continue }
            styled[line.id] = key
            if !began {
                storage.beginEditing()
                began = true
            }
            let start = lineStarts[index]
            let end = min(index + 1 < lineStarts.count ? lineStarts[index + 1] : length, length)
            guard start <= end else { continue }
            // The whole line and its return, so a line that stops being a heading loses its spacing too.
            // References keep their attachments.
            var kept: [(NSRange, Any)] = []
            if line.text.contains("{ref:") {
                storage.enumerateAttribute(.attachment, in: NSRange(location: start, length: end - start)) { value, range, _ in
                    if let value { kept.append((range, value)) }
                }
            }
            storage.setAttributes(TallyPalette.base, range: NSRange(location: start, length: end - start))
            for (range, value) in kept { storage.addAttribute(.attachment, value: value, range: range) }
            for (range, kind) in result.tokens {
                let span = NSRange(location: start + range.location, length: range.length)
                guard span.length > 0, NSMaxRange(span) <= length else { continue }
                storage.addAttributes(TallyPalette.attributes(kind), range: span)
            }
            // The marks of a heading are quieter than its words.
            if result.kind == .heading {
                var marks = start
                while marks < length, [35, 32].contains(text.character(at: marks)) { marks += 1 }
                if marks > start { storage.addAttribute(.foregroundColor, value: TallyPalette.dim, range: NSRange(location: start, length: marks - start)) }
            }
        }
        if began { storage.endEditing() }
        if styled.count > lines.count * 2 + 64 {
            let live = Set(lines.map(\.id))
            styled = styled.filter { live.contains($0.key) }
        }
    }

    // MARK: Layout

    /// Where the rule between the text and the answers stands.
    private var dividerX: CGFloat {
        let width = bounds.width
        let wanted = width - answerWidth
        return max(min(wanted, width - Self.minAnswerWidth), min(Self.leftInset + minText, width - Self.minAnswerWidth))
    }

    func setCompact(_ on: Bool) {
        guard on != compact else { return }
        compact = on
        let saved = TallyStore.startsEmpty ? 0 : UserDefaults.standard.double(forKey: answerKey)
        answerWidth = saved > 0 ? CGFloat(saved) : standardAnswerWidth
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let low = showsFoot ? TallyFootView.height : 0
        foot.isHidden = !showsFoot
        foot.frame = NSRect(x: 0, y: 0, width: bounds.width, height: low)
        scroll.frame = NSRect(x: 0, y: low, width: bounds.width, height: max(0, bounds.height - low))
        let x = dividerX
        foot.answerX = x
        rule.frame = NSRect(x: x, y: low, width: 1, height: max(0, bounds.height - low))
        handle.frame = NSRect(x: x - 4, y: low, width: 9, height: max(0, bounds.height - low))
        updateContainer()
    }

    private func updateContainer() {
        guard let container = textView.textContainer else { return }
        let width = max(60, dividerX - Self.gap - Self.leftInset)
        if abs(container.size.width - width) > 0.5 {
            container.size = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            if let manager = textView.textLayoutManager { manager.invalidateLayout(for: manager.documentRange) }
            textView.needsLayout = true
            textView.needsDisplay = true
        }
        placeAnswers()
    }

    func dragDivider(to x: CGFloat) {
        let width = bounds.width
        let most = max(Self.minAnswerWidth, width - Self.leftInset - minText)
        answerWidth = min(max(width - x, Self.minAnswerWidth), most)
        needsLayout = true
    }

    private func keepAnswerWidth() {
        guard !TallyStore.startsEmpty else { return }
        UserDefaults.standard.set(Double(answerWidth), forKey: answerKey)
    }

    private func placeAnswersSoon() {
        guard !placeQueued else { return }
        placeQueued = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.placeQueued = false
                self?.placeAnswers()
            }
        }
    }

    /// Puts each answer beside the first row of its line, on the same baseline, and draws the
    /// rule of each divider line.
    func placeAnswers() {
        guard let manager = textView.textLayoutManager, let content = manager.textContentManager else { return }
        let start = manager.documentRange.location
        let origin = textView.textContainerOrigin
        let x = dividerX
        let right = textView.bounds.width
        var shown = 0
        var drawn = 0
        // From the top, so every line above stands where it is drawn rather than where TextKit
        // guesses it is, and only down to a screen below the view.
        let visible = textView.visibleRect
        let low = visible.maxY + max(visible.height, 300) - origin.y
        manager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
            if fragment.layoutFragmentFrame.minY > low { return false }
            guard let row = fragment.textLineFragments.first else { return true }
            let index = self.lineIndex(at: content.offset(from: start, to: fragment.rangeInElement.location))
            guard index < self.lines.count, let result = self.results[self.lines[index].id] else { return true }
            let frame = fragment.layoutFragmentFrame
            let box = row.typographicBounds
            let top = origin.y + frame.minY + box.minY
            let baseline = top + row.glyphOrigin.y
            if result.kind == .divider {
                let view = self.ruleView(drawn)
                drawn += 1
                // Through the middle of the hyphens, a little above half an x-height.
                let y = (baseline - TallyPalette.body.xHeight * 0.7).rounded()
                view.frame = NSRect(x: Self.leftInset, y: y, width: max(0, right - Self.rightInset - Self.leftInset), height: 1)
            } else if self.waiting.contains(result.id) {
                let view = self.answerView(shown)
                shown += 1
                view.frame = NSRect(x: x + 1, y: top, width: max(0, right - x - 1), height: box.height)
                view.showMissing(self.missingRate.text, detail: self.missingRate.detail, baseline: baseline - top, line: index)
            } else if let text = result.answer {
                let view = self.answerView(shown)
                shown += 1
                view.frame = NSRect(x: x + 1, y: top, width: max(0, right - x - 1), height: box.height)
                let strong = result.kind == .subtotal
                view.show(text, copy: result.copy ?? text, baseline: baseline - top, line: index, strong: strong, detail: result.usesRates ? self.rateDate : nil)
                if strong {
                    // A subtotal is ruled off from the lines it adds up, as in a ledger.
                    let line = self.ruleView(drawn)
                    drawn += 1
                    line.frame = NSRect(x: x + 11, y: (top - 4).rounded(), width: max(0, right - x - 11 - Self.rightInset), height: 1)
                }
            }
            return true
        }
        for view in answers[shown...] { view.isHidden = true }
        for view in rules[drawn...] { view.isHidden = true }
        syncHover()
    }

    /// Sets the wash of each answer from where the pointer rests. A row that scrolls, or that takes
    /// another line, moves under a pointer at rest, and no event tells it so.
    private func syncHover() {
        var point: NSPoint?
        if let window, !window.ignoresMouseEvents,
           NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber {
            point = window.mouseLocationOutsideOfEventStream
        }
        for view in answers where !view.isHidden {
            // Both: a view that does not clip what it draws can see more of the sheet than its own row.
            let at = point.map { view.convert($0, from: nil) }
            view.setHover(at.map { view.bounds.contains($0) && view.visibleRect.contains($0) } ?? false)
        }
    }

    private func answerView(_ index: Int) -> TallyAnswerView {
        if index < answers.count {
            answers[index].isHidden = false
            return answers[index]
        }
        let view = TallyAnswerView()
        view.editor = self
        textView.addSubview(view)
        answers.append(view)
        return view
    }

    private func ruleView(_ index: Int) -> NSView {
        if index < rules.count {
            rules[index].isHidden = false
            return rules[index]
        }
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = TallyPalette.faint.cgColor
        textView.addSubview(view)
        rules.append(view)
        return view
    }

    // MARK: For the screenshots

    /// The answers shown now, with the line each stands beside and the gap between the answer's
    /// baseline and the baseline of that line's text, measured through the text view's own
    /// character rectangles.
    func alignmentReport() -> [(line: Int, answer: String, offBy: CGFloat)] {
        var out: [(Int, String, CGFloat)] = []
        let ns = textView.string as NSString
        let visible = textView.visibleRect
        for view in answers where !view.isHidden && visible.intersects(view.frame) {
            let index = view.line
            guard index < lineStarts.count, let window else { continue }
            let start = lineStarts[index]
            let length = (index + 1 < lineStarts.count ? lineStarts[index + 1] - 1 : ns.length) - start
            guard length > 0 else { continue }
            let screen = textView.firstRect(forCharacterRange: NSRange(location: start, length: 1), actualRange: nil)
            let inWindow = window.convertFromScreen(screen)
            let rect = textView.convert(inWindow, from: nil)
            // The first character's rectangle starts at the top of its glyphs' line; the baseline
            // is one ascent below.
            let font = (textView.textStorage?.attribute(.font, at: start, effectiveRange: nil) as? NSFont) ?? TallyPalette.body
            let textBaseline = rect.minY + font.ascender
            out.append((index, view.shown, view.frame.minY + view.baselineInView - textBaseline))
        }
        return out
    }
}

/// One answer: a button that copies itself with Option double-click or from its menu, and puts the
/// caret on its line with a click.
final class TallyAnswerView: NSView, NSDraggingSource {
    private let label = NSTextField(labelWithString: "")
    private(set) var shown = ""
    private(set) var copyText = ""
    private(set) var line = 0
    /// True when it says why the line has no answer. There is nothing to copy or to refer to then.
    private var missing = false
    private var ink: NSColor { missing ? TallyPalette.dim : TallyPalette.fg }
    private var baseline: CGFloat = 0
    weak var editor: TallyEditorView?
    private var hovering = false
    private var restore: DispatchWorkItem?
    private var tracking: NSTrackingArea?
    private var downAt: NSPoint?
    private var pendingCaret: DispatchWorkItem?
    private let wash = TallyWash(radius: Film.Radius.s)

    override var isFlipped: Bool { true }

    /// Where the label's baseline is, from the top of this view.
    var baselineInView: CGFloat { label.frame.minY + label.firstBaselineOffsetFromTop }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(wash)
        label.font = TallyPalette.answer
        label.textColor = TallyPalette.fg
        label.alignment = .right
        label.lineBreakMode = .byTruncatingTail
        label.allowsDefaultTighteningForTruncation = true
        label.isSelectable = false
        label.setAccessibilityElement(false)
        addSubview(label)
        setAccessibilityElement(true)
        setMissing(false)
    }

    private func setMissing(_ on: Bool) {
        missing = on
        if restore == nil { label.textColor = ink }
        setAccessibilityRole(on ? .staticText : .button)
        setAccessibilityCustomActions(on ? [] : [NSAccessibilityCustomAction(name: "Insert Reference", target: self, selector: #selector(referenceForAccessibility))])
    }

    /// A few quiet words in place of an answer.
    func showMissing(_ text: String, detail: String, baseline: CGFloat, line: Int) {
        if !missing { setMissing(true) }
        place(text, font: TallyPalette.note, baseline: baseline, line: line)
        copyText = ""
        toolTip = detail
    }

    @objc private func referenceForAccessibility() -> Bool {
        editor?.referenceAnswer(atLine: line)
        return true
    }

    required init?(coder: NSCoder) { nil }

    func show(_ text: String, copy: String, baseline: CGFloat, line: Int, strong: Bool = false, detail: String? = nil) {
        if missing { setMissing(false) }
        place(text, font: strong ? TallyPalette.total : TallyPalette.answer, baseline: baseline, line: line)
        copyText = copy
        toolTip = detail.map { text + "\n" + $0 } ?? text
    }

    private func place(_ text: String, font: NSFont, baseline: CGFloat, line: Int) {
        if label.font != font {
            label.font = font
            needsLayout = true
        }
        if text != shown, restore == nil { label.stringValue = text }
        shown = text
        self.line = line
        setAccessibilityLabel(text + ", line " + String(line + 1))
        if baseline != self.baseline {
            self.baseline = baseline
            needsLayout = true
        }
    }

    override func layout() {
        super.layout()
        let height = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 10, y: 0, width: max(0, bounds.width - 10 - TallyEditorView.rightInset), height: height)
        label.frame.origin.y = (baseline - label.firstBaselineOffsetFromTop).rounded()
        // A little inside the column and a little taller than the row, so it reads as a row of a list.
        wash.frame = NSRect(x: 4, y: -2, width: max(0, bounds.width - 12), height: bounds.height + 4)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        // One is enough, as it follows the view. A new one for each move of the row would not
        // tell when a pointer that rests on it leaves.
        guard tracking == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { setHover(true) }
    override func mouseExited(with event: NSEvent) { setHover(false) }

    func setHover(_ on: Bool) {
        guard on != hovering else { return }
        hovering = on
        if downAt == nil { wash.fill = on ? TallyPalette.hover : nil }
    }

    // A row put away and taken out again for another line starts without a wash.
    override func viewDidHide() {
        super.viewDidHide()
        hovering = false
        downAt = nil
        wash.fill = nil
    }

    // A click puts the caret on this line, once no second click follows; a double click puts a
    // reference to this answer at the caret instead; Option double click copies it; dragging it
    // into a later line puts a reference there.
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            downAt = nil
            pendingCaret?.cancel()
            pendingCaret = nil
            if missing { return }
            if event.modifierFlags.contains(.option) { copyAnswer() } else { editor?.referenceAnswer(atLine: line) }
            return
        }
        downAt = event.locationInWindow
        wash.fill = TallyPalette.selected
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3,
              let editor, let item = editor.dragItem(forLine: line) else { return }
        downAt = nil
        wash.fill = hovering ? TallyPalette.hover : nil
        // The picture that follows the pointer has a ground of its own: it passes over other windows.
        let image = TallyRefs.token(shown, solid: true)
        let point = convert(event.locationInWindow, from: nil)
        let dragging = NSDraggingItem(pasteboardWriter: item)
        dragging.setDraggingFrame(NSRect(x: point.x - image.size.width / 2, y: point.y - image.size.height / 2, width: image.size.width, height: image.size.height), contents: image)
        beginDraggingSession(with: [dragging], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        wash.fill = hovering ? TallyPalette.hover : nil
        guard downAt != nil, event.clickCount == 1 else {
            downAt = nil
            return
        }
        downAt = nil
        pendingCaret?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pendingCaret = nil
                self.editor?.moveCaret(toLine: self.line)
            }
        }
        pendingCaret = work
        DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    override func menu(for event: NSEvent) -> NSMenu? {
        if missing { return nil }
        let menu = NSMenu()
        let copy = NSMenuItem(title: "Copy", action: #selector(copyFromMenu), keyEquivalent: "")
        copy.target = self
        menu.addItem(copy)
        let reference = NSMenuItem(title: "Insert Reference", action: #selector(referenceFromMenu), keyEquivalent: "")
        reference.target = self
        menu.addItem(reference)
        if editor?.lineHasReferences(line) == true {
            let unlink = NSMenuItem(title: "Unlink References", action: #selector(unlinkFromMenu), keyEquivalent: "")
            unlink.target = self
            menu.addItem(unlink)
        }
        menu.addItem(.separator())
        let places = NSMenuItem(title: "Decimal Places", action: nil, keyEquivalent: "")
        let choices = NSMenu()
        let current = editor?.decimals(ofLine: line)
        for choice in [nil, 0, 1, 2, 3, 4, 5, 6] as [Int?] {
            let item = NSMenuItem(title: choice.map { String($0) } ?? "Automatic", action: #selector(decimalsFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = choice ?? -1
            item.state = choice == current ? .on : .off
            choices.addItem(item)
            if choice == nil { choices.addItem(.separator()) }
        }
        places.submenu = choices
        menu.addItem(places)
        return menu
    }

    @objc private func decimalsFromMenu(_ item: NSMenuItem) { editor?.setDecimals(item.tag < 0 ? nil : item.tag, ofLine: line) }
    @objc private func copyFromMenu() { copyAnswer() }
    @objc private func referenceFromMenu() { editor?.referenceAnswer(atLine: line) }
    @objc private func unlinkFromMenu() { editor?.unlinkLine(line) }

    override func accessibilityPerformPress() -> Bool {
        if missing { return false }
        copyAnswer()
        return true
    }

    func copyAnswer() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copyText, forType: .string)
        label.stringValue = "Copied"
        label.textColor = TallyPalette.dim
        restore?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.restore = nil
                self.label.stringValue = self.shown
                self.label.textColor = self.ink
            }
        }
        restore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: "Copied"])
    }
}

/// The foot of a sheet: the total of its lines, or their average, count or median, standing under
/// the answers. A click or a right click opens the menu that switches between them.
final class TallyFootView: NSView {
    static let height: CGFloat = 40

    weak var editor: TallyEditorView?
    /// Where the answers start, so the figure stands under them.
    var answerX: CGFloat = 0 {
        didSet { if answerX != oldValue { needsLayout = true } }
    }
    private let name = NSTextField(labelWithString: "Total")
    private let figure = NSTextField(labelWithString: "")
    private let line = NSView()
    private let wash = TallyWash(radius: Film.Radius.m)
    private var mode: TallyTotalMode = .sum
    private var shown: String?
    private var copyText: String?
    private var restore: DispatchWorkItem?
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        addSubview(wash)
        line.wantsLayer = true
        line.layer?.backgroundColor = TallyPalette.rule.cgColor
        addSubview(line)
        name.font = TallyPalette.caption
        name.textColor = TallyPalette.dim
        name.lineBreakMode = .byTruncatingTail
        name.setAccessibilityElement(false)
        addSubview(name)
        figure.font = TallyPalette.total
        figure.textColor = TallyPalette.fg
        figure.alignment = .right
        figure.lineBreakMode = .byTruncatingTail
        figure.setAccessibilityElement(false)
        addSubview(figure)
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
    }

    required init?(coder: NSCoder) { nil }

    static func title(_ mode: TallyTotalMode) -> String {
        switch mode {
        case .sum: return "Total"
        case .average: return "Average"
        case .count: return "Count"
        case .median: return "Median"
        }
    }

    /// note: what is left out of the figure. detail: more about it, in the tooltip.
    func show(mode: TallyTotalMode, answer: String?, copy: String?, note: String?, detail: String?) {
        self.mode = mode
        let title = Self.title(mode) + (note.map { ", " + $0 } ?? "")
        // The film's small label: mono capitals, tracked out.
        name.attributedStringValue = NSAttributedString(string: title.uppercased(), attributes: [
            .font: TallyPalette.caption, .foregroundColor: TallyPalette.dim, .kern: Film.labelTracking,
        ])
        shown = answer
        copyText = copy
        if restore == nil { figure.stringValue = answer ?? "" }
        toolTip = answer.map { figure in detail.map { figure + "\n" + $0 } ?? figure } ?? note.map { _ in title }
        setAccessibilityLabel(title)
        setAccessibilityValue(answer ?? "None")
        needsLayout = true
    }

    override func layout() {
        super.layout()
        line.frame = NSRect(x: 0, y: 0, width: bounds.width, height: 1)
        wash.frame = bounds.insetBy(dx: 8, dy: 5)
        let left = answerX + 11
        let height = ceil(figure.intrinsicContentSize.height)
        figure.frame = NSRect(x: left, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - left - TallyEditorView.rightInset), height: height)
        let baseline = figure.frame.minY + figure.firstBaselineOffsetFromTop
        let nameHeight = ceil(name.intrinsicContentSize.height)
        name.frame = NSRect(x: TallyEditorView.leftInset, y: 0, width: max(0, answerX - TallyEditorView.leftInset - TallyEditorView.gap), height: nameHeight)
        name.frame.origin.y = (baseline - name.firstBaselineOffsetFromTop).rounded()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { wash.fill = TallyPalette.hover }
    override func mouseExited(with event: NSEvent) { wash.fill = nil }

    override func viewDidHide() {
        super.viewDidHide()
        wash.fill = nil
    }

    override func mouseDown(with event: NSEvent) {
        wash.fill = TallyPalette.selected
        NSMenu.popUpContextMenu(makeMenu(), with: event, for: self)
        // The menu ran its own loop, so the pointer may have left meanwhile.
        let inside = window.map { bounds.contains(convert($0.mouseLocationOutsideOfEventStream, from: nil)) } ?? false
        wash.fill = inside ? TallyPalette.hover : nil
    }

    override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }

    override func accessibilityPerformPress() -> Bool {
        makeMenu().popUp(positioning: nil, at: NSPoint(x: answerX + 11, y: bounds.height), in: self)
        return true
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        for each in TallyTotalMode.allCases {
            let item = NSMenuItem(title: Self.title(each), action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = each.rawValue
            item.state = each == mode ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let copy = NSMenuItem(title: "Copy", action: copyText == nil ? nil : #selector(copyFigure), keyEquivalent: "")
        copy.target = self
        menu.addItem(copy)
        let hide = NSMenuItem(title: "Hide Total", action: #selector(hideFromMenu), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        return menu
    }

    @objc private func choose(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let found = TallyTotalMode(rawValue: raw) else { return }
        editor?.setTotalMode(found)
    }

    @objc private func hideFromMenu() { editor?.hideTotal() }

    @objc private func copyFigure() {
        guard let copyText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copyText, forType: .string)
        figure.stringValue = "Copied"
        figure.textColor = TallyPalette.dim
        restore?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.restore = nil
                self.figure.stringValue = self.shown ?? ""
                self.figure.textColor = TallyPalette.fg
            }
        }
        restore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: "Copied"])
    }
}

/// The strip over the rule that drags the answer column wider or narrower. A double click puts it
/// back to its first width.
final class TallyDividerHandle: NSView {
    var onDrag: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    var onReset: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    private var tracking: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel("Width of the answers")
    }

    required init?(coder: NSCoder) { nil }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.resizeLeftRight.set() }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onReset?() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let superview else { return }
        onDrag?(superview.convert(event.locationInWindow, from: nil).x)
    }

    override func mouseUp(with event: NSEvent) { onEnd?() }

    // The strip lies over the text; the wheel still scrolls it.
    override func scrollWheel(with event: NSEvent) {
        (superview as? TallyEditorView)?.scroll.scrollWheel(with: event)
    }
}

/// The wash under the pointer: a rounded box behind a row, as on a row of a list. It takes no clicks.
final class TallyWash: NSView {
    var fill: NSColor? {
        didSet { layer?.backgroundColor = fill?.cgColor }
    }

    init(radius: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
