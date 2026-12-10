import AppKit
import SwiftUI

// How to Use, in Settings > Calculator: a short sheet with the answers the calculator's own engine
// gives it, the clicks and keys of the window, and a button that puts the same sheet in it to try.

enum TallyHowTo {
    /// The example. No line holds a grouping or decimal mark, a second currency or a date that
    /// moves, so it reads the same on every Mac; the answers come out in the Mac's own format.
    static let lines = [
        "# Trip to Da Nang",
        "Flights: $1240",
        "nights = 4",
        "hotel nights x $180",
        "subtotal",
        "+ 8% tax",
        "beach run 5 km in miles",
        "June 20 + 3 weeks",
        "9:30am + 2h 45m",
    ]

    /// The sheet the button makes: the lines, and an empty one to write on.
    static var text: String { (lines + [""]).joined(separator: "\n") }

    struct Row {
        let text: String
        let kind: LineKind
        let tokens: [(NSRange, TokenKind)]
        let answer: String?
    }

    struct Action: Identifiable {
        let title: String
        let how: String
        /// The way in, as VoiceOver says it.
        let spoken: String
        var id: String { title }
    }

    /// The clicks and keys to know once the window is open.
    static let actions = [
        Action(title: "Use an answer in a line below", how: "Double-click it", spoken: "Double-click it"),
        Action(title: "Copy an answer", how: "Hold ⌥ and double-click it", spoken: "Hold Option and double-click it"),
        Action(title: "Show the average, count or median", how: "Click the total", spoken: "Click the total"),
        Action(title: "Add a subtotal", how: "⌘T", spoken: "Command T"),
        Action(title: "New sheet", how: "⌘N", spoken: "Command N"),
    ]

    /// The lines worked out as a sheet, and the total at its foot. The engine has no rates and no
    /// definition sheet, so nothing kept on this Mac can change an answer.
    static func read(locale: Locale = .current) -> (rows: [Row], total: String?) {
        var engine = TallyEngine(rates: [:], locale: locale)
        engine.dividersEndVariables = true
        let results = engine.evaluate(lines.map { LineInput(id: UUID(), text: $0, references: []) }, definitions: .none)
        let rows = zip(lines, results).map { Row(text: $0, kind: $1.kind, tokens: $1.tokens, answer: $1.answer) }
        return (rows, engine.summary(results, mode: .sum)?.answer)
    }

    /// Worked out once, the first time the pane shows it.
    @MainActor static let shown = read()

    /// Shows the example in Tally: the sheet made from it before while it still holds these lines,
    /// or a new one. A sheet that was changed is left as it is.
    @MainActor
    static func open() {
        let store = TallyStore.shared
        let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let made = store.ordered.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == wanted }) {
            store.choose(made.id)
        } else {
            store.add(text: text)
        }
        TallyWindow.shared.show(compact: false)
    }
}

/// The example sheet as Tally shows it: each line in the sheet's own shades, its answer beside it,
/// and the total at the foot.
struct TallyHowToSheet: View {
    private let read = TallyHowTo.shown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                FilmLabel("You write")
                Spacer(minLength: 16)
                FilmLabel("Calculator answers")
            }
            .padding(.bottom, 6)
            .accessibilityHidden(true)
            ForEach(Array(read.rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Self.line(row)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let answer = row.answer {
                        Text(answer)
                            .font(.system(size: 13, weight: row.kind == .subtotal ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(Film.ink)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .frame(minHeight: row.kind == .heading ? 28 : 24)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.kind == .heading ? TallyReading.heading(row.text) : row.text)
                .accessibilityValue(row.answer ?? "")
            }
            if let total = read.total {
                FilmRule()
                    .padding(.vertical, 8)
                HStack(alignment: .firstTextBaseline) {
                    FilmLabel(TallyReading.name(.sum))
                    Spacer(minLength: 16)
                    Text(total)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Film.ink)
                        .fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(TallyReading.name(.sum))
                .accessibilityValue(total)
            }
        }
        .padding(.vertical, 4)
    }

    /// A line in the shades of the sheet: figures, units and names in full white, other words a
    /// step back, operators and notes quieter still, a label in bold and a heading larger.
    static func line(_ row: TallyHowTo.Row, size: CGFloat = 13) -> Text {
        var out = AttributedString(row.text)
        out.font = row.kind == .heading ? Film.heading(15) : .system(size: size).monospacedDigit()
        out.foregroundColor = Film.ink
        for (range, kind) in row.tokens {
            guard range.length > 0, let span = Range(range, in: out) else { continue }
            switch kind {
            case .word, .tag: out[span].foregroundColor = Film.secondary
            case .op, .note: out[span].foregroundColor = Film.label
            case .label: out[span].font = .system(size: size, weight: .semibold).monospacedDigit()
            case .divider: out[span].foregroundColor = .clear
            case .heading, .number, .unit, .variable, .reference: break
            }
        }
        if row.kind == .heading {
            // The marks of a heading stand back, as in the sheet.
            let marks = row.text.prefix { $0 == "#" || $0 == " " }.count
            if marks > 0, let span = Range(NSRange(location: 0, length: marks), in: out) {
                out[span].foregroundColor = Film.label
            }
        }
        return Text(out)
    }
}

/// The clicks and keys of the window, one to a line.
struct TallyHowToActions: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FilmLabel("In the window")
                .padding(.bottom, 6)
            ForEach(TallyHowTo.actions) { action in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(action.title).foregroundStyle(Film.ink)
                    Spacer(minLength: 16)
                    Text(action.how).foregroundStyle(Film.secondary)
                }
                .font(.system(size: 13))
                .lineLimit(1)
                .frame(minHeight: 24)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(action.title + ", " + action.spoken)
            }
        }
        .padding(.vertical, 4)
    }
}
