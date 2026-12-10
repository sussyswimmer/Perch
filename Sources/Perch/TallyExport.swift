import AppKit
import UniformTypeIdentifiers

// A sheet read outside its window: its lines with their answers, for copying them as text or as
// a picture, for saving the sheet as plain text, HTML or PDF, and for the Dock tile and the
// Launcher.

/// One line as it reads: its text, with each reference written as the answer it shows, and the
/// answer beside it.
struct TallyRow {
    let text: String
    let answer: String?
    let kind: LineKind
    /// How the stretches of the text are coloured. The ranges are in text.
    let tokens: [(NSRange, TokenKind)]

    /// True for a line that shows something: text or an answer.
    var isFilled: Bool { answer != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty }
}

struct TallyReadSheet {
    let title: String
    let rows: [TallyRow]
    /// The foot of the sheet: "Total" and the figure. Nil when nothing on the sheet adds up.
    let total: (name: String, answer: String)?
}

@MainActor
enum TallyReading {
    nonisolated static func name(_ mode: TallyTotalMode) -> String {
        switch mode {
        case .sum: return "Total"
        case .average: return "Average"
        case .count: return "Count"
        case .median: return "Median"
        }
    }

    /// A sheet worked out as its window works it out. The checks pass an engine and definitions of
    /// their own, so the sheets on this Mac play no part in them.
    static func read(_ sheet: TallySheet, engine given: TallyEngine? = nil, definitions: Definitions? = nil) -> TallyReadSheet {
        var engine = given ?? TallyEngine.shared
        engine.notation = sheet.notation
        if given == nil { engine.dividersEndVariables = ToolPrefs.shared.tallyDividers }
        let splits = sheet.lines.map { TallyRefs.split($0.text) }
        var inputs: [LineInput] = []
        inputs.reserveCapacity(sheet.lines.count)
        for (line, split) in zip(sheet.lines, splits) {
            inputs.append(LineInput(id: line.id, text: split.text, references: split.refs, decimals: line.decimals))
        }
        let results = engine.evaluate(inputs, definitions: definitions ?? TallyStore.shared.definitions(for: sheet.id))
        var found: [UUID: (index: Int, result: LineResult)] = [:]
        for (index, result) in results.enumerated() { found[result.id] = (index, result) }
        var rows: [TallyRow] = []
        rows.reserveCapacity(sheet.lines.count)
        for (index, line) in sheet.lines.enumerated() {
            guard let result = found[line.id]?.result else {
                rows.append(TallyRow(text: splits[index].text.replacingOccurrences(of: TallyRefs.mark, with: ""), answer: nil, kind: .empty, tokens: []))
                continue
            }
            // A reference reads as the answer of its line, as long as that line stands above.
            let shown = written(splits[index], tokens: result.tokens) { id in
                guard let target = found[id], target.index < index else { return "" }
                return target.result.answer ?? ""
            }
            rows.append(TallyRow(text: shown.text, answer: result.answer, kind: result.kind, tokens: shown.tokens))
        }
        let total = engine.summary(results, mode: sheet.totalMode).map { (name: name(sheet.totalMode), answer: $0.answer) }
        return TallyReadSheet(title: sheet.title, rows: rows, total: total)
    }

    /// A line with each reference mark written out, and its colours moved to match.
    private static func written(_ split: (text: String, refs: [UUID]), tokens: [(NSRange, TokenKind)], answer: (UUID) -> String) -> (text: String, tokens: [(NSRange, TokenKind)]) {
        guard !split.refs.isEmpty else { return (split.text, tokens) }
        let ns = split.text as NSString
        let mark = (TallyRefs.mark as NSString).character(at: 0)
        var out = ""
        // Where each mark stood, and how much longer its answer is.
        var grown: [(at: Int, by: Int)] = []
        var ordinal = 0
        var start = 0
        for i in 0..<ns.length where ns.character(at: i) == mark {
            out += ns.substring(with: NSRange(location: start, length: i - start))
            let piece = ordinal < split.refs.count ? answer(split.refs[ordinal]) : ""
            ordinal += 1
            out += piece
            grown.append((i, (piece as NSString).length - 1))
            start = i + 1
        }
        out += ns.substring(from: start)
        func moved(_ location: Int) -> Int { location + grown.reduce(0) { $0 + ($1.at < location ? $1.by : 0) } }
        let shifted = tokens.map { range, kind -> (NSRange, TokenKind) in
            let from = moved(range.location)
            return (NSRange(location: from, length: max(0, moved(NSMaxRange(range)) - from)), kind)
        }
        return (out, shifted)
    }

    /// The words of a heading, without its marks.
    nonisolated static func heading(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return String(trimmed.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)
    }
}

// MARK: Paper

/// Rows drawn on a page or as a picture: the text at the left, wrapped, and the answers in a
/// column at the right. Everything is measured from the top, as the window does.
struct TallyPaper {
    let rows: [TallyRow]
    let width: CGFloat
    let body: NSFont
    let heading: NSFont
    let answer: NSFont
    let strong: NSFont
    let ink: NSColor
    let dim: NSColor
    let rule: NSColor
    /// True for a picture, which keeps the brightness and weights of the window. False prints in one ink.
    let window: Bool
    let gap: CGFloat
    let answerWidth: CGFloat
    let lineHeight: CGFloat
    let rowGap: CGFloat
    let hairline: CGFloat

    /// The column of answers takes at most 45 parts in 100 of the width, unless its width is given.
    init(rows: [TallyRow], total: String?, width: CGFloat, answers given: CGFloat? = nil, size: CGFloat, ink: NSColor, dim: NSColor, rule: NSColor, window: Bool, hairline: CGFloat) {
        self.rows = rows
        self.width = width
        body = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        heading = NSFont.systemFont(ofSize: (size * 1.3).rounded(), weight: .semibold)
        answer = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
        strong = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        self.ink = ink
        self.dim = dim
        self.rule = rule
        self.window = window
        self.hairline = hairline
        lineHeight = ceil(body.ascender - body.descender + body.leading)
        rowGap = (size * 0.45).rounded()
        var widest: CGFloat = 0
        for text in rows.compactMap(\.answer) + (total.map { [$0] } ?? []) {
            widest = max(widest, ceil((text as NSString).size(withAttributes: [.font: strong]).width))
        }
        answerWidth = widest > 0 ? (given ?? min(widest + 2, (width * 0.45).rounded())) : 0
        gap = widest > 0 ? (size * 1.6).rounded() : 0
    }

    var textWidth: CGFloat { max(40, width - answerWidth - gap) }

    private static let wrapped: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        return style
    }()

    private static let right: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.alignment = .right
        style.lineBreakMode = .byTruncatingMiddle
        return style
    }()

    func text(_ row: TallyRow) -> NSAttributedString {
        if row.kind == .heading {
            var attributes: [NSAttributedString.Key: Any] = [.font: heading, .foregroundColor: ink, .paragraphStyle: Self.wrapped]
            if window { attributes[.kern] = Film.tracking(heading.pointSize) }
            return NSAttributedString(string: TallyReading.heading(row.text), attributes: attributes)
        }
        let out = NSMutableAttributedString(string: row.text, attributes: [.font: body, .foregroundColor: row.kind == .comment ? dim : ink, .paragraphStyle: Self.wrapped])
        let length = out.length
        for (range, kind) in row.tokens where range.length > 0 && NSMaxRange(range) <= length {
            if window {
                var attributes = TallyPalette.attributes(kind)
                // The picture keeps the window's brightness and weights, in the sizes of the picture.
                attributes[.paragraphStyle] = nil
                if attributes[.font] != nil { attributes[.font] = strong }
                // A reference is a chip in the window; here its answer takes the weight of the chip's.
                if kind == .reference { attributes[.font] = answer }
                out.addAttributes(attributes, range: range)
            } else if kind == .op || kind == .note {
                out.addAttribute(.foregroundColor, value: dim, range: range)
            } else if kind == .label {
                out.addAttribute(.font, value: strong, range: range)
            }
        }
        return out
    }

    /// Room above a row's text: a heading stands off from what is above it.
    private func lead(_ index: Int) -> CGFloat { rows[index].kind == .heading && index > 0 ? (lineHeight * 0.5).rounded() : 0 }

    func height(_ index: Int) -> CGFloat {
        let row = rows[index]
        switch row.kind {
        case .divider:
            return lineHeight
        case .empty where row.answer == nil:
            return (lineHeight * 0.6).rounded()
        default:
            let box = text(row).boundingRect(with: NSSize(width: textWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading])
            return lead(index) + max(ceil(box.height), lineHeight) + rowGap
        }
    }

    /// Draws a row with its top left corner at a point of a flipped context.
    func draw(_ index: Int, at origin: CGPoint) {
        let row = rows[index]
        if row.kind == .divider {
            rule.setFill()
            NSRect(x: origin.x, y: origin.y + (lineHeight / 2).rounded(), width: width, height: hairline).fill()
            return
        }
        let top = origin.y + lead(index)
        text(row).draw(with: NSRect(x: origin.x, y: top, width: textWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading])
        guard let shown = row.answer, answerWidth > 0 else { return }
        let subtotal = row.kind == .subtotal
        let x = origin.x + width - answerWidth
        if subtotal {
            // A subtotal is ruled off from the lines it adds up, as in a ledger.
            rule.setFill()
            NSRect(x: x, y: top - (rowGap / 2).rounded(), width: answerWidth, height: hairline).fill()
        }
        NSAttributedString(string: shown, attributes: [.font: subtotal ? strong : answer, .foregroundColor: ink, .paragraphStyle: Self.right])
            .draw(with: NSRect(x: x, y: top, width: answerWidth, height: lineHeight + 4), options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine])
    }

    var footHeight: CGFloat { rowGap + hairline + rowGap + lineHeight }

    /// The foot of a sheet: a rule, the name of the figure and the figure.
    func drawFoot(_ name: String, _ figure: String, at origin: CGPoint) {
        (window ? rule : ink.withAlphaComponent(0.5)).setFill()
        NSRect(x: origin.x, y: origin.y + rowGap, width: width, height: hairline).fill()
        let top = origin.y + rowGap + hairline + rowGap
        if window {
            // As the foot of the window names its figure: small capitals of the mono face, on the figure's baseline.
            let caption = TallyPalette.caption
            NSAttributedString(string: name.uppercased(), attributes: [.font: caption, .foregroundColor: dim, .kern: Film.labelTracking])
                .draw(with: NSRect(x: origin.x, y: top + (strong.ascender - caption.ascender).rounded(), width: textWidth, height: lineHeight + 4),
                      options: [.usesLineFragmentOrigin, .usesFontLeading])
        } else {
            NSAttributedString(string: name, attributes: [.font: body, .foregroundColor: dim])
                .draw(with: NSRect(x: origin.x, y: top, width: textWidth, height: lineHeight + 4), options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        NSAttributedString(string: figure, attributes: [.font: strong, .foregroundColor: ink, .paragraphStyle: Self.right])
            .draw(with: NSRect(x: origin.x + width - answerWidth, y: top, width: answerWidth, height: lineHeight + 4), options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine])
    }
}

// MARK: Copying and saving

@MainActor
enum TallyExport {
    enum Kind: CaseIterable {
        case text, pdf, html

        var title: String {
            switch self {
            case .text: return "Plain Text…"
            case .pdf: return "PDF…"
            case .html: return "HTML…"
            }
        }

        var type: UTType {
            switch self {
            case .text: return .plainText
            case .pdf: return .pdf
            case .html: return .html
            }
        }

        var ending: String {
            switch self {
            case .text: return "txt"
            case .pdf: return "pdf"
            case .html: return "html"
            }
        }
    }

    /// The rows asked for, without the empty lines at their end.
    private static func picked(_ sheet: TallyReadSheet, _ lines: Range<Int>?) -> [TallyRow] {
        var rows = Array(sheet.rows[(lines ?? 0..<sheet.rows.count).clamped(to: 0..<sheet.rows.count)])
        while let last = rows.last, !last.isFilled, last.kind != .divider { rows.removeLast() }
        return rows
    }

    /// True when the foot belongs under the rows: the whole sheet was asked for and it shows one.
    private static func foot(_ sheet: TallyReadSheet, _ lines: Range<Int>?, shows: Bool) -> (name: String, answer: String)? {
        lines == nil && shows ? sheet.total : nil
    }

    // MARK: Plain text

    /// Lines with their answers in a column beside them, for a face with letters of one width.
    static func text(_ sheet: TallyReadSheet, lines: Range<Int>? = nil, foot shows: Bool = true) -> String {
        let rows = picked(sheet, lines)
        let total = foot(sheet, lines, shows: shows)
        var widest = rows.filter { $0.answer != nil }.map(\.text.count).max() ?? 0
        if let total { widest = max(widest, total.name.count) }
        let column = min(widest, 56) + 3
        func beside(_ text: String, _ answer: String) -> String {
            text + String(repeating: " ", count: max(2, column - text.count)) + answer
        }
        var out = rows.map { row -> String in
            guard let answer = row.answer else { return row.text }
            return beside(row.text, answer)
        }
        if let total {
            out.append("")
            out.append(beside(total.name, total.answer))
        }
        return out.joined(separator: "\n")
    }

    // MARK: HTML

    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// A row's text with its quieter and stronger stretches marked.
    private static func marked(_ row: TallyRow) -> String {
        let ns = row.text as NSString
        var out = ""
        var at = 0
        for (range, kind) in row.tokens.sorted(by: { $0.0.location < $1.0.location }) {
            guard range.length > 0, range.location >= at, NSMaxRange(range) <= ns.length else { continue }
            let wrap: (open: String, close: String)
            switch kind {
            case .op, .note: wrap = ("<span class=\"q\">", "</span>")
            case .label: wrap = ("<b>", "</b>")
            default: continue
            }
            out += escaped(ns.substring(with: NSRange(location: at, length: range.location - at)))
            out += wrap.open + escaped(ns.substring(with: range)) + wrap.close
            at = NSMaxRange(range)
        }
        return out + escaped(ns.substring(from: at))
    }

    /// One page that stands on its own: no script, no font or picture from anywhere else.
    static func html(_ sheet: TallyReadSheet, foot shows: Bool = true) -> String {
        let rows = picked(sheet, nil)
        var body = ""
        for row in rows {
            let answer = row.answer.map(escaped) ?? ""
            switch row.kind {
            case .heading:
                body += "<tr class=\"h\"><th colspan=\"2\" scope=\"colgroup\">" + escaped(TallyReading.heading(row.text)) + "</th></tr>\n"
            case .divider:
                body += "<tr class=\"d\"><td colspan=\"2\"><hr></td></tr>\n"
            case .empty where row.answer == nil:
                body += "<tr class=\"e\"><td colspan=\"2\"></td></tr>\n"
            default:
                let kind: String = row.kind == .subtotal ? " class=\"s\"" : row.kind == .comment ? " class=\"c\"" : ""
                body += "<tr" + kind + "><td>" + marked(row) + "</td>"
                body += "<td class=\"a\">" + answer + "</td></tr>\n"
            }
        }
        var tail = ""
        if let total = foot(sheet, nil, shows: shows) {
            tail = "<tfoot><tr><td>" + escaped(total.name) + "</td><td class=\"a\">" + escaped(total.answer) + "</td></tr></tfoot>\n"
        }
        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escaped(sheet.title))</title>
        <style>
        :root { color-scheme: light dark; --ink: #17171a; --dim: #62626c; --rule: #d6d6dc; --paper: #ffffff; }
        @media (prefers-color-scheme: dark) { :root { --ink: #ededf0; --dim: #a0a0ab; --rule: #34343b; --paper: #131315; } }
        @media print { :root { --ink: #000000; --dim: #555555; --rule: #bbbbbb; --paper: #ffffff; } }
        body { margin: 0; background: var(--paper); color: var(--ink); font: 15px/1.5 -apple-system, "SF Pro Text", "Helvetica Neue", Helvetica, Arial, sans-serif; font-variant-numeric: tabular-nums; -webkit-text-size-adjust: 100%; }
        main { max-width: 680px; margin: 0 auto; padding: 48px 24px 64px; }
        table { width: 100%; border-collapse: collapse; }
        td, th { padding: 4px 0; vertical-align: baseline; text-align: left; font-weight: 400; overflow-wrap: anywhere; }
        td.a { text-align: right; padding-left: 32px; white-space: nowrap; font-weight: 500; overflow-wrap: normal; }
        tr.h th { font-size: 20px; line-height: 1.3; font-weight: 700; padding: 20px 0 6px; }
        tr.h:first-child th { padding-top: 0; }
        tr.d td { padding: 10px 0; }
        tr.d hr { border: 0; border-top: 1px solid var(--rule); margin: 0; }
        tr.e td { height: 12px; padding: 0; }
        tr.s td.a { font-weight: 600; box-shadow: inset 0 1px 0 var(--rule); }
        tr.c td, .q { color: var(--dim); }
        b { font-weight: 600; }
        tfoot td { border-top: 1px solid var(--ink); padding-top: 10px; color: var(--dim); }
        tfoot td.a { color: var(--ink); font-weight: 600; }
        .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
        </style>
        </head>
        <body>
        <main>
        <table>
        <thead class="sr"><tr><th scope="col">Line</th><th scope="col">Answer</th></tr></thead>
        <tbody>
        \(body)</tbody>
        \(tail)</table>
        </main>
        </body>
        </html>

        """
    }

    // MARK: PDF

    /// The sheet on pages of the paper this Mac prints on, in one ink.
    static func pdf(_ sheet: TallyReadSheet, foot shows: Bool = true) -> Data? {
        let rows = picked(sheet, nil)
        let total = foot(sheet, nil, shows: shows)
        var page = NSPrintInfo.shared.paperSize
        if page.width < 200 || page.height < 200 { page = NSSize(width: 612, height: 792) }
        let margin: CGFloat = 56
        let paper = TallyPaper(
            rows: rows, total: total?.answer, width: page.width - margin * 2, size: 11,
            ink: .black, dim: NSColor(white: 0.38, alpha: 1), rule: NSColor(white: 0.72, alpha: 1), window: false, hairline: 0.5
        )
        let room = page.height - margin * 2
        // Rows are kept whole: one that does not fit under the others starts the next page.
        var pages: [[Int]] = [[]]
        var used: CGFloat = 0
        for index in rows.indices {
            let height = paper.height(index)
            if used + height > room, !(pages.last ?? []).isEmpty {
                pages.append([])
                used = 0
            }
            pages[pages.count - 1].append(index)
            used += height
        }
        var footOnNewPage = false
        if total != nil, used + paper.footHeight > room, !(pages.last ?? []).isEmpty {
            pages.append([])
            footOnNewPage = true
        }
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        let about: [CFString: Any] = [kCGPDFContextTitle: sheet.title, kCGPDFContextCreator: "Perch"]
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, about as CFDictionary) else { return nil }
        let before = NSGraphicsContext.current
        let numbers: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 8, weight: .regular), .foregroundColor: NSColor(white: 0.45, alpha: 1)]
        for (number, indexes) in pages.enumerated() {
            context.beginPDFPage(nil)
            context.saveGState()
            context.translateBy(x: 0, y: page.height)
            context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            var y = margin
            for index in indexes {
                paper.draw(index, at: CGPoint(x: margin, y: y))
                y += paper.height(index)
            }
            if let total, number == pages.count - 1 {
                paper.drawFoot(total.name, total.answer, at: CGPoint(x: margin, y: footOnNewPage ? margin : y))
            }
            if pages.count > 1 {
                let text = (String(number + 1) + " / " + String(pages.count)) as NSString
                let size = text.size(withAttributes: numbers)
                text.draw(at: NSPoint(x: page.width - margin - size.width, y: page.height - margin * 0.6), withAttributes: numbers)
            }
            context.restoreGState()
            context.endPDFPage()
        }
        NSGraphicsContext.current = before
        context.closePDF()
        return data as Data
    }

    // MARK: Picture

    /// A picture, and how many of the rows asked for it holds: a very long sheet does not fit one.
    struct Picture {
        let rep: NSBitmapImageRep
        let rows: Int
        let asked: Int
    }

    /// The tallest picture, in points. It is drawn at twice that.
    private static let tallest: CGFloat = 8000

    static func image(_ sheet: TallyReadSheet, lines: Range<Int>? = nil, foot shows: Bool = true) -> NSBitmapImageRep? {
        picture(sheet, lines: lines, foot: shows)?.rep
    }

    /// Lines and their answers as the window shows them, on its graphite ground, at twice the size
    /// for a sharp picture.
    static func picture(_ sheet: TallyReadSheet, lines: Range<Int>? = nil, foot shows: Bool = true) -> Picture? {
        var rows = picked(sheet, lines)
        guard rows.contains(where: \.isFilled) else { return nil }
        let asked = rows.count
        var total = foot(sheet, lines, shows: shows)
        let padding: CGFloat = 24
        let rule = TallyPalette.faint
        // As wide as the longest line needs, up to the width of a sheet.
        let loose = TallyPaper(rows: rows, total: total?.answer, width: 2000, size: TallyPalette.size, ink: TallyPalette.fg, dim: TallyPalette.dim, rule: rule, window: true, hairline: 1)
        var natural: CGFloat = 0
        for row in rows where row.kind != .divider { natural = max(natural, ceil(loose.text(row).size().width)) }
        let textWidth = min(max(natural, 120), 460)
        // The answers keep the width they need: a long one is not cut short in a narrow picture.
        let answers = min(loose.answerWidth, 460)
        var paper = TallyPaper(
            rows: rows, total: total?.answer, width: textWidth + loose.gap + answers, answers: answers, size: TallyPalette.size,
            ink: TallyPalette.fg, dim: TallyPalette.dim, rule: rule, window: true, hairline: 1
        )
        var heights: [CGFloat] = []
        var filled: CGFloat = padding * 2
        for index in rows.indices {
            let next = paper.height(index)
            if filled + next > tallest, index > 0 { break }
            heights.append(next)
            filled += next
        }
        if heights.count < rows.count {
            // The rows that fit, without the foot: it is the total of rows the picture does not show.
            rows = Array(rows.prefix(heights.count))
            total = nil
            paper = TallyPaper(
                rows: rows, total: nil, width: paper.width, answers: answers, size: TallyPalette.size,
                ink: TallyPalette.fg, dim: TallyPalette.dim, rule: rule, window: true, hairline: 1
            )
        }
        let width = paper.width + padding * 2
        let height = max(heights.reduce(0, +) + (total == nil ? 0 : paper.footHeight) + padding * 2 - paper.rowGap, 1)
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: width, height: height)
        guard let bitmap = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let context = bitmap.cgContext
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        Film.groundNS.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        var y = padding
        for index in rows.indices {
            paper.draw(index, at: CGPoint(x: padding, y: y))
            y += heights[index]
        }
        if let total { paper.drawFoot(total.name, total.answer, at: CGPoint(x: padding, y: y - paper.rowGap)) }
        NSGraphicsContext.current = before
        return Picture(rep: rep, rows: rows.count, asked: asked)
    }

    // MARK: Pasteboard

    /// Lines of a sheet, or all of it, on the pasteboard with their answers.
    static func copyText(_ sheet: TallySheet, lines: Range<Int>? = nil) {
        let out = text(TallyReading.read(sheet), lines: lines, foot: ToolPrefs.shared.tallyTotal)
        guard !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            nothing()
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(out, forType: .string)
        NoticeCenter.shared.post(.info(symbol: "doc.on.doc.fill", title: "Copied with answers", detail: ""), hold: 2)
    }

    /// Lines of a sheet, or all of it, on the pasteboard as a picture.
    static func copyImage(_ sheet: TallySheet, lines: Range<Int>? = nil) {
        guard let made = picture(TallyReading.read(sheet), lines: lines, foot: ToolPrefs.shared.tallyTotal),
              let png = made.rep.representation(using: .png, properties: [:]) else {
            nothing()
            return
        }
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(png, forType: .png)
        // Older apps paste TIFF only. It is not packed, so a very large picture goes without it.
        if made.rep.pixelsWide * made.rep.pixelsHigh <= 4_000_000, let tiff = made.rep.tiffRepresentation { board.setData(tiff, forType: .tiff) }
        let title: String = made.rows < made.asked ? "Copied the first " + String(made.rows) + " lines as an image" : "Copied as an image"
        NoticeCenter.shared.post(.info(symbol: "photo.fill", title: title, detail: ""), hold: made.rows < made.asked ? 4 : 2)
    }

    /// Said when a sheet or a selection has nothing on it to copy or to save.
    private static func nothing() {
        NoticeCenter.shared.post(.info(symbol: "doc", title: "Nothing on these lines yet", detail: ""), hold: 2)
    }

    // MARK: Files

    static func data(_ sheet: TallyReadSheet, as kind: Kind, foot shows: Bool = true) -> Data? {
        switch kind {
        case .text: return (text(sheet, foot: shows) + "\n").data(using: .utf8)
        case .html: return html(sheet, foot: shows).data(using: .utf8)
        case .pdf: return pdf(sheet, foot: shows)
        }
    }

    /// A name for the file from the sheet's title, without what a file name may not hold.
    static func fileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let clean = title.components(separatedBy: bad).joined(separator: " ").split(separator: " ").joined(separator: " ")
        let name = String(clean.prefix(60)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return name.isEmpty ? "Sheet" : name
    }

    /// Asks where to save a sheet, then writes it there.
    static func save(_ sheet: TallySheet, as kind: Kind) {
        let read = TallyReading.read(sheet)
        guard read.rows.contains(where: \.isFilled) else {
            nothing()
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [kind.type]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = fileName(read.title) + "." + kind.ending
        let shows = ToolPrefs.shared.tallyTotal
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                write(read, as: kind, foot: shows, to: url)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        if let window = TallyEditorView.active?.window, window.isVisible {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    private static func write(_ sheet: TallyReadSheet, as kind: Kind, foot shows: Bool, to url: URL) {
        var problem = "The sheet could not be put into this form."
        if let data = data(sheet, as: kind, foot: shows) {
            do {
                try data.write(to: url, options: .atomic)
                return
            } catch {
                problem = error.localizedDescription
            }
        }
        NSLog("Perch: a Calculator sheet could not be saved: %@", problem)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "The sheet was not saved"
        alert.informativeText = problem
        alert.addButton(withTitle: "OK")
        if let window = TallyEditorView.active?.window, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
