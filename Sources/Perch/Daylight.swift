import AppKit
import Foundation

// Daylight: how far through the day, or any range of hours set for it, it is now.
// Its state lives here, outside any view, so the tile, the menu bar, the notch and the
// self-check all read the same numbers.

/// A day of the week, numbered the way Calendar numbers them (Sunday is 1).
enum Weekday: Int, Codable, CaseIterable, Identifiable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    var id: Int { rawValue }

    /// The short name the automation links use: mon, tue and so on.
    var code: String { ["sun", "mon", "tue", "wed", "thu", "fri", "sat"][rawValue - 1] }

    /// The day's name in the language of the Mac.
    var title: String { Calendar.current.weekdaySymbols[rawValue - 1] }

    /// The week as the range editor lists it: Sunday first where the calendar starts on Sunday,
    /// Monday first everywhere else.
    static func week(_ calendar: Calendar = .current) -> [Weekday] {
        calendar.firstWeekday == 1 ? allCases : Array(allCases.dropFirst()) + [.sunday]
    }
}

/// A time on the clock, without a day.
struct ClockTime: Codable, Hashable, Comparable {
    var hour: Int
    var minute: Int

    /// Minutes since midnight.
    var minutes: Int { hour * 60 + minute }

    static func < (a: ClockTime, b: ClockTime) -> Bool { a.minutes < b.minutes }
}

extension ClockTime {
    /// Reads "9:00", "09:00" or "17:30". Anything else is nil.
    init?(text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1].count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.init(hour: hour, minute: minute)
    }
}

/// The hours a range covers on one day.
struct DaySpan: Codable, Hashable {
    var on: Bool = true
    var start = ClockTime(hour: 9, minute: 0)
    /// At or before the start: the range ends the next day. The same time as the start is a full day.
    var end = ClockTime(hour: 17, minute: 0)
}

/// One named range of hours, such as a workday, with the same hours every day or its own for each weekday.
struct DayRange: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name = "Workday"
    var enabled = true
    var sameEveryDay = true
    var everyDay = DaySpan()
    /// The hours of each weekday, keyed by Weekday.rawValue. A day with no entry is off.
    var perDay: [Int: DaySpan] = [:]
    /// A Shortcuts shortcut to run when the range ends. Empty is none.
    var shortcutAtEnd = ""

    /// The hours on a weekday, or nil when the range is off that day.
    func span(on weekday: Int) -> DaySpan? {
        let span = sameEveryDay ? everyDay : (perDay[weekday] ?? DaySpan(on: false))
        return span.on ? span : nil
    }
}

/// A range for one stretch of time only, added by a perch://daylight/add link and removed once it is over.
struct OneOffRange: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var name: String
    var start: Date
    var end: Date
}

/// The drawings the menu bar readout can show.
enum DaylightStyle: String, Codable, CaseIterable { case pie, ring, dots, bar, thinBar, hours, battery }

/// The words beside or inside a drawing.
enum DaylightText: String, Codable, CaseIterable { case none, percent, time, minutes }

struct DaylightSettings: Codable, Equatable {
    var enabled = true
    var ranges: [DayRange] = [DayRange(id: "day", name: "Day", everyDay: DaySpan(start: .init(hour: 8, minute: 0), end: .init(hour: 22, minute: 0)))]
    /// False shows the time that has passed instead of the time left.
    var remaining = true
    /// The extra menu bar item. Off by default, as Perch already has its own icon there.
    var menuBar = false
    var menuStyle = DaylightStyle.pie
    var menuGraphic = true
    var menuText = DaylightText.percent
    var showWhileIdle = true
    var noticeAtEnd = false
}

// A settings file from an older Perch lacks the keys added since. Each missing or unreadable key
// takes its default instead of throwing the whole file away.
extension DaySpan {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = DaySpan()
        on = c.daylightValue(.on, or: base.on)
        start = c.daylightValue(.start, or: base.start)
        end = c.daylightValue(.end, or: base.end)
    }
}

extension DayRange {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = DayRange()
        id = c.daylightValue(.id, or: base.id)
        name = c.daylightValue(.name, or: base.name)
        enabled = c.daylightValue(.enabled, or: base.enabled)
        sameEveryDay = c.daylightValue(.sameEveryDay, or: base.sameEveryDay)
        everyDay = c.daylightValue(.everyDay, or: base.everyDay)
        perDay = c.daylightValue(.perDay, or: base.perDay)
        shortcutAtEnd = c.daylightValue(.shortcutAtEnd, or: base.shortcutAtEnd)
    }
}

extension DaylightSettings {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = DaylightSettings()
        enabled = c.daylightValue(.enabled, or: base.enabled)
        ranges = c.daylightValue(.ranges, or: base.ranges)
        remaining = c.daylightValue(.remaining, or: base.remaining)
        menuBar = c.daylightValue(.menuBar, or: base.menuBar)
        menuStyle = c.daylightValue(.menuStyle, or: base.menuStyle)
        menuGraphic = c.daylightValue(.menuGraphic, or: base.menuGraphic)
        menuText = c.daylightValue(.menuText, or: base.menuText)
        showWhileIdle = c.daylightValue(.showWhileIdle, or: base.showWhileIdle)
        noticeAtEnd = c.daylightValue(.noticeAtEnd, or: base.noticeAtEnd)
    }
}

private extension KeyedDecodingContainer {
    func daylightValue<Value: Decodable>(_ key: Key, or fallback: Value) -> Value {
        ((try? decodeIfPresent(Value.self, forKey: key)) ?? nil) ?? fallback
    }
}

/// The range in progress at one moment.
struct DaylightNow: Equatable {
    let rangeID: String
    let name: String
    let start: Date
    let end: Date
    /// Share of the range that has passed, 0 to 1.
    let fraction: Double
    var left: TimeInterval { end.timeIntervalSince(start) * (1 - fraction) }
    var done: TimeInterval { end.timeIntervalSince(start) * fraction }
}

/// What a Daylight view shows: the range in progress, or what comes next, or that Daylight is off.
struct DaylightState {
    var off = false
    var now: DaylightNow?
    var nextName: String?
    var next: Date?
    /// The end of the next range, when it is known, so an idle tile can size its dots.
    var nextEnd: Date?
}

@MainActor
final class Daylight: ObservableObject {
    static let shared = Daylight()

    /// One stretch of time a range covers: real dates, worked out from the clock times of one day.
    struct Occurrence: Equatable {
        let rangeID: String
        let name: String
        let start: Date
        let end: Date
    }

    @Published var settings: DaylightSettings {
        didSet {
            guard settings != oldValue, !demo else { return }
            StoredJSON.save(settings, key: "daylight.settings")
            // What ended until now ended by the hours that held until now.
            report(at: Date(), oldValue, oneOffs)
            apply()
        }
    }
    @Published private(set) var now: DaylightNow?
    /// When the next range starts, and its name.
    @Published private(set) var next: Date?
    @Published private(set) var nextName: String?
    /// Midnight before now. It changes with the date, so the words that say "today" are drawn again.
    @Published private(set) var today: Date?
    @Published var oneOffs: [OneOffRange] {
        didSet {
            guard oneOffs != oldValue, !demo else { return }
            StoredJSON.save(oneOffs, key: "daylight.oneOffs")
            report(at: Date(), settings, oldValue)
            apply()
        }
    }

    let calendar = Calendar.autoupdatingCurrent
    /// True once start() has run. The timers, the menu bar item and the file for shortcuts exist
    /// only then, so a snapshot run never touches them.
    private(set) var running = false
    private var demo = false
    /// The minute tick while a range is going, or the one timer for the next start while none is.
    private var timer: Timer?
    /// A timer for the exact end, set once less than a minute is left.
    private var endTimer: Timer?
    /// The last moment looked at for ranges that ended.
    private var looked = Date()
    /// The last ends that were announced, so a clock that is set back a little does not announce them again.
    /// An older Perch kept only one, as a text.
    private var ended = UserDefaults.standard.stringArray(forKey: "daylight.lastEnded") ?? UserDefaults.standard.string(forKey: "daylight.lastEnded").map { [$0] } ?? []
    private var lastFile: Data?

    /// Where a shortcut can read the progress: Get File, then Get Dictionary.
    static var fileURL: URL { LayoutStore.directory.appendingPathComponent("daylight.json") }
    static let endedName = "dev.perch.Perch.daylightEnded"
    /// An end longer ago than this gets no notice and runs no shortcut.
    private static let fresh: TimeInterval = 15 * 60

    private init() {
        settings = StoredJSON.load("daylight.settings") ?? DaylightSettings()
        oneOffs = StoredJSON.load("daylight.oneOffs") ?? []
        apply()
    }

    // MARK: Scheduler

    /// Starts keeping the numbers up to date. Called once at launch.
    func start() {
        guard !running, !demo else { return }
        running = true
        // A range that ended while Perch was opened again, or updated, still counts.
        let date = Date()
        looked = min(date, max(UserDefaults.standard.object(forKey: "daylight.looked") as? Date ?? date, date.addingTimeInterval(-Self.fresh)))
        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Daylight.shared.apply() }
            }
        }
        // A timer does not count the time the Mac sleeps, so every way back works the numbers out again.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Daylight.shared.apply() }
            }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Daylight.shared.apply() }
        }
        apply()
    }

    /// Works out the range in progress and the next start again, and sets the timers for what comes next.
    func apply() {
        timer?.invalidate()
        timer = nil
        endTimer?.invalidate()
        endTimer = nil
        guard !demo else { return }
        let date = Date()
        report(at: date, settings, oneOffs)
        // One-off ranges that are over are dropped; setting the list calls this again. Before start()
        // they stay: one that ended while Perch was opened again is still to be told.
        let live = running ? oneOffs.filter { $0.end > date } : oneOffs
        if live != oneOffs {
            oneOffs = live
            return
        }
        if settings.enabled {
            refresh(at: date)
            if running { schedule(from: date) }
        } else {
            if now != nil { now = nil }
            if next != nil { next = nil }
            if nextName != nil { nextName = nil }
        }
        if running {
            writeFile()
            DaylightBar.shared.apply()
        }
    }

    private func refresh(at date: Date) {
        let midnight = calendar.startOfDay(for: date)
        if today != midnight { today = midnight }
        let found = Self.current(at: date, ranges: settings.ranges, oneOffs: oneOffs, calendar: calendar)
        if found != now { now = found }
        let coming = Self.upcoming(after: date, ranges: settings.ranges, oneOffs: oneOffs, calendar: calendar)
        if next != coming?.start { next = coming?.start }
        if nextName != coming?.name { nextName = coming?.name }
    }

    private func schedule(from date: Date) {
        if let now {
            // On the next whole minute, then once a minute, also while the screen is locked or dark:
            // other ranges can begin and end behind this one, and a shortcut can read the file.
            let minute = calendar.nextDate(after: date, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? date.addingTimeInterval(60)
            timer = Self.timer(at: minute, every: 60) { Daylight.shared.apply() }
            if now.end.timeIntervalSince(date) < 61 { armEnd(now) }
        } else if let next {
            // Nothing is going: no tick, one timer for the next start.
            timer = Self.timer(at: next, every: 0) { Daylight.shared.apply() }
        }
    }

    private func armEnd(_ now: DaylightNow) {
        endTimer = Self.timer(at: now.end, every: 0, tolerance: 0) { Daylight.shared.apply() }
    }

    private static func timer(at date: Date, every interval: TimeInterval, tolerance: TimeInterval = 1, action: @escaping @MainActor () -> Void) -> Timer {
        // A hair after the moment, so the clock already reads the new minute or the end when it fires.
        let timer = Timer(fire: date.addingTimeInterval(0.05), interval: interval, repeats: interval > 0) { _ in
            MainActor.assumeIsolated { action() }
        }
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    // MARK: When a range ends

    /// Announces every range that ended since the last look, whether it was the one shown or not, once
    /// and in the order they ended. The hours are given, because the end of a range that was changed
    /// since belongs to the hours it had.
    private func report(at date: Date, _ settings: DaylightSettings, _ oneOffs: [OneOffRange]) {
        guard running else { return }
        let since = looked
        looked = date
        UserDefaults.standard.set(date, forKey: "daylight.looked")
        guard settings.enabled else { return }
        func key(_ one: Occurrence) -> String { one.rangeID + "@" + String(Int(one.end.timeIntervalSince1970)) }
        // An end told while the clock ran far ahead is still to come once the clock is right.
        let ahead = date.timeIntervalSince1970 + Self.fresh
        ended.removeAll { (Double($0.split(separator: "@").last ?? "") ?? 0) > ahead }
        let over = Self.ended(after: since, through: date, ranges: settings.ranges, oneOffs: oneOffs, calendar: calendar)
            .filter { !ended.contains(key($0)) }
        guard !over.isEmpty else { return }
        ended = (ended + over.map(key)).suffix(60)
        UserDefaults.standard.set(ended, forKey: "daylight.lastEnded")
        let iso = ISO8601DateFormatter()
        for one in over {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name(Self.endedName), object: nil,
                userInfo: ["name": one.name, "id": one.rangeID, "end": iso.string(from: one.end)], deliverImmediately: true
            )
        }
        // An end the Mac slept through long ago is told to those who listen, with its time, but it gets
        // no notice and runs no shortcut.
        let recent = over.filter { date.timeIntervalSince($0.end) < Self.fresh }
        guard !recent.isEmpty else { return }
        if settings.noticeAtEnd {
            NoticeCenter.shared.post(.info(symbol: "sun.horizon.fill", title: Self.overLine(recent.map(\.name)), detail: afterLine(at: date)), hold: 4)
        }
        for one in recent {
            if let range = settings.ranges.first(where: { $0.id == one.rangeID }), !range.shortcutAtEnd.isEmpty {
                ShortcutsRunner.run(range.shortcutAtEnd)
            }
        }
    }

    /// "Workday is over", or "Workday and Gym are over" when they end together.
    nonisolated static func overLine(_ names: [String]) -> String {
        let names = names.map { $0.isEmpty ? "Untitled" : $0 }
        guard let last = names.last, names.count > 1 else { return (names.first ?? "") + " is over" }
        return names.dropLast().joined(separator: ", ") + " and " + last + " are over"
    }

    /// What follows an end, for the notice: the range that has begun, or the next one today.
    private func afterLine(at date: Date) -> String {
        if let going = Self.current(at: date, ranges: settings.ranges, oneOffs: oneOffs, calendar: calendar) {
            return "Now: " + going.name
        }
        if let coming = Self.upcoming(after: date, ranges: settings.ranges, oneOffs: oneOffs, calendar: calendar),
           calendar.isDate(coming.start, inSameDayAs: date) {
            return "Next: " + coming.name + " " + DaylightFormat.clock(coming.start)
        }
        return "Nothing more today"
    }

    // MARK: For a shortcut to read

    private func writeFile() {
        var object: [String: Any] = ["active": now != nil]
        let iso = ISO8601DateFormatter()
        if let now {
            object["name"] = now.name
            object["fraction"] = (now.fraction * 100).rounded() / 100
            object["leftMinutes"] = DaylightFormat.wholeMinutes(now, remaining: true)
            object["start"] = iso.string(from: now.start)
            object["end"] = iso.string(from: now.end)
        }
        if let next, let nextName {
            object["next"] = iso.string(from: next)
            object["nextName"] = nextName
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), data != lastFile else { return }
        lastFile = data
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: perch://daylight links

    /// on, off, set and add, from the one handler Perch has for perch:// links (MusicExtras.swift).
    func handle(url: URL) {
        guard !demo, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        var items: [String: String] = [:]
        for item in parts.queryItems ?? [] {
            if let value = item.value { items[item.name.lowercased()] = value }
        }
        let command = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let index = items["range"].flatMap { Self.index(of: $0, in: settings.ranges) }
        switch command {
        case "on", "off":
            guard let index else { return complain("No range is named " + (items["range"] ?? "in the link")) }
            settings.ranges[index].enabled = command == "on"
        case "set":
            guard let index else { return complain("No range is named " + (items["range"] ?? "in the link")) }
            guard let start = items["start"].flatMap(ClockTime.init(text:)), let end = items["end"].flatMap(ClockTime.init(text:)) else {
                return complain("Give start and end as 09:00 and 17:30")
            }
            guard let days = Self.days(items["days"] ?? "all") else { return complain("Give days as mon,tue,wed or all") }
            var range = settings.ranges[index]
            let span = DaySpan(on: true, start: start, end: end)
            if days.count == 7 {
                range.sameEveryDay = true
                range.everyDay = span
            } else {
                if range.sameEveryDay {
                    // The days not named keep the hours they had.
                    for day in Weekday.allCases { range.perDay[day.rawValue] = range.everyDay }
                    range.sameEveryDay = false
                }
                for day in days { range.perDay[day.rawValue] = span }
            }
            settings.ranges[index] = range
        case "add":
            guard let start = items["start"].flatMap(ClockTime.init(text:)), let end = items["end"].flatMap(ClockTime.init(text:)) else {
                return complain("Give start and end as 19:00 and 21:00")
            }
            let name = String((items["name"] ?? "").trimmingCharacters(in: .whitespaces).prefix(40))
            let date = Date()
            let today = calendar.startOfDay(for: date)
            func occurrence(on day: Date) -> (Date, Date)? {
                guard let from = calendar.date(bySettingHour: start.hour, minute: start.minute, second: 0, of: day),
                      let endDay = end <= start ? calendar.date(byAdding: .day, value: 1, to: day) : day,
                      let to = calendar.date(bySettingHour: end.hour, minute: end.minute, second: 0, of: endDay) else { return nil }
                return (from, to)
            }
            // Today, or tomorrow once today's has passed.
            guard var span = occurrence(on: today) else { return }
            if span.1 <= date, let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), let later = occurrence(on: tomorrow) { span = later }
            var list = oneOffs.filter { $0.end > date }
            list.append(OneOffRange(name: name.isEmpty ? "Range" : name, start: span.0, end: span.1))
            // A link opened again and again cannot pile them up.
            oneOffs = Array(list.suffix(20))
        default:
            complain("Use on, off, set or add")
        }
    }

    /// A link that names a range: "perch://daylight/on?range=Work%20%26%20Study". Everything but plain
    /// letters and digits is coded, so the name comes back as it is, whatever is in it.
    nonisolated static func link(_ command: String, range name: String) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return "perch://daylight/" + command + "?range=" + (name.addingPercentEncoding(withAllowedCharacters: plain) ?? "")
    }

    /// The range a link names: the one of just that name, or else one that differs only in capitals
    /// and in spaces around it.
    nonisolated static func index(of name: String, in ranges: [DayRange]) -> Int? {
        func bare(_ text: String) -> String { text.trimmingCharacters(in: .whitespaces) }
        return ranges.firstIndex { $0.name == name }
            ?? ranges.firstIndex { bare($0.name).compare(bare(name), options: .caseInsensitive) == .orderedSame }
    }

    /// Weekdays from "mon,tue,wed" or "all".
    nonisolated static func days(_ text: String) -> [Weekday]? {
        let words = text.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if words == ["all"] { return Weekday.allCases }
        let found = words.compactMap { word in Weekday.allCases.first { $0.code == String(word.prefix(3)) } }
        return found.isEmpty || found.count != words.count ? nil : Array(Set(found)).sorted { $0.rawValue < $1.rawValue }
    }

    private func complain(_ detail: String) {
        NoticeCenter.shared.post(.info(symbol: "sun.horizon.fill", title: "Daylight did not follow the link", detail: detail), hold: 4)
    }

    // MARK: For the views

    /// The range a view shows: the one in progress, or the range with the given id alone (a tile pinned to it).
    func state(for rangeID: String?, at date: Date = Date()) -> DaylightState {
        guard settings.enabled else { return DaylightState(off: true) }
        guard let rangeID, !demo, let range = settings.ranges.first(where: { $0.id == rangeID }) else {
            return DaylightState(now: now, nextName: nextName, next: next)
        }
        let going = Self.current(at: date, ranges: [range], oneOffs: [], calendar: calendar)
        let coming = Self.upcoming(after: date, ranges: [range], oneOffs: [], calendar: calendar)
        return DaylightState(now: going, nextName: coming?.name ?? range.name, next: coming?.start, nextEnd: coming?.end)
    }

    /// A fixed workday at 63 percent with a gym session next, for snapshots. Nothing is saved.
    func showDemo() {
        demo = true
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: today) ?? today
        let end = calendar.date(bySettingHour: 17, minute: 30, second: 0, of: today) ?? today
        now = DaylightNow(rangeID: "demo", name: "Workday", start: start, end: end, fraction: 0.63)
        next = calendar.date(bySettingHour: 18, minute: 30, second: 0, of: today)
        nextName = "Gym"
    }

    // MARK: Engine

    /// The occurrences of the enabled ranges that start on the given days, counted from the day of date.
    nonisolated static func occurrences(of ranges: [DayRange], around date: Date, days: ClosedRange<Int>, calendar: Calendar) -> [Occurrence] {
        let today = calendar.startOfDay(for: date)
        var found: [Occurrence] = []
        for offset in days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            for range in ranges where range.enabled {
                guard let span = range.span(on: weekday),
                      let start = moment(span.start, on: day, calendar: calendar) else { continue }
                // An end at or before the start falls on the next day, so the same time is a full day.
                let endDay = span.end <= span.start ? calendar.date(byAdding: .day, value: 1, to: day) : day
                guard let endDay, let end = moment(span.end, on: endDay, calendar: calendar), end > start else { continue }
                found.append(Occurrence(rangeID: range.id, name: range.name, start: start, end: end))
            }
        }
        return found
    }

    /// A clock time on a day, found through the calendar so that a daylight saving change on that
    /// day moves it the way a wall clock moves, never by adding seconds to midnight.
    nonisolated private static func moment(_ time: ClockTime, on day: Date, calendar: Calendar) -> Date? {
        let start = calendar.startOfDay(for: day)
        if time.hour == 0, time.minute == 0 { return start }
        return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: start)
    }

    /// The range in progress at date. A one-off range comes first; among the rest, the one that
    /// started last wins, and on the same start the one higher in the list.
    nonisolated static func current(at date: Date, ranges: [DayRange], oneOffs: [OneOffRange], calendar: Calendar) -> DaylightNow? {
        let active = { (start: Date, end: Date) in start <= date && date < end }
        let pick: Occurrence?
        if let oneOff = oneOffs.filter({ active($0.start, $0.end) }).max(by: { $0.start < $1.start }) {
            pick = Occurrence(rangeID: oneOff.id, name: oneOff.name, start: oneOff.start, end: oneOff.end)
        } else {
            // Yesterday's ranges count: 21:00 to 02:00 is still going at 01:00.
            pick = occurrences(of: ranges, around: date, days: -1...1, calendar: calendar)
                .filter { active($0.start, $0.end) }
                .max(by: { $0.start < $1.start })
        }
        guard let pick else { return nil }
        let length = pick.end.timeIntervalSince(pick.start)
        let fraction = length > 0 ? min(max(date.timeIntervalSince(pick.start) / length, 0), 1) : 1
        return DaylightNow(rangeID: pick.rangeID, name: pick.name, start: pick.start, end: pick.end, fraction: fraction)
    }

    /// The ranges that ended after one moment and up to another, in the order they ended. A range
    /// that others hide counts too. More than a week is not looked back.
    nonisolated static func ended(after from: Date, through to: Date, ranges: [DayRange], oneOffs: [OneOffRange], calendar: Calendar) -> [Occurrence] {
        guard from < to else { return [] }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        // One day more, for a range that runs past midnight or a full day long.
        var all = occurrences(of: ranges, around: to, days: -(min(max(days, 0), 7) + 1)...0, calendar: calendar)
        all += oneOffs.map { Occurrence(rangeID: $0.id, name: $0.name, start: $0.start, end: $0.end) }
        return all.filter { from < $0.end && $0.end <= to }.sorted { ($0.end, $0.start) < ($1.end, $1.start) }
    }

    /// When the next range starts after date.
    nonisolated static func nextStart(after date: Date, ranges: [DayRange], calendar: Calendar) -> Date? {
        upcoming(after: date, ranges: ranges, oneOffs: [], calendar: calendar)?.start
    }

    /// The range that starts next after date, one-off ranges included. A week and a day ahead is
    /// far enough for a range that is on one weekday only.
    nonisolated static func upcoming(after date: Date, ranges: [DayRange], oneOffs: [OneOffRange], calendar: Calendar) -> Occurrence? {
        var all = occurrences(of: ranges, around: date, days: 0...8, calendar: calendar)
        all += oneOffs.map { Occurrence(rangeID: $0.id, name: $0.name, start: $0.start, end: $0.end) }
        return all.filter { $0.start > date }.min(by: { $0.start < $1.start })
    }
}

/// The numbers and words Daylight shows.
enum DaylightFormat {
    /// "3h 12m", "3h" on the hour, or "42m" under an hour.
    static func time(minutes: Int) -> String {
        let total = max(0, minutes)
        if total < 60 { return String(total) + "m" }
        let rest = total % 60
        return String(total / 60) + "h" + (rest == 0 ? "" : " " + String(rest) + "m")
    }

    /// "192m".
    static func minutes(_ minutes: Int) -> String { String(max(0, minutes)) + "m" }

    /// Whole minutes left, rounded up so the last minute reads 1m, or whole minutes done, rounded down.
    static func wholeMinutes(_ now: DaylightNow, remaining: Bool) -> Int {
        let seconds = (remaining ? now.left : now.done).rounded()
        return Int(remaining ? (seconds / 60).rounded(.up) : (seconds / 60).rounded(.down))
    }

    /// The share shown: what is left, or what is done.
    static func share(_ now: DaylightNow, remaining: Bool) -> Double {
        remaining ? 1 - now.fraction : now.fraction
    }

    /// "3h" or "42m": the hours alone from an hour up, for the small ring of the compact tile.
    static func short(minutes: Int) -> String {
        minutes >= 60 ? String(minutes / 60) + "h" : String(max(0, minutes)) + "m"
    }

    /// A time on the clock in the format chosen in Settings, Widgets.
    @MainActor
    static func clock(_ date: Date) -> String {
        let p = ClockText.parts(date, twentyFour: ClockText.twentyFour)
        return p.hour + ":" + p.minute + (p.meridiem.isEmpty ? "" : " " + p.meridiem)
    }

    /// A clock time of a range, in the same format.
    @MainActor
    static func clock(_ time: ClockTime) -> String {
        clock(Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: Date()) ?? Date())
    }

    /// "3 hours, 12 minutes", for VoiceOver.
    static func spoken(minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .full
        return formatter.string(from: TimeInterval(max(0, minutes) * 60)) ?? String(minutes) + " minutes"
    }

    /// The readout in the chosen form: "63%", "3h 12m" or "192m". None is empty.
    static func readout(_ now: DaylightNow, _ text: DaylightText, remaining: Bool) -> String {
        switch text {
        case .none: return ""
        case .percent: return Fmt.percent(share(now, remaining: remaining))
        case .time: return time(minutes: wholeMinutes(now, remaining: remaining))
        case .minutes: return minutes(wholeMinutes(now, remaining: remaining))
        }
    }
}

/// Perch --daylight-check: runs the engine on fixed dates with a fixed calendar, prints PASS or
/// FAIL for each case, and exits with 1 when any case fails. Nothing is saved or shown.
enum DaylightCheck {
    static func run() -> Never {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var failures = 0

        func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
        }
        func range(_ id: String, _ start: String, _ end: String) -> DayRange {
            DayRange(id: id, name: id, everyDay: DaySpan(start: ClockTime(text: start)!, end: ClockTime(text: end)!))
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
        func report(_ ok: Bool, _ title: String, _ detail: String = "") {
            if !ok { failures += 1 }
            print((ok ? "PASS " : "FAIL ") + title + (detail.isEmpty ? "" : " (" + detail + ")"))
        }
        func current(_ date: Date, _ ranges: [DayRange], _ oneOffs: [OneOffRange] = []) -> DaylightNow? {
            Daylight.current(at: date, ranges: ranges, oneOffs: oneOffs, calendar: calendar)
        }
        func describe(_ now: DaylightNow?) -> String {
            guard let now else { return "nothing active" }
            return now.rangeID + " " + String(format: "%.6f", now.fraction)
        }

        // 2026-06-01 is a Monday; 2026-03-08 and 2026-11-01 are the daylight saving days in New York.

        // 1
        let workday = range("work", "09:00", "17:00")
        let one = current(at(2026, 6, 1, 13), [workday])
        report(one.map { near($0.fraction, 0.5) } ?? false, "1 09:00 to 17:00 at 13:00 gives 0.5", describe(one))

        // 2
        let late = range("late", "21:00", "02:00")
        let evening = current(at(2026, 6, 1, 23), [late])
        let night = current(at(2026, 6, 2, 1), [late])
        report(evening.map { near($0.fraction, 0.4) } ?? false, "2a 21:00 to 02:00 at 23:00 gives 0.4", describe(evening))
        report(night.map { near($0.fraction, 0.8) && $0.start == at(2026, 6, 1, 21) } ?? false,
               "2b 21:00 to 02:00 at 01:00 the next day: yesterday's range, 0.8", describe(night))

        // 3
        var mondays = DayRange(id: "mondays", name: "Mondays", sameEveryDay: false)
        mondays.perDay[Weekday.monday.rawValue] = DaySpan(start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 17, minute: 0))
        mondays.perDay[Weekday.tuesday.rawValue] = DaySpan(on: false)
        let tuesday = current(at(2026, 6, 2, 10), [mondays])
        let monday = current(at(2026, 6, 1, 10), [mondays])
        report(tuesday == nil && monday != nil, "3 Monday on, Tuesday off: Tuesday 10:00 gives nil",
               "Tuesday: " + describe(tuesday) + ", Monday: " + describe(monday))

        // 4
        let morning = range("morning", "09:00", "12:00")
        let afternoon = range("afternoon", "12:00", "17:00")
        let noon = current(at(2026, 6, 1, 12), [morning, afternoon])
        report(noon?.rangeID == "afternoon" && noon.map { near($0.fraction, 0) } ?? false,
               "4 back to back at 12:00 exactly: the second is active", describe(noon))

        // 5
        let meeting = range("meeting", "13:00", "15:00")
        let overlapA = current(at(2026, 6, 1, 14), [workday, meeting])
        let overlapB = current(at(2026, 6, 1, 14), [meeting, workday])
        report(overlapA?.rangeID == "meeting" && overlapB?.rangeID == "meeting",
               "5 overlapping ranges: the most recent start wins", describe(overlapA) + ", " + describe(overlapB))

        // 6
        let study = OneOffRange(id: "study", name: "Study", start: at(2026, 6, 1, 13, 30), end: at(2026, 6, 1, 14, 30))
        let withOneOff = current(at(2026, 6, 1, 14), [workday, meeting], [study])
        report(withOneOff?.rangeID == "study" && withOneOff.map { near($0.fraction, 0.5) } ?? false,
               "6 a one-off beats a scheduled range", describe(withOneOff))

        // 7
        let allDay = range("allDay", "00:00", "00:00")
        let six = current(at(2026, 6, 1, 6), [allDay])
        report(six.map { $0.end.timeIntervalSince($0.start) == 86_400 && near($0.fraction, 0.25) && $0.start == at(2026, 6, 1, 0) } ?? false,
               "7 00:00 to 00:00 is a full 24 h", describe(six))

        // 8
        for (title, day, hours) in [("spring forward", 8, 23.0), ("fall back", 1, 25.0)] {
            let month = day == 8 ? 3 : 11
            let midnight = at(2026, month, day, 0)
            var ok = true
            var detail = ""
            var last = -1.0
            var step = 0.0
            while step < hours * 3600 {
                let date = midnight.addingTimeInterval(step)
                guard let now = current(date, [allDay]) else { ok = false; detail = "nothing active at +" + String(Int(step)) + " s"; break }
                let length = now.end.timeIntervalSince(now.start)
                if now.start != midnight || length != hours * 3600 || !near(now.fraction, step / length) || now.fraction <= last {
                    ok = false
                    detail = "at +" + String(Int(step)) + " s: length " + String(length / 3600) + " h, " + describe(now)
                    break
                }
                last = now.fraction
                step += 600
            }
            report(ok, "8 New York " + title + ": the day is " + String(Int(hours)) + " h and the share rises steadily", detail)
        }
        let early = range("early", "01:00", "03:00")
        let fallBack = current(at(2026, 11, 1, 2), [early])
        report(fallBack.map { $0.end.timeIntervalSince($0.start) == 3 * 3600 } ?? false,
               "8 01:00 to 03:00 on the fall back day lasts 3 real hours",
               fallBack.map { String($0.end.timeIntervalSince($0.start) / 3600) + " h" } ?? "nothing active")
        let dawn = range("dawn", "01:00", "04:00")
        let springForward = current(at(2026, 3, 8, 1, 30), [dawn])
        report(springForward.map { $0.end.timeIntervalSince($0.start) == 2 * 3600 && near($0.fraction, 0.25) } ?? false,
               "8 01:00 to 04:00 on the spring forward day lasts 2 real hours", describe(springForward))

        // 9
        var weekdays = DayRange(id: "weekdays", name: "Weekdays", sameEveryDay: false)
        for day in [Weekday.monday, .tuesday, .wednesday, .thursday, .friday] {
            weekdays.perDay[day.rawValue] = DaySpan(start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 17, minute: 0))
        }
        let saturday = Daylight.nextStart(after: at(2026, 6, 6, 10), ranges: [weekdays], calendar: calendar)
        report(saturday == at(2026, 6, 8, 9), "9 nextStart from a Saturday with weekday ranges gives Monday 09:00",
               saturday.map { $0.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone)) } ?? "none")

        // 10
        let hour = DaylightNow(rangeID: "a", name: "a", start: at(2026, 6, 1, 9), end: at(2026, 6, 1, 10), fraction: 0.3)
        let fourHours = DaylightNow(rangeID: "b", name: "b", start: at(2026, 6, 1, 9), end: at(2026, 6, 1, 13), fraction: 0.2)
        let texts = [
            DaylightFormat.readout(hour, .time, remaining: true),
            DaylightFormat.readout(fourHours, .time, remaining: true),
            DaylightFormat.readout(fourHours, .minutes, remaining: true),
            DaylightFormat.readout(fourHours, .percent, remaining: true),
            DaylightFormat.readout(fourHours, .time, remaining: false),
        ]
        report(texts == ["42m", "3h 12m", "192m", "80%", "48m"], "10 42 min reads 42m, 192 min reads 3h 12m, minutes mode reads 192m",
               texts.joined(separator: ", "))

        // 11
        var settings = DaylightSettings()
        settings.ranges.append(mondays)
        settings.menuStyle = .battery
        let saved = (try? JSONEncoder().encode(settings)).flatMap { try? JSONDecoder().decode(DaylightSettings.self, from: $0) }
        let older = try? JSONDecoder().decode(DaylightSettings.self, from: Data("{\"menuBar\":true}".utf8))
        report(saved == settings && older?.menuBar == true && older?.ranges == DaylightSettings().ranges,
               "11 settings come back the same after a save, and an older file keeps its defaults")

        // 12
        func ends(_ from: Date, _ to: Date, _ ranges: [DayRange], _ oneOffs: [OneOffRange] = []) -> [String] {
            Daylight.ended(after: from, through: to, ranges: ranges, oneOffs: oneOffs, calendar: calendar).map(\.rangeID)
        }
        let minute = ends(at(2026, 6, 1, 14, 59), at(2026, 6, 1, 15), [workday, meeting])
        let again = ends(at(2026, 6, 1, 15), at(2026, 6, 1, 15, 1), [workday, meeting])
        let afternoonAsleep = ends(at(2026, 6, 1, 12, 30), at(2026, 6, 1, 18), [workday, meeting], [study])
        let nightAsleep = ends(at(2026, 6, 1, 20), at(2026, 6, 2, 12), [late, workday, morning])
        report(minute == ["meeting"] && again.isEmpty, "12 a range that ends is found once, also inside another", minute.joined(separator: ", "))
        report(afternoonAsleep == ["study", "meeting", "work"], "12 all that ended during a sleep, in order", afternoonAsleep.joined(separator: ", "))
        report(nightAsleep == ["late", "morning"], "12 an end past midnight is found the next day", nightAsleep.joined(separator: ", "))

        // 13
        let names = ["Workday", "Work & Study", "a+b=c", "100% #1", "Bob's; day?/", "Ca đêm", " spaces ", ""]
        let named = names.map { DayRange(name: $0) }
        let back = names.map { name in
            URLComponents(string: Daylight.link("on", range: name))?.queryItems?.first?.value.flatMap { Daylight.index(of: $0, in: named) }
        }
        report(back == Array(names.indices), "13 a copied link finds the range of that name, whatever is in it")

        print(failures == 0 ? "All cases passed" : String(failures) + " failed")
        exit(failures == 0 ? 0 : 1)
    }
}
