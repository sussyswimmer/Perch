import AppKit
import SwiftUI

// What Daylight draws: the dock tile, the chip beside the notch, and the readout in the menu bar.
// Each one reads Daylight.shared, which changes once a minute while a range is going and only at
// midnight while none is, so nothing here runs a timer of its own.

/// The color of Daylight's ring and its current dot: the ink, never the amber of a low sun.
private func daylightColor(_ t: TileStyle) -> Color {
    t.fg
}

// MARK: Dock tile

struct DaylightTile: View {
    let spec: TileSpec
    @ObservedObject private var daylight = Daylight.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t

    var body: some View {
        let state = daylight.state(for: spec.label)
        TileShell(spec.size) {
            Group {
                if spec.size == .compact {
                    compact(state)
                } else {
                    long(state, wide: spec.size == .wide)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(state))
        }
        .help(help(state))
        .contextMenu {
            Picker("Show", selection: Binding(
                get: { spec.label ?? "" },
                set: { id in LayoutStore.shared.edit(spec.id) { $0.label = id.isEmpty ? nil : id } }
            )) {
                Text("Active Range").tag("")
                ForEach(daylight.settings.ranges) { range in
                    Text(range.name.isEmpty ? "Untitled" : range.name).tag(range.id)
                }
            }
            .pickerStyle(.inline)
            Button("Daylight Settings…") { AppDelegate.shared?.showSettings(pane: .daylight) }
            Divider()
            TileMenu(spec: spec)
        }
    }

    // MARK: Numbers

    private var remaining: Bool { daylight.settings.remaining }

    private func share(_ now: DaylightNow) -> Double { DaylightFormat.share(now, remaining: remaining) }

    private func minutes(_ now: DaylightNow) -> Int { DaylightFormat.wholeMinutes(now, remaining: remaining) }

    /// The name on the tile: the range in progress, the next one, or Daylight itself.
    private func title(_ state: DaylightState) -> String {
        if state.off { return "Daylight" }
        if let now = state.now { return now.name.isEmpty ? "Untitled" : now.name }
        return state.nextName.map { $0.isEmpty ? "Untitled" : $0 } ?? "Daylight"
    }

    /// "Starts 09:00" while nothing is going, or "No range today".
    private func idleLine(_ state: DaylightState) -> String {
        if state.off { return "Off" }
        guard let next = state.next, Calendar.current.isDate(next, inSameDayAs: Date()) else { return "No range today" }
        return "Starts " + DaylightFormat.clock(next)
    }

    private func spoken(_ state: DaylightState) -> String {
        if state.off { return "Daylight is off" }
        guard let now = state.now else { return title(state) + ", " + idleLine(state) }
        let percent = String(Int((share(now) * 100).rounded())) + " percent"
        return title(state) + ", " + DaylightFormat.spoken(minutes: minutes(now)) + (remaining ? " left, " : " done, ") + percent
    }

    private func help(_ state: DaylightState) -> String {
        if state.off { return "Daylight is off. Turn it on in Settings, Daylight." }
        guard let now = state.now else { return idleLine(state) }
        return title(state) + ": " + DaylightFormat.time(minutes: minutes(now)) + (remaining ? " left" : " done") + ", until " + DaylightFormat.clock(now.end)
    }

    // MARK: Sizes

    /// A ring with the share or the time in the middle, and the name under it.
    private func compact(_ state: DaylightState) -> some View {
        let center: String
        if state.off {
            center = "Off"
        } else if let now = state.now {
            let text = daylight.settings.menuText
            center = text == .time || text == .minutes ? DaylightFormat.short(minutes: minutes(now)) : Fmt.percent(share(now))
        } else if let next = state.next, Calendar.current.isDate(next, inSameDayAs: Date()) {
            center = DaylightFormat.clock(next)
        } else {
            center = "–"
        }
        return VStack(spacing: 3 * t.u) {
            ZStack {
                RingGauge(value: state.now.map(share) ?? 0, color: daylightColor(t), width: 3.5 * t.u)
                Text(center)
                    .font(t.mono(state.now == nil ? 7.5 : 9, .bold))
                    .foregroundStyle(state.now == nil ? t.dim : t.fg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 6 * t.u)
            }
            .frame(width: 33 * t.u, height: 33 * t.u)
            Text(title(state))
                .font(t.text(8.5, .semibold))
                .foregroundStyle(t.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 48 * t.u)
        }
    }

    /// The name and the time left, one dot for every quarter hour (every five minutes when wide)
    /// lit up to now, and the start and the end.
    private func long(_ state: DaylightState, wide: Bool) -> some View {
        let step: TimeInterval = wide ? 300 : 900
        let cap = wide ? 96 : 48
        let now = state.now
        let span: TimeInterval? = now.map { $0.end.timeIntervalSince($0.start) }
            ?? state.next.flatMap { next in state.nextEnd.map { $0.timeIntervalSince(next) } }
        let count = span.map { min(cap, max(1, Int(($0 / step).rounded(.up)))) } ?? (wide ? 64 : 32)
        let current = now.map { min(count - 1, Int(($0.fraction * Double(count)).rounded(.down))) }
        let (columns, rows) = Self.grid(count, maxColumns: wide ? 34 : 18, minColumns: wide ? 16 : 8)
        // The medium tile has room for the time alone beside the name; the wide one adds the share.
        let headline: String = {
            // Beside "Starts 10:00 PM" the medium tile has no room for the name, so there it goes below.
            guard let now else { return wide ? idleLine(state) : "" }
            let time = DaylightFormat.time(minutes: minutes(now))
            return wide ? time + (remaining ? " left · " : " done · ") + Fmt.percent(share(now)) : time
        }()
        return VStack(alignment: .leading, spacing: 3 * t.u) {
            HStack(spacing: 6 * t.u) {
                Text(title(state))
                    .font(t.text(11, .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4 * t.u)
                Text(headline)
                    .font(t.mono(9.5, .semibold))
                    .foregroundStyle(now == nil ? t.dim : daylightColor(t))
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            DotField(
                columns: columns, rows: rows,
                filled: current ?? 0, total: count,
                lit: t.fg.opacity(0.72), unlit: t.faint,
                marked: current, mark: daylightColor(t)
            )
            HStack(spacing: 4 * t.u) {
                Text(now.map { DaylightFormat.clock($0.start) } ?? (wide ? " " : idleLine(state)))
                Spacer(minLength: 2 * t.u)
                if wide, let line = nextLine(state) {
                    Text(line).lineLimit(1)
                    Spacer(minLength: 2 * t.u)
                }
                Text(now.map { DaylightFormat.clock($0.end) } ?? " ")
            }
            .font(t.mono(8.5, .semibold))
            .foregroundStyle(t.dim)
            .lineLimit(1)
        }
        .padding(.horizontal, 9 * t.u)
        .padding(.vertical, 6 * t.u)
    }

    /// Columns and rows for a number of dots: at most maxColumns wide, with as few empty places as
    /// can be, so the last row is not left with a few strays. A short range keeps small dots in one row.
    static func grid(_ count: Int, maxColumns: Int, minColumns: Int) -> (columns: Int, rows: Int) {
        guard count > minColumns else { return (minColumns, 1) }
        var best = (columns: maxColumns, rows: (count + maxColumns - 1) / maxColumns)
        var waste = best.columns * best.rows - count
        for rows in [2, 3, 1, 4] {
            let columns = (count + rows - 1) / rows
            guard columns <= maxColumns, columns >= minColumns else { continue }
            let extra = columns * rows - count
            if extra < waste {
                best = (columns, rows)
                waste = extra
            }
        }
        return best
    }

    /// "Next: Gym 18:30", for the wide tile while a range is going.
    private func nextLine(_ state: DaylightState) -> String? {
        guard state.now != nil, let name = state.nextName, let next = state.next,
              Calendar.current.isDate(next, inSameDayAs: Date()) else { return nil }
        return "Next: " + name + " " + DaylightFormat.clock(next)
    }
}

// MARK: Notch chip

/// A small ring and the time left, to the right of the pill at rest. It is ambient: while a
/// recording, a focus session, a sleep timer, a countdown or a Pomodoro shows there, it steps aside.
struct DaylightChip: View {
    let side: CGFloat
    @ObservedObject private var daylight = Daylight.shared
    @ObservedObject private var prefs = NotchPrefs.shared

    var body: some View {
        if Self.shows, let now = daylight.now {
            let remaining = daylight.settings.remaining
            let text = Self.text(now, remaining: remaining)
            RingGauge(value: DaylightFormat.share(now, remaining: remaining), color: .white.opacity(0.85), width: 2.5, animated: false)
                .frame(width: side, height: side)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize()
                .accessibilityLabel(now.name + ", " + text + (remaining ? " left" : " done"))
                .help(now.name + ": " + text + (remaining ? " left" : " done"))
        }
    }

    static func text(_ now: DaylightNow, remaining: Bool) -> String {
        DaylightFormat.time(minutes: DaylightFormat.wholeMinutes(now, remaining: remaining))
    }

    /// True while the chip is wanted, a range is going and no real timer is beside the pill.
    @MainActor
    static var shows: Bool {
        let prefs = NotchPrefs.shared
        let daylight = Daylight.shared
        guard prefs.showDaylight, daylight.settings.enabled, daylight.now != nil else { return false }
        if ScreenRecorder.shared.recording || FocusSession.shared.active || SleepTimer.shared.active { return false }
        if prefs.showTimer && (Countdown.shared.active || Pomodoro.shared.running) { return false }
        return true
    }

    /// The room the chip takes beside the pill, for the width of the shape at rest.
    @MainActor
    static var width: CGFloat {
        guard shows, let now = Daylight.shared.now else { return 0 }
        let text = Self.text(now, remaining: Daylight.shared.settings.remaining)
        return 26 + CGFloat(text.count) * 7 + 6
    }
}

// MARK: Menu bar

/// The readout in the menu bar: a drawing, the number beside it, and a menu with the details.
/// It exists only while Daylight and its menu bar switch are both on.
@MainActor
final class DaylightBar: NSObject, NSMenuDelegate {
    static let shared = DaylightBar()
    private var item: NSStatusItem?
    private let menu = NSMenu()

    func apply() {
        let daylight = Daylight.shared
        let settings = daylight.settings
        let wanted = daylight.running && settings.enabled && settings.menuBar
        if wanted, item == nil {
            let made = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            made.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            menu.delegate = self
            made.menu = menu
            item = made
        } else if !wanted, let old = item {
            NSStatusBar.system.removeStatusItem(old)
            item = nil
        }
        guard let item, let button = item.button else { return }
        // Outside every range it either rests empty or steps out until the next start.
        if daylight.now == nil, !settings.showWhileIdle {
            if item.isVisible { item.isVisible = false }
            return
        }
        if !item.isVisible { item.isVisible = true }
        let look = Self.readout(settings, daylight.now)
        button.image = look.image
        button.title = look.text
        button.imagePosition = look.image == nil ? .noImage : look.text.isEmpty ? .imageOnly : .imageLeading
        button.appearsDisabled = daylight.now == nil
        let summary = Self.summary(daylight)
        button.toolTip = summary
        button.setAccessibilityLabel(summary)
    }

    /// The drawing and the words for one moment, also used by the preview in Settings.
    static func readout(_ settings: DaylightSettings, _ now: DaylightNow?) -> (image: NSImage?, text: String) {
        let fill = now.map { DaylightFormat.share($0, remaining: settings.remaining) } ?? 0
        let hours = now.map { Int(($0.end.timeIntervalSince($0.start) / 3600).rounded(.up)) } ?? 8
        let image = settings.menuGraphic ? DaylightGlyph.image(settings.menuStyle, fill: fill, segments: hours) : nil
        var text = now.map { DaylightFormat.readout($0, settings.menuText, remaining: settings.remaining) } ?? ""
        // With no drawing and no words chosen the item would be empty; the share stands in.
        if image == nil, text.isEmpty { text = now == nil ? "–" : Fmt.percent(fill) }
        return (image, text)
    }

    /// "Daylight: Workday, 3h 12m left (63%)".
    static func summary(_ daylight: Daylight) -> String {
        let settings = daylight.settings
        guard let now = daylight.now else {
            if let next = daylight.next, Calendar.current.isDate(next, inSameDayAs: Date()) {
                return "Daylight: " + (daylight.nextName ?? "next range") + " starts " + DaylightFormat.clock(next)
            }
            return "Daylight: no range today"
        }
        let minutes = DaylightFormat.wholeMinutes(now, remaining: settings.remaining)
        return "Daylight: " + now.name + ", " + DaylightFormat.time(minutes: minutes) + (settings.remaining ? " left (" : " done (")
            + Fmt.percent(DaylightFormat.share(now, remaining: settings.remaining)) + ")"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let daylight = Daylight.shared
        let settings = daylight.settings
        func info(_ text: String) {
            let row = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            row.isEnabled = false
            menu.addItem(row)
        }
        if let now = daylight.now {
            info(now.name.isEmpty ? "Untitled" : now.name)
            info(DaylightFormat.time(minutes: DaylightFormat.wholeMinutes(now, remaining: true)) + " left · "
                + Fmt.percent(DaylightFormat.share(now, remaining: settings.remaining)) + (settings.remaining ? " left" : " done"))
            info("Ends " + DaylightFormat.clock(now.end))
        } else {
            info("Daylight")
            info(daylight.next.map { Calendar.current.isDate($0, inSameDayAs: Date()) ? "Starts " + DaylightFormat.clock($0) : "No range today" } ?? "No range today")
        }
        if daylight.now != nil, let next = daylight.next, let name = daylight.nextName, Calendar.current.isDate(next, inSameDayAs: Date()) {
            info("Next: " + name + " " + DaylightFormat.clock(next))
        }
        menu.addItem(.separator())
        menu.addItem(ActionItem("Daylight Settings…") { AppDelegate.shared?.showSettings(pane: .daylight) })
    }
}

/// The seven drawings of the menu bar readout, as template images 18 points tall, so the menu bar
/// tints them like its own symbols.
enum DaylightGlyph {
    /// fill is the part drawn solid, 0 to 1. segments is the number of hours for the hours style.
    static func image(_ style: DaylightStyle, fill: Double, segments: Int) -> NSImage {
        let amount = CGFloat(min(max(fill, 0), 1))
        let count = min(max(segments, 1), 12)
        let size: NSSize
        switch style {
        case .pie, .ring: size = NSSize(width: 16, height: 18)
        case .dots: size = NSSize(width: 35, height: 18)
        case .bar: size = NSSize(width: 30, height: 18)
        case .thinBar: size = NSSize(width: 38, height: 18)
        case .hours: size = NSSize(width: 40, height: 18)
        case .battery: size = NSSize(width: 29, height: 18)
        }
        let image = NSImage(size: size, flipped: false) { _ in
            draw(style, fill: amount, segments: count, in: size)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Daylight"
        return image
    }

    static func title(_ style: DaylightStyle) -> String {
        switch style {
        case .pie: return "Pie"
        case .ring: return "Ring"
        case .dots: return "Dots"
        case .bar: return "Bar"
        case .thinBar: return "Thin Bar"
        case .hours: return "Hours"
        case .battery: return "Battery"
        }
    }

    private static func draw(_ style: DaylightStyle, fill: CGFloat, segments: Int, in size: NSSize) {
        let solid = NSColor.black
        let faint = NSColor.black.withAlphaComponent(0.3)
        let middle = size.height / 2
        /// Fills part of a shape from the left.
        func fillPart(_ shape: NSBezierPath, of rect: NSRect, _ part: CGFloat) {
            guard part > 0 else { return }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: NSRect(x: rect.minX, y: rect.minY, width: rect.width * min(part, 1), height: rect.height)).addClip()
            solid.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        switch style {
        case .pie:
            // A wedge that grows clockwise from twelve o'clock, inside a circle.
            let circle = NSRect(x: 1.5, y: middle - 6.5, width: 13, height: 13)
            let outline = NSBezierPath(ovalIn: circle)
            outline.lineWidth = 1
            solid.setStroke()
            outline.stroke()
            guard fill > 0 else { return }
            let center = NSPoint(x: circle.midX, y: circle.midY)
            let wedge = NSBezierPath()
            if fill >= 0.999 {
                wedge.appendOval(in: circle.insetBy(dx: 2, dy: 2))
            } else {
                wedge.move(to: center)
                wedge.appendArc(withCenter: center, radius: 4.5, startAngle: 90, endAngle: 90 - 360 * fill, clockwise: true)
                wedge.close()
            }
            solid.setFill()
            wedge.fill()
        case .ring:
            let center = NSPoint(x: size.width / 2, y: middle)
            let track = NSBezierPath(ovalIn: NSRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
            track.lineWidth = 2.2
            faint.setStroke()
            track.stroke()
            guard fill > 0 else { return }
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 6, startAngle: 90, endAngle: 90 - 360 * min(fill, 0.9999), clockwise: true)
            arc.lineWidth = 2.2
            arc.lineCapStyle = .butt
            solid.setStroke()
            arc.stroke()
        case .dots:
            // Five dots; the last one lit is lit only in part.
            for index in 0..<5 {
                let rect = NSRect(x: 1 + CGFloat(index) * 7, y: middle - 2.5, width: 5, height: 5)
                let dot = NSBezierPath(ovalIn: rect)
                faint.setFill()
                dot.fill()
                fillPart(dot, of: rect, fill * 5 - CGFloat(index))
            }
        case .bar:
            let body = NSRect(x: 1, y: middle - 5, width: 28, height: 10)
            let outline = NSBezierPath(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            outline.lineWidth = 1
            solid.setStroke()
            outline.stroke()
            let inner = body.insetBy(dx: 2, dy: 2)
            fillPart(NSBezierPath(roundedRect: inner, xRadius: 1.5, yRadius: 1.5), of: inner, fill)
        case .thinBar:
            let track = NSRect(x: 1, y: middle - 1.5, width: 36, height: 3)
            let shape = NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5)
            faint.setFill()
            shape.fill()
            fillPart(shape, of: track, fill)
        case .hours:
            // One segment for each hour of the range, at most twelve.
            let gap: CGFloat = 1.5
            let width = (38 - gap * CGFloat(segments - 1)) / CGFloat(segments)
            for index in 0..<segments {
                let rect = NSRect(x: 1 + CGFloat(index) * (width + gap), y: middle - 4, width: width, height: 8)
                let shape = NSBezierPath(roundedRect: rect, xRadius: min(1.5, width / 2), yRadius: min(1.5, width / 2))
                faint.setFill()
                shape.fill()
                fillPart(shape, of: rect, fill * CGFloat(segments) - CGFloat(index))
            }
        case .battery:
            let body = NSRect(x: 1, y: middle - 5.5, width: 24, height: 11)
            let outline = NSBezierPath(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
            outline.lineWidth = 1
            solid.setStroke()
            outline.stroke()
            solid.setFill()
            NSBezierPath(roundedRect: NSRect(x: body.maxX + 1, y: middle - 2.5, width: 2, height: 5), xRadius: 1, yRadius: 1).fill()
            let inner = body.insetBy(dx: 2, dy: 2)
            fillPart(NSBezierPath(roundedRect: inner, xRadius: 1.5, yRadius: 1.5), of: inner, fill)
        }
    }
}
