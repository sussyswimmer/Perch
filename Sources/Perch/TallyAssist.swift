import AppKit

// Help while a sheet is written: what a name stands for, shown while the pointer rests on it, and
// the names Escape offers to finish a word.

/// What a name stands for, shown over the name while the pointer rests on it.
final class TallyValueChip: NSView {
    private let label = NSTextField(labelWithString: "")

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        // A small box that floats over the sheet: a step lighter, with the film's corner and hairline.
        layer?.backgroundColor = TallyPalette.lifted.cgColor
        layer?.cornerRadius = Film.Radius.s
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = TallyPalette.rule.cgColor
        label.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textColor = TallyPalette.fg
        label.lineBreakMode = .byTruncatingTail
        label.setAccessibilityElement(false)
        addSubview(label)
        isHidden = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    /// Takes a text and gives the size the chip needs for it.
    func show(_ text: String) -> NSSize {
        label.stringValue = text
        let fit = label.intrinsicContentSize
        let width = min(ceil(fit.width), 260)
        label.frame = NSRect(x: 8, y: 4, width: width, height: ceil(fit.height))
        return NSSize(width: width + 16, height: ceil(fit.height) + 8)
    }

    // The pointer passes through to the text under the chip.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Finishing a name as it is typed. Names are found whatever their case and offered as their
/// lines write them.
enum TallyCompletion {
    /// The name a line gives, as it is written there: what stands before the first "=".
    static func name(in line: String) -> String? {
        guard let equals = line.firstIndex(of: "=") else { return nil }
        let name = line[..<equals].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Names in lower case, as the engine keeps them, each as the line that gives it writes it. A
    /// name no line writes stays as it is.
    static func written(_ names: [String], in lines: [String]) -> [String] {
        var forms: [String: String] = [:]
        for line in lines {
            guard let name = name(in: line) else { continue }
            let key = name.lowercased().split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
            if forms[key] == nil { forms[key] = name }
        }
        return names.sorted().map { forms[$0] ?? $0 }
    }

    /// The tags of some lines, each with its mark, in the order they first stand.
    static func tags(in lines: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for line in lines where line.contains("#") {
            let chars = Array(line)
            var i = 0
            while i < chars.count {
                let starts = chars[i] == "#" && i + 1 < chars.count && chars[i + 1].isLetter
                    && (i == 0 || !(chars[i - 1].isLetter || chars[i - 1].isNumber || chars[i - 1] == "#"))
                guard starts else {
                    i += 1
                    continue
                }
                var j = i + 1
                while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j += 1 }
                let tag = String(chars[i..<j])
                if seen.insert(tag.lowercased()).inserted { out.append(tag) }
                i = j
            }
        }
        return out
    }

    private static func isWord(_ c: unichar) -> Bool {
        c == 95 || (Unicode.Scalar(c).map { CharacterSet.alphanumerics.contains($0) } ?? false)
    }

    /// True where a word or a tag starts. The word of a tag is part of the tag, not a start of its own.
    private static func starts(_ ns: NSString, _ i: Int) -> Bool {
        let c = ns.character(at: i)
        guard isWord(c) || c == 35 else { return false }
        if i == 0 { return true }
        let before = ns.character(at: i - 1)
        return !isWord(before) && before != 35
    }

    /// The names that go on from some text, the shortest first.
    private static func goingOn(from typed: String, names: [String]) -> [String] {
        let low = typed.lowercased()
        return names.filter {
            let name = $0.lowercased()
            return name.count > low.count && name.hasPrefix(low)
        }
        .sorted { $0.count != $1.count ? $0.count < $1.count : $0.lowercased() < $1.lowercased() }
    }

    /// Where the stretch to finish starts in what stands before the caret on its line, counted as
    /// NSString counts: the earliest start of a word from which the text goes on to be the
    /// beginning of a name, so "monthly re" finishes as "monthly rent". Nil when no name begins so.
    static func start(in before: String, names: [String]) -> Int? {
        let ns = before as NSString
        guard ns.length > 0, !names.isEmpty else { return nil }
        for i in 0..<ns.length where starts(ns, i) {
            if !goingOn(from: ns.substring(from: i), names: names).isEmpty { return i }
        }
        return nil
    }

    /// What the typed stretch can be finished as. The names that go on from all of it come first.
    /// Then the names that go on from a later word of it, each with the words before it kept, so
    /// "total re" offers "total rent" and also "rent" after a name "total".
    static func matches(_ typed: String, names: [String]) -> [String] {
        let ns = typed as NSString
        var out: [String] = []
        var seen = Set<String>()
        for i in 0..<ns.length where starts(ns, i) {
            let kept = ns.substring(to: i)
            for name in goingOn(from: ns.substring(from: i), names: names) {
                let whole = kept + name
                if seen.insert(whole.lowercased()).inserted { out.append(whole) }
            }
        }
        return out
    }
}
