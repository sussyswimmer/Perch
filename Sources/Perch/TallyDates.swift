import Foundation

// Dates and clock times on a sheet: "June 20 + 3 weeks", "3 weeks from today", "9:30am + 2h 45m",
// "days between June 1 and June 20". A date is an amount like any other, held as seconds since
// 1970, and shows as a day, a time of day, or both. The clock of another place comes from the
// Launcher's own table of places (LauncherMath.time).

/// What a date or a time shows: "11 July", "3:00 PM", or "11 July, 3:00 PM".
enum TallyMoment { case day, time, both }

/// The calendar, the names of months and days, and how a date reads.
enum TallyCalendar {
    /// Follows the Mac's calendar and time zone as they change.
    static let calendar = Calendar.autoupdatingCurrent

    static let months: [String: Int] = [
        "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "mar": 3, "april": 4, "apr": 4, "may": 5, "june": 6, "jun": 6,
        "july": 7, "jul": 7, "august": 8, "aug": 8, "september": 9, "sep": 9, "sept": 9, "october": 10, "oct": 10,
        "november": 11, "nov": 11, "december": 12, "dec": 12,
    ]

    /// Sunday is 1, as the calendar counts.
    static let weekdays: [String: Int] = [
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
    ]

    /// Every word a date or a time can start with, and their first letters, so other words are passed over quickly.
    static let words: Set<String> = Set(months.keys).union(weekdays.keys).union(["today", "tomorrow", "yesterday", "now", "noon", "midday", "midnight", "next", "last", "this"])
    /// The first three letters of each of those words, as one number, in lower case.
    static let starts: Set<UInt32> = Set(words.compactMap { word -> UInt32? in
        let bytes = Array(word.utf8.prefix(3))
        return bytes.count == 3 ? start(bytes[0], bytes[1], bytes[2]) : nil
    })

    /// Three ASCII letters as one number, whatever their case.
    static func start(_ a: UInt8, _ b: UInt8, _ c: UInt8) -> UInt32 {
        UInt32(a | 0x20) << 16 | UInt32(b | 0x20) << 8 | UInt32(c | 0x20)
    }

    enum Direction { case after, before, onOrAfter }

    /// A day of a month, or nil when the month has no such day (February 30).
    static func day(_ year: Int, _ month: Int, _ day: Int) -> Date? {
        guard (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.day, from: date) == day else { return nil }
        return date
    }

    /// The nearest such day of the week after a day, before it, or on it.
    static func weekday(_ weekday: Int, from today: Date, _ direction: Direction) -> Date? {
        let now = calendar.component(.weekday, from: today)
        var ahead = (weekday - now + 7) % 7
        switch direction {
        case .after: if ahead == 0 { ahead = 7 }
        case .before: ahead = ahead == 0 ? -7 : ahead - 7
        case .onOrAfter: break
        }
        return calendar.date(byAdding: .day, value: ahead, to: today)
    }

    /// The part of the calendar a unit of time moves a date by, when it is one of the calendar's own.
    static func component(for unit: TallyUnit) -> Calendar.Component? {
        switch unit.name {
        case "days": return .day
        case "weeks": return .weekOfYear
        case "months": return .month
        case "years": return .year
        default: return nil
        }
    }

    private static let lock = NSLock()
    private static var today: (second: Int, day: Date)?
    private static let isoDay: ISO8601DateFormatter = {
        let made = ISO8601DateFormatter()
        made.formatOptions = [.withFullDate]
        return made
    }()
    private static let isoTime = ISO8601DateFormatter()

    /// The start of today. Every date on a sheet asks for it, so it is kept for the rest of the second.
    static func startOfToday(_ now: Date = Date()) -> Date {
        let second = Int(now.timeIntervalSinceReferenceDate)
        lock.lock()
        defer { lock.unlock() }
        if let today, today.second == second { return today.day }
        let day = calendar.startOfDay(for: now)
        today = (second, day)
        return day
    }

    /// 2026-06-20, or the day with the time and the zone. The formatters are kept: making one
    /// costs more than a whole sheet.
    static func iso(_ date: Date, day: Bool) -> String {
        let formatter = day ? isoDay : isoTime
        lock.lock()
        defer { lock.unlock() }
        let zone = calendar.timeZone
        if formatter.timeZone != zone { formatter.timeZone = zone }
        return formatter.string(from: date)
    }

    private static var formatters: [String: DateFormatter] = [:]
    private static var timeFormats: [String: String] = [:]

    /// Formatters are kept: making one for each answer would cost more than the sum itself.
    private static func formatter(_ format: String, _ locale: Locale) -> DateFormatter {
        let key = locale.identifier + "|" + format
        lock.lock()
        defer { lock.unlock() }
        if let found = formatters[key] { return found }
        let made = DateFormatter()
        made.locale = locale
        made.dateFormat = format
        formatters[key] = made
        return made
    }

    /// The locale's own clock, 3:00 PM or 15:00, with a plain space before AM and PM so the
    /// answer reads back as typed.
    private static func timeFormat(_ locale: Locale) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let found = timeFormats[locale.identifier] { return found }
        let made = (DateFormatter.dateFormat(fromTemplate: "jmm", options: 0, locale: locale) ?? "HH:mm")
            .replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
        timeFormats[locale.identifier] = made
        return made
    }

    /// "11 July", with the year when it is not this one; "3:00 PM"; or both.
    static func show(_ seconds: Double, _ moment: TallyMoment, locale: Locale) -> String {
        let date = Date(timeIntervalSince1970: seconds)
        let time = { formatter(timeFormat(locale), locale).string(from: date) }
        if moment == .time { return time() }
        let thisYear = calendar.component(.year, from: date) == calendar.component(.year, from: Date())
        let day = formatter(thisYear ? "d MMMM" : "d MMMM yyyy", locale).string(from: date)
        return moment == .day ? day : day + ", " + time()
    }
}

extension TallyEngine {
    /// Today, as a day.
    var today: TallyAmount {
        TallyAmount(base: TallyCalendar.startOfToday().timeIntervalSince1970, moment: .day)
    }

    /// A date or a time plus or minus a length of time, or the time from one date to another.
    func addMoment(_ a: TallyAmount, _ b: TallyAmount, subtract: Bool) -> TallyAmount? {
        guard a.form == .plain, b.form == .plain else { return nil }
        if a.moment != nil, b.moment != nil { return subtract ? span(from: b, to: a) : nil }
        if a.moment != nil { return shifted(a, by: b, sign: subtract ? -1 : 1) }
        return subtract ? nil : shifted(b, by: a, sign: 1)
    }

    /// A date moved by a length of time. Days, weeks, months and years follow the calendar, so
    /// January 31 and a month is the last day of February, and a day is a day across a clock change.
    func shifted(_ moment: TallyAmount, by length: TallyAmount, sign: Double) -> TallyAmount? {
        guard moment.moment != nil, length.moment == nil, length.dims == .time, let unit = length.unit, length.base.isFinite else { return nil }
        let calendar = TallyCalendar.calendar
        let date = Date(timeIntervalSince1970: moment.base)
        var out = moment
        let count = value(of: length, in: unit) * sign
        if let component = TallyCalendar.component(for: unit), count == count.rounded(), abs(count) < 1_000_000,
           let moved = calendar.date(byAdding: component, value: Int(count), to: date) {
            out.base = moved.timeIntervalSince1970
            return out
        }
        let seconds = sign * length.base
        if seconds.truncatingRemainder(dividingBy: 86_400) == 0, abs(seconds) < 86_400 * 1_000_000,
           let moved = calendar.date(byAdding: .day, value: Int(seconds / 86_400), to: date) {
            out.base = moved.timeIntervalSince1970
            return out
        }
        out.base += seconds
        // A day moved by hours has a time of day now.
        if out.moment == .day { out.moment = .both }
        return out
    }

    /// The time from one date to another: days between days, hours when a time of day is involved.
    func span(from start: TallyAmount, to end: TallyAmount) -> TallyAmount? {
        guard let first = start.moment, let second = end.moment else { return nil }
        if first == .day, second == .day, let day = TallyUnits.find("day") {
            let calendar = TallyCalendar.calendar
            let from = calendar.startOfDay(for: Date(timeIntervalSince1970: start.base))
            let to = calendar.startOfDay(for: Date(timeIntervalSince1970: end.base))
            let days = calendar.dateComponents([.day], from: from, to: to).day ?? Int(((end.base - start.base) / 86_400).rounded())
            return amount(Double(days), in: day)
        }
        return amount((end.base - start.base) / 3600, in: TallyUnits.hour)
    }

    /// "days between June 1 and June 20", "weeks until June 20": the time between two dates in a unit.
    func between(_ start: TallyAmount, _ end: TallyAmount, in unit: TallyAmount, absolute: Bool) -> TallyAmount? {
        guard let target = unit.unit, target.dims == .time, var found = span(from: start, to: end) else { return nil }
        if absolute { found.base = abs(found.base) }
        return convert(found, to: target)
    }

    /// "3 weeks from today", "3 days after June 20".
    func after(_ length: TallyAmount, _ moment: TallyAmount) -> TallyAmount? {
        guard length.moment == nil, moment.moment != nil else { return nil }
        return shifted(moment, by: length, sign: 1)
    }

    /// "2 weeks before June 20".
    func before(_ length: TallyAmount, _ moment: TallyAmount) -> TallyAmount? {
        guard length.moment == nil, moment.moment != nil else { return nil }
        return shifted(moment, by: length, sign: -1)
    }

    /// "3 weeks ago": a day when the length is whole days, otherwise a day and a time.
    func ago(_ length: TallyAmount) -> TallyAmount? {
        guard length.moment == nil, length.dims == .time, length.base.isFinite else { return nil }
        let whole = length.base.truncatingRemainder(dividingBy: 86_400) == 0
        return shifted(whole ? today : TallyAmount(base: Date().timeIntervalSince1970, moment: .both), by: length, sign: -1)
    }

    /// "workdays between June 1 and June 13": Mondays to Fridays from the first day up to the last.
    func workdays(_ start: TallyAmount, _ end: TallyAmount) -> TallyAmount? {
        guard start.moment != nil, end.moment != nil, let day = TallyUnits.find("day") else { return nil }
        let calendar = TallyCalendar.calendar
        var from = calendar.startOfDay(for: Date(timeIntervalSince1970: min(start.base, end.base)))
        let to = calendar.startOfDay(for: Date(timeIntervalSince1970: max(start.base, end.base)))
        var count = 0
        var steps = 0
        while from < to, steps < 100_000 {
            let weekday = calendar.component(.weekday, from: from)
            if weekday != 1, weekday != 7 { count += 1 }
            guard let next = calendar.date(byAdding: .day, value: 1, to: from) else { break }
            from = next
            steps += 1
        }
        return amount(Double(count), in: day)
    }

    /// "1700000000 as date": seconds since 1970, or milliseconds when the number is that large.
    func asDate(_ a: TallyAmount) -> TallyAmount? {
        if a.moment != nil {
            var out = a
            out.base = TallyCalendar.calendar.startOfDay(for: Date(timeIntervalSince1970: a.base)).timeIntervalSince1970
            out.moment = .day
            return out
        }
        guard a.isBare, a.base.isFinite, abs(a.base) < 1e14 else { return nil }
        return TallyAmount(base: abs(a.base) >= 1e11 ? a.base / 1000 : a.base, moment: .both)
    }

    /// "now as unix": seconds since 1970.
    func asUnix(_ a: TallyAmount) -> TallyAmount? {
        guard a.moment != nil, a.base.isFinite, abs(a.base) < 1e14 else { return nil }
        return TallyAmount(base: a.base.rounded(), text: String(Int64(a.base.rounded())))
    }

    /// "June 20 as iso": 2026-06-20, with the time and the zone when there is a time of day.
    func asISO(_ a: TallyAmount) -> TallyAmount? {
        guard let moment = a.moment, a.base.isFinite else { return nil }
        return TallyAmount(base: a.base, text: TallyCalendar.iso(Date(timeIntervalSince1970: a.base), day: moment == .day))
    }

    /// "time in Tokyo", "3pm London in Tokyo": the clock of another place, from the Launcher's
    /// table of places. Only on the main thread, where that table lives, and only for a line that
    /// names the time or reads as a time of day.
    /// True for a line with the word "time" in it, in any case. Read byte by byte: this runs for
    /// every line of a sheet.
    private static func saysTime(_ text: String) -> Bool {
        var step = 0
        for byte in text.utf8 {
            let low = byte | 0x20
            switch step {
            case 0: step = low == 0x74 ? 1 : 0
            case 1: step = low == 0x69 ? 2 : (low == 0x74 ? 1 : 0)
            case 2: step = low == 0x6D ? 3 : (low == 0x74 ? 1 : 0)
            default:
                if low == 0x65 { return true }
                step = low == 0x74 ? 1 : 0
            }
        }
        return false
    }

    func zoneClock(_ text: String, _ result: LineResult) -> LineResult? {
        guard result.kind == .calc else { return nil }
        let timed = result.amount?.moment == .time
        guard timed || Self.saysTime(text), Thread.isMainThread else { return nil }
        let query = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard query.count >= 4, query.count < 80 else { return nil }
        let clock = timed && (query.contains(" in ") || query.contains(" to "))
        guard clock || query.hasPrefix("time ") || query.hasSuffix(" time") || query.contains("the time ") else { return nil }
        guard let found = MainActor.assumeIsolated({ LauncherMath.time(query) }) else { return nil }
        return LineResult(id: result.id, kind: .calc, value: nil, answer: found.text, copy: found.copy, tokens: result.tokens, worked: true)
    }
}
