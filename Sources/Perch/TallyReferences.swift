import AppKit

// References: a line that uses the answer of a line above it. In the sheet's file a reference is
// written {ref:<line id>}; in the editor it is one attachment character that draws the answer it
// points at, so it moves with its line and shows the new answer whenever that line changes. Line
// ids stay with their lines while the text around them changes (TallyMemory.swift), so a reference
// keeps pointing at the same line.

enum TallyRefs {
    static let mark = "\u{FFFC}"
    /// Lines copied from a sheet, as stored, so references survive a copy and paste inside Tally.
    static let pasteboardType = NSPasteboard.PasteboardType("com.perch.tally.lines")
    /// The lines behind the copied text and the figures of its references (TallyCopied).
    static let copiedType = NSPasteboard.PasteboardType("com.perch.tally.copied")

    static func stored(_ id: UUID) -> String { "{ref:" + id.uuidString + "}" }

    /// A stored line as the editor and the engine read it: one mark for each reference, and the
    /// ids of the lines they point at, in order.
    static func split(_ given: String) -> (text: String, refs: [UUID]) {
        // A mark is only ever a reference: one already in the text would take the place of one.
        let stored = given.contains(mark) ? given.replacingOccurrences(of: mark, with: "") : given
        guard stored.contains("{ref:") else { return (stored, []) }
        var text = ""
        var refs: [UUID] = []
        var rest = Substring(stored)
        while let open = rest.range(of: "{ref:") {
            let after = rest[open.upperBound...]
            if let close = after.index(after.startIndex, offsetBy: 36, limitedBy: after.endIndex), close < after.endIndex,
               after[close] == "}", let id = UUID(uuidString: String(after[after.startIndex..<close])) {
                text += rest[..<open.lowerBound]
                text += mark
                refs.append(id)
                rest = after[after.index(after: close)...]
            } else {
                text += rest[..<open.upperBound]
                rest = after
            }
        }
        text += rest
        return (text, refs)
    }

    /// Stored text with some of its references changed: each becomes the text that change gives for
    /// its id, and stays as it is when change gives none.
    static func changed(_ stored: String, _ change: (UUID) -> String?) -> String {
        guard stored.contains("{ref:") else { return stored }
        let (text, refs) = split(stored)
        guard !refs.isEmpty else { return stored }
        var out = ""
        var ordinal = 0
        for scalar in text.unicodeScalars {
            guard mark.unicodeScalars.first == scalar, ordinal < refs.count else {
                out.unicodeScalars.append(scalar)
                continue
            }
            out += change(refs[ordinal]) ?? Self.stored(refs[ordinal])
            ordinal += 1
        }
        return out
    }

    /// Stored text as the editor shows it: each reference becomes what make gives for its id, an
    /// attachment, or the reference's text when make gives nothing.
    static func attributed(_ stored: String, attributes: [NSAttributedString.Key: Any], make: (UUID) -> NSAttributedString?) -> NSAttributedString {
        let (text, refs) = split(stored)
        guard !refs.isEmpty else { return NSAttributedString(string: text, attributes: attributes) }
        let out = NSMutableAttributedString()
        var ordinal = 0
        for piece in text.split(separator: Character(mark), omittingEmptySubsequences: false).enumerated() {
            // A mark that was in the text itself, with no reference behind it, is left out.
            if piece.offset > 0, ordinal < refs.count {
                out.append(make(refs[ordinal]) ?? NSAttributedString(string: "", attributes: attributes))
                ordinal += 1
            }
            out.append(NSAttributedString(string: String(piece.element), attributes: attributes))
        }
        return out
    }

    /// The editor's text as stored, or a part of it: each reference written {ref:<line id>}.
    static func stored(_ text: NSAttributedString, in range: NSRange? = nil) -> String {
        convert(text, in: range) { stored($0.line) }
    }

    /// The editor's text with each reference written as the answer it shows, for other apps.
    static func shown(_ text: NSAttributedString, in range: NSRange? = nil) -> String {
        convert(text, in: range) { $0.shown == TallyReferenceAttachment.missing ? "" : $0.shown }
    }

    static func hasReferences(_ text: NSAttributedString, in range: NSRange) -> Bool {
        guard range.length > 0, (text.string as NSString).range(of: mark, options: [], range: range).location != NSNotFound else { return false }
        var found = false
        text.enumerateAttribute(.attachment, in: range) { value, _, stop in
            if value is TallyReferenceAttachment {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private static func convert(_ text: NSAttributedString, in given: NSRange?, _ write: (TallyReferenceAttachment) -> String) -> String {
        let range = given ?? NSRange(location: 0, length: text.length)
        let ns = text.string as NSString
        guard ns.range(of: mark, options: [], range: range).location != NSNotFound else { return ns.substring(with: range) }
        var out = ""
        var at = range.location
        text.enumerateAttribute(.attachment, in: range) { value, run, _ in
            guard let ref = value as? TallyReferenceAttachment else { return }
            out += ns.substring(with: NSRange(location: at, length: run.location - at))
            // Only the mark itself is the reference; anything else in the run stays as it is.
            var from = run.location
            while from < NSMaxRange(run) {
                let found = ns.range(of: mark, options: [], range: NSRange(location: from, length: NSMaxRange(run) - from))
                guard found.location != NSNotFound else {
                    out += ns.substring(with: NSRange(location: from, length: NSMaxRange(run) - from))
                    break
                }
                out += ns.substring(with: NSRange(location: from, length: found.location - from))
                out += write(ref)
                from = NSMaxRange(found)
            }
            at = NSMaxRange(run)
        }
        out += ns.substring(with: NSRange(location: at, length: NSMaxRange(range) - at))
        return out
    }

    /// The token a reference draws: the answer on a small rounded chip, a step lighter than the sheet.
    /// A solid one has a ground of its own, for the picture that follows the pointer over other windows.
    static func token(_ shown: String, solid: Bool = false) -> NSImage {
        let missing = shown == TallyReferenceAttachment.missing
        let font = TallyPalette.answer
        let colour = missing ? TallyPalette.secondary : TallyPalette.fg
        let text = NSAttributedString(string: shown, attributes: [.font: font, .foregroundColor: colour])
        let size = tokenSize(shown)
        return NSImage(size: size, flipped: false) { rect in
            let box = rect.insetBy(dx: 1, dy: 0)
            if solid {
                TallyPalette.lifted.setFill()
                NSBezierPath(roundedRect: box, xRadius: Film.Radius.xs, yRadius: Film.Radius.xs).fill()
                TallyPalette.faint.setStroke()
                NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: Film.Radius.xs - 0.5, yRadius: Film.Radius.xs - 0.5).stroke()
            } else {
                (missing ? TallyPalette.control : TallyPalette.selected).setFill()
                NSBezierPath(roundedRect: box, xRadius: Film.Radius.xs, yRadius: Film.Radius.xs).fill()
            }
            // The image's bottom stands one point below the descender, so the baseline is here.
            let baseline = 1 - floor(font.descender)
            text.draw(with: NSRect(x: box.minX + tokenPadding, y: baseline, width: box.width, height: 0), options: [], context: nil)
            return true
        }
    }

    static let tokenPadding: CGFloat = 5

    static func tokenSize(_ shown: String) -> NSSize {
        let font = TallyPalette.answer
        let width = ceil((shown as NSString).size(withAttributes: [.font: font]).width)
        return NSSize(width: width + tokenPadding * 2 + 2, height: ceil(font.ascender - font.descender + 2))
    }
}

/// A reference in the editor: the id of the line it points at and the answer it shows. A new
/// attachment takes its place whenever the answer changes, so the text lays out again.
final class TallyReferenceAttachment: NSTextAttachment {
    static let missing = "—"

    let line: UUID
    let shown: String

    init(line: UUID, shown: String) {
        self.line = line
        self.shown = shown
        super.init(data: nil, ofType: nil)
        let token = TallyRefs.token(shown)
        token.accessibilityDescription = shown == Self.missing ? "Reference with no answer" : "Reference, " + shown
        image = token
    }

    required init?(coder: NSCoder) { nil }

    private var box: CGRect {
        let size = TallyRefs.tokenSize(shown)
        return CGRect(x: 0, y: floor(TallyPalette.answer.descender) - 1, width: size.width, height: size.height)
    }

    override func attachmentBounds(for attributes: [NSAttributedString.Key: Any], location: NSTextLocation, textContainer: NSTextContainer?,
                                   proposedLineFragment: CGRect, position: CGPoint) -> CGRect { box }

    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect, glyphPosition position: CGPoint,
                                   characterIndex charIndex: Int) -> CGRect { box }
}
