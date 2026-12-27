import AppKit
import EventKit
import SwiftUI

// The clock and calendar tiles.

enum ClockText {
    /// True when the clock should count 0 to 23.
    @MainActor
    static var twentyFour: Bool {
        switch Prefs.shared.clockFormat {
        case .twentyFour: return true
        case .twelve: return false
        case .system:
            let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
            return !format.contains("a")
        }
    }

    static func parts(_ date: Date, zone: TimeZone = .current, twentyFour: Bool) -> (hour: String, minute: String, second: String, meridiem: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = c.hour ?? 0
        let shown = twentyFour ? String(format: "%02d", hour) : String(hour % 12 == 0 ? 12 : hour % 12)
        return (shown, String(format: "%02d", c.minute ?? 0), String(format: "%02d", c.second ?? 0), twentyFour ? "" : hour < 12 ? "AM" : "PM")
    }

    /// A schedule that fires on whole seconds, or on whole minutes.
    static func schedule(seconds: Bool) -> PeriodicTimelineSchedule {
        .periodic(from: Calendar.current.startOfDay(for: Date()), by: seconds ? 1 : 60)
    }
}

/// Counts the times a date or an hour on show may have become wrong before its next turn: a new
/// day, another time zone, a clock that was set, another language or region, and the Mac waking up.
@MainActor
final class DayWatch: ObservableObject {
    static let shared = DayWatch()
    @Published private(set) var turns = 0

    private init() {
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, .NSCalendarDayChanged, NSLocale.currentLocaleDidChangeNotification] {
            watch(name, NotificationCenter.default)
        }
        watch(NSWorkspace.didWakeNotification, NSWorkspace.shared.notificationCenter)
    }

    private func watch(_ name: Notification.Name, _ center: NotificationCenter) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.turns += 1 }
        }
    }
}

/// What a clock or a calendar tile shows, drawn again every so many seconds from midnight on. It
/// starts over in the new time zone after a change of zone, which a TimelineView alone would show
/// only at its next turn.
struct DayTimeline<Content: View>: View {
    let step: TimeInterval
    let content: (Date) -> Content
    @ObservedObject private var watch = DayWatch.shared

    init(every step: TimeInterval, @ViewBuilder content: @escaping (Date) -> Content) {
        self.step = step
        self.content = content
    }

    var body: some View {
        TimelineView(.periodic(from: Calendar.current.startOfDay(for: Date()), by: step)) { context in
            content(context.date)
        }
        .id(watch.turns)
    }
}

private func openCalendarApp() {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
}

struct DotClockTile: View {
    let spec: TileSpec
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t

    var body: some View {
        let wide = spec.size == .wide
        TileShell(spec.size) {
            DayTimeline(every: wide ? 1 : 60) { date in
                let p = ClockText.parts(date, twentyFour: ClockText.twentyFour)
                DotDisplay(
                    text: wide ? p.hour + ":" + p.minute + ":" + p.second : p.hour + ":" + p.minute,
                    // Quieter than the apps and what is playing: a clock should not be the loudest tile.
                    lit: t.fg.opacity(0.72),
                    unlit: t.fg.opacity(0.05)
                )
                .padding(3 * t.u)
            }
        }
        .onTapGesture(perform: openCalendarApp)
        .help("Open Calendar")
    }
}

struct DigitalClockTile: View {
    let spec: TileSpec
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            DayTimeline(every: 60) { date in
                let p = ClockText.parts(date, twentyFour: ClockText.twentyFour)
                if spec.size == .compact {
                    VStack(spacing: -3 * t.u) {
                        Text(p.hour)
                        Text(p.minute).foregroundStyle(t.dim)
                    }
                    .font(t.text(20, .bold))
                    .monospacedDigit()
                } else {
                    HStack(alignment: .center, spacing: 6 * t.u) {
                        Text(p.hour + ":" + p.minute)
                            .font(t.text(27, .bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        VStack(alignment: .leading, spacing: 3 * t.u) {
                            TileLabel(p.meridiem.isEmpty ? "24H" : p.meridiem)
                            TileLabel(date.formatted(.dateTime.weekday(.abbreviated)))
                        }
                    }
                    .padding(.horizontal, 8 * t.u)
                }
            }
        }
        .onTapGesture(perform: openCalendarApp)
        .help("Open Calendar")
    }
}

/// The color of a weekday name and of today: the accent of a look in color, else the ink at full strength.
private func dayColor(_ t: TileStyle) -> Color {
    t.vivid ? t.accent : t.fg
}

struct DateTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            DayTimeline(every: 3600) { date in
                let block = VStack(spacing: -2 * t.u) {
                    Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(t.mono(8.5, .bold))
                        .foregroundStyle(dayColor(t))
                    Text(date.formatted(.dateTime.day()))
                        .font(t.text(25, .bold))
                        .monospacedDigit()
                }
                if spec.size == .compact {
                    block
                } else {
                    HStack(spacing: 9 * t.u) {
                        block
                        Rectangle().fill(t.faint).frame(width: 1).padding(.vertical, 9 * t.u)
                        VStack(alignment: .leading, spacing: 3 * t.u) {
                            Text(date.formatted(.dateTime.month(.abbreviated).year()).uppercased())
                                .font(t.mono(9, .bold))
                                .lineLimit(1)
                                .fixedSize()
                            TileLabel("Week " + String(Calendar.current.component(.weekOfYear, from: date)))
                            TileLabel("Day " + String(Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 0))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8 * t.u)
                }
            }
        }
        .onTapGesture(perform: openCalendarApp)
        .help("Open Calendar")
    }
}

struct MonthGridTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            DayTimeline(every: 3600) { date in
                let calendar = Calendar.current
                let day = calendar.component(.day, from: date)
                let days = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
                let first = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
                // Empty cells before the first day, so the columns are weekdays.
                let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
                // Square, the month's name and today's date sit on one line above the grid.
                let compact = spec.size == .compact
                let layout = compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4 * t.u)) : AnyLayout(HStackLayout(spacing: 8 * t.u))
                layout {
                    if compact {
                        HStack(alignment: .firstTextBaseline) {
                            Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
                                .font(t.mono(8.5, .bold))
                                .foregroundStyle(dayColor(t))
                            Spacer(minLength: 2)
                            Text(String(day)).font(t.text(10, .bold)).monospacedDigit()
                        }
                    } else {
                        VStack(alignment: .leading, spacing: -2 * t.u) {
                            Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
                                .font(t.mono(8.5, .bold))
                                .foregroundStyle(dayColor(t))
                            Text(String(day)).font(t.text(23, .bold)).monospacedDigit()
                        }
                    }
                    Canvas { canvas, size in
                        let rows = Int(ceil(Double(lead + days) / 7))
                        let pitch = min(size.width / 7, size.height / CGFloat(rows))
                        let side = pitch * 0.74
                        let originX = size.width - pitch * 7
                        let originY = (size.height - pitch * CGFloat(rows)) / 2
                        for number in 1...days {
                            let index = lead + number - 1
                            let rect = CGRect(
                                x: originX + CGFloat(index % 7) * pitch + (pitch - side) / 2,
                                y: originY + CGFloat(index / 7) * pitch + (pitch - side) / 2,
                                width: side, height: side
                            )
                            let color = number == day ? dayColor(t) : number < day ? t.fg.opacity(0.5) : t.faint
                            canvas.fill(Path(roundedRect: rect, cornerRadius: side * 0.28), with: .color(color))
                        }
                    }
                    .padding(.vertical, compact ? 0 : 7 * t.u)
                }
                .padding(.horizontal, 10 * t.u)
                .padding(.vertical, compact ? 9 * t.u : 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
            }
        }
        .onTapGesture(perform: openCalendarApp)
        .help("Open Calendar")
    }
}

struct DaysLeftTile: View {
    let spec: TileSpec
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            DayTimeline(every: 3600) { date in
                let calendar = Calendar.current
                let year = spec.size == .wide
                let compact = spec.size == .compact
                let unit: Calendar.Component = year ? .year : .month
                let today = calendar.ordinality(of: .day, in: unit, for: date) ?? 1
                let total = calendar.range(of: .day, in: unit, for: date)?.count ?? (year ? 365 : 30)
                let left = total - today
                let name = year
                    ? String(calendar.component(.year, from: date))
                    : date.formatted(.dateTime.month(.abbreviated))
                VStack(spacing: 4 * t.u) {
                    DotField(
                        columns: year ? 53 : compact ? 7 : 11, rows: year ? 7 : compact ? 5 : 3,
                        filled: today - 1, total: total,
                        lit: t.fg.opacity(0.72), unlit: t.faint,
                        marked: today - 1, mark: dayColor(t), byColumn: year
                    )
                    if compact {
                        // Square, the two labels are smaller and plain so they fit beside each other.
                        HStack(spacing: 2) {
                            Text(name)
                            Spacer(minLength: 2)
                            Text(String(left) + " left")
                        }
                        .font(t.mono(6.5, .semibold))
                        .foregroundStyle(t.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    } else {
                        HStack(spacing: 4) {
                            TileLabel(name)
                            Spacer(minLength: 2)
                            TileLabel(left == 1 ? "1 day left" : String(left) + " days left")
                        }
                    }
                }
                .padding(.horizontal, 9 * t.u)
                .padding(.vertical, 7 * t.u)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(left) + " days left in " + name)
            }
        }
        .help(spec.size == .wide ? "One dot for each day of the year" : "One dot for each day of the month")
    }
}

// MARK: Calendar events

/// The next events from the calendars on this Mac, through EventKit.
@MainActor
final class CalendarService: ObservableObject {
    static let shared = CalendarService()

    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date
        let allDay: Bool
        let color: Color
    }

    /// One event of a day, with what the day view shows.
    struct DayEvent: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let color: Color
        let place: String
    }

    enum Access { case notAsked, granted, denied }

    /// The events of the day the Calendar tab shows, and that day (its first moment).
    @Published private(set) var day: [DayEvent] = []
    @Published private(set) var dayShown = Calendar.current.startOfDay(for: Date())
    /// When that day was chosen: at launch, or later in the Calendar tab. Reading it again does not count.
    var dayChosenOn = Date()

    /// Reads every event of one day.
    func loadDay(_ date: Date) {
        let from = Calendar.current.startOfDay(for: date)
        if from != dayShown { dayShown = from }
        if !demo { day = events(on: from) }
    }

    /// The events of one day, for a view that chooses its own day.
    func events(on date: Date) -> [DayEvent] {
        let from = Calendar.current.startOfDay(for: date)
        if demo { return Calendar.current.isDateInToday(date) ? day : [] }
        guard access == .granted, let to = Calendar.current.date(byAdding: .day, value: 1, to: from) else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                DayEvent(
                    id: (event.eventIdentifier ?? UUID().uuidString) + String(event.startDate.timeIntervalSince1970),
                    title: event.title ?? "Untitled",
                    start: event.startDate,
                    end: event.endDate,
                    allDay: event.isAllDay,
                    color: Color(nsColor: event.calendar.color),
                    place: event.location ?? ""
                )
            }
    }

    /// The days of a month, by number, that have an event in them.
    func busyDays(inMonthOf date: Date) -> Set<Int> {
        let calendar = Calendar.current
        if demo { return calendar.isDate(date, equalTo: Date(), toGranularity: .month) ? [2, 5, 9, 10, 16, 18, 24, 27] : [] }
        guard access == .granted, let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        var days = Set<Int>()
        for event in store.events(matching: store.predicateForEvents(withStart: month.start, end: month.end, calendars: nil)) {
            // An event that runs over several days marks each of them. It ends before its last moment.
            var day = calendar.startOfDay(for: max(event.startDate, month.start))
            let end = min(event.endDate, month.end)
            repeat {
                days.insert(calendar.component(.day, from: day))
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            } while day < end
        }
        return days
    }

    @Published private(set) var access: Access = .notAsked
    @Published private(set) var items: [Item] = []
    private let store = EKEventStore()
    private var timer: Timer?
    private var demo = false

    private init() {}

    /// Called by an events tile when it appears. Does nothing until one does.
    func start() {
        guard !demo else { return }
        refreshAccess()
        guard timer == nil else { return }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard Power.shared.awake, LayoutStore.shared.uses([.events]) else { return }
                self?.reload()
            }
        }
        reload()
    }

    private func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .notAsked
        default: access = .denied
        }
    }

    func request() {
        store.requestFullAccessToEvents { _, _ in
            Task { @MainActor in
                self.refreshAccess()
                self.reload()
            }
        }
    }

    func reload() {
        guard access == .granted, !demo else { return }
        let now = Date()
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: now)
        let to = calendar.date(byAdding: .day, value: 7, to: from) ?? now
        let events = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil))
        items = events
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(3)
            .map { event in
                Item(
                    id: (event.eventIdentifier ?? UUID().uuidString) + String(event.startDate.timeIntervalSince1970),
                    title: event.title ?? "Untitled",
                    start: event.startDate,
                    allDay: event.isAllDay,
                    color: Color(nsColor: event.calendar.color)
                )
            }
    }

    /// Fixed entries for the --snapshot development aid.
    func showDemo() {
        demo = true
        access = .granted
        let now = Date()
        let morning = Calendar.current.startOfDay(for: now)
        func at(_ hours: Double) -> Date { morning.addingTimeInterval(hours * 3600) }
        let hour = Double(Calendar.current.component(.hour, from: now))
        day = [
            DayEvent(id: "a", title: "Robotics build session", start: morning, end: at(24), allDay: true, color: Color(hex: "#5EE6FF"), place: ""),
            DayEvent(id: "b", title: "Swim practice", start: at(hour - 0.5), end: at(hour + 1), allDay: false, color: Color(hex: "#7CF29A"), place: "Pool"),
            DayEvent(id: "c", title: "Design review", start: at(hour + 0.5), end: at(hour + 1.5), allDay: false, color: Color(hex: "#FFB13B"), place: "Room 2"),
            DayEvent(id: "d", title: "Debate prep", start: at(hour + 2), end: at(hour + 3.5), allDay: false, color: Color(hex: "#C58CFF"), place: ""),
            DayEvent(id: "e", title: "Call home", start: at(hour + 4), end: at(hour + 4.5), allDay: false, color: Color(hex: "#FF6BB5"), place: ""),
        ]
        items = [
            Item(id: "1", title: "Robotics build session", start: now, allDay: true, color: Color(hex: "#5EE6FF")),
            Item(id: "2", title: "Design review", start: now.addingTimeInterval(5400), allDay: false, color: Color(hex: "#FFB13B")),
            Item(id: "3", title: "Swim practice", start: now.addingTimeInterval(86400), allDay: false, color: Color(hex: "#7CF29A")),
        ]
    }
}

struct EventsTile: View {
    let spec: TileSpec
    @ObservedObject private var service = CalendarService.shared
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 8 * t.u) {
                if spec.size == .wide {
                    DayTimeline(every: 3600) { date in
                        VStack(spacing: -2 * t.u) {
                            Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                                .font(t.mono(8.5, .bold))
                                .foregroundStyle(dayColor(t))
                            Text(date.formatted(.dateTime.day()))
                                .font(t.text(22, .bold))
                                .monospacedDigit()
                        }
                        .frame(width: 34 * t.u)
                    }
                }
                list
            }
            .padding(.horizontal, 9 * t.u)
        }
        .onAppear { service.start() }
        .onTapGesture {
            switch service.access {
            case .notAsked: service.request()
            case .denied:
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            case .granted: openCalendarApp()
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        switch service.access {
        case .notAsked:
            message("Calendar is off", "Click to let Perch read your events")
        case .denied:
            message("No calendar access", "Click to open Privacy settings")
        case .granted:
            if service.items.isEmpty {
                message("Nothing coming up", "No events in the next 7 days")
            } else {
                VStack(alignment: .leading, spacing: 3 * t.u) {
                    ForEach(service.items) { item in
                        HStack(spacing: 5 * t.u) {
                            // Events in the ink, not in their calendar's color.
                            Capsule()
                                .fill(t.dim)
                                .frame(width: 2 * t.u, height: 11 * t.u)
                            Text(item.title).font(t.text(10, .semibold)).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(when(item))
                                .font(t.mono(8))
                                .foregroundStyle(t.dim)
                                .fixedSize()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2 * t.u) {
            Text(title).font(t.text(10.5, .semibold)).lineLimit(1)
            Text(detail).font(t.text(8.5)).foregroundStyle(t.dim).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func when(_ item: CalendarService.Item) -> String {
        let today = Calendar.current.isDateInToday(item.start) || item.start < Date()
        if item.allDay { return today ? "All day" : item.start.formatted(.dateTime.weekday(.abbreviated)) }
        if today { return item.start.formatted(date: .omitted, time: .shortened) }
        return item.start.formatted(.dateTime.weekday(.abbreviated))
    }
}
