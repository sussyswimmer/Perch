import AppKit
import SwiftUI

// The parts the menu bar panel is built from. One set of sizes, colors and states, so every tab
// and page reads as the same surface.

enum PanelStyle {
    static let width: CGFloat = 360
    static let pad: CGFloat = 12
    static let gap: CGFloat = 8
    static let radius: CGFloat = 12
    static let inner: CGFloat = 8

    static let card = Color.white.opacity(0.065)
    static let cardHover = Color.white.opacity(0.11)
    static let cardPressed = Color.white.opacity(0.15)
    static let line = Color.white.opacity(0.09)
    static let text = Color.white.opacity(0.95)
    static let dim = Color.white.opacity(0.66)
    static let faint = Color.white.opacity(0.5)
    /// Perch's own accent, the one chosen in Appearance. It does not fade while another app is in front.
    @MainActor static var accent: Color { Prefs.shared.accent }
    /// White on a dark accent, near black on a light one, so what sits on the accent can be read.
    @MainActor static var onAccent: Color {
        guard let color = NSColor(Prefs.shared.accent).usingColorSpace(.sRGB) else { return .white }
        let light: CGFloat = 0.2126 * color.redComponent + 0.7152 * color.greenComponent + 0.0722 * color.blueComponent
        return light > 0.62 ? Color.black.opacity(0.85) : Color.white
    }
    static let good = Color(red: 0.35, green: 0.84, blue: 0.5)
    static let warn = Color(red: 1, green: 0.68, blue: 0.24)
    static let bad = Color(red: 1, green: 0.42, blue: 0.4)

    static let title = Font.system(size: 13, weight: .medium)
    static let caption = Font.system(size: 11)
    static let label = Font.system(size: 10.5, weight: .semibold)
    static let number = Font.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit()
    static let big = Font.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit()

    /// Green while there is room, orange when it gets tight, red when it is nearly gone.
    static func level(_ value: Double) -> Color {
        value >= 0.9 ? bad : value >= 0.75 ? warn : good
    }
}

struct PanelCard<Content: View>: View {
    var padding: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: PanelStyle.radius, style: .continuous).fill(PanelStyle.card))
    }
}

/// The small title above a group of cards, with an optional button at its right end.
struct PanelSection<Content: View>: View {
    let title: String
    var symbol: String?
    var help = ""
    var action: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: PanelStyle.gap) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(PanelStyle.label)
                    .tracking(0.7)
                    .foregroundStyle(PanelStyle.faint)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let symbol, let action {
                    Button(action: action) {
                        Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(width: 22, height: 18)
                    }
                    .buttonStyle(PanelButtonStyle(compact: true))
                    .help(help)
                    .accessibilityLabel(help)
                }
            }
            .padding(.horizontal, 4)
            content
        }
    }
}

/// How every button in the panel answers the pointer: lighter under it, lighter still when
/// pressed, dim when it cannot be used.
struct PanelButtonStyle: ButtonStyle {
    var selected = false
    var compact = false
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, selected: selected, compact: compact, tint: tint)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let compact: Bool
        let tint: Color?
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let fill: Color = selected ? (tint ?? PanelStyle.accent) : configuration.isPressed ? PanelStyle.cardPressed : hover ? PanelStyle.cardHover : compact ? Color.clear : PanelStyle.card
            configuration.label
                .foregroundStyle(selected ? (tint == nil ? PanelStyle.onAccent : Color.white) : PanelStyle.text)
                .background(RoundedRectangle(cornerRadius: compact ? 6 : PanelStyle.inner + 1, style: .continuous).fill(fill))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : 0.4)
                .onHover { hover = $0 }
        }
    }
}

/// The switch of the panel. It keeps its color while another app is in front, which the
/// system's switch does not.
struct PanelSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? PanelStyle.accent : Color.white.opacity(0.2))
                    .frame(width: 36, height: 21)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Color.white).frame(width: 17, height: 17).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// A square that holds the symbol of a row.
struct PanelGlyph: View {
    let symbol: String
    var on = false
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(on ? PanelStyle.onAccent : PanelStyle.dim)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(on ? PanelStyle.accent : Color.white.opacity(0.08)))
            .accessibilityHidden(true)
    }
}

/// A switch with what it does written under its name.
struct PanelToggle<Extra: View>: View {
    let symbol: String
    let title: String
    var caption = ""
    @Binding var isOn: Bool
    @ViewBuilder var extra: Extra

    var body: some View {
        PanelCard {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $isOn) {
                    HStack(spacing: 10) {
                        PanelGlyph(symbol: symbol, on: isOn)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).font(PanelStyle.title).foregroundStyle(PanelStyle.text)
                            if !caption.isEmpty {
                                Text(caption).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 4)
                    }
                }
                .toggleStyle(PanelSwitchStyle())
                if isOn { extra }
            }
        }
    }
}

extension PanelToggle where Extra == EmptyView {
    init(symbol: String, title: String, caption: String = "", isOn: Binding<Bool>) {
        self.init(symbol: symbol, title: title, caption: caption, isOn: isOn) { EmptyView() }
    }
}

/// A row that opens or runs something.
struct PanelRow: View {
    let symbol: String
    let title: String
    var caption = ""
    /// The key that does the same, or a short reading.
    var hint = ""
    var on = false
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PanelGlyph(symbol: symbol, on: on)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(PanelStyle.title).foregroundStyle(PanelStyle.text)
                    if !caption.isEmpty {
                        Text(caption).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim).lineLimit(2).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 4)
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(PanelStyle.dim)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.08)))
                }
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(PanelStyle.faint).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(PanelButtonStyle())
    }
}

/// A bar that fills from the left.
struct PanelMeter: View {
    let value: Double
    var color: Color?
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(color ?? PanelStyle.level(value)).frame(width: max(height, geo.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The last readings as a line, so a number has its recent past beside it.
struct PanelSpark: View {
    let values: [Double]
    var color = PanelStyle.accent
    /// The value at the top edge. Nil scales to the largest reading.
    var top: Double?

    var body: some View {
        GeometryReader { geo in
            let high = max(top ?? (values.max() ?? 1), 0.0001)
            let step = values.count > 1 ? geo.size.width / CGFloat(values.count - 1) : 0
            let points = values.enumerated().map { index, value in
                CGPoint(x: CGFloat(index) * step, y: geo.size.height - 1 - CGFloat(min(1, max(0, value / high))) * (geo.size.height - 2))
            }
            ZStack {
                if points.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: geo.size.height))
                        points.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { path in
                        path.move(to: points[0])
                        points.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// One reading with its name: a tile in a row of tiles.
struct PanelStat: View {
    let title: String
    let value: String
    var symbol: String?
    var color = PanelStyle.text

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)).accessibilityHidden(true) }
                Text(title).font(PanelStyle.caption)
            }
            .foregroundStyle(PanelStyle.dim)
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: PanelStyle.radius, style: .continuous).fill(PanelStyle.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

/// A line of plain words: why something is empty, or what just happened.
struct PanelNote: View {
    let text: String
    var symbol = "info.circle"

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol).font(.system(size: 11)).padding(.top, 1).accessibilityHidden(true)
            Text(text).font(PanelStyle.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(PanelStyle.dim)
        .padding(.horizontal, 4)
    }
}

/// A name at the left and a reading at the right.
struct PanelLine: View {
    let title: String
    let value: String
    var color = PanelStyle.text

    var body: some View {
        HStack {
            Text(title).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
            Spacer(minLength: 8)
            Text(value).font(PanelStyle.number).foregroundStyle(color).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

struct AppIcon: View {
    let path: String
    var size: CGFloat = 22
    @ObservedObject private var icons = IconStudio.shared

    var body: some View {
        Image(nsImage: PerchIcon.image(for: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct PanelHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Scrolls only when its content is taller than the room there is. Until then it is exactly as
/// tall as its content, so the panel fits what it shows.
struct FittedScroll<Content: View>: View {
    let limit: CGFloat
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 120

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content.background(GeometryReader { geo in Color.clear.preference(key: PanelHeightKey.self, value: geo.size.height) })
        }
        .frame(height: max(40, min(height, limit)))
        .onPreferenceChange(PanelHeightKey.self) { height = $0 }
    }
}
