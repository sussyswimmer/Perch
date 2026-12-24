import AppKit
import SwiftUI

/// Your time beside two or three other cities. Drag or scroll across it to see another time; a click comes back to now.
/// The tile's label holds the other cities as WorldPlace writes them, separated by commas. The card that opens
/// over the tile has a globe to choose them on, anywhere in the world.
struct TimeConverterTile: View {
    let spec: TileSpec
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared
    @ObservedObject private var notch = NotchStore.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Minutes away from now, in steps of a quarter hour.
    @State private var offset = 0
    @State private var dragStart: Int?
    @State private var wheel = WheelSteps()

    private static let defaults = ["Europe/London", "America/New_York", "Asia/Tokyo", "America/Los_Angeles", "Australia/Sydney"]
    private static let reach = 48 * 60
    private static let slots = ["First City", "Second City", "Third City"]

    /// The cities the pickers offer, by time zone.
    static let cities: [(id: String, city: String)] = [
        ("Pacific/Honolulu", "Honolulu"), ("America/Los_Angeles", "Los Angeles"), ("America/Denver", "Denver"), ("America/Chicago", "Chicago"),
        ("America/New_York", "New York"), ("America/Sao_Paulo", "São Paulo"), ("Europe/London", "London"),
        ("Europe/Paris", "Paris"), ("Europe/Berlin", "Berlin"), ("Africa/Johannesburg", "Johannesburg"),
        ("Asia/Dubai", "Dubai"), ("Asia/Kolkata", "Mumbai"), ("Asia/Bangkok", "Bangkok"),
        ("Asia/Ho_Chi_Minh", "Ho Chi Minh City"), ("Asia/Singapore", "Singapore"), ("Asia/Shanghai", "Shanghai"),
        ("Asia/Hong_Kong", "Hong Kong"), ("Asia/Seoul", "Seoul"), ("Asia/Tokyo", "Tokyo"), ("Australia/Sydney", "Sydney"),
        ("Pacific/Auckland", "Auckland"),
    ]

    /// At least three cities: the saved ones, then defaults that are not the zone you are in.
    static func places(_ label: String?) -> [WorldPlace] {
        var list = WorldPlace.list(label)
        for id in defaults where list.count < 3 && !list.contains(where: { $0.zone == id }) && id != TimeZone.current.identifier {
            list.append(Globe.city(inZone: id))
        }
        return list
    }

    private var shown: Int { spec.size == .wide ? 3 : 2 }
    private var editing: Bool { ui.editing || notch.editing }

    var body: some View {
        TileShell(spec.size) {
            TimelineView(ClockText.schedule(seconds: false)) { context in
                let moment = target(context.date)
                let places = [Globe.city(inZone: TimeZone.current.identifier)] + Self.places(spec.label).prefix(shown)
                if spec.size == .wide {
                    HStack(spacing: 0) {
                        ForEach(Array(places.enumerated()), id: \.offset) { index, place in
                            if index > 0 {
                                Rectangle().fill(t.fg.opacity(0.1)).frame(width: 1).padding(.vertical, 12 * t.u)
                            }
                            column(place, here: index == 0, moment: moment, now: context.date)
                        }
                    }
                    .padding(.horizontal, 3 * t.u)
                } else {
                    VStack(spacing: 2.5 * t.u) {
                        ForEach(Array(places.enumerated()), id: \.offset) { index, place in
                            row(place, here: index == 0, moment: moment, now: context.date)
                        }
                    }
                    .padding(.horizontal, 9 * t.u)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(drag, including: editing ? .none : .all)
        .onTapGesture { if !editing { reset() } }
        .onHover { inside in
            if inside && !editing { wheel.start { move(by: $0) } } else { wheel.stop() }
        }
        .onDisappear { wheel.stop() }
        .contextMenu { menu }
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            move(by: direction == .increment ? 1 : -1)
        }
        .help("Drag or scroll across it to try another time. Click to go back to now.")
    }

    // MARK: Layout

    /// Square-ish tile: one line per city, name at the left, time at the right.
    private func row(_ place: WorldPlace, here: Bool, moment: Date, now: Date) -> some View {
        let zone = place.timeZone
        let p = ClockText.parts(moment, zone: zone, twentyFour: ClockText.twentyFour)
        return HStack(alignment: .firstTextBaseline, spacing: 3.5 * t.u) {
            Image(systemName: Self.daytime(moment, zone) ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 6.5 * t.u, weight: .semibold))
                .foregroundStyle(here ? t.fg : t.dim)
                .frame(width: 8 * t.u)
            Text(name(place, here: here))
                .font(t.mono(7, .semibold))
                .foregroundStyle(here && offset != 0 ? t.accent : here ? t.fg : t.dim)
                .lineLimit(1)
            Spacer(minLength: 2)
            if let day = Self.otherDay(moment, zone, now: now) {
                Text(day).font(t.mono(6.5, .semibold)).foregroundStyle(t.dim)
            }
            HStack(alignment: .firstTextBaseline, spacing: 1.5 * t.u) {
                Text(p.hour + ":" + p.minute)
                    .font(t.text(11.5, .bold))
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText())
                if !p.meridiem.isEmpty {
                    Text(p.meridiem).font(t.mono(6, .semibold)).foregroundStyle(t.dim)
                }
            }
            .foregroundStyle(here ? t.fg : t.fg.opacity(0.88))
        }
        .lineLimit(1)
    }

    /// Wide tile: one column per city.
    private func column(_ place: WorldPlace, here: Bool, moment: Date, now: Date) -> some View {
        let zone = place.timeZone
        let p = ClockText.parts(moment, zone: zone, twentyFour: ClockText.twentyFour)
        return VStack(alignment: .leading, spacing: 1.5 * t.u) {
            HStack(spacing: 3 * t.u) {
                Image(systemName: Self.daytime(moment, zone) ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 6 * t.u, weight: .semibold))
                Text(name(place, here: here)).font(t.mono(6.5, .semibold))
            }
            .foregroundStyle(here && offset != 0 ? t.accent : here ? t.fg : t.dim)
            HStack(alignment: .firstTextBaseline, spacing: 1.5 * t.u) {
                Text(p.hour + ":" + p.minute)
                    .font(t.text(15, .bold))
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText())
                if !p.meridiem.isEmpty {
                    Text(p.meridiem).font(t.mono(6, .semibold)).foregroundStyle(t.dim)
                }
            }
            .minimumScaleFactor(0.7)
            Text(Self.otherDay(moment, zone, now: now) ?? " ")
                .font(t.mono(6, .semibold))
                .foregroundStyle(t.dim)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 5 * t.u)
    }

    /// The first line names your own zone, or how far it has moved from now.
    private func name(_ place: WorldPlace, here: Bool) -> String {
        if here && offset != 0 { return Self.offsetText(offset) }
        return Self.short[place.name] ?? place.name
    }

    @ViewBuilder private var menu: some View {
        if offset != 0 {
            Button("Back to Now") { reset() }
            Divider()
        }
        let list = Self.places(spec.label)
        ForEach(0..<shown, id: \.self) { slot in
            Picker(Self.slots[slot], selection: Binding(
                // A place chosen on the globe may not be one of the cities in this menu.
                get: { Self.cities.first { $0.id == list[slot].zone && $0.city == list[slot].name }?.id ?? "" },
                set: { id in
                    var next = list
                    next[slot] = Globe.city(inZone: id)
                    store.edit(spec.id) { $0.label = WorldPlace.label(next) }
                }
            )) {
                ForEach(TimeConverterTile.cities, id: \.id) { zone in
                    Text(zone.city).tag(zone.id)
                }
            }
        }
        Divider()
        TileMenu(spec: spec)
    }

    // MARK: Moving the time

    private var drag: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                let start = dragStart ?? offset
                if dragStart == nil { dragStart = offset }
                let steps = Int((value.translation.width / (5 * t.u)).rounded())
                set(start + steps * 15)
            }
            .onEnded { _ in dragStart = nil }
    }

    private func move(by steps: Int) {
        set(offset + steps * 15)
    }

    private func set(_ minutes: Int) {
        let next = max(-Self.reach, min(Self.reach, minutes))
        guard next != offset else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        offset = next
    }

    private func reset() {
        guard offset != 0 else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { offset = 0 }
    }

    /// Now, or the quarter hour the tile has been moved to.
    private func target(_ now: Date) -> Date {
        guard offset != 0 else { return now }
        let quarter: TimeInterval = 15 * 60
        let shifted = now.addingTimeInterval(TimeInterval(offset * 60)).timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: (shifted / quarter).rounded(.down) * quarter)
    }

    // MARK: Helpers

    /// Names too long for a line of the tile.
    private static let short = ["Ho Chi Minh City": "HCMC", "Ho Chi Minh": "HCMC", "Saigon": "HCMC", "Johannesburg": "Joburg"]

    static func offsetText(_ minutes: Int) -> String {
        let sign = minutes < 0 ? "−" : "+"
        let h = abs(minutes) / 60, m = abs(minutes) % 60
        if h == 0 { return sign + String(m) + "M" }
        return sign + String(h) + "H" + (m == 0 ? "" : " " + String(m) + "M")
    }

    static func daytime(_ date: Date, _ zone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let hour = calendar.component(.hour, from: date)
        return hour >= 7 && hour < 19
    }

    private static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE")
        return f
    }()

    /// The weekday in that zone when it is not today where you are.
    static func otherDay(_ date: Date, _ zone: TimeZone, now: Date) -> String? {
        var there = Calendar(identifier: .gregorian)
        there.timeZone = zone
        let a = there.dateComponents([.year, .month, .day], from: date)
        let b = Calendar.current.dateComponents([.year, .month, .day], from: now)
        guard a.year != b.year || a.month != b.month || a.day != b.day else { return nil }
        weekday.timeZone = zone
        return weekday.string(from: date).uppercased()
    }
}

/// Scrolling over the tile, read from the app's own events while the pointer is on it.
/// Fingers moving up or right move the time later.
final class WheelSteps {
    private var monitor: Any?
    private var carried: CGFloat = 0

    func start(_ step: @escaping (Int) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            let natural = event.isDirectionInvertedFromDevice
            let x = natural ? event.scrollingDeltaX : -event.scrollingDeltaX
            let y = natural ? -event.scrollingDeltaY : event.scrollingDeltaY
            self.carried += (x + y) * (event.hasPreciseScrollingDeltas ? 1 : 10)
            let steps = Int(self.carried / 8)
            if steps != 0 {
                self.carried -= CGFloat(steps) * 8
                step(steps)
            }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        carried = 0
    }

    deinit { stop() }
}
