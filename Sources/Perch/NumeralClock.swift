import AppKit
import SwiftUI

// A clock face of four large numerals that run off the edges, with broad hands over them and the
// date in a small tag under the hub. Round or rounded square.

struct NumeralClockTile: View {
    let spec: TileSpec
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @Environment(\.tile) private var t

    private var round: Bool { spec.label == "round" }

    var body: some View {
        let side = t.h
        let shape = round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: t.radius, style: .continuous))
        TimelineView(ClockText.schedule(seconds: prefs.analogSeconds)) { context in
            NumeralFace(date: context.date, seconds: prefs.analogSeconds, light: t.isLight, round: round, hand: handColor)
        }
        .frame(width: side, height: side)
        .background(t.isLight ? Color.white : Color.black)
        .clipShape(shape)
        .overlay { rim }
        .contentShape(shape)
        .onTapGesture(perform: Self.openCalendar)
        .contextMenu {
            Button(round ? "Square Face" : "Round Face") {
                let label = round ? nil : "round"
                store.edit(spec.id) { $0.label = label }
            }
            Toggle("Second Hand", isOn: $prefs.analogSeconds)
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel("Clock")
        .help("Open Calendar")
    }

    private static func openCalendar() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    @ViewBuilder private var rim: some View {
        if round {
            Circle().strokeBorder(t.fg.opacity(0.1), lineWidth: 1)
        } else {
            RoundedRectangle(cornerRadius: t.radius, style: .continuous).strokeBorder(t.fg.opacity(0.1), lineWidth: 1)
        }
    }

    /// Red, as on a watch, unless the palette draws everything in its accent.
    private var handColor: Color { t.look.mono && t.accent.luminance < 0.9 ? t.accent : Color(hex: "#FF453A") }
}

/// The face itself, drawn for any square size.
struct NumeralFace: View {
    let date: Date
    var seconds = true
    var light = false
    /// A round face loses its corners, so the numerals sit a little further in.
    var round = false
    var hand = Color(hex: "#FF453A")

    var body: some View {
        Canvas { canvas, size in
            let s = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ink = light ? Color(hex: "#111214") : Color.white
            let face = light ? Color.white : Color.black

            // The numerals, large enough that each one is cut by the edge it stands at.
            let font = Font.system(size: s * (round ? 0.36 : 0.41), weight: .bold, design: .rounded)
            let reach = s * (round ? 0.33 : 0.37)
            let numerals: [(String, CGPoint)] = [
                ("12", CGPoint(x: center.x, y: center.y - reach)),
                ("3", CGPoint(x: center.x + reach, y: center.y)),
                ("6", CGPoint(x: center.x, y: center.y + reach)),
                ("9", CGPoint(x: center.x - reach, y: center.y)),
            ]
            for (text, point) in numerals {
                let resolved = canvas.resolve(Text(text).font(font).monospacedDigit().foregroundColor(ink.opacity(0.94)))
                canvas.draw(resolved, at: point, anchor: .center)
            }

            let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
            let sec = Double(c.second ?? 0)
            let minutes = Double(c.minute ?? 0) + sec / 60
            let hours = Double((c.hour ?? 0) % 12) + minutes / 60
            func point(_ turn: Double, _ length: CGFloat) -> CGPoint {
                let angle = turn * 2 * .pi - .pi / 2
                return CGPoint(x: center.x + CGFloat(cos(angle)) * length, y: center.y + CGFloat(sin(angle)) * length)
            }
            func line(_ turn: Double, from: CGFloat, to: CGFloat) -> Path {
                var path = Path()
                path.move(to: point(turn, from))
                path.addLine(to: point(turn, to))
                return path
            }

            // The date, under the hub, where the hands pass over it.
            if s >= 84 {
                let label = canvas.resolve(Text(Self.day.string(from: date)).font(.system(size: max(8, s * 0.062), weight: .semibold)).foregroundColor(ink.opacity(0.85)))
                let measured = label.measure(in: CGSize(width: s, height: s))
                let tag = CGRect(x: center.x - measured.width / 2 - s * 0.03, y: center.y + s * 0.1, width: measured.width + s * 0.06, height: measured.height + s * 0.022)
                canvas.fill(Path(roundedRect: tag, cornerRadius: tag.height / 2), with: .color(face.opacity(0.72)))
                canvas.fill(Path(roundedRect: tag, cornerRadius: tag.height / 2), with: .color(ink.opacity(0.12)))
                canvas.draw(label, at: CGPoint(x: tag.midX, y: tag.midY), anchor: .center)
            }

            // Broad hands with a slot down the middle. A rim in the face color lifts each hand off the numerals.
            func broad(_ turn: Double, length: CGFloat, width: CGFloat, slot: Color) {
                let body = line(turn, from: 0, to: length)
                canvas.stroke(body, with: .color(face), style: StrokeStyle(lineWidth: width + s * 0.03, lineCap: .round))
                canvas.stroke(body, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
                canvas.stroke(line(turn, from: length * 0.34, to: length * 0.9), with: .color(slot), style: StrokeStyle(lineWidth: width * 0.36, lineCap: .round))
            }
            broad(hours / 12, length: s * 0.26, width: s * 0.085, slot: hand)
            broad(minutes / 60, length: s * 0.4, width: s * 0.07, slot: face)

            if seconds {
                let needle = line(sec / 60, from: -s * 0.07, to: s * 0.45)
                canvas.stroke(needle, with: .color(face.opacity(0.6)), style: StrokeStyle(lineWidth: max(1, s * 0.012) + s * 0.016, lineCap: .round))
                canvas.stroke(needle, with: .color(hand), style: StrokeStyle(lineWidth: max(1, s * 0.012), lineCap: .round))
            }
            let hub = s * 0.05
            canvas.fill(Path(ellipseIn: CGRect(x: center.x - hub / 2, y: center.y - hub / 2, width: hub, height: hub)), with: .color(ink))
            let pin = s * 0.022
            canvas.fill(Path(ellipseIn: CGRect(x: center.x - pin / 2, y: center.y - pin / 2, width: pin, height: pin)), with: .color(hand))
        }
    }

    private static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return formatter
    }()
}
