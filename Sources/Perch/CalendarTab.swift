import AppKit
import EventKit
import SwiftUI

// The Calendar tab of the notch panel: one day laid out along a line of hours, the way a day
// view shows it, with the all-day events above it, the date beside it and a month to pick from.

extension CalendarService {
    /// Lays events out in rows so that no two in a row overlap. Returns the row of each event.
    static func lanes(for events: [DayEvent]) -> [String: Int] {
        var ends: [Date] = []
        var out: [String: Int] = [:]
        for event in events.sorted(by: { $0.start < $1.start }) {
            if let free = ends.firstIndex(where: { $0 <= event.start }) {
                ends[free] = event.end
                out[event.id] = free
            } else {
                ends.append(event.end)
                out[event.id] = ends.count - 1
            }
        }
        return out
    }

    /// Where a moment stands on the line of hours of a day: 0 before that day and 24 after it. It goes
    /// by the clock, as the labels do: a day on which the clock changes has 23 or 25 hours.
    nonisolated static func hour(_ date: Date, on day: Date, _ calendar: Calendar = .current) -> Double {
        guard calendar.isDate(date, inSameDayAs: day) else { return date < day ? 0 : 24 }
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        return Double(clock.hour ?? 0) + Double(clock.minute ?? 0) / 60
    }
}

struct CalendarTab: View {
    @ObservedObject private var service = CalendarService.shared
    @Environment(\.tile) private var t
    @State private var shownMonth = Date()

    private static let hourWidth: CGFloat = 104
    private var calendar: Calendar { Calendar.current }
    private var isToday: Bool { calendar.isDateInToday(service.dayShown) }
    /// Today and the line of now: full white. Events are drawn in white and grey, not in the
    /// colours of their calendars.
    private var now: Color { Film.ink }

    var body: some View {
        HStack(spacing: 10) {
            dateCard.frame(width: 132)
            Group {
                switch service.access {
                case .granted: dayCard
                case .notAsked: ask("Your calendar is not connected", nil, "Show My Calendar") { service.request() }
                case .denied: ask("No calendar access", "Allow Perch under Privacy & Security, Calendars.", "Open Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .filmPane(radius: t.radius)
            monthCard.frame(width: 186)
        }
        .foregroundStyle(Film.ink)
        .onAppear {
            service.start()
            // A day chosen earlier today is kept. One chosen on a day before gives way to today.
            if calendar.isDateInToday(service.dayChosenOn) {
                service.loadDay(service.dayShown)
                shownMonth = service.dayShown
            } else {
                show(Date())
            }
        }
        .onChange(of: service.access) { service.loadDay(service.dayShown) }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in service.loadDay(service.dayShown) }
        // A window of its own stays open over midnight.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in show(Date()) }
    }

    private func ask(_ title: String, _ detail: String?, _ button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold))
            if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(Film.secondary) }
            Button(button, action: action)
                .buttonStyle(FilmButtonStyle(kind: .primary, height: 26))
                .padding(.top, 2)
        }
    }

    // MARK: The date

    private var dateCard: some View {
        let day = service.dayShown
        return VStack(alignment: .leading, spacing: 0) {
            // The weekday is the small label of the card, full white on today.
            Text(day.formatted(.dateTime.weekday(.wide)).uppercased())
                .font(Film.labelFont).tracking(Film.labelTracking)
                .foregroundStyle(isToday ? now : Film.label).lineLimit(1).minimumScaleFactor(0.7)
            Text(day.formatted(.dateTime.day()))
                .filmHeading(36).monospacedDigit()
            Text(day.formatted(.dateTime.month(.wide).year()))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Film.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            HStack(spacing: 5) {
                step("chevron.left", "The day before") { move(-1) }
                Button { show(Date()) } label: {
                    Text("Today").font(.system(size: 11, weight: .semibold)).padding(.horizontal, 9).frame(height: 22)
                        .background(Film.control, in: Film.shape(Film.Radius.s))
                        .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
                        .contentShape(Film.shape(Film.Radius.s))
                }
                .buttonStyle(PressableStyle())
                .disabled(isToday)
                step("chevron.right", "The day after") { move(1) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .filmPane(radius: t.radius)
    }

    private func step(_ symbol: String, _ label: String, height: CGFloat = 22, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).frame(width: 22, height: height)
                .background(Film.control, in: Film.shape(Film.Radius.s))
                .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
                .contentShape(Film.shape(Film.Radius.s))
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
    }

    private func move(_ days: Int) {
        if let next = calendar.date(byAdding: .day, value: days, to: service.dayShown) { show(next) }
    }

    private func show(_ date: Date) {
        service.dayChosenOn = Date()
        service.loadDay(date)
        shownMonth = date
    }

    // MARK: The day

    private var dayCard: some View {
        let timed = service.day.filter { !$0.allDay }
        let whole = service.day.filter(\.allDay)
        let lanes = CalendarService.lanes(for: timed)
        let rows = max((lanes.values.max() ?? 0) + 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                FilmLabel("All day")
                if whole.isEmpty {
                    Text(service.day.isEmpty ? "Nothing on this day" : "None").font(.system(size: 11)).foregroundStyle(Film.secondary)
                }
                ForEach(whole.prefix(4)) { event in
                    Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 7).frame(height: 18)
                        .filmPane(Film.selected, edge: Film.strong, radius: Film.Radius.xs)
                }
                if whole.count > 4 { Text("+" + String(whole.count - 4)).font(.system(size: 10, weight: .semibold)).foregroundStyle(Film.secondary) }
                Spacer(minLength: 0)
                Button("Open Calendar") { openCalendar() }.buttonStyle(.plain).font(.system(size: 11, weight: .semibold)).foregroundStyle(Film.ink)
            }
            .frame(height: 18)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    timeline(timed, lanes: lanes, rows: rows)
                }
                .onAppear { scroll(reader) }
                .onChange(of: service.dayShown) { scroll(reader) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func scroll(_ reader: ScrollViewProxy) {
        // Today opens an hour before now; another day opens at its first event, or at eight. One from
        // the evening before begins with the day.
        let first = service.day.filter { !$0.allDay }.map(\.start).min()
        let hour = isToday ? calendar.component(.hour, from: Date()) - 1 : first.map { Int(hours($0)) } ?? 8
        reader.scrollTo(min(max(hour, 0), 23), anchor: .leading)
    }

    private func hours(_ date: Date) -> CGFloat {
        CGFloat(CalendarService.hour(date, on: service.dayShown))
    }

    private func timeline(_ events: [CalendarService.DayEvent], lanes: [String: Int], rows: Int) -> some View {
        let width = Self.hourWidth
        return GeometryReader { geometry in
            let top: CGFloat = 14
            let room = geometry.size.height - top
            let rowHeight = min(max(room / CGFloat(rows), 15), 34)
            ZStack(alignment: .topLeading) {
                // The hours: a label and a faint line each.
                HStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { hour in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hourLabel(hour)).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(Film.label).frame(height: 10)
                            Rectangle().fill(Film.hairline).frame(width: 1).frame(maxHeight: .infinity)
                        }
                        .frame(width: width, alignment: .leading)
                        .id(hour)
                    }
                }
                ForEach(events) { event in
                    let from = hours(event.start)
                    let to = max(hours(event.end), from)
                    let lane = lanes[event.id] ?? 0
                    block(event, height: rowHeight - 3)
                        .frame(width: max((to - from) * width - 2, 40), height: rowHeight - 3, alignment: .leading)
                        .offset(x: from * width + 1, y: top + CGFloat(lane) * rowHeight)
                }
                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Rectangle().fill(now).frame(width: 1)
                            .overlay(alignment: .top) { Circle().fill(now).frame(width: 5, height: 5).offset(y: 8) }
                            .frame(maxHeight: .infinity)
                            .offset(x: hours(context.date) * width)
                    }
                    .accessibilityLabel("Now")
                }
            }
        }
        .frame(width: width * 24)
    }

    private func block(_ event: CalendarService.DayEvent, height: CGFloat) -> some View {
        let times = event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened)
        // A low block gets the smaller corner, so it does not turn into a pill.
        let radius = height < 20 ? Film.Radius.xs : Film.Radius.s
        return Button(action: openCalendar) {
            HStack(spacing: 5) {
                Rectangle().fill(Film.ink).frame(width: 2)
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    if height > 25 {
                        Text(event.place.isEmpty ? times : times + " · " + event.place).font(.system(size: 11)).foregroundStyle(Film.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.trailing, 5)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .filmPane(Film.selected, edge: Film.hairline, radius: radius)
            .contentShape(Film.shape(radius))
        }
        .buttonStyle(.plain)
        .help(event.title + ", " + times + (event.place.isEmpty ? "" : ", " + event.place))
    }

    private func hourLabel(_ hour: Int) -> String {
        if ClockText.twentyFour { return String(format: "%02d:00", hour) }
        return String(hour % 12 == 0 ? 12 : hour % 12) + (hour < 12 ? " AM" : " PM")
    }

    private func openCalendar() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NotchController.shared.collapseAll()
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    // MARK: The month

    private var monthCard: some View {
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: shownMonth)) ?? shownMonth
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        let lead = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortWeekdaySymbols
        let names = (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
        // A month that touches six weeks has lower rows: the card is as high as the tab.
        let row: CGFloat = lead + count > 35 ? 11 : 13
        return VStack(spacing: 2) {
            HStack {
                Text(start.formatted(.dateTime.month(.abbreviated).year())).font(.system(size: 11, weight: .bold))
                Spacer()
                step("chevron.left", "The month before", height: 18) { shiftMonth(-1) }
                step("chevron.right", "The month after", height: 18) { shiftMonth(1) }
            }
            HStack(spacing: 0) {
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    Text(name).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(Film.label).frame(maxWidth: .infinity).frame(height: 10)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<(lead + count), id: \.self) { cell in
                    if cell < lead {
                        Color.clear.frame(height: row)
                    } else {
                        let date = calendar.date(byAdding: .day, value: cell - lead, to: start) ?? start
                        let today = calendar.isDateInToday(date)
                        let chosen = calendar.isDate(date, inSameDayAs: service.dayShown)
                        Button { show(date) } label: {
                            Text(String(cell - lead + 1))
                                .font(.system(size: 11, weight: today || chosen ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(today ? Film.onInk : Film.ink)
                                .frame(maxWidth: .infinity).frame(height: row)
                                .background {
                                    if today { Film.shape(Film.Radius.xs).fill(now) } else if chosen { Film.shape(Film.Radius.xs).fill(Film.selected) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(date.formatted(date: .long, time: .omitted))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .filmPane(radius: t.radius)
    }

    private func shiftMonth(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: shownMonth) { shownMonth = next }
    }
}
