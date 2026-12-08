import AppKit
import SwiftUI

// The parts the menu bar panel is built from. One set of sizes, colors and states, so every tab
// and page reads as the same surface.

enum PanelStyle {
    static let width: CGFloat = 360
    static let pad: CGFloat = 12
    static let gap: CGFloat = 8
    /// A card's corner, and the corner of what sits inside a card.
    static let radius: CGFloat = Film.Radius.l
    static let inner: CGFloat = Film.Radius.m

    /// A card is a step lighter than the ground, with a hairline edge (PanelCard and the buttons draw the edge).
    static let card = Film.raised
    static let cardHover = Film.hover
    static let cardPressed = Film.selected
    static let edge = Film.hairline
    static let line = Film.hairline
    static let text = Film.ink
    static let dim = Film.secondary
    static let faint = Film.label
    /// The film has no accent colour: what is on, or chosen, is white.
    static let accent = Film.ink
    /// What sits on the ink is dark.
    static let onAccent = Film.onInk
    /// Levels as brightness instead of green, orange and red.
    static let good = Color.white.opacity(0.64)
    static let warn = Color.white.opacity(0.86)
    static let bad = Color.white

    static let title = Font.system(size: 13, weight: .medium)
    static let caption = Font.system(size: 11)
    static let label = Film.labelFont
    static let number = Font.system(size: 12, weight: .semibold).monospacedDigit()
    static let big = Font.system(size: 22, weight: .semibold).monospacedDigit()

    /// Quiet while there is room, brighter when it gets tight, full white when it is nearly gone.
    static func level(_ value: Double) -> Color {
        Film.level(value)
    }
}

struct PanelCard<Content: View>: View {
    var padding: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .filmPane(PanelStyle.card, edge: PanelStyle.edge, radius: PanelStyle.radius)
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
                FilmLabel(title)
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

/// How every button in the panel answers the pointer: a rounded box that is lighter under it, lighter
/// still when pressed, edged when chosen, dim when it cannot be used. A tint no longer colours it.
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
            let fill: Color = selected ? Film.selected : configuration.isPressed ? PanelStyle.cardPressed : hover ? PanelStyle.cardHover : compact ? Color.clear : PanelStyle.card
            let shape = PanelButtonShape(compact: compact)
            configuration.label
                .foregroundStyle(PanelStyle.text)
                .background(shape.fill(fill))
                .overlay {
                    if selected {
                        shape.strokeBorder(Film.strong, lineWidth: 1).allowsHitTesting(false)
                    } else if !compact {
                        shape.strokeBorder(hover ? Film.strong : PanelStyle.edge, lineWidth: 1).allowsHitTesting(false)
                    }
                }
                .contentShape(shape)
                .opacity(enabled ? 1 : 0.4)
                .onHover { hover = $0 }
                .animation(Film.ease, value: hover)
        }
    }
}

/// The box of a panel button. Its corner follows its height: a row as tall as a card takes the
/// card's corner, a button the inner corner, a chip or a compact button the small one, so nothing
/// short turns into a pill.
private struct PanelButtonShape: InsettableShape {
    var compact: Bool
    /// How far the edge is drawn inside the box, for a border.
    var margin: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = compact || rect.height < 26 ? Film.Radius.s : rect.height < 40 ? PanelStyle.inner : PanelStyle.radius
        return Film.shape(max(0, radius - margin)).path(in: rect.insetBy(dx: margin, dy: margin))
    }

    func inset(by amount: CGFloat) -> PanelButtonShape {
        var copy = self
        copy.margin += amount
        return copy
    }
}

/// The switch of the panel, drawn as the film's switch: a grey capsule when off, the ink with a
/// dark knob when on. It looks the same while another app is in front.
struct PanelSwitchStyle: ToggleStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label
                FilmSwitchFace(isOn: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// A rounded square that holds the symbol of a row.
struct PanelGlyph: View {
    let symbol: String
    var on = false
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(on ? PanelStyle.onAccent : PanelStyle.dim)
            .frame(width: size, height: size)
            .background(Film.shape(Film.corner(size)).fill(on ? PanelStyle.accent : Film.lifted))
            .overlay { if !on { Film.shape(Film.corner(size)).strokeBorder(PanelStyle.edge, lineWidth: 1) } }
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
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelStyle.dim)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .overlay(Film.shape(Film.Radius.xs).strokeBorder(Film.strong, lineWidth: 1))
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
                Capsule().fill(Film.hairline)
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
                    .fill(color.opacity(0.08))
                    Path { path in
                        path.move(to: points[0])
                        points.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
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
                if let symbol { Image(systemName: symbol).font(.system(size: 10, weight: .medium)).foregroundStyle(PanelStyle.faint).accessibilityHidden(true) }
                FilmLabel(title)
            }
            Text(value).font(.system(size: 17, weight: .semibold).monospacedDigit()).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filmPane(PanelStyle.card, edge: PanelStyle.edge, radius: PanelStyle.radius)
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
