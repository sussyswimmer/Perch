import Foundation

// Tally's calculator. A line is read into tokens; words that mean nothing to it are set aside as
// comments, and the longest run of what is left that makes sense is worked out. On a tie the later
// run wins, so "lunch was $55 + 25% tip" answers $68.75. It reads the characters itself and never
// runs typed text as code, the same promise the old Sum parser made.

/// What a calculator gives the Launcher and the sheets. TallyEngine is Perch's
/// own; a licensed engine could stand behind the same two calls later.
protocol CalcEngine {
    /// One line on its own: what the Launcher asks. Nil unless something was
    /// worked out, so an app name with a number in it ("iPhone 15") gets no answer row.
    func answer(for line: String) -> LineResult?
    /// A whole sheet, top to bottom, because later lines depend on earlier ones.
    func evaluate(_ lines: [LineInput], definitions: Definitions) -> [LineResult]
}

struct LineInput {
    let id: UUID
    let text: String
    let references: [UUID]
    /// Decimal places for this line's answer alone; nil leaves them to the engine.
    var decimals: Int? = nil
}

/// Global variables and units from the definition sheet, for every other sheet and the Launcher.
struct Definitions {
    static let none = Definitions()
    /// The names the definition sheet gives amounts, and the units it makes: "1 sprint = 2 weeks".
    var names = TallyNames()
}

enum LineKind { case calc, heading, divider, subtotal, comment, assignment, empty }

/// What a subtotal line adds up. A subtotal takes the lines above it back to the nearest subtotal,
/// heading or divider; a total takes them back to the nearest divider or total.
enum TallyAggregate { case subtotal, total }

/// How a stretch of a line is coloured.
enum TokenKind { case number, unit, op, variable, word, note, label, heading, divider, tag, reference }

enum TallyValue: Equatable {
    case number(Double)
    case quantity(Double, TallyUnit)
    case money(Double, currency: String)
    /// A share: 0.1 is 10%.
    case percent(Double)
    case multiplier(Double)
    case date(Date)
    case duration(TimeInterval)
}

struct LineResult {
    let id: UUID
    let kind: LineKind
    let value: TallyValue?
    /// The answer as shown; nil when nothing on the line works out.
    let answer: String?
    /// What Copy puts on the pasteboard.
    let copy: String?
    let tokens: [(NSRange, TokenKind)]
    /// The line needs an exchange rate Perch does not hold yet.
    var waitsForRates = false
    /// The answer came through an exchange rate.
    var usesRates = false
    /// Something was worked out (an operator, a conversion, a phrase), not only a number read back.
    var worked = false
    /// The amount behind the answer, for later lines of a sheet.
    var amount: TallyAmount? = nil
    /// What the line adds to the subtotals and the total of its sheet. A line that goes on from
    /// the one above ("+ 8% tax") adds only the change; subtotals and percentages add nothing.
    var counts: TallyAmount? = nil
    /// What each name on the line stands for, as shown, for a pointer resting on it. The ranges
    /// are in the line.
    var values: [(range: NSRange, text: String)] = []
    /// The answer came from a date or a time on the line.
    var dated = false
}

/// The names a sheet has given amounts, as words in lower case. Longer names are tried first, so
/// "monthly rent" wins over "rent".
struct TallyNames {
    private var byFirst: [String: [(words: [String], amount: TallyAmount, line: Int)]] = [:]

    /// Units made in the definition sheet, by name in lower case.
    private var units: [String: TallyUnit] = [:]

    var isEmpty: Bool { byFirst.isEmpty }
    var hasUnits: Bool { !units.isEmpty }

    /// Every name, its words joined by spaces, for completing a word as it is typed.
    var all: [String] { byFirst.values.flatMap { list in list.map { $0.words.joined(separator: " ") } } }
    var unitNames: [String] { Array(units.keys) }

    mutating func setUnit(_ name: String, _ unit: TallyUnit) { units[name.lowercased()] = unit }

    /// A unit made in the definition sheet, found by its name or its plural.
    func unit(_ word: String) -> TallyUnit? {
        guard !units.isEmpty else { return nil }
        let low = word.lowercased()
        if let found = units[low] { return found }
        if low.count > 2, low.hasSuffix("s"), let found = units[String(low.dropLast())] { return found }
        if low.count > 3, low.hasSuffix("es"), let found = units[String(low.dropLast(2))] { return found }
        return nil
    }

    /// The words of a name: "Monthly rent" and "monthly_rent" are both "monthly rent".
    static func words(_ name: String) -> [String] {
        name.lowercased().split(whereSeparator: { $0 == " " || $0 == "_" || $0 == "\t" }).map(String.init)
    }

    mutating func set(_ words: [String], _ amount: TallyAmount, line: Int = -1) {
        guard let first = words.first else { return }
        var list = byFirst[first] ?? []
        list.removeAll { $0.words == words }
        list.append((words, amount, line))
        list.sort { $0.words.count > $1.words.count }
        byFirst[first] = list
    }

    func value(_ words: [String]) -> TallyAmount? {
        guard let first = words.first else { return nil }
        return byFirst[first]?.first { $0.words == words }?.amount
    }

    /// Whether a name starts with this word, or ends with it: "monthly rent-tax" takes one from the other.
    func starts(_ word: String) -> Bool { byFirst[word] != nil }
    func ends(_ word: String) -> Bool { byFirst.values.contains { list in list.contains { $0.words.last == word } } }

    /// The longest name at the start of some words, how many of the words it takes, and the line
    /// that gave it its amount.
    func match(_ words: [String]) -> (count: Int, amount: TallyAmount, line: Int)? {
        guard let first = words.first, let list = byFirst[first] else { return nil }
        for entry in list where entry.words.count <= words.count && Array(words.prefix(entry.words.count)) == entry.words {
            return (entry.words.count, entry.amount, entry.line)
        }
        return nil
    }
}

/// An amount while it is worked out.
struct TallyAmount {
    enum Form { case plain, percent, multiplier }
    /// The value in base units. Money is in US dollars at the day's rate, or one to one while no
    /// rate is known, which is exact as long as only one currency is involved.
    var base: Double
    var dims: TallyDims = .none
    /// The unit the answer shows in; nil for a plain number.
    var unit: TallyUnit? = nil
    var form: Form = .plain
    var currencies: Set<String> = []
    /// A plain quotient such as 2/3, which "of" multiplies.
    var fraction = false
    /// An answer that is not a number: "1/2", "1 km = 1,000 m".
    var text: String? = nil
    /// A date or a time of day, held as seconds since 1970: "June 20", "9:30am".
    var moment: TallyMoment? = nil

    var isBare: Bool { unit == nil && dims.isNone && form == .plain && moment == nil }
}

struct TallyEngine: CalcEngine {
    /// Units of each currency per US dollar, as CurrencyRates keeps them.
    var rates: [String: Double]
    var locale: Locale { didSet { format = TallyFormat(locale: locale, notation: notation) } }
    /// Large numbers as 1.2M.
    var notation: Bool { didSet { format.notation = notation } }
    /// Kept, not made for each answer: reading the locale's separators is not free.
    private(set) var format: TallyFormat
    /// A divider line forgets the names given above it.
    var dividersEndVariables = true
    /// Names and units from the definition sheet, known on every line.
    var definitions = Definitions.none

    init(rates: [String: Double] = [:], locale: Locale = .current, notation: Bool = true) {
        self.rates = rates
        self.locale = locale
        self.notation = notation
        format = TallyFormat(locale: locale, notation: notation)
    }

    /// Rates that stand in for the ones Perch holds. The pictures of the made-up sheets use them, so
    /// they come out the same on any day and ask the rates service for nothing.
    @MainActor static var fixedRates: [String: Double]?

    /// The engine with the rates Perch holds now, and the definition sheet's names while Tally is on.
    @MainActor static var shared: TallyEngine {
        var engine = TallyEngine(rates: fixedRates ?? CurrencyRates.shared.rates)
        if TallyWindow.enabled { engine.definitions = TallyStore.shared.definitions(for: nil) }
        return engine
    }

    func answer(for line: String) -> LineResult? {
        // A line with a date in it is left to the Launcher's own dates, which say more about a day.
        guard let result = single(line), !result.dated else { return nil }
        return result
    }

    /// A sum with a date or a time in it ("June 20 + 3 weeks"), for the Launcher once its own
    /// dates have nothing to say.
    func dateAnswer(for line: String) -> LineResult? {
        guard let result = single(line), result.dated, result.answer != nil else { return nil }
        return result
    }

    private func single(_ line: String) -> LineResult? {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.count < 120 else { return nil }
        let reading = reading(text, id: UUID(), names: definitions.names, before: nil)
        let result = reading.result
        // "windows 10 x32", "2x iphone 15": more likely a search than a sum.
        guard !reading.loose, result.kind == .calc, result.worked || result.waitsForRates else { return nil }
        return result
    }

    /// The lines top to bottom. Each line can use the names given above it, a line that starts with
    /// an operator goes on from the answer above it, and subtotal and total lines add up the lines
    /// above them.
    func evaluate(_ lines: [LineInput], definitions: Definitions) -> [LineResult] {
        let base = definitions.names
        var pass = run(lines, inputs: [], base: base)
        // A name used further down is an input, not an entry: "rate = $50" above "rate x 8 hours" is
        // not added up beside the $400.
        let inputs = pass.used.filter { pass.out[$0].counts != nil }
        guard !inputs.isEmpty else { return pass.out }
        for index in inputs { pass.out[index].counts = nil }
        // The sums that took an input in are added up again. The sheet is worked out again only when
        // such a sum hands its amount on, to a name or to a line that goes on from it.
        for aggregate in pass.aggregates {
            let found = sum(of: pass.out[aggregate.from..<aggregate.index].compactMap(\.counts))
            let old = pass.out[aggregate.index].amount
            if let found, let old, found.dims == old.dims, abs(found.base - old.base) <= abs(old.base) * 1e-12 { continue }
            if found == nil, old == nil { continue }
            if aggregate.hands || pass.continued.contains(aggregate.index + 1) || pass.referenced.contains(aggregate.index) {
                return run(lines, inputs: inputs, base: base).out
            }
            if let found {
                finish(&pass.out[aggregate.index], found, worked: true, places: lines[aggregate.index].decimals)
            } else {
                let was = pass.out[aggregate.index]
                pass.out[aggregate.index] = LineResult(id: was.id, kind: was.kind, value: nil, answer: nil, copy: nil, tokens: was.tokens)
            }
        }
        return pass.out
    }

    /// The units a definition sheet makes: "1 sprint = 2 weeks", "a dozen = 12".
    func unitDefinitions(from lines: [LineInput]) -> Definitions {
        var found = Definitions()
        for line in lines {
            guard let equals = line.text.firstIndex(of: "=") else { continue }
            let left = line.text[..<equals].lowercased().split(separator: " ").map(String.init)
            guard left.count == 2, ["1", "one", "a", "an"].contains(left[0]), left[1].count >= 2, left[1].allSatisfy(\.isLetter) else { continue }
            let right = String(line.text[line.text.index(after: equals)...])
            guard let amount = reading(right, id: line.id, names: found.names, before: nil).result.amount,
                  amount.form == .plain, amount.moment == nil, amount.text == nil, amount.base.isFinite, amount.base > 0 else { continue }
            let name = left[1]
            found.names.setUnit(name, TallyUnit(symbol: name, plural: name.hasSuffix("s") ? name : name + "s", name: name, dims: amount.dims, scale: amount.base))
        }
        return found
    }

    /// The names and units a definition sheet gives every other sheet: "rate = $50", "1 sprint = 2 weeks".
    func definitions(from lines: [LineInput]) -> Definitions {
        var found = unitDefinitions(from: lines)
        var engine = self
        engine.definitions = found
        let results = engine.evaluate(lines, definitions: found)
        for (line, result) in zip(lines, results) where result.kind == .assignment {
            guard let amount = result.amount else { continue }
            let lexer = TallyLexer(text: line.text, locale: locale, names: TallyNames(), refs: [])
            _ = lexer.read()
            if let assignment = lexer.assignment { found.names.set(assignment.words, amount) }
        }
        return found
    }

    /// One pass down the sheet. Lines in inputs give their names an amount but add nothing. A line
    /// a reference points at is used like a name: an input, not an entry.
    private func run(_ lines: [LineInput], inputs: Set<Int>, base: TallyNames)
        -> (out: [LineResult], used: Set<Int>, aggregates: [(index: Int, from: Int, hands: Bool)], continued: Set<Int>, referenced: Set<Int>) {
        var names = base
        // What each tag's lines add up to so far: "#food".
        var tagged: [String: [TallyAmount]] = [:]
        var out: [LineResult] = []
        out.reserveCapacity(lines.count)
        var used = Set<Int>()
        // Each subtotal and total, where its lines start, and whether it gives a name its amount.
        var aggregates: [(index: Int, from: Int, hands: Bool)] = []
        var continued = Set<Int>()
        // Where the lines a subtotal adds up start, and where those of a total start.
        var block = 0
        var section = 0
        // The lines worked out so far, by id: a reference can point only at a line above it.
        var above: [UUID: Int] = [:]
        var referenced = Set<Int>()
        for line in lines {
            let index = out.count
            let previous = out.last.flatMap { $0.kind == .calc || $0.kind == .assignment || $0.kind == .subtotal ? $0.amount : nil }
            let targets = line.references.map { above[$0] }
            let refs: [TallyAmount?] = targets.map { $0.flatMap { out[$0].amount } }
            var reading = self.reading(line.text, id: line.id, names: names, before: previous, refs: refs)
            // "time in Tokyo", "3pm London in Tokyo": the clock of another place, as the Launcher shows it.
            if let clock = zoneClock(line.text, reading.result) { reading.result = clock }
            above[line.id] = index
            used.formUnion(reading.uses)
            if !reading.refs.isEmpty, reading.result.amount != nil {
                let found = reading.refs.compactMap { $0 < targets.count ? targets[$0] : nil }
                used.formUnion(found)
                referenced.formUnion(found)
            }
            if reading.from != nil { continued.insert(index) }
            switch reading.result.kind {
            case .heading:
                block = index + 1
            case .divider:
                block = index + 1
                section = index + 1
                if dividersEndVariables { names = base }
            case .subtotal:
                // "total of #food": the lines above with that tag, wherever they stand.
                if let tagSum = reading.tagSum {
                    if let found = aggregate(tagged[tagSum.tag] ?? [], mode: tagSum.mode) { finish(&reading.result, found, worked: true) }
                    break
                }
                let whole = reading.aggregate == .total
                aggregates.append((index, whole ? section : block, reading.assignment != nil))
                if let found = sum(of: out[(whole ? section : block)..<index].compactMap(\.counts)) {
                    finish(&reading.result, found, worked: true)
                }
                block = index + 1
                if whole { section = index + 1 }
            default:
                break
            }
            if var amount = reading.result.amount {
                // A line that goes on from the one above adds its change, or nothing when the two are not of one kind.
                var counts: TallyAmount? = amount
                if let from = reading.from {
                    counts = amount.dims == from.dims && (amount.unit == nil) == (from.unit == nil) ? add(amount, from, subtract: true) : nil
                }
                if let assignment = reading.assignment {
                    if let op = assignment.op {
                        // "items += 2": the line shows what the name holds now and adds only the change.
                        let change = op == .minus ? negate(amount) : amount
                        if let old = names.value(assignment.words), let now = add(old, change, subtract: false) {
                            amount = now
                        } else {
                            amount = change
                        }
                        counts = change
                        finish(&reading.result, amount, worked: true)
                    }
                    names.set(assignment.words, amount, line: index)
                }
                let countable = counts.map { $0.form == .plain && $0.text == nil && $0.moment == nil && $0.base.isFinite } ?? false
                if countable, let counts, !reading.tags.isEmpty, reading.result.kind != .subtotal {
                    for tag in reading.tags { tagged[tag, default: []].append(counts) }
                }
                if reading.result.kind != .subtotal, !inputs.contains(index), countable {
                    reading.result.counts = counts
                }
            }
            // Decimal places chosen for this line alone.
            if let places = line.decimals, let amount = reading.result.amount, reading.result.answer != nil {
                let counts = reading.result.counts
                finish(&reading.result, amount, worked: reading.result.worked, places: places)
                reading.result.counts = counts
            }
            out.append(reading.result)
        }
        return (out, used, aggregates, continued, referenced)
    }

    /// The amounts of the kind most of them share; on a tie, the kind of the latest. A plain number
    /// among amounts with units is a count ("nights = 4"), not one of them, and is left out.
    func dominant(_ all: [TallyAmount]) -> [TallyAmount] {
        let parts = all.contains(where: { !$0.isBare }) ? all.filter { !$0.isBare } : all
        guard let first = parts.first, parts.contains(where: { $0.dims != first.dims }) else { return parts }
        var groups: [TallyDims: [TallyAmount]] = [:]
        var latest: [TallyDims: Int] = [:]
        for (index, part) in parts.enumerated() {
            groups[part.dims, default: []].append(part)
            latest[part.dims] = index
        }
        let kind = groups.keys.max { (groups[$0]?.count ?? 0, latest[$0] ?? 0) < (groups[$1]?.count ?? 0, latest[$1] ?? 0) }
        return kind.flatMap { groups[$0] } ?? parts
    }

    /// Amounts added up, of the kind most of them share.
    func sum(of all: [TallyAmount]) -> TallyAmount? {
        let parts = dominant(all)
        guard ratesKnown(for: parts), var total = parts.first else { return nil }
        for part in parts.dropFirst() {
            guard let next = add(total, part, subtract: false) else { return nil }
            total = next
        }
        return total
    }

    /// Money in more than one currency adds up only once every rate is known. Without a rate a euro
    /// would count as a dollar, and the figure would be wrong where it should be missing.
    func ratesKnown(for parts: [TallyAmount]) -> Bool {
        let codes = moneyCodes(parts)
        return codes.count < 2 || codes.allSatisfy { rate($0) != nil }
    }

    /// The currencies among amounts of money. The ratio of two prices is a plain number that still
    /// carries their code, and it needs no rate.
    func moneyCodes(_ parts: [TallyAmount]) -> Set<String> {
        var codes = Set<String>()
        for part in parts where part.dims.powers["money"] != nil { codes.formUnion(part.currencies) }
        return codes
    }

    /// The figure at the foot of a sheet: the lines that count, of the kind most of them share
    /// (money, say, when a length or two is among them). Count counts every line that counts.
    func summary(_ results: [LineResult], mode: TallyTotalMode) -> (answer: String, copy: String)? {
        guard let found = aggregate(results.compactMap(\.counts), mode: mode), let shown = present(found) else { return nil }
        return (shown.answer, shown.copy)
    }

    /// Some amounts added up, or their average, count or median, of the kind most of them share.
    func aggregate(_ parts: [TallyAmount], mode: TallyTotalMode) -> TallyAmount? {
        guard !parts.isEmpty else { return nil }
        if mode == .count { return TallyAmount(base: Double(parts.count)) }
        let chosen = dominant(parts)
        guard !chosen.isEmpty, ratesKnown(for: chosen) else { return nil }
        switch mode {
        case .sum:
            return sum(of: chosen)
        case .average:
            return sum(of: chosen).map { scaled($0, by: 1 / Double(chosen.count)) }
        case .median:
            let sorted = chosen.sorted { $0.base < $1.base }
            let middle = sorted.count / 2
            return sorted.count % 2 == 1 ? sorted[middle] : add(sorted[middle - 1], sorted[middle], subtract: false).map { scaled($0, by: 0.5) }
        case .count:
            return nil
        }
    }

    // MARK: A line

    /// A line as read, with what the sheet does with it.
    private struct Reading {
        var result: LineResult
        var assignment: TallyLexer.Assignment?
        var aggregate: TallyAggregate?
        /// The answer of the line above, when this line goes on from it.
        var from: TallyAmount?
        /// The lines whose names this line uses.
        var uses: [Int] = []
        /// Which of the line's references were read as part of its sum, by order; a reference in
        /// a comment or a label is not.
        var refs: [Int] = []
        /// The tags on the line, in lower case without the #.
        var tags: [String] = []
        /// "total of #food": what to work out over the lines with a tag.
        var tagSum: (mode: TallyTotalMode, tag: String)?
        /// A count written on its x, of no amount of money: "2x iphone 15", "2x 32gb ram".
        var loose = false
    }

    private func read(_ text: String, id: UUID) -> LineResult {
        reading(text, id: id, names: definitions.names, before: nil).result
    }

    private func reading(_ text: String, id: UUID, names: TallyNames, before: TallyAmount?, refs: [TallyAmount?] = []) -> Reading {
        let lexer = TallyLexer(text: text, locale: locale, names: names, refs: refs)
        let lexed = lexer.read()
        var reading = Reading(result: LineResult(id: id, kind: lexed.kind, value: nil, answer: nil, copy: nil, tokens: lexed.colours),
                              assignment: lexer.assignment, aggregate: lexer.aggregate, uses: lexer.uses, refs: lexer.consumed)
        reading.tags = lexer.tags
        reading.tagSum = lexer.tagSum
        if !lexer.named.isEmpty {
            reading.result.values = lexer.named.compactMap { name in present(name.amount).map { (name.range, $0.answer) } }
        }
        // A reference to a line that is gone, or not above, leaves the whole line without an answer.
        guard lexed.kind == .calc || lexed.kind == .assignment, !lexer.brokenReference else { return reading }
        var tokens = lexed.tokens
        var joined = false
        if let before, lexed.kind == .calc, tokens.count > 1, continues(text, tokens[0]) {
            tokens.insert(TallyToken(kind: .value(before), text: ""), at: 0)
            joined = true
        }
        guard let (amount, worked, start, dated, counted, converted) = best(tokens) else { return reading }
        reading.loose = (counted || lexer.counted) && (amount.isBare || (amount.dims != .money && lexer.remarked && !converted))
        if joined, start == 0 { reading.from = before }
        if amount.currencies.count > 1, amount.currencies.contains(where: { rate($0) == nil }) {
            reading.result.waitsForRates = true
            reading.result.usesRates = true
            reading.result.worked = worked
            return reading
        }
        finish(&reading.result, amount, worked: worked)
        reading.result.dated = dated
        return reading
    }

    /// Whether a line goes on from the answer above it: it starts with an operator and then a number
    /// or a sign ("+ 8% tax", "- $4", "x 3"). A list ("- eggs") and a negative number ("-5 °C") stand
    /// on their own.
    private func continues(_ text: String, _ first: TallyToken) -> Bool {
        guard case .op(let op) = first.kind, op != .open, op != .close else { return false }
        let start = text.drop(while: \.isWhitespace)
        guard !first.text.isEmpty, start.hasPrefix(first.text) else { return false }
        let rest = start.dropFirst(first.text.count)
        guard let next = rest.first(where: { !$0.isWhitespace }), !next.isLetter || first.text.first?.isLetter == true else { return false }
        if op == .minus { return rest.first?.isWhitespace == true }
        return true
    }

    /// An amount as text that reads back as the same amount, without large-number notation: what a
    /// reference becomes when it is unlinked.
    func literal(_ a: TallyAmount) -> String? {
        var plain = self
        plain.notation = false
        return plain.present(a)?.answer
    }

    /// Gives a result the answer of an amount.
    private func finish(_ result: inout LineResult, _ amount: TallyAmount, worked: Bool, places: Int? = nil) {
        let shown = present(amount, places: places)
        var out = LineResult(id: result.id, kind: result.kind, value: shown?.value, answer: shown?.answer, copy: shown?.copy, tokens: result.tokens,
                             usesRates: amount.currencies.count > 1, worked: worked, amount: amount)
        out.values = result.values
        out.dated = result.dated
        result = out
    }

    private typealias Found = (amount: TallyAmount, worked: Bool, start: Int, dated: Bool, counted: Bool, converted: Bool)

    /// The longest run of tokens that works out, and where it starts; on a tie, the later one. When a
    /// price rules out all of them, the price itself is better than nothing: "3/$10 deal", "w/ tax $50".
    private func best(_ all: [TallyToken]) -> Found? { best(all, strict: true) ?? best(all, strict: false) }

    private func best(_ all: [TallyToken], strict: Bool) -> Found? {
        let tokens = Array(all.suffix(48))
        let skipped = all.count - tokens.count
        let count = tokens.count
        guard count > 0 else { return nil }
        let priced = strict && tokens.indices.contains { index in
            guard tokens[index].isPrice else { return false }
            // A rate leaves the hours beside it an answer: "8 h + 7 h at $20/h".
            let next = tokens[index].lead ? index + 2 : index + 1
            let first = tokens[index].lead ? index : index - 1
            if first > 0, case .op = tokens[first - 1].kind { return true }
            if next + 1 < count, case .op(.divide) = tokens[next].kind, tokens[next + 1].isUnit { return false }
            if tokens[index].lead, index + 1 < count, case .number = tokens[index + 1].kind { return true }
            if index > 0, case .number = tokens[index - 1].kind { return true }
            return false
        }
        for length in stride(from: count, through: 1, by: -1) {
            for start in stride(from: count - length, through: 0, by: -1) {
                let run = Array(tokens[start..<start + length])
                guard run.contains(where: \.isNumber) || run.contains(where: \.isUnit) else { continue }
                // A run cannot start with an operator that needs a left side, or end with one that needs a right side.
                if let first = run.first, first.needsLeft { continue }
                if let last = run.last, last.needsRight { continue }
                // A run never splits a sum: "1 / 0" has no answer, not "0".
                if start > 0, case .op(let op) = tokens[start - 1].kind, op != .close, strict || !(run[0].lead && run[0].isPrice) { continue }
                if start + length < count, case .op(let op) = tokens[start + length].kind, op != .open { continue }
                // Nor the sign from its number: in "3x iPhone 15 $999" the $ is not the 15's.
                if start + length < count, let last = run.last, last.lead, last.isUnit, last.text.last?.isLetter == false,
                   case .number = tokens[start + length].kind { continue }
                var parser = TallyParser(tokens: run, engine: self)
                if let found = parser.whole() {
                    // Where there is a price, a size is no answer, however long: "2x 500g pasta $3", "8 x 10 rug $200".
                    // Nor a number from the sign before it: "$45 in SF" is no 45 inches. "$60/200 as %" is a share, and in
                    // "corn 4/$1 + $3" the sign has no reading of its own. "$20 USD to EUR" says its currency twice.
                    let signed = start > 0 && tokens[start - 1].lead && tokens[start - 1].isPrice && tokens[start - 1].text.last?.isLetter == false && tokens[start].isNumber
                        && !(run.count > 1 && run[1].isPrice)
                    if strict, signed, found.form == .plain {
                        guard start > 1, case .op(let op) = tokens[start - 2].kind, op != .close, op != .open else { continue }
                    }
                    if priced, !(signed && found.form != .plain), found.dims != .money, !run.contains(where: \.isPrice), !run.contains(where: \.isValue) { continue }
                    let dated = found.moment != nil || run.contains { token in
                        if case .value(let amount) = token.kind { return amount.moment != nil }
                        return false
                    }
                    return (found, parser.worked, start + skipped, dated, parser.counted, parser.converted)
                }
            }
        }
        return nil
    }

    private func present(_ a: TallyAmount, places: Int? = nil) -> (value: TallyValue?, answer: String, copy: String)? {
        var f = format
        f.places = places
        guard a.base.isFinite else { return nil }
        if let text = a.text { return (.number(a.base), text, text) }
        if let moment = a.moment {
            let text = TallyCalendar.show(a.base, moment, locale: locale)
            return (.date(Date(timeIntervalSince1970: a.base)), text, text)
        }
        switch a.form {
        case .percent: return (.percent(a.base), f.percent(a.base), f.percent(a.base))
        case .multiplier: return (.multiplier(a.base), f.multiplier(a.base), f.multiplier(a.base))
        case .plain: break
        }
        guard let unit = a.unit else { return (.number(a.base), f.plain(a.base), f.number(a.base)) }
        let value = self.value(of: a, in: unit)
        guard value.isFinite else { return nil }
        if let code = unit.currency {
            let places = TallyUnits.decimals(for: code)
            if unit.isMoney { return (.money(value, currency: code), f.money(value, code: code), f.number(value, places: places, fixed: true)) }
            // A rate of money: "$60/day".
            return (.quantity(value, unit), f.money(value, code: code) + unit.symbol, f.number(value, places: places, fixed: true))
        }
        return (.quantity(value, unit), f.quantity(value, unit: unit), unit.clock ? f.quantity(value, unit: unit) : f.number(value))
    }

    // MARK: Rates and units

    func rate(_ code: String) -> Double? { code == "USD" ? 1 : rates[code] }

    /// The base value of one of a unit. Money divides by the rate, or by one while it is unknown.
    func factor(_ unit: TallyUnit) -> Double {
        guard let code = unit.currency else { return unit.scale }
        return unit.scale / (rate(code) ?? 1)
    }

    func amount(_ value: Double, in unit: TallyUnit) -> TallyAmount {
        TallyAmount(base: value * factor(unit) + unit.offset, dims: unit.dims, unit: unit, currencies: unit.currency.map { [$0] } ?? [])
    }

    func value(of a: TallyAmount, in unit: TallyUnit) -> Double { (a.base - unit.offset) / factor(unit) }

    /// The number as the amount shows it, in its own unit.
    func shown(_ a: TallyAmount) -> Double { a.unit.map { value(of: a, in: $0) } ?? a.base }

    /// A unit typed into a sheet: "operations" in "3 operations/second".
    static func custom(_ word: String) -> TallyUnit {
        let low = word.lowercased()
        let single = low.count > 3 && low.hasSuffix("s") ? String(low.dropLast()) : low
        return TallyUnit(symbol: single, plural: single + "s", name: single + "s", dims: .custom(single), scale: 1)
    }

    // MARK: Arithmetic

    private func joined(_ a: TallyAmount, _ b: TallyAmount) -> Set<String> { a.currencies.union(b.currencies) }

    /// The amount times a plain factor, in the same unit.
    func scaled(_ a: TallyAmount, by k: Double) -> TallyAmount {
        if let unit = a.unit, unit.isTemperature { return amount(shown(a) * k, in: unit) }
        var out = a
        out.base *= k
        out.fraction = false
        out.text = nil
        return out
    }

    func negate(_ a: TallyAmount) -> TallyAmount { scaled(a, by: -1) }

    /// Plus and minus. A bare percentage is applied to the other side: 200 + 10% is 220.
    func add(_ a: TallyAmount, _ b: TallyAmount, subtract: Bool) -> TallyAmount? {
        if a.moment != nil || b.moment != nil { return addMoment(a, b, subtract: subtract) }
        let sign = subtract ? -1.0 : 1.0
        switch (a.form, b.form) {
        case (.percent, .percent), (.multiplier, .multiplier):
            var out = a
            out.base += sign * b.base
            return out
        case (.plain, .percent):
            return scaled(a, by: 1 + sign * b.base)
        case (.plain, .plain):
            break
        default:
            return nil
        }
        if a.isBare && b.isBare { return TallyAmount(base: a.base + sign * b.base) }
        // A plain number beside a unit takes that unit: 300 + 20 km is 320 km.
        if a.isBare, let unit = b.unit { return same(amount(a.base, in: unit), b, sign) }
        if b.isBare, let unit = a.unit { return same(a, amount(b.base, in: unit), sign) }
        if a.dims == b.dims { return same(a, b, sign) }
        // No shared base: the last unit wins.
        guard let unit = b.unit else { return nil }
        return amount(shown(a) + sign * shown(b), in: unit)
    }

    /// Two amounts of one kind. The larger unit wins: 1 km + 1,000 m is 2 km.
    private func same(_ a: TallyAmount, _ b: TallyAmount, _ sign: Double) -> TallyAmount? {
        guard let ua = a.unit, let ub = b.unit else { return nil }
        if ua.isTemperature {
            // Temperatures add as differences, in the first unit.
            return amount(shown(a) + sign * shown(b) * ub.scale / ua.scale, in: ua)
        }
        var out = a
        out.base = a.base + sign * b.base
        out.unit = factor(ub) > factor(ua) ? ub : ua
        out.currencies = joined(a, b)
        out.fraction = false
        return out
    }

    func combine(_ a: TallyAmount, _ b: TallyAmount, _ op: TallyOp) -> TallyAmount? {
        guard a.moment == nil, b.moment == nil else { return nil }
        switch op {
        case .times: return multiply(a, b)
        case .divide: return divide(a, b)
        case .mod:
            guard a.form == .plain, b.form == .plain else { return nil }
            if b.isBare {
                guard b.base != 0 else { return nil }
                guard let unit = a.unit else { return TallyAmount(base: fmod(a.base, b.base)) }
                return amount(fmod(shown(a), b.base), in: unit)
            }
            guard a.dims == b.dims, b.base != 0, a.unit?.isTemperature != true else { return nil }
            var out = a
            out.base = fmod(a.base, b.base)
            out.currencies = joined(a, b)
            return out
        default: return nil
        }
    }

    func multiply(_ a: TallyAmount, _ b: TallyAmount) -> TallyAmount? {
        guard a.moment == nil, b.moment == nil else { return nil }
        switch (a.form, b.form) {
        case (.percent, .percent): return TallyAmount(base: a.base * b.base, form: .percent)
        case (.percent, .plain), (.multiplier, .plain): return scaled(b, by: a.base)
        case (.plain, .percent), (.plain, .multiplier): return scaled(a, by: b.base)
        case (.plain, .plain): break
        default: return nil
        }
        if a.isBare { return scaled(b, by: a.base) }
        if b.isBare { return scaled(a, by: b.base) }
        guard let ua = a.unit, let ub = b.unit, !ua.isTemperature, !ub.isTemperature else { return nil }
        // Money times days (or nights, or anything not money) reads as a rate: $30 × 4 days is $120.
        if a.dims == .money, b.dims != .money { return scaled(a, by: shown(b)) }
        if b.dims == .money, a.dims != .money { return scaled(b, by: shown(a)) }
        let dims = a.dims * b.dims
        let base = a.base * b.base
        if dims.isNone { return TallyAmount(base: base, currencies: joined(a, b)) }
        guard let unit = unit(for: dims, scale: factor(ua) * factor(ub), from: ua, ub) else { return nil }
        return TallyAmount(base: base, dims: dims, unit: unit, currencies: joined(a, b))
    }

    func divide(_ a: TallyAmount, _ b: TallyAmount) -> TallyAmount? {
        guard a.moment == nil, b.moment == nil else { return nil }
        switch (a.form, b.form) {
        case (.plain, .percent), (.plain, .multiplier):
            guard b.base != 0 else { return nil }
            return scaled(a, by: 1 / b.base)
        case (.percent, .percent), (.multiplier, .multiplier):
            guard b.base != 0 else { return nil }
            return TallyAmount(base: a.base / b.base)
        case (.percent, .plain), (.multiplier, .plain):
            guard b.isBare, b.base != 0 else { return nil }
            var out = a
            out.base /= b.base
            return out
        case (.plain, .plain): break
        default: return nil
        }
        guard b.base != 0 else { return nil }
        if b.isBare {
            var out = scaled(a, by: 1 / b.base)
            out.fraction = a.isBare
            return out
        }
        guard a.unit?.isTemperature != true, let ub = b.unit, !ub.isTemperature else { return nil }
        let dims = a.dims / b.dims
        let base = a.base / b.base
        if dims.isNone { return TallyAmount(base: base, currencies: joined(a, b)) }
        let scale = (a.unit.map(factor) ?? 1) / factor(ub)
        if let unit = unit(for: dims, scale: scale, from: a.unit, ub) {
            return TallyAmount(base: base, dims: dims, unit: unit, currencies: joined(a, b))
        }
        // A rate with no name of its own: "$60/day", "operations/s".
        guard let ua = a.unit else { return nil }
        let top = ua.currency != nil ? "" : (ua.plural ?? ua.symbol)
        let rate = TallyUnit(symbol: top + "/" + ub.symbol, name: ua.name + " per " + ub.name, dims: dims, scale: ua.scale / ub.scale, currency: ua.currency)
        return TallyAmount(base: base, dims: dims, unit: rate, currencies: joined(a, b))
    }

    /// The unit for a product or quotient: money in the currency it came in, a made-up unit by its
    /// name, or a unit from the table. Nil when Tally has no name for it.
    private func unit(for dims: TallyDims, scale: Double, from a: TallyUnit?, _ b: TallyUnit?) -> TallyUnit? {
        if dims == .money { return TallyUnits.money(a?.currency ?? b?.currency ?? "USD") }
        if let name = dims.customName { return TallyEngine.custom(name) }
        return TallyUnits.shown(for: dims, scale: scale)
    }

    func raise(_ a: TallyAmount, _ b: TallyAmount) -> TallyAmount? {
        guard b.isBare, a.form != .multiplier, a.moment == nil else { return nil }
        if a.form == .percent { return TallyAmount(base: pow(a.base, b.base), form: .percent) }
        guard let unit = a.unit else { return TallyAmount(base: pow(a.base, b.base)) }
        guard b.base == b.base.rounded(), abs(b.base) <= 4, !unit.isTemperature, !unit.isMoney else { return nil }
        let power = Int(b.base)
        let dims = a.dims.raised(to: power)
        guard let shown = TallyUnits.shown(for: dims, scale: pow(factor(unit), b.base)) else { return nil }
        return TallyAmount(base: pow(a.base, b.base), dims: dims, unit: shown)
    }

    /// "10% of 200", "10% on 200", "10% off 200", "2/3 of 600".
    func share(_ a: TallyAmount, _ word: String, _ b: TallyAmount) -> TallyAmount? {
        guard b.form == .plain, b.moment == nil else { return nil }
        if a.form == .percent {
            switch word {
            case "of": return scaled(b, by: a.base)
            case "on": return scaled(b, by: 1 + a.base)
            case "off": return scaled(b, by: 1 - a.base)
            default: return nil
            }
        }
        guard word == "of", a.fraction else { return nil }
        return scaled(b, by: a.base)
    }

    /// One amount over another of the same kind, or a plain number over an amount.
    func ratio(_ a: TallyAmount, _ b: TallyAmount) -> Double? {
        guard a.form == .plain, b.form == .plain else { return nil }
        let r: Double
        if a.dims == b.dims, !a.dims.isNone || (a.isBare && b.isBare) {
            r = a.base / b.base
        } else if a.isBare, b.unit != nil {
            r = a.base / shown(b)
        } else if b.isBare, a.unit != nil {
            r = shown(a) / b.base
        } else {
            return nil
        }
        return r.isFinite ? r : nil
    }

    // MARK: Conversions

    func convert(_ a: TallyAmount, to unit: TallyUnit) -> TallyAmount? {
        guard a.form == .plain else { return nil }
        if a.isBare { return amount(a.base, in: unit) }
        if a.dims == unit.dims {
            var out = a
            out.unit = unit
            if let code = unit.currency { out.currencies.insert(code) }
            return out
        }
        // The sky turns 15° an hour, so 90° is 6 hours.
        if a.dims == .angle, unit.dims == .time {
            var clock = unit
            clock.clock = unit.symbol == "h"
            return TallyAmount(base: a.base * 180 / .pi / 15 * 3600, dims: .time, unit: clock)
        }
        if a.dims == .time, unit.dims == .angle {
            return TallyAmount(base: a.base / 3600 * 15 * .pi / 180, dims: .angle, unit: unit)
        }
        return nil
    }

    /// "5 km cast miles": the same number, another unit.
    func cast(_ a: TallyAmount, to unit: TallyUnit) -> TallyAmount? {
        guard a.form == .plain else { return nil }
        return amount(shown(a), in: unit)
    }

    /// "1 cm in px at 326 ppi": a length times a density, or pixels over one.
    func atDensity(_ a: TallyAmount, _ density: TallyAmount, to unit: TallyUnit) -> TallyAmount? {
        for found in [multiply(a, density), divide(a, density)] {
            if let found, found.dims == unit.dims { return convert(found, to: unit) }
        }
        return nil
    }

    func asPercent(_ a: TallyAmount) -> TallyAmount? {
        if a.form == .percent { return a }
        guard a.isBare else { return nil }
        return TallyAmount(base: a.base, form: .percent)
    }

    func asMultiplier(_ a: TallyAmount) -> TallyAmount? {
        if a.form == .multiplier { return a }
        guard a.isBare else { return nil }
        return TallyAmount(base: a.base, form: .multiplier)
    }

    /// "as dec", "as number": the number alone. A percentage gives its share: 20% is 0.2.
    func asNumber(_ a: TallyAmount) -> TallyAmount {
        TallyAmount(base: a.form == .plain ? shown(a) : a.base)
    }

    func asFraction(_ a: TallyAmount) -> TallyAmount? {
        let number = asNumber(a).base
        guard let text = format.fraction(number) else { return nil }
        return TallyAmount(base: number, text: text)
    }

    /// "km m": how many of the second unit one of the first is.
    func pair(_ a: TallyUnit, _ b: TallyUnit) -> TallyAmount? {
        guard a.dims == b.dims, a != b else { return nil }
        let one = amount(1, in: a)
        let f = format
        let left = a.currency.map { f.money(1, code: $0) } ?? "1 " + a.label(for: 1)
        let v = value(of: one, in: b)
        let right = b.currency.map { f.money(v, code: $0) } ?? f.quantity(v, unit: b)
        var out = one
        out.currencies.formUnion(b.currency.map { [$0] } ?? [])
        out.text = left + " = " + right
        return out
    }
}

// MARK: Tokens

enum TallyOp: Equatable { case plus, minus, times, divide, power, mod, open, close }

/// A token of a line, once the words Tally cannot use have been set aside.
struct TallyToken {
    enum Kind {
        case number(Double)
        /// A percentage, as a share: 10% is 0.1.
        case percent(Double)
        /// A multiplier written on a number: 10x.
        case times(Double)
        case unit(TallyUnit)
        /// A word used as a unit before "/": "operations" in "3 operations/second".
        case custom(String)
        case op(TallyOp)
        /// A word the parser reads, in lower case: in, to, as, of, on, off, is, what, if, at...
        case word(String)
        /// A % or "percent" on its own: "as a %".
        case percentSign
        /// Something Tally does not work out yet (a clock time, "="). A run stops at it.
        case other
        /// An amount worked out already: a name the sheet gave it, or the answer above.
        case value(TallyAmount)
    }

    let kind: Kind
    /// As typed: tells "x" from "×".
    let text: String
    /// Money that may stand before its number: "$", "USD". Currency words ("dollars") come after.
    var lead = false

    var isNumber: Bool {
        switch kind {
        case .number, .percent, .times, .value: return true
        default: return false
        }
    }

    var isUnit: Bool {
        if case .unit = kind { return true }
        return false
    }
    /// The amount of a name or of a line.
    var isValue: Bool {
        if case .value = kind { return true }
        return false
    }

    /// The "$" of "$3", the "dollars" of "3 dollars".
    var isPrice: Bool {
        if case .unit(let unit) = kind { return unit.isMoney }
        return false
    }

    var needsLeft: Bool {
        guard case .op(let op) = kind else { return false }
        return op == .times || op == .divide || op == .power || op == .mod || op == .close
    }

    var needsRight: Bool {
        guard case .op(let op) = kind else { return false }
        if op == .times, text.lowercased() == "x" { return false }
        return op != .close
    }
}

// MARK: Phrases

/// The phrases of percentages and proportions, tried before plain arithmetic: "50 as a % of $300",
/// "20 is 10% of what", "50 to 75 is what %", "if 20 is 30%, what is 60%".
enum TallyPhrases {
    enum Part {
        /// Any expression.
        case any
        /// An expression that is a percentage.
        case share
        case word(String)
        case sign
        case x
        case divide
        /// Any unit, which the rule gets as one of it: the "days" of "days between".
        case unit

        var isSlot: Bool {
            switch self {
            case .any, .share: return true
            default: return false
            }
        }
    }

    struct Rule {
        let parts: [Part]
        let words: Set<String>
        let make: ([TallyAmount], TallyEngine) -> TallyAmount?

        init(_ parts: [Part], _ make: @escaping ([TallyAmount], TallyEngine) -> TallyAmount?) {
            self.parts = parts
            self.make = make
            words = Set(parts.compactMap { if case .word(let w) = $0 { return w }; return nil })
        }
    }

    private static func percent(_ value: Double?) -> TallyAmount? { value.map { TallyAmount(base: $0, form: .percent) } }
    private static func times(_ value: Double?) -> TallyAmount? { value.map { TallyAmount(base: $0, form: .multiplier) } }

    private static func divided(_ a: TallyAmount, by d: Double, _ e: TallyEngine) -> TallyAmount? {
        d == 0 ? nil : e.scaled(a, by: 1 / d)
    }

    static let rules: [Rule] = [
        // "6 is to 60 as 8 is to what"
        Rule([.any, .word("is"), .word("to"), .any, .word("as"), .any, .word("is"), .word("to"), .word("what")]) { s, e in
            e.ratio(s[1], s[0]).map { e.scaled(s[2], by: $0) }
        },
        Rule([.word("if"), .any, .word("is"), .share, .word("what"), .word("is"), .share]) { s, e in
            s[1].base == 0 ? nil : e.scaled(s[0], by: s[2].base / s[1].base)
        },
        Rule([.any, .word("as"), .sign, .word("of"), .any]) { s, e in percent(e.ratio(s[0], s[1])) },
        Rule([.any, .word("as"), .sign, .word("on"), .any]) { s, e in percent(e.ratio(s[0], s[1]).map { $0 - 1 }) },
        Rule([.any, .word("as"), .sign, .word("off"), .any]) { s, e in percent(e.ratio(s[0], s[1]).map { 1 - $0 }) },
        Rule([.any, .word("as"), .x, .word("of"), .any]) { s, e in times(e.ratio(s[0], s[1])) },
        Rule([.any, .word("is"), .share, .word("of"), .word("what")]) { s, e in divided(s[0], by: s[1].base, e) },
        Rule([.any, .word("is"), .share, .word("off"), .word("what")]) { s, e in divided(s[0], by: 1 - s[1].base, e) },
        Rule([.any, .word("is"), .share, .word("on"), .word("what")]) { s, e in divided(s[0], by: 1 + s[1].base, e) },
        Rule([.share, .word("of"), .word("what"), .word("is"), .any]) { s, e in divided(s[1], by: s[0].base, e) },
        Rule([.share, .word("on"), .word("what"), .word("is"), .any]) { s, e in divided(s[1], by: 1 + s[0].base, e) },
        Rule([.share, .word("off"), .word("what"), .word("is"), .any]) { s, e in divided(s[1], by: 1 - s[0].base, e) },
        Rule([.any, .word("is"), .word("what"), .sign, .word("of"), .any]) { s, e in percent(e.ratio(s[0], s[1])) },
        Rule([.any, .word("is"), .word("what"), .sign, .word("off"), .any]) { s, e in percent(e.ratio(s[0], s[1]).map { 1 - $0 }) },
        Rule([.any, .word("is"), .word("what"), .sign, .word("on"), .any]) { s, e in percent(e.ratio(s[0], s[1]).map { $0 - 1 }) },
        Rule([.any, .word("to"), .any, .word("is"), .word("what"), .sign]) { s, e in percent(e.ratio(s[1], s[0]).map { $0 - 1 }) },
        Rule([.any, .word("to"), .any, .word("as"), .sign]) { s, e in percent(e.ratio(s[1], s[0]).map { $0 - 1 }) },
        Rule([.any, .word("to"), .any, .word("is"), .word("what"), .x]) { s, e in times(e.ratio(s[1], s[0])) },
        Rule([.any, .word("to"), .any, .word("as"), .x]) { s, e in times(e.ratio(s[1], s[0])) },
        Rule([.word("remainder"), .word("of"), .any, .divide, .any]) { s, e in e.combine(s[0], s[1], .mod) },
    ] + functions + calendar

    /// "larger of 100 and 200", "half of 175", "gcd of 20 and 30", "25 combination 3".
    private static let functions: [Rule] = {
        var out: [Rule] = []
        for word in ["larger", "largest", "bigger", "biggest", "greater", "max", "maximum"] {
            out.append(Rule([.word(word), .word("of"), .any, .word("and"), .any]) { s, e in e.pick(s[0], s[1], larger: true) })
        }
        for word in ["smaller", "smallest", "lesser", "minimum"] {
            out.append(Rule([.word(word), .word("of"), .any, .word("and"), .any]) { s, e in e.pick(s[0], s[1], larger: false) })
        }
        out.append(Rule([.word("half"), .word("of"), .any]) { s, e in s[0].moment == nil ? e.scaled(s[0], by: 0.5) : nil })
        for join in ["between", "of"] {
            out.append(Rule([.word("midpoint"), .word(join), .any, .word("and"), .any]) { s, e in
                e.add(s[0], s[1], subtract: false).flatMap { $0.moment == nil ? e.scaled($0, by: 0.5) : nil }
            })
        }
        out.append(Rule([.word("random"), .word("number"), .word("between"), .any, .word("and"), .any]) { s, e in e.random(s[0], s[1]) })
        out.append(Rule([.word("random"), .word("between"), .any, .word("and"), .any]) { s, e in e.random(s[0], s[1]) })
        for word in ["gcd", "gcf", "hcf"] {
            out.append(Rule([.word(word), .word("of"), .any, .word("and"), .any]) { s, e in e.divisor(s[0], s[1], multiple: false) })
        }
        out.append(Rule([.word("lcm"), .word("of"), .any, .word("and"), .any]) { s, e in e.divisor(s[0], s[1], multiple: true) })
        for word in ["permutation", "permutations", "npr"] {
            out.append(Rule([.any, .word(word), .any]) { s, e in e.arrangements(s[0], s[1], ordered: true) })
        }
        for word in ["combination", "combinations", "choose", "ncr"] {
            out.append(Rule([.any, .word(word), .any]) { s, e in e.arrangements(s[0], s[1], ordered: false) })
        }
        out.append(Rule([.word("clamp"), .any, .word("between"), .any, .word("and"), .any]) { s, e in e.clamp(s[0], s[1], s[2]) })
        return out
    }()

    /// "3 weeks from today", "days between June 1 and June 20", "2 weeks ago" (TallyDates.swift).
    private static let calendar: [Rule] = {
        var out: [Rule] = [
            Rule([.unit, .word("between"), .any, .word("and"), .any]) { s, e in e.between(s[1], s[2], in: s[0], absolute: true) },
            Rule([.unit, .word("from"), .any, .word("to"), .any]) { s, e in e.between(s[1], s[2], in: s[0], absolute: true) },
            Rule([.unit, .word("since"), .any]) { s, e in e.between(s[1], e.today, in: s[0], absolute: false) },
            Rule([.any, .word("from"), .any]) { s, e in e.after(s[0], s[1]) },
            Rule([.any, .word("after"), .any]) { s, e in e.after(s[0], s[1]) },
            Rule([.any, .word("before"), .any]) { s, e in e.before(s[0], s[1]) },
            Rule([.any, .word("ago")]) { s, e in e.ago(s[0]) },
            Rule([.any, .word("to"), .any]) { s, e in s[0].moment != nil && s[1].moment != nil ? e.span(from: s[0], to: s[1]) : nil },
        ]
        for word in ["until", "till", "til"] {
            out.append(Rule([.unit, .word(word), .any]) { s, e in e.between(e.today, s[1], in: s[0], absolute: false) })
        }
        for word in ["workdays", "weekdays"] {
            out.append(Rule([.word(word), .word("between"), .any, .word("and"), .any]) { s, e in e.workdays(s[0], s[1]) })
            out.append(Rule([.word(word), .word("from"), .any, .word("to"), .any]) { s, e in e.workdays(s[0], s[1]) })
        }
        return out
    }()

    /// The rules by one of their words, the least everyday one, so a line is tried only against
    /// the rules that could match it.
    private static let byWord: [String: [Int]] = {
        let everyday: Set<String> = ["of", "is", "to", "as", "and", "what", "on", "off", "in"]
        var out: [String: [Int]] = [:]
        for (index, rule) in rules.enumerated() {
            let words = rule.parts.compactMap { part -> String? in
                if case .word(let w) = part { return w }
                return nil
            }
            guard let key = words.first(where: { !everyday.contains($0) }) ?? words.first else { continue }
            out[key, default: []].append(index)
        }
        return out
    }()

    static func match(_ tokens: [TallyToken], _ engine: TallyEngine) -> TallyAmount? {
        var present = Set<String>()
        var candidates: [Int] = []
        for token in tokens {
            if case .word(let w) = token.kind, present.insert(w).inserted, let found = byWord[w] { candidates.append(contentsOf: found) }
        }
        guard !candidates.isEmpty else { return nil }
        // In the order the rules are written: the first that fits wins.
        for index in candidates.sorted() where rules[index].words.isSubset(of: present) {
            let rule = rules[index]
            guard let slots = fill(rule.parts, tokens, engine), var found = rule.make(slots, engine) else { continue }
            // "€5 as % of $20" is a plain share, and it needs the rates of both all the same.
            let codes = Set(slots.flatMap(\.currencies))
            if codes.count > 1 { found.currencies.formUnion(codes) }
            return found
        }
        return nil
    }

    private static func literal(_ part: Part, _ token: TallyToken) -> Bool {
        switch (part, token.kind) {
        case (.word(let w), .word(let t)): return w == t
        case (.sign, .percentSign): return true
        case (.x, .op(.times)): return token.text.lowercased() == "x"
        case (.divide, .op(.divide)): return true
        case (.unit, .unit): return true
        default: return false
        }
    }

    /// Fills the slots of a rule, trying each split of the tokens between its words.
    private static func fill(_ parts: [Part], _ tokens: [TallyToken], _ engine: TallyEngine) -> [TallyAmount]? {
        var slots: [TallyAmount] = []
        func walk(_ p: Int, _ t: Int) -> Bool {
            if p == parts.count { return t == tokens.count }
            guard t < tokens.count else { return false }
            let part = parts[p]
            if case .unit = part {
                guard case .unit(let unit) = tokens[t].kind else { return false }
                slots.append(engine.amount(1, in: unit))
                if walk(p + 1, t + 1) { return true }
                slots.removeLast()
                return false
            }
            guard part.isSlot else { return literal(part, tokens[t]) && walk(p + 1, t + 1) }
            let next = p + 1 < parts.count ? parts[p + 1] : nil
            for stop in (t + 1)...tokens.count {
                if let next {
                    guard !next.isSlot, stop < tokens.count, literal(next, tokens[stop]) else { continue }
                } else if stop != tokens.count {
                    continue
                }
                var parser = TallyParser(tokens: Array(tokens[t..<stop]), engine: engine)
                guard let value = parser.expression() else { continue }
                if case .share = part, value.form != .percent { continue }
                slots.append(value)
                if walk(p + 1, stop) { return true }
                slots.removeLast()
            }
            return false
        }
        return walk(0, 0) ? slots : nil
    }
}

// MARK: Parser

/// A Pratt parser over one run of tokens. Lowest to highest: conversion (in, to, as, cast),
/// plus and minus, times, divide, mod and "of", powers, unary minus. It works the amounts out as it goes.
struct TallyParser {
    let tokens: [TallyToken]
    let engine: TallyEngine
    /// Something was worked out, not just a number read back.
    private(set) var worked = false
    /// A count written on its x was multiplied: "3x $25".
    private(set) var counted = false
    /// The line asks for a unit: "2x 500g flour to lb".
    private(set) var converted = false
    private var at = 0

    init(tokens: [TallyToken], engine: TallyEngine) {
        self.tokens = tokens
        self.engine = engine
    }

    /// The run as a whole: the special forms first, then plain arithmetic.
    mutating func whole() -> TallyAmount? {
        if let found = special() {
            worked = true
            return found
        }
        return expression()
    }

    /// Plain arithmetic and conversions, using every token.
    mutating func expression() -> TallyAmount? {
        at = 0
        guard let value = conversion(), at == tokens.count else { return nil }
        return value
    }

    /// Unit pairs ("km m"), conversions written backwards ("days in 3 weeks"), and the phrases.
    private func special() -> TallyAmount? {
        let count = tokens.count
        if count == 2 || count == 3, case .unit(let a) = tokens[0].kind, case .unit(let b) = tokens[count - 1].kind {
            if count == 2 { return engine.pair(a, b) }
            if case .word(let w) = tokens[1].kind, w == "in" || w == "to" || w == "as" { return engine.pair(a, b) }
        }
        if count > 2, case .unit(let unit) = tokens[0].kind, case .word("in") = tokens[1].kind {
            var rest = TallyParser(tokens: Array(tokens[2...]), engine: engine)
            if let value = rest.expression(), let found = engine.convert(value, to: unit) { return found }
        }
        return TallyPhrases.match(tokens, engine)
    }

    private func kind(_ ahead: Int = 0) -> TallyToken.Kind? {
        at + ahead < tokens.count ? tokens[at + ahead].kind : nil
    }

    private mutating func conversion() -> TallyAmount? {
        guard var value = sum() else { return nil }
        while case .word(let w)? = kind(), w == "in" || w == "to" || w == "as" || w == "into" || w == "cast" {
            at += 1
            guard let found = convert(value, cast: w == "cast") else { return nil }
            value = found
            worked = true
            converted = true
        }
        return value
    }

    private mutating func convert(_ value: TallyAmount, cast: Bool) -> TallyAmount? {
        guard let target = kind() else { return nil }
        let text = tokens[at].text.lowercased()
        at += 1
        switch target {
        case .percentSign: return engine.asPercent(value)
        case .op(.times) where text == "x": return engine.asMultiplier(value)
        case .word("fraction"), .word("fractions"): return engine.asFraction(value)
        case .word("dec"), .word("decimal"), .word("decimals"), .word("number"): return engine.asNumber(value)
        case .word("date"): return engine.asDate(value)
        case .word("unix"), .word("timestamp"): return engine.asUnix(value)
        case .word("iso"): return engine.asISO(value)
        default: break
        }
        var unit: TallyUnit
        switch target {
        case .unit(let found): unit = found
        // "5 cm to in"
        case .word("in"): unit = TallyUnits.inch
        case .custom(let word): unit = TallyEngine.custom(word)
        default: return nil
        }
        // A target made of two units: "km/h", "$/day".
        if case .op(.divide)? = kind(), case .unit(let below)? = kind(1) {
            at += 2
            let dims = unit.dims / below.dims
            let scale = unit.scale / below.scale
            if let known = TallyUnits.shown(for: dims, scale: scale), abs(known.scale - scale) <= abs(scale) * 1e-9 {
                unit = known
            } else {
                unit = TallyUnit(symbol: (unit.currency != nil ? "" : unit.symbol) + "/" + below.symbol, name: unit.name + " per " + below.name,
                                 dims: dims, scale: scale, currency: unit.currency)
            }
        }
        // "1 cm in px at 326 ppi"
        if case .word("at")? = kind() {
            at += 1
            guard let density = sum() else { return nil }
            return engine.atDensity(value, density, to: unit)
        }
        return cast ? engine.cast(value, to: unit) : engine.convert(value, to: unit)
    }

    private mutating func sum() -> TallyAmount? {
        guard var left = product() else { return nil }
        while case .op(let op)? = kind(), op == .plus || op == .minus {
            at += 1
            guard let right = product(), let found = engine.add(left, right, subtract: op == .minus) else { return nil }
            left = found
            worked = true
        }
        return left
    }

    private mutating func product() -> TallyAmount? {
        guard var left = power() else { return nil }
        while let next = kind() {
            if case .op(let op) = next, op == .times || op == .divide || op == .mod {
                at += 1
                let right: TallyAmount?
                // A unit on its own after a division is one of it: "$60/day", "km per hour".
                if op == .divide, case .unit(let unit)? = kind(), !(isNumber(kind(1))) {
                    at += 1
                    right = engine.amount(1, in: unit)
                } else {
                    right = power().map { rate($0, after: left, op) }
                }
                guard let right, let found = engine.combine(left, right, op) else { return nil }
                left = found
                worked = true
            } else if case .word(let w) = next, w == "of" || w == "on" || w == "off", left.form == .percent || (w == "of" && left.fraction) {
                at += 1
                guard let right = power(), let found = engine.share(left, w, right) else { return nil }
                left = found
                worked = true
            } else if left.form == .multiplier, startsAmount(next) {
                // "3x $25" is three of them.
                guard let right = power(), let found = engine.multiply(left, right) else { return nil }
                left = found
                worked = true
                counted = true
            } else if case .op(.open) = next {
                // 2(3 + 4)
                guard let right = power(), let found = engine.multiply(left, right) else { return nil }
                left = found
                worked = true
            } else {
                break
            }
        }
        return left
    }

    /// "$25/hour" after a times is one amount, a rate: 40 hours of it are $1,000, not $1,000 an hour.
    /// So is "6 L/100 km", and what "100 km / 50 km/h" divides by. Everything else goes from left to right,
    /// such as "$25/hour x 40 hours/week".
    private mutating func rate(_ value: TallyAmount, after left: TallyAmount, _ op: TallyOp) -> TallyAmount {
        guard case .op(.divide)? = kind(), !left.isBare, left.form == .plain, !value.isBare, value.form == .plain,
              op == .times || (op == .divide && left.dims == value.dims) else { return value }
        let below: TallyAmount
        let length: Int
        if case .unit(let unit)? = kind(1), !isNumber(kind(2)) {
            below = engine.amount(1, in: unit)
            length = 2
        } else if case .number(let count)? = kind(1), case .unit(let unit)? = kind(2), !tokens[at + 2].lead {
            below = engine.amount(count, in: unit)
            length = 3
        } else {
            return value
        }
        guard op == .divide || left.dims == below.dims, let found = engine.divide(value, below) else { return value }
        at += length
        return found
    }

    /// Whether an amount can start here: a number, a name's amount, or money with its sign before it.
    private func startsAmount(_ kind: TallyToken.Kind) -> Bool {
        switch kind {
        case .number, .value: return true
        case .unit(let unit): return unit.isMoney && tokens[at].lead && isNumber(self.kind(1))
        default: return false
        }
    }

    private func isNumber(_ kind: TallyToken.Kind?) -> Bool {
        switch kind {
        case .number?, .percent?, .times?, .value?: return true
        default: return false
        }
    }

    private mutating func power() -> TallyAmount? {
        guard let base = unary() else { return nil }
        guard case .op(.power)? = kind() else { return base }
        at += 1
        guard let exponent = power(), let found = engine.raise(base, exponent) else { return nil }
        worked = true
        return found
    }

    private mutating func unary() -> TallyAmount? {
        if case .op(.minus)? = kind() {
            at += 1
            return unary().map(engine.negate)
        }
        if case .op(.plus)? = kind() {
            at += 1
            return unary()
        }
        return primary()
    }

    private mutating func primary() -> TallyAmount? {
        guard let token = kind() else { return nil }
        switch token {
        case .op(.open):
            at += 1
            guard let inner = conversion(), case .op(.close)? = kind() else { return nil }
            at += 1
            if case .percentSign? = kind(), inner.isBare {
                at += 1
                return TallyAmount(base: inner.base / 100, form: .percent)
            }
            return inner
        case .unit(let unit) where unit.isMoney && tokens[at].lead:
            // "$55", "USD 100"
            guard case .number(let value)? = kind(1) else { return nil }
            at += 2
            return engine.amount(value, in: unit)
        case .number(let value):
            at += 1
            return quantity(value)
        case .percent(let share):
            at += 1
            return TallyAmount(base: share, form: .percent)
        case .times(let value):
            at += 1
            return TallyAmount(base: value, form: .multiplier)
        case .value(let amount):
            at += 1
            return amount
        default:
            return nil
        }
    }

    /// A number and the unit after it, if any.
    private mutating func quantity(_ value: Double) -> TallyAmount {
        guard let unit = unitAfter() else { return TallyAmount(base: value) }
        var total = engine.amount(value, in: unit)
        // Amounts of one kind side by side add up: "5 hours 30 minutes", "5 ft 3 in".
        while !unit.isMoney, !unit.isTemperature, case .number(let more)? = kind() {
            let mark = at
            at += 1
            guard var next = unitAfter() else {
                at = mark
                break
            }
            // "2h 45m": after hours, m is minutes, not metres.
            if unit.dims == .time, next.dims == .length, next.symbol == "m", let minute = TallyUnits.find("min") { next = minute }
            guard next.dims == unit.dims else {
                at = mark
                break
            }
            total.base += engine.amount(more, in: next).base
        }
        return total
    }

    private mutating func unitAfter() -> TallyUnit? {
        switch kind() {
        case .unit(let unit)?:
            at += 1
            return unit
        case .custom(let word)?:
            at += 1
            return TallyEngine.custom(word)
        case .word("in")?:
            // "5 in", "5 in to cm", "12 in + 3 in": inches, when nothing follows that "in" could convert to.
            switch kind(1) {
            case nil, .word?, .op?:
                at += 1
                return TallyUnits.inch
            default:
                return nil
            }
        default:
            return nil
        }
    }
}

// MARK: Lexer

/// Reads a line into tokens and colours. Headings, dividers, comments, labels, quoted text,
/// tags and parentheses with words in them are coloured and set aside before the sums.
final class TallyLexer {
    /// "monthly rent = $1,900": the words of the name, and + or - for "+=" and "-=".
    struct Assignment {
        let words: [String]
        let op: TallyOp?
    }

    private enum Piece {
        case number(Double, TallyAmount.Form)
        case word(String)
        case sign(String)
        case op(TallyOp, String)
        case percentSign
        case other
        case reference(TallyAmount)
        /// A date or a time read from the text: "June 20", "9:30am".
        case moment(TallyAmount)
    }

    private struct Raw {
        let piece: Piece
        let from: Int
        let to: Int
    }

    private let chars: [Character]
    private let decimalMark: Character
    private let groupMark: Character
    private var offsets: [Int] = []
    private var end = 0
    private var raws: [Raw] = []
    private var colours: [(NSRange, TokenKind)] = []
    private let names: TallyNames
    /// Set by read: the name the line gives an amount, and whether it is a subtotal or a total.
    private(set) var assignment: Assignment?
    private(set) var aggregate: TallyAggregate?
    /// The lines that gave the names this line uses their amounts.
    private(set) var uses: [Int] = []
    /// The amounts of the line's references, one for each reference mark in order; nil for a line
    /// that is gone or not above.
    private let refs: [TallyAmount?]
    /// Where each reference mark is in the line.
    private var marks: [Int] = []
    /// A reference whose line is gone or not above.
    private(set) var brokenReference = false
    /// The tags on the line, in lower case without the #.
    private(set) var tags: [String] = []
    /// "total of #food", "average of #food": the line works out its tag's lines.
    private(set) var tagSum: (mode: TallyTotalMode, tag: String)?
    /// Each name the line uses, where it stands and what it stands for.
    private(set) var named: [(range: NSRange, amount: TallyAmount)] = []
    /// Where comment words stand: before the token with this number.
    private var remarks = Set<Int>()
    private var keywordSpans: [Int: NSRange] = [:]
    /// Where the line starts after its label or its name and "=".
    private var body = 0
    /// The references read as part of the sum, by order.
    private(set) var consumed: [Int] = []
    /// A count written on its x stands after an amount: "$25 x3".
    private(set) var counted = false
    /// There are words on the line that say nothing to the calculator.
    var remarked: Bool { !remarks.isEmpty }

    init(text: String, locale: Locale, names: TallyNames = TallyNames(), refs: [TallyAmount?] = []) {
        chars = Array(text)
        decimalMark = locale.decimalSeparator?.first ?? "."
        groupMark = locale.groupingSeparator?.first ?? ","
        self.names = names
        self.refs = refs
    }

    /// The character the editor puts where a reference is, one per reference.
    static let mark: Character = "\u{FFFC}"

    private static let aggregates: [String: TallyAggregate] = [
        "subtotal": .subtotal, "sub total": .subtotal, "sub-total": .subtotal, "sum": .subtotal, "total": .total, "grand total": .total,
    ]

    private static let keywords: Set<String> = [
        "in", "to", "as", "into", "cast", "of", "on", "off", "is", "what", "if", "at",
        "remainder", "fraction", "fractions", "dec", "decimal", "decimals", "number",
        // Functions: "larger of 100 and 200", "half of 175", "10 permutation 3".
        "larger", "largest", "bigger", "biggest", "greater", "max", "maximum", "smaller", "smallest", "lesser", "minimum",
        "half", "midpoint", "between", "and", "random", "gcd", "gcf", "hcf", "lcm", "permutation", "permutations", "npr",
        "combination", "combinations", "choose", "ncr", "clamp",
        // Dates: "3 weeks from today", "2 weeks ago", "days until June 20", "now as unix".
        "from", "after", "before", "ago", "since", "until", "till", "til", "workdays", "weekdays", "date", "unix", "timestamp", "iso",
    ]
    /// The keywords that also start a remark: "at Hilton", "to Hanoi", "of rice", "and drinks".
    private static let places: Set<String> = ["at", "to", "of", "on", "in", "off", "from", "after", "before", "into", "as", "and"]
    /// After "10x" they say how strong a thing is, not how many there are.
    private static let strengths: Set<String> = ["zoom", "magnification"]
    /// One of these after a "/" is what the price is for.
    private static let singles: Set<String> = ["person", "head", "night", "guest", "kid", "child", "adult", "student", "ticket", "seat", "plate", "box", "item", "piece", "room", "class", "nacht", "karte", "stück", "người", "đêm", "vé"]
    /// What these stand for is taken away, hyphen or not: "Trade-in - $8,000", "3-day discount - $50".
    private static let deductions: Set<String> = ["refund", "rebate", "discount", "adjustment", "trade-in", "write-off", "buy-back", "cash-back"]
    /// After "/" they say that what it is divided by is still to come: "$600 / the 3 of us".
    private static let leadIns: Set<String> = ["the", "a", "an", "all", "my", "our", "your", "their", "his", "her", "these", "those", "about", "around", "roughly", "số"]
    private static let tagModes: [String: TallyTotalMode] = [
        "total": .sum, "sum": .sum, "subtotal": .sum, "average": .average, "avg": .average, "mean": .average, "median": .median, "count": .count,
    ]
    private static let opWords: [String: TallyOp] = [
        "plus": .plus, "minus": .minus, "times": .times, "x": .times, "mod": .mod, "modulo": .mod, "per": .divide,
    ]
    private static let opPhrases: [([String], TallyOp)] = [
        (["raised", "to", "the", "power", "of"], .power), (["to", "the", "power", "of"], .power),
        (["multiplied", "by"], .times), (["divided", "by"], .divide),
    ]
    private static let scales: [String: Double] = [
        "thousand": 1e3, "million": 1e6, "millions": 1e6, "mil": 1e6, "mn": 1e6, "billion": 1e9, "billions": 1e9, "bn": 1e9, "trillion": 1e12,
    ]
    private static let percentWords: Set<String> = ["percent", "pct", "percentage"]
    private static let signs: Set<Character> = ["$", "€", "£", "¥", "₫", "₹", "₩", "₽", "₺", "₱", "฿", "₪", "₴", "₦"]

    func read() -> (kind: LineKind, tokens: [TallyToken], colours: [(NSRange, TokenKind)]) {
        var position = 0
        for c in chars {
            offsets.append(position)
            position += c.utf16.count
        }
        offsets.append(position)
        end = chars.count
        if !refs.isEmpty { marks = chars.indices.filter { chars[$0] == Self.mark } }
        let whole = span(0, end)
        let trimmed = String(chars).trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return (.empty, [], []) }
        if trimmed.hasPrefix("#"), trimmed.count == 1 || [" ", "#"].contains(trimmed.dropFirst().first!) { return (.heading, [], [(whole, .heading)]) }
        if trimmed.count >= 3, trimmed.allSatisfy({ $0 == "-" }) || trimmed.allSatisfy({ $0 == "_" }) || trimmed.allSatisfy({ $0 == "=" }) {
            return (.divider, [], [(whole, .divider)])
        }
        if trimmed.hasPrefix("//") { return (.comment, [], [(whole, .note)]) }

        // "//" to the end of the line is a comment.
        if chars.count > 1, let slash = (0..<chars.count - 1).first(where: { chars[$0] == "/" && chars[$0 + 1] == "/" }) {
            colours.append((span(slash, end), .note))
            end = slash
        }
        var i = 0
        // "monthly rent = $1,900", "items += 2": a name, then what it stands for.
        if let equals = (0..<end).first(where: { chars[$0] == "=" }), equals + 1 >= end || chars[equals + 1] != "=" {
            var stop = equals
            var op: TallyOp?
            if stop > 0, chars[stop - 1] == "+" {
                op = .plus
                stop -= 1
            } else if stop > 0, "-−–".contains(chars[stop - 1]) {
                op = .minus
                stop -= 1
            }
            if let words = nameWords(String(chars[0..<stop])) {
                var from = 0
                while from < stop, chars[from].isWhitespace { from += 1 }
                var to = stop
                while to > from, chars[to - 1].isWhitespace { to -= 1 }
                colours.append((span(from, to), .variable))
                colours.append((span(stop, equals + 1), .op))
                assignment = Assignment(words: words, op: op)
                i = equals + 1
            }
        }
        // "Cost of iPhone: $999": text before a colon and a space is a label. A clock time has no space after its colon.
        var label: Int?
        if assignment == nil, let colon = (0..<end).first(where: { chars[$0] == ":" && ($0 + 1 == end || chars[$0 + 1] == " ") }), chars[0..<colon].contains(where: \.isLetter) {
            colours.append((span(0, colon + 1), .label))
            label = colon
            i = colon + 1
        }
        // A list mark before words is not a minus or a times: "- eggs 12", "* milk 3", "• bread".
        if assignment == nil, label == nil {
            var mark = 0
            while mark < end, chars[mark].isWhitespace { mark += 1 }
            if mark + 2 < end, "-*•–".contains(chars[mark]), chars[mark + 1] == " " {
                var next = mark + 1
                while next < end, chars[next] == " " { next += 1 }
                if next < end, letter(chars[next]) {
                    colours.append((span(mark, mark + 1), .op))
                    i = mark + 1
                }
            }
        }
        // "subtotal", "Food: total", "food = subtotal", and "Subtotal:" on its own.
        var from = i
        while from < end, chars[from].isWhitespace { from += 1 }
        var to = end
        while to > from, chars[to - 1].isWhitespace { to -= 1 }
        if from == to, let colon = label {
            from = 0
            while from < colon, chars[from].isWhitespace { from += 1 }
            to = colon
        }
        // "total of #food", "average #food": the lines with that tag.
        if to - from >= 5, let found = readTagSum(from, to) {
            tagSum = found
            let tag = max(from, to - found.tag.count - 1)
            colours.append((span(from, tag), .label))
            colours.append((span(tag, to), .tag))
            return (.subtotal, [], colours)
        }
        if to - from >= 3, to - from <= 11, let found = Self.aggregates[String(chars[from..<to]).lowercased()] {
            aggregate = found
            if label == nil || from > 0 { colours.append((span(from, to), .label)) }
            return (.subtotal, [], colours)
        }
        body = i
        while i < end { i = scan(i) }
        dropWordyParentheses()
        return (assignment == nil ? .calc : .assignment, tokens(), colours)
    }

    /// "total of #food" read as a mode and a tag, or nil.
    private func readTagSum(_ from: Int, _ to: Int) -> (mode: TallyTotalMode, tag: String)? {
        guard chars[from..<to].contains("#") else { return nil }
        let words = String(chars[from..<to]).lowercased().split(separator: " ").map(String.init)
        guard words.count == 2 || words.count == 3, let mode = Self.tagModes[words[0]], words.count == 2 || words[1] == "of",
              let last = words.last, last.hasPrefix("#"), last.count > 1,
              last.dropFirst().allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }
        return (mode, String(last.dropFirst()))
    }

    /// The words of a name before "=", or nil when the text there is not one. A name is up to six
    /// words, each starting with a letter, and does not start with a word Tally reads itself ("per
    /// person" would take "per" from "$60 per person").
    private func nameWords(_ text: String) -> [String]? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count <= 40, trimmed.allSatisfy({ $0.isLetter || isDigit($0) || $0 == " " || $0 == "_" || $0 == "'" || $0 == "’" }) else { return nil }
        let typed = trimmed.split(whereSeparator: { $0 == " " || $0 == "_" }).map(String.init)
        guard let lead = typed.first, typed.count <= 6, typed.allSatisfy({ $0.first?.isLetter == true }) else { return nil }
        if known(lead) || (typed.count == 1 && Self.aggregates[lead.lowercased()] != nil) { return nil }
        return typed.map { $0.lowercased() }
    }

    private func span(_ from: Int, _ to: Int) -> NSRange { NSRange(location: offsets[from], length: offsets[to] - offsets[from]) }

    // Letters and digits are asked for with every character of a sheet. Plain ASCII, the usual
    // case, is answered without the tables of Unicode.
    private func isDigit(_ c: Character) -> Bool {
        guard let ascii = c.asciiValue else { return false }
        return ascii >= 48 && ascii <= 57
    }

    private func letter(_ c: Character) -> Bool {
        guard let ascii = c.asciiValue else { return c.isLetter }
        let low = ascii | 0x20
        return low >= 97 && low <= 122
    }

    private func add(_ piece: Piece, _ from: Int, _ to: Int) { raws.append(Raw(piece: piece, from: from, to: to)) }

    /// Reads what starts at a character and returns where the next thing starts.
    private func scan(_ i: Int) -> Int {
        let c = chars[i]
        if c == Self.mark {
            let ordinal = marks.firstIndex(of: i) ?? marks.count
            if ordinal < refs.count, let amount = refs[ordinal] {
                add(.reference(amount), i, i + 1)
                consumed.append(ordinal)
            } else {
                brokenReference = true
                add(.other, i, i + 1)
            }
            colours.append((span(i, i + 1), .reference))
            return i + 1
        }
        if c.isWhitespace || c == "," || c == ";" || c == "!" || c == "?" { return i + 1 }
        // Quoted text is a comment: Boeing "747".
        if c == "\"" || c == "“" || c == "”" {
            var j = i + 1
            while j < end, !(chars[j] == "\"" || chars[j] == "“" || chars[j] == "”") { j += 1 }
            let stop = min(j + 1, end)
            colours.append((span(i, stop), .note))
            return stop
        }
        if isDigit(c), let stop = dateDigits(i) { return stop }
        if isDigit(c) || (c == decimalMark && i + 1 < end && isDigit(chars[i + 1])) { return number(i) }
        if Self.signs.contains(c) {
            add(.sign(TallyUnits.currencySigns[String(c)] ?? "USD"), i, i + 1)
            return i + 1
        }
        if c == "#" {
            var j = i + 1
            while j < end, letter(chars[j]) || isDigit(chars[j]) || chars[j] == "_" { j += 1 }
            if j > i + 1 {
                colours.append((span(i, j), .tag))
                tags.append(String(chars[(i + 1)..<j]).lowercased())
            }
            return j
        }
        let lettered = letter(c)
        if lettered, let stop = dateWords(i) { return stop }
        if lettered || "°ºµ℃℉".contains(c) { return word(i) }
        switch c {
        case "+": add(.op(.plus, "+"), i, i + 1)
        case "-", "–":
            if let stop = hyphen(i) { return stop }
            add(.op(.minus, "-"), i, i + 1)
        case "−": add(.op(.minus, "-"), i, i + 1)
        case "*":
            if i + 1 < end, chars[i + 1] == "*" {
                add(.op(.power, "**"), i, i + 2)
                return i + 2
            }
            add(.op(.times, "*"), i, i + 1)
        case "×", "·", "∙", "⋅": add(.op(.times, String(c)), i, i + 1)
        case "/", "÷": add(.op(.divide, String(c)), i, i + 1)
        case "^": add(.op(.power, "^"), i, i + 1)
        case "(": add(.op(.open, "("), i, i + 1)
        case ")": add(.op(.close, ")"), i, i + 1)
        case "%": add(.percentSign, i, i + 1)
        case "=": add(.other, i, i + 1)
        default: break
        }
        return i + 1
    }

    /// A hyphen between a number and a word is no minus: "3-night stay", "10-pack", "20-in monitor".
    /// Where to read on, or nil when something is taken away: "100-tax" with a name tax.
    private func hyphen(_ i: Int) -> Int? {
        guard i + 1 < end, letter(chars[i + 1]), let last = raws.last, last.to == i, case .number = last.piece else { return nil }
        let (word, stop) = letters(i + 1)
        if names.starts(nameWord(i + 1)) || TallyCalendar.words.contains(word) { return nil }
        // "US$50-US$20", "USD 50-USD 20"
        let typed = String(chars[(i + 1)..<stop])
        if stop < end, TallyUnits.currencySigns[typed + String(chars[stop])] != nil { return nil }
        let next = afterSpaces(stop)
        if TallyUnits.isoCodes.contains(typed) || TallyUnits.everydayCodes.contains(typed), next < end, isDigit(chars[next]) { return nil }
        // The unit of the number, a word that says nothing, or the "off" of "10%-off".
        guard Self.keywords.contains(word) || Self.opWords[word] != nil, chars[i - 1] != "%" else {
            guard chars[i - 1] != "%" else { return i + 1 }
            // "1-800-FLOWERS"
            if raws.count > 2, last.from > 1, chars[last.from - 1] == "-", raws[raws.count - 3].to == last.from - 1, case .number = raws[raws.count - 3].piece, !known(typed) {
                let first = raws[raws.count - 3].from
                raws.removeLast(3)
                colours.append((span(first, stop), .word))
                return stop
            }
            switch size(last, typed, stop) {
            case .counts: return i + 1
            case .says: return dropSize(last, stop)
            case .thing:
                raws.remove(at: raws.count - 2)
                return dropSize(last, stop)
            case .each:
                if case .number(_, .plain) = raws[raws.count - 2].piece { raws.insert(Raw(piece: .op(.times, "x"), from: last.from, to: last.from), at: raws.count - 1) }
                add(.word(typed), i + 1, stop)
                // "5 8-hour days": the days are what the 5 counts.
                let next = afterSpaces(stop)
                guard next < end, letter(chars[next]) else { return stop }
                let (thing, after) = letters(next)
                guard TallyUnits.find(thing) != nil else { return stop }
                colours.append((span(next, after), .word))
                return after
            }
        }
        // "7-in-1 hub", "9-to-5 job": all of it is one word.
        if stop + 1 < end, chars[stop] == "-", isDigit(chars[stop + 1]) {
            var j = stop + 1
            while j < end, isDigit(chars[j]) || letter(chars[j]) { j += 1 }
            return dropSize(last, j)
        }
        // "27-in to cm" is in inches.
        if word == "in" { return size(last, typed, stop) == .counts || asksUnit(stop) ? i + 1 : dropSize(last, stop) }
        colours.append((span(i, stop), .word))
        return stop
    }

    /// Takes the number of a word such as "3-day" out of the sum, with the word.
    private func dropSize(_ number: Raw, _ stop: Int) -> Int {
        raws.removeLast()
        // All of "7-year-old", "3-day-pass" and "2-for-1".
        var stop = stop
        while stop + 1 < end, "-'’".contains(chars[stop]), letter(chars[stop + 1]) || isDigit(chars[stop + 1]) {
            stop += 1
            while stop < end, letter(chars[stop]) || isDigit(chars[stop]) { stop += 1 }
        }
        add(.word(String(chars[number.from..<stop])), number.from, stop)
        colours.append((span(number.from, stop), .word))
        return stop
    }

    /// What the number before a hyphen is to the sum.
    private enum Size {
        /// A part of it: "3-night stay x $180".
        case counts
        /// No part of it, it only says which thing: "2 3-day passes x $45", "$45 for a 3-day pass".
        case says
        /// A part of it, for each of the things before it: "2 8-hour shifts x $25/hour".
        case each
        /// No part of it, nor the "x" before it: "2 x 12-pack x $6".
        case thing
    }

    /// Time that is paid for each: "2 rooms x 3-night stay x $180".
    private func lasts(_ unit: String) -> Bool { ["hour", "hr", "day", "night", "week", "month", "year"].contains(unit.lowercased()) }

    private func size(_ number: Raw, _ unit: String, _ stop: Int) -> Size {
        guard raws.count > 1 else { return .counts }
        let before = raws[..<(raws.count - 1)]
        func isOp(_ raw: Raw) -> Bool {
            switch raw.piece {
            case .op: return true
            case .word(let word): return Self.opWords[word.lowercased()] != nil
            default: return false
            }
        }
        // What was added before is a sum of its own: "$50 + 2 x 3-day pass $45".
        let term = before[((before.lastIndex { raw in
            if case .op(let op, _) = raw.piece { return op == .plus }
            return false
        } ?? -1) + 1)...]
        let price = term.lastIndex { if case .sign = $0.piece { return true } else { return false } }
        // "$45 + 3-day pass $10": in a sum the price says how much it is.
        if case .op(.plus, _) = before[before.count - 1].piece, priceAhead(stop, stopping: true) { return .says }
        func times() -> Size {
            guard term.count > 1, price == nil else { return .counts }
            if priceAhead(stop) { return .says }
            return !lasts(unit) && timesPrice(stop) && !pricedPer(unit, stop) ? .thing : .counts
        }
        switch before[before.count - 1].piece {
        case .number: return pricedPer(unit, stop) || (TallyUnits.find(unit) != nil && asksUnit(stop)) ? .each : .says
        case .op(.times, _): return times()
        case .word(let word):
            if let op = Self.opWords[word.lowercased()] { return op == .times ? times() : .counts }
            // The price was there before it, with nothing but words in between.
            return price.map { !before[$0...].contains(where: isOp) } == true && !timesPrice(stop) ? .says : .counts
        // "45 € 3-day ticket": the sign belongs to the number before it.
        case .sign:
            if before.count > 1, case .number = before[before.count - 2].piece { return .says }
            return .counts
        default: return .counts
        }
    }

    /// Whether a price comes further on, and no "x" before it. `stopping`: nor a "+".
    private func priceAhead(_ from: Int, stopping: Bool = false) -> Bool {
        var j = from
        while j < end {
            if stopping, chars[j] == "+" { return false }
            if Self.signs.contains(chars[j]) { return true }
            if "*×·".contains(chars[j]) { return false }
            guard letter(chars[j]) else {
                j += 1
                continue
            }
            let (word, stop) = letters(j)
            if Self.opWords[word] == .times { return false }
            if TallyUnits.currencyWords[word] != nil || TallyUnits.everydayCodes.contains(word) || TallyUnits.isoCodes.contains(String(chars[j..<stop])) { return true }
            j = max(stop, j + 1)
        }
        return false
    }

    /// Whether an "x" and a price come next, with nothing but words before them: "stay x $180".
    private func timesPrice(_ from: Int) -> Bool {
        var j = from
        while j < end {
            if "*×·".contains(chars[j]) { return afterSpaces(j + 1) < end && Self.signs.contains(chars[afterSpaces(j + 1)]) }
            if letter(chars[j]) {
                let (word, stop) = letters(j)
                if Self.opWords[word] == .times { return afterSpaces(stop) < end && Self.signs.contains(chars[afterSpaces(stop)]) }
                j = max(stop, j + 1)
            } else if chars[j].isWhitespace || chars[j] == "-" { j += 1 } else { return false }
        }
        return false
    }

    /// Whether the line goes on to ask for a unit: "2 45-lb plates in kg".
    private func asksUnit(_ from: Int) -> Bool {
        var j = from
        while j < end {
            guard letter(chars[j]) else {
                j += 1
                continue
            }
            let (word, stop) = letters(j)
            let next = afterSpaces(stop)
            if ["in", "to", "into", "as"].contains(word), next < end, letter(chars[next]), TallyUnits.find(letters(next).0) != nil { return true }
            j = max(stop, j + 1)
        }
        return false
    }

    /// Whether the price further on is for each of this unit: "$25/hour", "$12 per kg".
    private func pricedPer(_ unit: String, _ from: Int) -> Bool {
        guard let dims = TallyUnits.find(unit)?.dims else { return false }
        var j = from
        while j < end {
            var next = j + 1
            var per = chars[j] == "/"
            if letter(chars[j]) {
                let (word, stop) = letters(j)
                per = Self.opWords[word] == .divide
                next = max(stop, next)
            }
            if per {
                let start = afterSpaces(next)
                if start < end, letter(chars[start]), let found = TallyUnits.find(letters(start).0), found.dims == dims { return true }
            }
            j = next
        }
        return false
    }

    /// Past the parts of a word with hyphens in it, from the end of its first part: "T-shirt", "check-in",
    /// "COVID-19", "and/or". The mark stays a minus or a division between two things that have a value:
    /// "rent-tax" with those names, "5km-3km".
    private func compound(_ start: Int, _ stop: Int) -> Int {
        var from = start
        var j = stop
        while j + 1 < end, "-–\u{2011}/".contains(chars[j]), letter(chars[j + 1]) || isDigit(chars[j + 1]) {
            let slash = chars[j] == "/"
            let left = String(chars[from..<j])
            let low = left.lowercased()
            let counted = from == start && raws.last.map { raw in
                if case .number = raw.piece { return raw.to == start || afterSpaces(raw.to) == start }
                return false
            } == true
            // What a rate is for has a value too: "$25/hour-20%", "$50 per day-10%".
            let under = from == start && raws.last.map { raw in
                if case .op(.divide, _) = raw.piece { return raw.to == start }
                if case .word(let word) = raw.piece { return Self.opWords[word.lowercased()] == .divide && afterSpaces(raw.to) == start }
                return false
            } == true
            // Only a share is taken from a rate: "$20 per COVID-19 test" is no $1.
            var digits = j + 1
            while digits < end, isDigit(chars[digits]) || chars[digits] == decimalMark { digits += 1 }
            let share = digits > j + 1 && digits < end && chars[digits] == "%"
            let slashed = under && chars[start - 1] == "/"
            let valued = names.ends(low) || ((counted || (under && (slashed || share || letter(chars[j + 1])))) && (known(left) || names.unit(left) != nil || left == "M" || left == "B"))
            if slash {
                let (right, _) = letters(j + 1)
                func measures(_ word: String) -> Bool { TallyUnits.find(word) != nil || TallyUnits.currencyWords[word.lowercased()] != nil || names.unit(word) != nil }
                guard letter(chars[j + 1]), !valued, !counted, !measures(left), !measures(right), !names.starts(nameWord(j + 1)) else { return j }
            } else if letter(chars[j + 1]) {
                let (right, _) = letters(j + 1)
                if valued, names.starts(nameWord(j + 1)) || TallyCalendar.words.contains(right) || TallyUnits.find(right) != nil { return j }
            } else {
                // "4 people-1" takes one away. "F-150" and "COVID-19" are names of things.
                let wordy = !Self.keywords.contains(low) && Self.opWords[low] == nil && Self.scales[low] == nil && !Self.percentWords.contains(low)
                    && TallyUnits.currencyWords[low] == nil && !TallyUnits.isoCodes.contains(left) && !TallyUnits.everydayCodes.contains(left)
                guard !valued, !(under && share), wordy, !counted || left.first?.isUppercase == true else { return j }
            }
            from = j + 1
            j += 2
            while j < end, letter(chars[j]) || isDigit(chars[j]) || "'’".contains(chars[j])
                || ((chars[j] == decimalMark || chars[j] == groupMark) && isDigit(chars[j - 1]) && j + 1 < end && isDigit(chars[j + 1])) { j += 1 }
        }
        return j
    }

    /// "x3" after an amount is times three: "$25 x3", "4 nights x3". Before one, or as part of a name
    /// ("BMW X5", "Windows 11 x64"), it is a word.
    private func timesBefore(_ text: String) -> Bool {
        guard text.count > 1, text.first == "x" || text.first == "X", text.dropFirst().allSatisfy(isDigit), !["x64", "x86"].contains(text.lowercased()), let last = raws.last else { return false }
        func isSign(_ raw: Raw) -> Bool {
            if case .sign = raw.piece { return true }
            return false
        }
        // "2 x4 lumber $5": the price is still to come, so this is no more than the size of the lumber.
        if !raws.contains(where: isSign), chars[..<end].contains(where: { Self.signs.contains($0) }) { return false }
        if case .number = last.piece { return true }
        // "5 x x2", "10% of x2" with that name on the sheet.
        if names.starts(text.lowercased()) { return false }
        // "beer $6 (x2)": the count is a remark there.
        if case .op(let op, _) = last.piece { return op == .close }
        guard text.first == "x" else { return false }
        // "$45,000 2022 bmw x3": with two numbers it is not clear what there are three of.
        let part = raws[((raws.lastIndex { if case .op = $0.piece { return true } else { return false } } ?? -1) + 1)...]
        guard part.filter({ if case .number = $0.piece { return true } else { return false } }).count < 2 else { return false }
        return raws.contains { raw in
            switch raw.piece {
            case .number, .reference: return true
            case .word: return names.ends(String(chars[raw.from..<raw.to]).lowercased())
            default: return false
            }
        }
    }

    private func number(_ i: Int) -> Int {
        var j = i
        var digits = ""
        var marked = false
        while j < end {
            let c = chars[j]
            if isDigit(c) {
                digits.append(c)
                j += 1
            } else if c == groupMark, !marked, !digits.isEmpty, j + 3 < end, (1...3).allSatisfy({ isDigit(chars[j + $0]) }), j + 4 >= end || !isDigit(chars[j + 4]) {
                j += 1
            } else if c == decimalMark, !marked, j + 1 < end, isDigit(chars[j + 1]) {
                digits.append(".")
                marked = true
                j += 1
            } else {
                break
            }
        }
        // 1e3, 2.5E-4
        if j < end, chars[j] == "e" || chars[j] == "E" {
            var k = j + 1
            var power = "e"
            if k < end, chars[k] == "-" || chars[k] == "+" {
                power.append(chars[k])
                k += 1
            }
            if k < end, isDigit(chars[k]) {
                while k < end, isDigit(chars[k]) {
                    power.append(chars[k])
                    k += 1
                }
                digits += power
                j = k
            }
        }
        guard var value = Double(digits) else {
            add(.other, i, j)
            return max(j, i + 1)
        }
        // Digits with a colon that are not a time of day (25:99): a run stops at them.
        if j + 2 < end, chars[j] == ":", isDigit(chars[j + 1]), isDigit(chars[j + 2]) {
            var k = j + 3
            while k < end, letter(chars[k]) || isDigit(chars[k]) || chars[k] == ":" { k += 1 }
            add(.other, i, k)
            colours.append((span(i, k), .number))
            return k
        }
        // An ordinal (1st, 22nd) is a word.
        var k = j
        while k < end, letter(chars[k]) { k += 1 }
        if ["st", "nd", "rd", "th"].contains(String(chars[j..<k]).lowercased()) {
            colours.append((span(i, k), .word))
            return k
        }
        var form = TallyAmount.Form.plain
        let letterAfter = j + 1 < end && letter(chars[j + 1])
        if j < end, !letterAfter {
            switch chars[j] {
            // Written on the number: 5k, $386.8M, 2B, 10x. "3x4" is a product.
            case "k", "K": value *= 1e3; j += 1
            case "M": value *= 1e6; j += 1
            case "B": value *= 1e9; j += 1
            case "x", "X":
                if j + 1 < end, isDigit(chars[j + 1]) {
                    add(.number(value, .plain), i, j)
                    colours.append((span(i, j), .number))
                    add(.op(.times, "x"), j, j + 1)
                    return j + 1
                }
                form = .multiplier
                j += 1
            default: break
            }
        }
        // 10% and 10 % are percentages. A % with a space before it and a number after is modulo: 21 % 5.
        var gap = j
        while gap < end, chars[gap] == " " { gap += 1 }
        if form == .plain, gap < end, chars[gap] == "%" {
            var after = gap + 1
            while after < end, chars[after] == " " { after += 1 }
            let modulo = gap > j && after < end && (isDigit(chars[after]) || chars[after] == "(")
            if modulo {
                add(.number(value, .plain), i, j)
                colours.append((span(i, j), .number))
                add(.op(.mod, "%"), gap, gap + 1)
                return gap + 1
            }
            form = .percent
            value /= 100
            j = gap + 1
        }
        add(.number(value, form), i, j)
        colours.append((span(i, j), .number))
        return j
    }

    // MARK: Dates and times

    /// The letters from i, in lower case, and where they stop.
    private func letters(_ i: Int) -> (word: String, stop: Int) {
        var j = i
        while j < end, letter(chars[j]) { j += 1 }
        return (String(chars[i..<j]).lowercased(), j)
    }

    /// The word at i as names are written, with digits and an apostrophe in it: "q1", "mom's".
    private func nameWord(_ i: Int) -> String {
        var j = i
        while j < end, letter(chars[j]) || isDigit(chars[j]) || "'’".contains(chars[j]) { j += 1 }
        return String(chars[i..<j]).lowercased()
    }

    private func afterSpaces(_ i: Int) -> Int {
        var j = i
        while j < end, chars[j] == " " { j += 1 }
        return j
    }

    /// Past the "th" of "20th", when that is all the letters there.
    private func afterOrdinal(_ i: Int) -> Int {
        let (word, stop) = letters(i)
        return ["st", "nd", "rd", "th"].contains(word) ? stop : i
    }

    /// A year written after a day, with or without a comma: "June 20, 2027". Nil when there is none.
    private func yearAfter(_ i: Int) -> (year: Int, stop: Int)? {
        var j = i
        if j < end, chars[j] == "," { j += 1 }
        j = afterSpaces(j)
        guard j + 3 < end, (0..<4).allSatisfy({ isDigit(chars[j + $0]) }), j + 4 >= end || !(isDigit(chars[j + 4]) || letter(chars[j + 4]) || chars[j + 4] == decimalMark),
              let year = Int(String(chars[j..<(j + 4)])), (1900...2200).contains(year) else { return nil }
        return (year, j + 4)
    }

    /// "am" or "pm" at i, after at most one space: "9:30am", "3 pm", "5 p.m.".
    private func meridiem(_ i: Int) -> (pm: Bool, stop: Int)? {
        var j = i
        if j < end, chars[j] == " " { j += 1 }
        guard j < end, let first = chars[j].lowercased().first, first == "a" || first == "p" else { return nil }
        var k = j + 1
        if k < end, chars[k] == "." { k += 1 }
        guard k < end, chars[k].lowercased() == "m" else { return nil }
        k += 1
        if k < end, chars[k] == ".", k > j + 2 { k += 1 }
        guard k >= end || !(letter(chars[k]) || isDigit(chars[k])) else { return nil }
        return (first == "p", k)
    }

    private func moment(_ date: Date, _ kind: TallyMoment, _ from: Int, _ to: Int) -> Int {
        add(.moment(TallyAmount(base: date.timeIntervalSince1970, moment: kind)), from, to)
        colours.append((span(from, to), .number))
        return to
    }

    /// "June 20", "June 20th, 2027", "today", "next friday", "noon": a date or a time in words.
    /// Nil when the word at i is not one, so "may" stays a word unless a day follows it.
    private func dateWords(_ i: Int) -> Int? {
        if i > 0, letter(chars[i - 1]) || isDigit(chars[i - 1]) { return nil }
        // Most words are not dates: the first letter and the length rule them out before the word is copied.
        guard i + 2 < end || i + 3 == end, let a = chars[i].asciiValue, let b = chars[i + 1].asciiValue, let c = chars[i + 2].asciiValue,
              TallyCalendar.starts.contains(TallyCalendar.start(a, b, c)) else { return nil }
        let (first, j) = letters(i)
        guard TallyCalendar.words.contains(first), j >= end || !(isDigit(chars[j]) || "'’".contains(chars[j])) else { return nil }
        let calendar = TallyCalendar.calendar
        let now = Date()
        let today = TallyCalendar.startOfToday(now)
        switch first {
        case "today": return moment(today, .day, i, j)
        case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: today).map { moment($0, .day, i, j) }
        case "yesterday": return calendar.date(byAdding: .day, value: -1, to: today).map { moment($0, .day, i, j) }
        case "now": return moment(now, .both, i, j)
        case "noon", "midday": return calendar.date(byAdding: .hour, value: 12, to: today).map { moment($0, .time, i, j) }
        case "midnight": return moment(today, .time, i, j)
        case "next", "last", "this":
            // "next friday" is the first one after today, "last friday" the one before, "this friday" today or after.
            let (second, stop) = letters(afterSpaces(j))
            guard let weekday = TallyCalendar.weekdays[second] else { return nil }
            return TallyCalendar.weekday(weekday, from: today, first == "next" ? .after : first == "last" ? .before : .onOrAfter).map { moment($0, .day, i, stop) }
        default:
            break
        }
        if let weekday = TallyCalendar.weekdays[first] {
            return TallyCalendar.weekday(weekday, from: today, .onOrAfter).map { moment($0, .day, i, j) }
        }
        guard let month = TallyCalendar.months[first] else { return nil }
        var k = afterSpaces(j)
        var digits = ""
        while k < end, isDigit(chars[k]), digits.count < 3 {
            digits.append(chars[k])
            k += 1
        }
        guard let day = Int(digits), (1...31).contains(day) else { return nil }
        k = afterOrdinal(k)
        guard k >= end || !(letter(chars[k]) || isDigit(chars[k]) || chars[k] == decimalMark || chars[k] == ":") else { return nil }
        var year = calendar.component(.year, from: now)
        if let found = yearAfter(k) {
            year = found.year
            k = found.stop
        }
        return TallyCalendar.day(year, month, day).map { moment($0, .day, i, k) }
    }

    /// "2026-06-20", "20 June", "9:30am", "14:45", "3pm": a date or a time that starts with digits.
    private func dateDigits(_ i: Int) -> Int? {
        if i > 0, letter(chars[i - 1]) || isDigit(chars[i - 1]) || chars[i - 1] == decimalMark || chars[i - 1] == groupMark { return nil }
        var j = i
        while j < end, isDigit(chars[j]) { j += 1 }
        // ISO 8601: 2026-06-20
        if j - i == 4, j + 5 < end, chars[j] == "-", isDigit(chars[j + 1]), isDigit(chars[j + 2]), chars[j + 3] == "-", isDigit(chars[j + 4]), isDigit(chars[j + 5]),
           j + 6 >= end || !isDigit(chars[j + 6]),
           let year = Int(String(chars[i..<j])), let month = Int(String(chars[(j + 1)...(j + 2)])), let day = Int(String(chars[(j + 4)...(j + 5)])),
           let date = TallyCalendar.day(year, month, day) {
            return moment(date, .day, i, j + 6)
        }
        guard j - i <= 2, j < end else { return nil }
        // A plain number is the usual case: only a colon, am or pm, or a month can follow a date's digits.
        let colon = chars[j] == ":"
        if !colon {
            let at = afterSpaces(afterOrdinal(j))
            guard at < end, at - j <= 4, let letter = chars[at].lowercased().first, "apjfmsond".contains(letter) else { return nil }
        }
        guard let first = Int(String(chars[i..<j])) else { return nil }
        // Only now is today asked for: a plain number never gets this far.
        let calendar = TallyCalendar.calendar
        let today = TallyCalendar.startOfToday()
        // A clock time: 9:30, 14:45:10, 9:30am, 9:30 pm.
        if j + 2 < end, chars[j] == ":", isDigit(chars[j + 1]), isDigit(chars[j + 2]), j + 3 >= end || !isDigit(chars[j + 3]) {
            var k = j + 3
            var hour = first
            let minute = Int(String(chars[(j + 1)...(j + 2)])) ?? 0
            var second = 0
            if k + 2 < end, chars[k] == ":", isDigit(chars[k + 1]), isDigit(chars[k + 2]), k + 3 >= end || !isDigit(chars[k + 3]) {
                second = Int(String(chars[(k + 1)...(k + 2)])) ?? 0
                k += 3
            }
            if let half = meridiem(k) {
                guard (1...12).contains(hour) else { return nil }
                hour = hour % 12 + (half.pm ? 12 : 0)
                k = half.stop
            }
            guard hour < 24, minute < 60, second < 60, k >= end || !(letter(chars[k]) || isDigit(chars[k]) || chars[k] == ":") else { return nil }
            return moment(today, .time, i, k, hour: hour, minute: minute, second: second)
        }
        // 3pm, 3 pm
        if let half = meridiem(j), (1...12).contains(first) {
            return moment(today, .time, i, half.stop, hour: first % 12 + (half.pm ? 12 : 0), minute: 0, second: 0)
        }
        // 20 June, 20th June 2027. "dec" after a number is "as dec", not December.
        guard (1...31).contains(first) else { return nil }
        let (word, stop) = letters(afterSpaces(afterOrdinal(j)))
        guard word != "dec", let month = TallyCalendar.months[word], stop >= end || !isDigit(chars[stop]) else { return nil }
        var year = calendar.component(.year, from: today)
        var k = stop
        if let found = yearAfter(k) {
            year = found.year
            k = found.stop
        }
        return TallyCalendar.day(year, month, first).map { moment($0, .day, i, k) }
    }

    /// A time of day today.
    private func moment(_ today: Date, _ kind: TallyMoment, _ from: Int, _ to: Int, hour: Int, minute: Int, second: Int) -> Int? {
        TallyCalendar.calendar.date(bySettingHour: hour, minute: minute, second: second, of: today).map { moment($0, kind, from, to) }
    }

    private func word(_ i: Int) -> Int {
        var j = i + 1
        while j < end, letter(chars[j]) || isDigit(chars[j]) || "°º²³µ'’".contains(chars[j]) { j += 1 }
        let text = String(chars[i..<j])
        // "US$", "HK$", "CN¥"
        if j < end, chars[j] == "$" || chars[j] == "¥", let code = TallyUnits.currencySigns[text + String(chars[j])] {
            add(.sign(code), i, j + 1)
            return j + 1
        }
        if timesBefore(text) {
            counted = true
            add(.op(.times, "x"), i, i + 1)
            return i + 1
        }
        let whole = compound(i, j)
        add(.word(whole == j ? text : String(chars[i..<whole])), i, whole)
        return whole
    }

    /// Whether a word means anything to the parser. Parentheses with such words only are sums.
    private func known(_ text: String) -> Bool {
        let low = text.lowercased()
        return TallyUnits.find(text) != nil || TallyUnits.currencyWords[low] != nil || TallyUnits.isoCodes.contains(text)
            || TallyUnits.everydayCodes.contains(text) || Self.keywords.contains(low) || Self.opWords[low] != nil
            || Self.scales[low] != nil || Self.percentWords.contains(low) || Self.opPhrases.contains { $0.0.contains(low) }
    }

    /// "$999 (for iPhone 16)": parentheses with a word in them are a comment.
    private func dropWordyParentheses() {
        var stack: [Int] = []
        var drop = IndexSet()
        for (index, raw) in raws.enumerated() {
            guard case .op(let op, _) = raw.piece else { continue }
            if op == .open { stack.append(index) }
            if op == .close, let open = stack.popLast() {
                let wordy = raws[open...index].contains { raw in
                    if case .word(let text) = raw.piece { return !known(text) }
                    return false
                }
                if wordy {
                    drop.insert(integersIn: open...index)
                    colours.append((span(raws[open].from, raw.to), .note))
                }
            }
        }
        guard !drop.isEmpty else { return }
        raws = raws.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
    }

    /// The pieces as tokens, words read in groups for names of more than one word.
    private func tokens() -> [TallyToken] {
        var out: [TallyToken] = []
        remarks = []
        keywordSpans = [:]
        // The operators with something on both sides: "+ $50", and not the sign of "-3".
        var between = Set<Int>()
        var p = 0
        while p < raws.count {
            let raw = raws[p]
            let text = String(chars[raw.from..<raw.to])
            switch raw.piece {
            case .number(let value, let form):
                switch form {
                case .plain: out.append(TallyToken(kind: .number(value), text: text))
                case .percent: out.append(TallyToken(kind: .percent(value), text: text))
                case .multiplier:
                    // "10x zoom lens $300" is one lens.
                    if p + 1 < raws.count, case .word(let next) = raws[p + 1].piece, Self.strengths.contains(next.lowercased()) || isZoom(p + 1), priceAhead(raw.to) {
                        remarks.insert(out.count)
                        colours.append((span(raw.from, raw.to), .word))
                    } else {
                        out.append(TallyToken(kind: .times(value), text: text))
                    }
                }
            case .sign(let code):
                out.append(TallyToken(kind: .unit(TallyUnits.money(code)), text: text, lead: !behind(p)))
                colours.append((span(raw.from, raw.to), .unit))
            case .op(.minus, _) where spaced(raw) && isDash(p, alone: out.isEmpty):
                // "T-shirt - $20", "5-star hotel - $200": the dash only stands between the thing and its price.
                out = []
                remarks = []
                keywordSpans = [:]
                between = []
                if raws[..<p].contains(where: { if case .word(let word) = $0.piece { return Self.deductions.contains(word.lowercased()) } else { return false } }) {
                    out.append(TallyToken(kind: .op(.minus), text: text))
                    colours.append((span(raw.from, raw.to), .op))
                }
            case .op(.divide, _) where out.isEmpty && p > 0 && raw.to < end && letter(chars[raw.to]) && isDigit(chars[raw.from - 1]):
                // "W32/L34 jeans $50"
                break
            case .op(let op, _):
                if op != .open, op != .close, op != .minus || (raw.to < end && chars[raw.to].isWhitespace) { between.insert(out.count) }
                out.append(TallyToken(kind: .op(op), text: text))
                colours.append((span(raw.from, raw.to), .op))
            case .percentSign:
                if case .number(let value)? = out.last?.kind, p > 0, case .number = raws[p - 1].piece {
                    out[out.count - 1] = TallyToken(kind: .percent(value / 100), text: out[out.count - 1].text + text)
                } else {
                    out.append(TallyToken(kind: .percentSign, text: text))
                }
                colours.append((span(raw.from, raw.to), .op))
            case .other:
                out.append(TallyToken(kind: .other, text: text))
            case .reference(let amount), .moment(let amount):
                out.append(TallyToken(kind: .value(amount), text: text))
            case .word:
                let first = out.count
                p += words(at: p, into: &out)
                if out.count > first, case .op? = out.last?.kind { between.insert(first) }
                continue
            }
            p += 1
        }
        return withoutPlaces(out, between)
    }

    /// Whether a word stands right before it: the X of "iPhone X - $50", not that of "2 X - 1".
    private func isNamed(_ p: Int) -> Bool {
        if p > 0, case .word = raws[p - 1].piece { return true }
        return false
    }

    /// "optical zoom", "digital zoom"
    private func isZoom(_ p: Int) -> Bool {
        guard p + 1 < raws.count, case .word(let kind) = raws[p].piece, case .word(let zoom) = raws[p + 1].piece else { return false }
        return ["optical", "digital"].contains(kind.lowercased()) && zoom.lowercased() == "zoom"
    }

    /// Whether a minus comes after nothing but words, one of them with a hyphen in it, and before a price.
    /// After other words it takes away: "Refund - $20".
    private func isDash(_ p: Int, alone: Bool) -> Bool {
        func isMoney(_ k: Int) -> Bool {
            guard k < raws.count else { return false }
            switch raws[k].piece {
            case .sign: return true
            case .word(let word): return TallyUnits.currencyWords[word.lowercased()] != nil || TallyUnits.isoCodes.contains(word) || TallyUnits.everydayCodes.contains(word)
            default: return false
            }
        }
        // "8-hour day - 30 min" takes away: after a number it takes a price to make it a dash.
        guard alone || isMoney(p + 1) || isMoney(p + 2) else { return false }
        for raw in raws[..<p] {
            switch raw.piece {
            case .number: guard raw.to < end, chars[raw.to] == "-" else { return false }
            case .word(let word): if Self.opWords[word.lowercased()] != nil || names.starts(word.lowercased()) || names.ends(word.lowercased()) { return false }
            default: return false
            }
        }
        let from = raws[p].from
        return (max(body, 1)..<max(from - 1, body, 1)).contains { chars[$0] == "-" && !chars[$0 - 1].isWhitespace && !chars[$0 + 1].isWhitespace }
    }

    /// Whether the sign at p is that of the number before it, with no number right after it: "120 €/night for 3 nights".
    private func behind(_ p: Int) -> Bool {
        guard p > 0, case .number = raws[p - 1].piece, afterSpaces(raws[p - 1].to) == raws[p].from else { return false }
        guard p + 1 < raws.count, case .number = raws[p + 1].piece else { return true }
        return afterSpaces(raws[p].to) != raws[p + 1].from
    }

    private func spaced(_ raw: Raw) -> Bool {
        raw.from > 0 && raw.to < end && chars[raw.from - 1].isWhitespace && chars[raw.to].isWhitespace
    }

    /// "4 nights at Hilton x $180": what follows "at" is a comment, so "at" is one too, and the sum
    /// goes on across it. The words before an operator are looked at from right to left. In "$50 at
    /// Nike - shoes" no amount follows, so nothing goes on.
    private func withoutPlaces(_ tokens: [TallyToken], _ between: Set<Int>) -> [TallyToken] {
        guard !remarks.isEmpty, !between.isEmpty else { return tokens }
        var drop = IndexSet()
        for index in between where remarks.contains(index) && amountFollows(tokens, index) {
            var k = index - 1
            while k > 0, case .word(let word) = tokens[k].kind, Self.places.contains(word), remarks.contains(k + 1) {
                // "5 in pipe / 2" is in inches, "$45 in SF" is not, and "10% off lunch" waits for a price.
                if word == "in", case .number = tokens[k - 1].kind, k < 2 || !tokens[k - 2].lead { break }
                if case .percent = tokens[k - 1].kind { break }
                drop.insert(k)
                if let place = keywordSpans[k] { colours.append((place, .word)) }
                k -= 1
            }
        }
        return drop.isEmpty ? tokens : tokens.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
    }

    /// Whether the word after a "/" stands before what it is divided by: "$600 / the guests" with that name,
    /// "$100 / people (4)". In "$120/night for 3 nights" it does not.
    private func dividesLater(_ p: Int) -> Bool {
        guard case .word(let first) = raws[p].piece else { return false }
        // "Apt 4/B", "Zimmer 3/A" are numbers of a flat.
        let from = raws[p].from
        if first.count == 1, from > 1, chars[from - 1] == "/", isDigit(chars[from - 2]) { return false }
        // "$600 / the class (30)": the word before this one has said so.
        if case .word(let before) = raws[p - 1].piece, Self.leadIns.contains(before.lowercased()) { return true }
        for k in (p + 1)..<max(raws.count, p + 1) {
            switch raws[k].piece {
            case .op(let op, _):
                // "$25/person (4)" is for each of four. "$100 / guests (4)" and "1.200 € / Personen (2)" are shared.
                let low = first.lowercased()
                let shared = low == "people" || (low.hasSuffix("s") && !low.hasSuffix("ss"))
                return op == .open && (shared || (chars[from - 1].isWhitespace && !Self.singles.contains(low)))
            case .number:
                // "10/pack 2,50 €" is a price.
                if k + 1 < raws.count, case .sign = raws[k + 1].piece { return false }
                return true
            case .reference: return true
            case .word(let word):
                if Self.opWords[word.lowercased()] != nil { return false }
                if names.starts(word.lowercased()) { return true }
                // "$240 / party size 8", "1200 / class size 30": all of the words say what the 8 are.
                let low = word.lowercased()
                if !Self.leadIns.contains(first.lowercased()) {
                    guard chars[from - 1].isWhitespace, low != "for", !known(word), !Self.singles.contains(first.lowercased()) || low == "size" || low == "count" else { return false }
                }
            default: return Self.leadIns.contains(first.lowercased())
            }
        }
        return false
    }

    /// Whether the "/" at the end comes after "from the smaller to the larger": "$200-300/night" and "2-3 slices
    /// per person" are no sums.
    private func isRange(_ out: [TallyToken]) -> Bool {
        let parts = out.dropLast().filter { !$0.isPrice }.suffix(3).map(\.kind)
        guard parts.count == 3, case .number(let low) = parts[0], case .op(.minus) = parts[1], case .number(let high) = parts[2] else { return false }
        return low < high
    }

    private func amountFollows(_ tokens: [TallyToken], _ index: Int) -> Bool {
        guard index + 1 < tokens.count, case .op(let op) = tokens[index].kind else { return false }
        switch tokens[index + 1].kind {
        case .number, .percent, .times, .value, .op(.open), .op(.minus): return true
        case .unit: return tokens[index + 1].lead || op == .divide
        default: return false
        }
    }

    /// Reads the word at p, and the words after it when they form one name. Returns how many it used.
    private func words(at p: Int, into out: inout [TallyToken]) -> Int {
        var group: [(text: String, raw: Raw)] = []
        var q = p
        while q < raws.count, group.count < 6, case .word(let text) = raws[q].piece {
            group.append((text, raws[q]))
            q += 1
        }
        let lower = group.map { $0.text.lowercased() }
        func colour(_ n: Int, _ kind: TokenKind) { colours.append((span(group[0].raw.from, group[n - 1].raw.to), kind)) }
        func joined(_ n: Int) -> String { group[0..<n].map(\.text).joined(separator: " ") }
        var followsNumber: Bool {
            guard p > 0, case .number = raws[p - 1].piece else { return false }
            return true
        }

        // A name the sheet gave an amount, longest first: "monthly rent". Not straight after a
        // number, where a word is the number's unit: "5 hours".
        if !names.isEmpty, !followsNumber, let found = names.match(lower) {
            out.append(TallyToken(kind: .value(found.amount), text: joined(found.count)))
            colour(found.count, .variable)
            named.append((span(group[0].raw.from, group[found.count - 1].raw.to), found.amount))
            if found.line >= 0 { uses.append(found.line) }
            return found.count
        }

        for (phrase, op) in Self.opPhrases where lower.starts(with: phrase) {
            out.append(TallyToken(kind: .op(op), text: joined(phrase.count)))
            colour(phrase.count, .op)
            return phrase.count
        }
        // A unit the definition sheet made: "3 sprints".
        if names.hasUnits, let unit = names.unit(lower[0]) {
            // "1 dozen = 12" is a number of its own: "2 dozen" is 24.
            if unit.dims.isNone {
                if followsNumber, case .number(let value)? = out.last?.kind {
                    out[out.count - 1] = TallyToken(kind: .number(value * unit.scale), text: out[out.count - 1].text + " " + group[0].text)
                } else {
                    out.append(TallyToken(kind: .number(unit.scale), text: group[0].text))
                }
                colour(1, .number)
                return 1
            }
            out.append(TallyToken(kind: .unit(unit), text: group[0].text))
            colour(1, .unit)
            return 1
        }
        // Units and currency names, longest first: "degrees celsius", "pounds sterling", "sq ft".
        for n in stride(from: min(TallyUnits.longestName, group.count), through: 1, by: -1) {
            let name = joined(n)
            if let code = TallyUnits.currencyWords[name.lowercased()] {
                out.append(TallyToken(kind: .unit(TallyUnits.money(code)), text: name))
                colour(n, .unit)
                return n
            }
            if let unit = TallyUnits.find(n == 1 ? name : name.lowercased()) {
                out.append(TallyToken(kind: .unit(unit), text: name))
                colour(n, .unit)
                return n
            }
        }
        let text = group[0].text
        let low = lower[0]
        // ISO codes: "USD", and the everyday ones in lower case: "usd".
        if text.count == 3, (text == text.uppercased() && TallyUnits.isoCodes.contains(text)) || TallyUnits.everydayCodes.contains(text) {
            out.append(TallyToken(kind: .unit(TallyUnits.money(text.uppercased())), text: text, lead: !behind(p)))
            colour(1, .unit)
            return 1
        }
        let afterNumber: Double? = {
            guard p > 0, case .number(let value, .plain) = raws[p - 1].piece, case .number(let last)? = out.last?.kind, last == value else { return nil }
            return value
        }()
        // "1.2 million", "5 M", "2 bn"
        if let value = afterNumber, let scale = Self.scales[low] ?? (text == "M" ? 1e6 : text == "B" ? 1e9 : nil) {
            out[out.count - 1] = TallyToken(kind: .number(value * scale), text: out[out.count - 1].text + " " + text)
            colour(1, .number)
            return 1
        }
        if Self.percentWords.contains(low) {
            if let value = afterNumber {
                out[out.count - 1] = TallyToken(kind: .percent(value / 100), text: out[out.count - 1].text + " " + text)
            } else {
                out.append(TallyToken(kind: .percentSign, text: text))
            }
            colour(1, .op)
            return 1
        }
        // The X of "iPhone X + $50" is a name: nothing comes after it to multiply by.
        if text == "X", let after = raws[(p + 1)...].first(where: { if case .word = $0.piece { return false } else { return true } }), case .op(let next, _) = after.piece,
           [.plus, .times, .divide].contains(next) || (next == .minus && spaced(after) && isNamed(p) && out.contains(where: \.isNumber)) {
            remarks.insert(out.count)
            colour(1, .word)
            return 1
        }
        // Nor does anything come before it to multiply: "iPhone X $999", "tickets x $45".
        if low == "x", p > 0, out.isEmpty, let next = raws[(p + 1)...].first(where: { if case .word = $0.piece { return false } else { return true } }), case .sign = next.piece {
            remarks.insert(out.count)
            colour(1, .word)
            return 1
        }
        if let op = Self.opWords[low] {
            out.append(TallyToken(kind: .op(op), text: text))
            colour(1, .op)
            return 1
        }
        if Self.keywords.contains(low) {
            keywordSpans[out.count] = span(group[0].raw.from, group[0].raw.to)
            out.append(TallyToken(kind: .word(low), text: text))
            colour(1, .op)
            return 1
        }
        // A word before "/" and a unit is a unit of its own: "3 operations/second".
        if p + 2 < raws.count, case .op(.divide, _) = raws[p + 1].piece, case .word(let after) = raws[p + 2].piece, TallyUnits.find(after) != nil {
            out.append(TallyToken(kind: .custom(text), text: text))
            colour(1, .unit)
            return 1
        }
        // "$180/night": a word that is no unit only says what the price is for.
        if out.count > 1, case .op(.divide)? = out.last?.kind, out[out.count - 2].isNumber || out[out.count - 2].isPrice, !isRange(out), !dividesLater(p) { out.removeLast() }
        // Any other word is a comment.
        remarks.insert(out.count)
        colour(1, .word)
        return 1
    }
}
