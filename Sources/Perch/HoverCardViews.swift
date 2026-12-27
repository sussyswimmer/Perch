import AppKit
import EventKit
import SwiftUI

// What the cards of HoverCards.swift hold. Each is laid out for the one size its kind has.

/// The few signs that keep a color of their own on a card: the sun, the moon and today.
enum CardInk {
    // A sign needs a contrast of 3 with the bar behind it, a word 4.5.
    static func sun(_ t: TileStyle, _ contrast: Double = 3) -> Color { clear(t.isLight ? "#B06A00" : "#FFD60A", t, contrast) }
    static func moon(_ t: TileStyle) -> Color { clear(t.isLight ? "#4A55D0" : "#8E9BFF", t, 3) }
    static func red(_ t: TileStyle, _ contrast: Double = 4.5) -> Color { clear(t.isLight ? "#D3203B" : "#FF4B68", t, contrast) }

    /// The color, moved toward the ink until it stands out from the bar.
    private static func clear(_ hex: String, _ t: TileStyle, _ contrast: Double) -> Color {
        let color = Color(hex: hex), bar = t.look.barColors[0]
        for step in 0..<10 {
            let mixed = color.blended(with: t.fg, by: Double(step) / 10)
            if SongTheme.contrast(mixed, bar) >= contrast { return mixed }
        }
        return t.fg
    }

    /// True for a bar of middle brightness under white ink: a colored one, not graphite.
    static func deep(_ t: TileStyle) -> Bool { !t.isLight && SongTheme.contrast(.white, t.look.barColors[0]) < 12 }

    /// The line of a graph: the look's accent, or yellow where the accent is only the ink.
    static func line(_ t: TileStyle) -> Color {
        let accent = NSColor(t.accent).usingColorSpace(.sRGB) ?? .white
        return accent.saturationComponent > 0.1 ? t.accent : sun(t, 4.5)
    }
}

/// One rounded field of a card.
private struct CardCell: ViewModifier {
    var radius: CGFloat = 10
    var ring: Color?
    @Environment(\.tile) private var t

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            // On a bright bar a field is lighter than the bar and on graphite too; on a deep color it
            // is darker, as the tiles are, so the small print stays clear.
            .background(t.isLight ? Color.white.opacity(0.5) : CardInk.deep(t) ? Color.black.opacity(0.26) : t.fg.opacity(0.075), in: shape)
            .overlay { if let ring { shape.strokeBorder(ring, lineWidth: 1.2).allowsHitTesting(false) } }
            .contentShape(shape)
    }
}

private extension View {
    func cardCell(_ radius: CGFloat = 10, ring: Color? = nil) -> some View { modifier(CardCell(radius: radius, ring: ring)) }
}

private func degrees(_ value: Double) -> String { String(Int(value.rounded())) + "°" }

@MainActor
private func clock(_ date: Date, _ zone: TimeZone) -> String {
    let p = ClockText.parts(date, zone: zone, twentyFour: ClockText.twentyFour)
    return p.hour + ":" + p.minute + (p.meridiem.isEmpty ? "" : " " + p.meridiem)
}

// MARK: World clock

struct WorldClockCard: View {
    let spec: TileSpec
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var prefs = Prefs.shared
    /// The cities of the plain clocks. A Time Converter keeps its own in its label.
    @AppStorage("world.cities") private var shared = ""
    @Environment(\.tile) private var t
    @State private var target: Int?
    @State private var pointed: WorldPlace?
    @State private var query = ""
    @State private var offset = 0
    /// The time and the pointer's way when the curve began to be dragged.
    @State private var scrubStart: (offset: Int, x: CGFloat)?
    @FocusState private var typing: Bool

    private static let most = 4
    private var converter: Bool { spec.kind == .timeConverter }
    private var home: WorldPlace { Globe.city(inZone: TimeZone.current.identifier) }

    private var places: [WorldPlace] {
        let label = converter ? store.spaces.lazy.flatMap(\.tiles).first { $0.id == spec.id }?.label ?? spec.label : shared
        return Array(TimeConverterTile.places(label).prefix(Self.most))
    }

    private func save(_ places: [WorldPlace]) {
        let label = WorldPlace.label(places)
        if converter { store.edit(spec.id) { $0.label = label } } else { shared = label }
    }

    /// Puts a place where the chosen city stood, or in front of the others: the first ones are on the tile.
    private func choose(_ place: WorldPlace) {
        var next = places
        if let target, next.indices.contains(target) {
            next[target] = place
            // The same place twice says nothing new.
            next = next.enumerated().filter { $0.offset == target || $0.element.name != place.name || $0.element.zone != place.zone }.map(\.element)
        } else {
            next.removeAll { $0.name == place.name && $0.zone == place.zone }
            next.insert(place, at: 0)
        }
        withAnimation(Motion.snappy) {
            save(Array(next.prefix(Self.most)))
            target = nil
            query = ""
        }
        typing = false
    }

    var body: some View {
        TimelineView(ClockText.schedule(seconds: false)) { context in
            let moment = context.date.addingTimeInterval(TimeInterval(offset * 60))
            let list = places
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    header(moment)
                    if query.isEmpty { cities(list, moment) } else { results(moment) }
                    Spacer(minLength: 0)
                    field
                }
                .frame(width: 322)
                VStack(spacing: 8) {
                    GlobeView(
                        home: home, places: list, selected: target.flatMap { list.indices.contains($0) ? list[$0] : nil },
                        date: moment, pointed: $pointed, choose: choose
                    )
                    hint(list, moment)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(18)
        }
        .onChange(of: typing) { HoverCards.shared.typing = typing }
    }

    private func header(_ moment: Date) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) {
                Text(clock(moment, .current)).font(.system(size: 29, weight: .medium)).monospacedDigit().tracking(-0.5)
                Text(offset == 0 ? home.name : home.name + "  " + TimeConverterTile.offsetText(offset).lowercased())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(offset == 0 ? t.fg : CardInk.line(t))
                Text(moment.formatted(.dateTime.month(.wide).day().year())).font(.system(size: 11)).foregroundStyle(t.dim)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            DayCurve(moment: moment)
                .frame(width: 104, height: 54)
                .contentShape(Rectangle())
                .gesture(
                    // A drag once it has moved a little, else a click.
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard scrubStart != nil || hypot(value.translation.width, value.translation.height) >= 3 else { return }
                            let start = scrubStart ?? (offset: offset, x: value.translation.width)
                            if scrubStart == nil { scrubStart = start }
                            // The width of the curve is one day; the time moves in quarter hours.
                            let quarters = (Double(value.translation.width - start.x) / 104 * 96).rounded()
                            offset = min(max(start.offset + Int(quarters) * 15, -2880), 2880)
                        }
                        .onEnded { _ in
                            if scrubStart == nil { withAnimation(Motion.release) { offset = 0 } }
                            scrubStart = nil
                        }
                )
                .help("Drag to try another time. Click to go back to now.")
                .accessibilityLabel("Try another time")
                .accessibilityAdjustableAction { offset += $0 == .increment ? 15 : -15 }
        }
        .frame(height: 64, alignment: .top)
    }

    private func cities(_ list: [WorldPlace], _ moment: Date) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(list.enumerated()), id: \.offset) { index, place in
                CityCell(
                    place: place, moment: moment, chosen: target == index,
                    remove: list.count > 3 ? {
                        var next = places
                        guard next.indices.contains(index) else { return }
                        next.remove(at: index)
                        target = nil
                        withAnimation(Motion.snappy) { save(next) }
                    } : nil
                ) { target = target == index ? nil : index }
            }
        }
    }

    private func results(_ moment: Date) -> some View {
        let found = Globe.search(query, limit: 4)
        return Group {
            if found.isEmpty {
                Text("No city by that name. Pick the place on the globe.")
                    .font(.system(size: 12)).foregroundStyle(t.dim).frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(found, id: \.place.id) { city in
                        CityCell(place: city.place, detail: city.country, moment: moment, chosen: false, remove: nil) { choose(city.place) }
                    }
                }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 7) {
            Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(t.dim)
            TextField("Add city", text: $query, prompt: Text("Add city").foregroundColor(t.dim))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(t.fg)
                .focused($typing)
                .accessibilityLabel("Add city")
                .onSubmit { if let first = Globe.search(query, limit: 1).first { choose(first.place) } }
                .onExitCommand {
                    query = ""
                    typing = false
                }
        }
        .frame(height: 18)
        .padding(.leading, 2)
    }

    /// The line under the globe: the place under the pointer, or what a click will do.
    private func hint(_ list: [WorldPlace], _ moment: Date) -> some View {
        Group {
            if let pointed {
                Text(pointed.name).foregroundColor(t.fg).fontWeight(.semibold) + Text("  " + clock(moment, pointed.timeZone)).foregroundColor(t.dim)
            } else if let target, list.indices.contains(target) {
                Text("Click a place to replace " + list[target].name).foregroundColor(t.dim)
            } else {
                Text("Click any place. Drag to turn, scroll to zoom.").foregroundColor(t.dim)
            }
        }
        .font(.system(size: 11))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 16)
    }
}

private struct CityCell: View {
    let place: WorldPlace
    var detail: String?
    let moment: Date
    let chosen: Bool
    let remove: (() -> Void)?
    let action: () -> Void
    @Environment(\.tile) private var t
    @State private var hovering = false

    var body: some View {
        let day = Globe.isDay(place, at: moment)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(place.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 2)
                    Image(systemName: day ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(day ? CardInk.sun(t) : CardInk.moon(t))
                        .opacity(hovering && remove != nil ? 0 : 1)
                        .accessibilityLabel(day ? "Day" : "Night")
                }
                HStack(spacing: 4) {
                    Text(detail ?? difference).font(.system(size: 11)).foregroundStyle(t.dim).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(clock(moment, place.timeZone)).font(.system(size: 11.5, weight: .semibold)).monospacedDigit().fixedSize()
                }
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .cardCell(ring: chosen ? CardInk.sun(t) : nil)
        }
        .buttonStyle(PressableStyle())
        .overlay(alignment: .topTrailing) {
            if hovering, let remove {
                Button(action: remove) {
                    Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(t.dim).frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(3)
                .accessibilityLabel("Remove " + place.name)
            }
        }
        .onHoverAlways { hovering = $0 }
    }

    /// How far the place is from here, and the weekday when it is another one.
    private var difference: String {
        let minutes = (place.timeZone.secondsFromGMT(for: moment) - TimeZone.current.secondsFromGMT(for: moment)) / 60
        let hours = abs(minutes) / 60, rest = abs(minutes) % 60
        let text = minutes == 0 ? "Same time" : (minutes < 0 ? "−" : "+") + String(hours) + (rest == 0 ? "" : String(format: ":%02d", rest)) + "h"
        var there = Calendar(identifier: .gregorian)
        there.timeZone = place.timeZone
        let a = there.component(.weekday, from: moment), b = Calendar.current.component(.weekday, from: moment)
        return a == b ? text : text + " · " + Calendar.current.shortWeekdaySymbols[a - 1]
    }
}

/// The day as a wave from midnight to midnight, over the horizon while it is light, with a dot at the time.
private struct DayCurve: View {
    let moment: Date
    @Environment(\.tile) private var t

    var body: some View {
        Canvas { context, size in
            let c = Calendar.current.dateComponents([.hour, .minute], from: moment)
            let now = (Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60) / 24
            func point(_ share: Double) -> CGPoint {
                let height = (1 - cos(share * 2 * .pi)) / 2
                return CGPoint(x: 5 + CGFloat(share) * (size.width - 10), y: size.height - 6 - CGFloat(height) * (size.height - 12))
            }
            var wave = Path()
            wave.move(to: point(0))
            for step in 1...48 { wave.addLine(to: point(Double(step) / 48)) }
            context.stroke(wave, with: .color(t.fg.opacity(0.4)), lineWidth: 1.2)
            var horizon = Path()
            horizon.move(to: CGPoint(x: 0, y: size.height / 2))
            horizon.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(horizon, with: .color(t.fg.opacity(0.2)), lineWidth: 1)
            let at = point(now)
            context.fill(Path(ellipseIn: CGRect(x: at.x - 8, y: at.y - 8, width: 16, height: 16)), with: .color(t.fg.opacity(0.14)))
            context.fill(Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8)), with: .color(t.fg))
        }
    }
}

// MARK: Weather

struct WeatherCard: View {
    @ObservedObject private var service = WeatherService.shared
    @Environment(\.tile) private var t

    var body: some View {
        if let report = service.report {
            VStack(alignment: .leading, spacing: 12) {
                header(report)
                Grid(horizontalSpacing: 7, verticalSpacing: 7) {
                    GridRow {
                        cell("Feels Like", degrees(report.feels), "thermometer.medium")
                        cell("Humidity", percent(report.humidity), "humidity")
                        cell("Rain", percent(report.rain), "cloud.rain")
                    }
                    GridRow {
                        cell("Wind" + (report.windFrom.map { " " + Self.compass($0) } ?? ""),
                             String(Int(report.wind.rounded())) + (report.miles ? " mph" : " km/h"), "wind")
                        cell("UV Index", report.uv.map { String(Int($0.rounded())) } ?? "–", "sun.max")
                        cell("Sunset", report.sunset.map { clock($0, report.zone) } ?? "–", "sunset")
                    }
                }
                HStack(spacing: 0) {
                    ForEach(report.ahead().prefix(7)) { hour in
                        VStack(spacing: 7) {
                            Text(label(hour.time, report.zone)).font(.system(size: 9.5)).foregroundStyle(t.dim)
                            icon(hour.code, hour.day, 13).frame(height: 15)
                            Text(degrees(hour.temp)).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 4)
                .cardCell(12)
            }
            .padding(16)
        } else {
            Text(service.problem ?? "Loading…").font(.system(size: 13, weight: .medium)).foregroundStyle(t.dim)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ report: WeatherService.Report) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(report.city).font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                // Only on a report too old to pass for the weather now.
                if let age = report.age() { Text(age).font(.system(size: 11)).foregroundStyle(t.dim).fixedSize() }
            }
            .lineLimit(1)
            HStack(spacing: 9) {
                icon(report.code, report.day, 27)
                Text(degrees(report.temp)).font(.system(size: 31, weight: .semibold)).tracking(-0.5)
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(WeatherService.condition(report.code, day: report.day).name).font(.system(size: 13, weight: .medium))
                    Text("↑ " + degrees(report.high) + "  ↓ " + degrees(report.low)).font(.system(size: 11)).foregroundStyle(t.dim)
                }
                .lineLimit(1)
            }
            .monospacedDigit()
        }
    }

    private func icon(_ code: Int, _ day: Bool, _ size: CGFloat) -> some View {
        // Drawn in outline on the card, where there is room for it.
        Image(systemName: WeatherService.condition(code, day: day).symbol.replacingOccurrences(of: ".fill", with: ""))
            .font(.system(size: size, weight: .regular))
    }

    private func cell(_ title: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 10)).foregroundStyle(t.dim)
                Text(value).font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(t.dim)
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 44)
        .cardCell()
        .accessibilityElement(children: .combine)
    }

    private func percent(_ value: Double?) -> String { value.map { String(Int($0.rounded())) + "%" } ?? "–" }

    private func label(_ date: Date, _ zone: TimeZone) -> String {
        let p = ClockText.parts(date, zone: zone, twentyFour: ClockText.twentyFour)
        return p.meridiem.isEmpty ? p.hour : p.hour + " " + p.meridiem
    }

    /// The side the wind comes from.
    private static func compass(_ degrees: Double) -> String {
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int((degrees / 45).rounded()) % 8
        return names[index < 0 ? index + 8 : index]
    }
}

// MARK: Calendar

struct CalendarCard: View {
    @ObservedObject private var service = CalendarService.shared
    @Environment(\.tile) private var t
    // Its own day, apart from the one chosen in the notch panel's Calendar tab.
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var events: [CalendarService.DayEvent] = []
    @State private var month = Date()
    @State private var busy: Set<Int> = []

    private var calendar: Calendar { Calendar.current }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased()).foregroundStyle(CardInk.red(t))
                Text(day.formatted(.dateTime.day()))
                Text("W" + String(calendar.component(.weekOfYear, from: day))).foregroundStyle(t.dim)
                Spacer()
                arrow("chevron.left", "The month before") { turn(-1) }
                Text(month.formatted(.dateTime.month(.abbreviated)).uppercased()).foregroundStyle(CardInk.red(t)).frame(minWidth: 32)
                arrow("chevron.right", "The month after") { turn(1) }
            }
            .font(.system(size: 12, weight: .bold))
            .frame(height: 16)
            HStack(alignment: .top, spacing: 16) {
                agenda.frame(width: 176).frame(maxHeight: .infinity, alignment: .top)
                grid.frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .onAppear {
            service.start()
            show(Date())
        }
        .onChange(of: service.access) { read() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged).receive(on: DispatchQueue.main)) { _ in read() }
    }

    private func show(_ date: Date) {
        day = calendar.startOfDay(for: date)
        month = date
        read()
    }

    private func read() {
        events = service.events(on: day)
        busy = service.busyDays(inMonthOf: month)
    }

    private func turn(_ by: Int) {
        guard let next = calendar.date(byAdding: .month, value: by, to: month) else { return }
        month = next
        busy = service.busyDays(inMonthOf: next)
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(t.dim).frame(width: 18, height: 18).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var agenda: some View {
        switch service.access {
        case .granted:
            if events.isEmpty {
                Text("Nothing on this day").font(.system(size: 12)).foregroundStyle(t.dim)
                    .frame(maxWidth: .infinity, minHeight: 40).cardCell()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 6) { ForEach(events) { row($0) } }
                }
            }
        case .notAsked:
            ask("Show the events of your calendars here.", "Show My Calendar") { service.request() }
        case .denied:
            ask("Perch has no access to your calendars.", "Open Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
            }
        }
    }

    private func row(_ event: CalendarService.DayEvent) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(event.color).frame(width: 3).padding(.vertical, 7)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.system(size: 11.5, weight: .semibold))
                Text(event.allDay ? "All day" : clock(event.start, .current) + " to " + clock(event.end, .current))
                    .font(.system(size: 10)).foregroundStyle(t.dim).monospacedDigit()
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .frame(height: 40)
        .cardCell(8)
        .accessibilityElement(children: .combine)
    }

    private func ask(_ text: String, _ button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 12)).foregroundStyle(t.dim).fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(button).font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 10).frame(height: 26).cardCell(7)
            }
            .buttonStyle(PressableStyle())
        }
    }

    private var grid: some View {
        let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let days = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let names = calendar.veryShortStandaloneWeekdaySymbols
        return VStack(spacing: 1) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    Text(names[(index + calendar.firstWeekday - 1) % 7])
                        .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(t.dim).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 14)
            ForEach(0..<((lead + days + 6) / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let number = row * 7 + column - lead + 1
                        if number >= 1, number <= days, let date = calendar.date(byAdding: .day, value: number - 1, to: first) {
                            dayButton(number, date)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 22)
                        }
                    }
                }
            }
        }
    }

    private func dayButton(_ number: Int, _ date: Date) -> some View {
        let today = calendar.isDateInToday(date)
        let shown = calendar.isDate(date, inSameDayAs: day)
        return Button {
            day = date
            events = service.events(on: date)
        } label: {
            Text(String(number))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(today ? Color.white : calendar.isDateInWeekend(date) ? t.dim : t.fg)
                .frame(width: 20, height: 20)
                .background {
                    if today { Circle().fill(Color(hex: "#E5243F")) } else if shown { Circle().fill(t.fg.opacity(0.14)) }
                }
                .overlay(alignment: .bottom) {
                    if busy.contains(number), !today { Circle().fill(t.dim).frame(width: 2.5, height: 2.5).offset(y: 1) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
    }
}

// MARK: Music

struct MusicHoverCard: View {
    @ObservedObject private var media = MediaController.shared
    /// Watched for the popover of the volume.
    @ObservedObject private var ui = DockUI.shared
    @Environment(\.tile) private var t
    @State private var lyrics = false

    var body: some View {
        if let now = media.now {
            VStack(spacing: 0) {
                banner(now)
                    .frame(height: 124)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(spacing: 2) {
                    Text(now.title).font(.system(size: 18, weight: .semibold)).minimumScaleFactor(0.8)
                    Text(now.artist).font(.system(size: 12)).foregroundStyle(t.dim)
                }
                .lineLimit(1)
                .padding(.top, 13)
                TrackLine(now: now).padding(.top, 5)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    button("speaker.wave.2.fill", "Volume", 12) { ui.toggle(HoverCards.volume) }
                        .tilePopover(HoverCards.volume) { VolumePopover() }
                        // The player may quit while it is open.
                        .onDisappear { if ui.popover == HoverCards.volume { ui.popover = nil } }
                    button("shuffle", now.shuffle ? "Turn Shuffle Off" : "Turn Shuffle On", 12, dim: !now.shuffle) { media.toggleShuffle() }
                    button("backward.fill", "Previous Track", 18) { media.send(.previous) }
                    button(now.playing ? "pause.fill" : "play.fill", now.playing ? "Pause" : "Play", 25) { media.send(.playPause) }
                    button("forward.fill", "Next Track", 18) { media.send(.next) }
                    button("arrow.up.left.and.arrow.down.right", "Full-Screen Player", 11) {
                        HoverCards.shared.close()
                        PlayerWindow.shared.open()
                    }
                    button("quote.bubble", lyrics ? "Hide Lyrics" : "Show Lyrics", 12, dim: !lyrics) {
                        withAnimation(Motion.release) { lyrics.toggle() }
                    }
                }
            }
            .padding(16)
        } else {
            Text("Not playing").font(.system(size: 13, weight: .medium)).foregroundStyle(t.dim)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func banner(_ now: MediaController.Now) -> some View {
        if lyrics {
            LyricsLines(now: now, ink: t.fg, size: 13, alignment: .center)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cardCell(11)
        } else if let art = media.art {
            Color.clear.overlay { Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill) }.clipped()
        } else {
            Image(systemName: "music.note").font(.system(size: 34)).foregroundStyle(t.dim)
                .frame(maxWidth: .infinity, maxHeight: .infinity).cardCell(11)
        }
    }

    private func button(_ symbol: String, _ label: String, _ size: CGFloat, dim: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(dim ? t.dim : t.fg)
                .frame(maxWidth: .infinity).frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Where the track is: the times over a bar that can be dragged.
private struct TrackLine: View {
    let now: MediaController.Now
    @ObservedObject private var playhead = MediaController.shared.playhead
    @Environment(\.tile) private var t
    @State private var scrub: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: now.playing ? 1 : 3600)) { context in
            let position = scrub.map { $0 * now.duration } ?? playhead.current(playing: now.playing, duration: now.duration, at: context.date)
            VStack(spacing: 3) {
                HStack {
                    Text(Fmt.clock(position))
                    Spacer()
                    Text(Fmt.clock(now.duration))
                }
                .font(.system(size: 10.5, weight: .semibold)).monospacedDigit().foregroundStyle(t.dim)
                GeometryReader { geometry in
                    let width = max(geometry.size.width, 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(t.fg.opacity(0.22))
                        Capsule().fill(t.fg).frame(width: max(5, width * (now.duration > 0 ? position / now.duration : 0)))
                    }
                    .frame(height: 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { scrub = Double(min(max($0.location.x / width, 0), 1)) }
                            .onEnded { value in
                                MediaController.shared.seek(to: Double(min(max(value.location.x / width, 0), 1)) * now.duration)
                                scrub = nil
                            }
                    )
                }
                .frame(height: 12)
                .accessibilityLabel("Position in the track")
                .accessibilityValue(Fmt.clock(position) + " of " + Fmt.clock(now.duration))
            }
        }
    }
}

// MARK: System

/// Every reading of the Mac at once, and the last minute of the chosen one as a line.
struct SystemCard: View {
    let start: TileKind
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t
    @State private var picked: String?

    private struct Reading: Identifiable {
        let id: String
        let value: String
        var note = ""
        /// The samples of the last minute. Empty for a reading that hardly moves.
        var history: [Double] = []
        /// The value at the top of the graph; nil scales to the largest sample.
        var ceiling: Double?
    }

    private var readings: [Reading] {
        let s = stats.now
        return [
            Reading(id: "CPU", value: Fmt.percent(s.cpu), note: s.cores.isEmpty ? "" : String(s.cores.count) + " cores", history: stats.cpuHistory, ceiling: 1),
            Reading(id: "GPU", value: s.gpu.map(Fmt.percent) ?? "–", history: s.gpu == nil ? [] : stats.gpuHistory, ceiling: 1),
            Reading(id: "Memory", value: Fmt.percent(s.memory), note: Fmt.bytes(Double(s.memUsed)), history: stats.memoryHistory, ceiling: 1),
            Reading(id: "Temperature", value: s.temp.map(degrees) ?? "–", history: s.temp == nil ? [] : stats.tempHistory, ceiling: 110),
            Reading(id: "Fan", value: s.fan.map { String(Int($0)) } ?? "None", note: s.fan == nil ? "" : "rpm"),
            Reading(id: "Disk", value: Fmt.bytes(Double(s.diskFree)), note: "free"),
            Reading(id: "Download", value: Fmt.rate(s.down), history: stats.downHistory),
            Reading(id: "Upload", value: Fmt.rate(s.up), history: stats.upHistory),
            Reading(id: "Battery", value: s.battery.map(Fmt.percent) ?? "None", note: s.charging ? "charging" : ""),
        ]
    }

    /// The reading the widget itself shows, or the processor where that one has no graph.
    private var first: String {
        switch start {
        case .ram, .topMemory: return "Memory"
        case .network: return "Download"
        default: return "CPU"
        }
    }

    var body: some View {
        let all = readings
        let shown = all.first { $0.id == picked ?? first } ?? all[0]
        VStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(shown.value).font(.system(size: 19, weight: .semibold)).monospacedDigit()
                    Text(shown.id).font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text("Last minute").font(.system(size: 11)).foregroundStyle(t.dim)
                }
                Sparkline(values: shown.history, ceiling: shown.ceiling, color: CardInk.line(t))
                    .frame(maxHeight: .infinity)
            }
            .padding(12)
            .cardCell(12)
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(all[(row * 3)..<(row * 3 + 3)]) { cell($0, chosen: $0.id == shown.id) }
                }
            }
        }
        .padding(14)
        .onAppear { stats.start() }
    }

    private func cell(_ reading: Reading, chosen: Bool) -> some View {
        Button { picked = reading.id } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(reading.id).font(.system(size: 11.5, weight: .medium))
                HStack(spacing: 4) {
                    Text(reading.value).foregroundStyle(t.dim)
                    Spacer(minLength: 0)
                    Text(reading.note).foregroundStyle(t.dim).font(.system(size: 10))
                }
                .font(.system(size: 11.5, weight: .medium)).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .cardCell(ring: chosen ? CardInk.line(t) : nil)
        }
        .buttonStyle(PressableStyle())
        // Only a reading with a graph can be chosen.
        .allowsHitTesting(!reading.history.isEmpty)
    }
}
