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
}

struct CalendarTab: View {
    @ObservedObject private var service = CalendarService.shared
    @Environment(\.tile) private var t
    @State private var shownMonth = Date()

    private static let hourWidth: CGFloat = 104
    private var calendar: Calendar { Calendar.current }
    private var isToday: Bool { calendar.isDateInToday(service.dayShown) }
    /// Red, as in Calendar, unless the palette draws in a dark accent. A white accent would hide
    /// the white number of today.
    private var red: Color { t.look.mono && t.accent.luminance < 0.9 ? t.accent : Color(hex: "#FF453A") }

    var body: some View {
        HStack(spacing: 10) {
            dateCard.frame(width: 132)
            Group {
                switch service.access {
                case .granted: dayCard
                case .notAsked: ask("Your calendar is not connected", "Perch reads your events to show the day here. It never changes them.", "Show My Calendar") { service.request() }
                case .denied: ask("No calendar access", "Allow Perch under Privacy & Security, Calendars.", "Open Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(t.fill, in: RoundedRectangle(cornerRadius: t.radius, style: .continuous))
            monthCard.frame(width: 186)
        }
        .foregroundStyle(t.fg)
        .onAppear {
            service.start()
            service.loadDay(service.dayShown)
            shownMonth = service.dayShown
        }
        .onChange(of: service.access) { service.loadDay(service.dayShown) }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in service.loadDay(service.dayShown) }
    }

    private func ask(_ title: String, _ detail: String, _ button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 13, weight: .bold))
            Text(detail).font(.system(size: 11)).foregroundStyle(t.dim)
            Button(action: action) {
                Text(button).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(t.accent.luminance > 0.55 ? Color.black : Color.white)
                    .padding(.horizontal, 12).frame(height: 26).background(t.accent, in: Capsule())
            }
            .buttonStyle(PressableStyle())
        }
    }

    // MARK: The date

    private var dateCard: some View {
        let day = service.dayShown
        return VStack(alignment: .leading, spacing: 0) {
            Text(day.formatted(.dateTime.weekday(.wide)).uppercased())
                .font(.system(size: 10, weight: .bold).monospacedDigit()).tracking(1)
                .foregroundStyle(isToday ? red : t.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 46, weight: .bold)).monospacedDigit()
            Text(day.formatted(.dateTime.month(.wide).year()))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(t.dim).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            HStack(spacing: 5) {
                step("chevron.left", "The day before") { move(-1) }
                Button { show(Date()) } label: {
                    Text("Today").font(.system(size: 11, weight: .semibold)).padding(.horizontal, 9).frame(height: 22)
                        .background(t.faint, in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(isToday)
                step("chevron.right", "The day after") { move(1) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(t.fill, in: RoundedRectangle(cornerRadius: t.radius, style: .continuous))
    }

    private func step(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).frame(width: 22, height: 22).background(t.faint, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
    }

    private func move(_ days: Int) {
        if let next = calendar.date(byAdding: .day, value: days, to: service.dayShown) { show(next) }
    }

    private func show(_ date: Date) {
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
                Text("All day").font(.system(size: 11, weight: .semibold)).foregroundStyle(t.dim)
                if whole.isEmpty {
                    Text(service.day.isEmpty ? "Nothing on this day" : "None").font(.system(size: 11)).foregroundStyle(t.dim)
                }
                ForEach(whole.prefix(4)) { event in
                    Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 7).frame(height: 18)
                        .background(event.color.opacity(0.32), in: Capsule())
                        .overlay(Capsule().strokeBorder(event.color.opacity(0.7), lineWidth: 1))
                }
                if whole.count > 4 { Text("+" + String(whole.count - 4)).font(.system(size: 10, weight: .semibold)).foregroundStyle(t.dim) }
                Spacer(minLength: 0)
                Button("Open Calendar") { openCalendar() }.buttonStyle(.plain).font(.system(size: 11, weight: .semibold)).foregroundStyle(t.accent)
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
        // Today opens an hour before now; another day opens at its first event, or at eight.
        let first = service.day.filter { !$0.allDay }.map(\.start).min()
        let hour = isToday ? calendar.component(.hour, from: Date()) - 1
            : first.map { calendar.component(.hour, from: $0) } ?? 8
        reader.scrollTo(min(max(hour, 0), 23), anchor: .leading)
    }

    private func hours(_ date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(service.dayShown) / 3600)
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
                            Text(hourLabel(hour)).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(t.dim).frame(height: 10)
                            Rectangle().fill(t.faint).frame(width: 1).frame(maxHeight: .infinity)
                        }
                        .frame(width: width, alignment: .leading)
                        .id(hour)
                    }
                }
                ForEach(events) { event in
                    let from = min(max(hours(event.start), 0), 24)
                    let to = min(max(hours(event.end), from), 24)
                    let lane = lanes[event.id] ?? 0
                    block(event, height: rowHeight - 3)
                        .frame(width: max((to - from) * width - 2, 40), height: rowHeight - 3, alignment: .leading)
                        .offset(x: from * width + 1, y: top + CGFloat(lane) * rowHeight)
                }
                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Rectangle().fill(red).frame(width: 1.5)
                            .overlay(alignment: .top) { Circle().fill(red).frame(width: 6, height: 6).offset(y: 8) }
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
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let times = event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened)
        return Button(action: openCalendar) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 1.5).fill(event.color).frame(width: 3)
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    if height > 25 {
                        Text(event.place.isEmpty ? times : times + " · " + event.place).font(.system(size: 11)).foregroundStyle(t.dim).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 3)
            .padding(.trailing, 5)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(event.color.opacity(0.26), in: shape)
            .contentShape(shape)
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
        return VStack(spacing: 3) {
            HStack {
                Text(start.formatted(.dateTime.month(.abbreviated).year())).font(.system(size: 11, weight: .bold))
                Spacer()
                step("chevron.left", "The month before") { shiftMonth(-1) }
                step("chevron.right", "The month after") { shiftMonth(1) }
            }
            HStack(spacing: 0) {
                ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                    Text(name).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(t.dim).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 1) {
                ForEach(0..<(lead + count), id: \.self) { cell in
                    if cell < lead {
                        Color.clear.frame(height: 13)
                    } else {
                        let date = calendar.date(byAdding: .day, value: cell - lead, to: start) ?? start
                        let today = calendar.isDateInToday(date)
                        let chosen = calendar.isDate(date, inSameDayAs: service.dayShown)
                        Button { show(date) } label: {
                            Text(String(cell - lead + 1))
                                .font(.system(size: 11, weight: today || chosen ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(today ? Color.white : t.fg)
                                .frame(maxWidth: .infinity).frame(height: 13)
                                .background {
                                    if today { Capsule().fill(red) } else if chosen { Capsule().fill(t.faint) }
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
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t.fill, in: RoundedRectangle(cornerRadius: t.radius, style: .continuous))
    }

    private func shiftMonth(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: shownMonth) { shownMonth = next }
    }
}
