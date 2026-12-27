import AppKit
import SwiftUI

// What every tile shares: its colors and metrics, its rounded shell, the small gauges, and the
// edit mode (outline, remove button, drag to reorder). Tiles wear the film's look, softened:
// rounded panes with a hairline edge, and every gauge in the one ink, white on dark or black on light.

/// A measurement. The film draws them all in the ink; only the second line of a two-line graph
/// is dimmer.
enum Signal {
    case cpu, gpu, ram, temp, down, up, battery, disk
}

/// Colors and metrics of the tiles in one bar. Handed down through the environment, so the same
/// tile views draw the real dock, the settings preview and the library.
struct TileStyle {
    var h: CGFloat = 56
    var look: Look = Palette.all[0].look
    /// True in the settings window and the library, where there is nothing behind the bar to blur.
    var preview = false
    /// True in the notch panel: one plain face for numbers and names, as on the system's widgets.
    var refined = false
    /// The strength of the second ink.
    var dimness = 0.64
    /// Where the Space numbers over the bar end, from the left edge of the dock's window. Zero in a
    /// bar without them.
    var numbersEnd: CGFloat = 0
    /// How wide the dock's window is. Zero where a name over a tile has nothing to keep within.
    var room: CGFloat = 0

    init(h: CGFloat = 56, look: Look = Palette.all[0].look, preview: Bool = false, refined: Bool = false, room: CGFloat = 0) {
        self.h = h
        // Every gauge in one ink, whatever an older layout saved.
        var single = look
        single.mono = true
        self.look = single
        self.preview = preview
        self.refined = refined
        self.room = room
    }

    /// Scale of everything inside a tile. Tiles are designed at a height of 56 points.
    var u: CGFloat { h / 56 }

    private var barLuminance: Double {
        Color(hex: look.barHex).luminance * look.barOpacity + (look.blur ? 0.18 : 0.5) * (1 - look.barOpacity)
    }

    var isLight: Bool {
        Color(hex: look.tileHex).luminance * look.tileOpacity + barLuminance * (1 - look.tileOpacity) > 0.55
    }

    /// True when the look wears its colors; otherwise everything is drawn in greys.
    var vivid: Bool { look.vivid == true }
    /// The pane of a tile, over the bar.
    var fill: Color { (vivid ? Color(hex: look.tileHex) : Color(hex: look.tileHex).greyed).opacity(look.tileOpacity) }
    /// The ink: white on the dark bar, black on the light one.
    var fg: Color { isLight ? Color.black : Color.white }
    var dim: Color { fg.opacity(dimness) }
    var faint: Color { fg.opacity(0.13) }
    /// The 1 px edge of a tile.
    var edge: Color { fg.opacity(min(max(look.border, 0), 0.4)) }
    var accent: Color { paint(Color(hex: look.accentHex)) }
    /// A color as this look draws it: as it is, or as the ink in a look of greys.
    func paint(_ color: Color) -> Color { vivid ? color : color.unhued(fg) }
    /// The corner of a tile: the bar's corner less the space between them, never more than a
    /// third of the tile.
    var radius: CGFloat { max(4, min(h * 0.3, (CGFloat(look.radius) - 7) * u)) }

    func signal(_ signal: Signal) -> Color {
        let ink = vivid ? accent : fg
        return signal == .up ? ink.opacity(0.5) : ink
    }

    /// The data face: the system face with digits of one width, so readings do not jiggle.
    func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size * u, weight: weight).monospacedDigit()
    }

    /// The reading face: names and titles, in the same system face.
    func text(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size * u, weight: weight)
    }
}

private struct TileStyleKey: EnvironmentKey {
    static let defaultValue = TileStyle()
}

extension EnvironmentValues {
    var tile: TileStyle {
        get { self[TileStyleKey.self] }
        set { self[TileStyleKey.self] = newValue }
    }
}

extension TileSpec {
    func width(_ h: CGFloat) -> CGFloat {
        // A gap is narrower than a tile of the same size.
        if kind == .spacer { return (h * (size == .compact ? 0.25 : size == .medium ? 0.55 : 1)).rounded() }
        return (h * size.units).rounded()
    }
}

extension Color {
    /// The same lightness without a hue: a grey stays as it is, a color becomes the grey of its
    /// brightness, at its own opacity.
    var greyed: Color {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return self }
        let spread = max(c.redComponent, c.greenComponent, c.blueComponent) - min(c.redComponent, c.greenComponent, c.blueComponent)
        guard spread >= 0.04 else { return self }
        let level = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return Color(white: Double(level)).opacity(Double(c.alphaComponent))
    }

    /// This color when it is black, white or a grey; otherwise the ink given, at this color's opacity.
    func unhued(_ ink: Color) -> Color {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return ink }
        let spread = max(c.redComponent, c.greenComponent, c.blueComponent) - min(c.redComponent, c.greenComponent, c.blueComponent)
        return spread < 0.04 ? self : ink.opacity(Double(c.alphaComponent))
    }
}

/// The rounded pane of a tile: its fill and a 1 px hairline edge.
struct TileShell<Content: View>: View {
    let size: TileSize
    /// True for content with a clear background of its own, such as the Downloads icon: no box behind it.
    var bare = false
    let content: Content
    @Environment(\.tile) private var t

    init(_ size: TileSize, bare: Bool = false, @ViewBuilder content: () -> Content) {
        self.size = size
        self.bare = bare
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: t.radius, style: .continuous)
        content
            .foregroundStyle(t.fg)
            .frame(width: (t.h * size.units).rounded(), height: t.h)
            .background(bare ? Color.clear : t.fill)
            .clipShape(shape)
            .overlay {
                if !bare { shape.strokeBorder(t.edge, lineWidth: 1).allowsHitTesting(false) }
            }
            .contentShape(shape)
    }
}

/// The small label of a gauge, in sentence case and the quieter color.
struct TileLabel: View {
    let text: String
    @Environment(\.tile) private var t

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(t.text(9.5, .semibold))
            .foregroundStyle(t.dim)
            .lineLimit(1)
            .fixedSize()
    }
}

struct RingGauge: View {
    let value: Double
    var color: Color
    var width: CGFloat = 4
    /// False for a reading that changes with every sample: gliding to each new value would redraw
    /// the ring for half a second out of every two.
    var animated = true
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(t.faint, lineWidth: width)
            Circle()
                .trim(from: 0, to: min(1, max(0.004, value)))
                .stroke(t.paint(color), style: StrokeStyle(lineWidth: width, lineCap: .butt))
                .rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
        .animation(reduceMotion || !animated ? nil : .easeOut(duration: 0.5), value: value)
    }
}

/// A line graph of recent samples, newest at the right edge.
struct Sparkline: View {
    let values: [Double]
    /// The value at the top edge. Nil scales to the largest sample.
    var ceiling: Double? = 1
    var color: Color
    var second: [Double] = []
    var secondColor: Color = .clear
    @Environment(\.tile) private var t

    var body: some View {
        Canvas { context, size in
            let top = max(ceiling ?? max(values.max() ?? 0, second.max() ?? 0), 0.0001)
            draw(second, top: top, color: t.paint(secondColor), filled: false, in: &context, size: size)
            draw(values, top: top, color: t.paint(color), filled: true, in: &context, size: size)
        }
    }

    private func draw(_ samples: [Double], top: Double, color: Color, filled: Bool, in context: inout GraphicsContext, size: CGSize) {
        guard samples.count > 1 else { return }
        let step = size.width / CGFloat(SystemStats.historyLength - 1)
        let start = size.width - step * CGFloat(samples.count - 1)
        var line = Path()
        for (index, sample) in samples.enumerated() {
            let point = CGPoint(
                x: start + CGFloat(index) * step,
                y: size.height - 1 - CGFloat(min(max(sample / top, 0), 1)) * (size.height - 2)
            )
            if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
        }
        if filled {
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .color(color.opacity(0.1)))
        }
        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
    }
}

/// A level shown as lit square segments, like the meter of a tape deck.
struct SegMeter: View {
    let value: Double
    var color: Color
    var segments = 12
    var vertical = false
    @Environment(\.tile) private var t

    var body: some View {
        Canvas { context, size in
            let count = max(segments, 1)
            let gap: CGFloat = 1.5
            let length = ((vertical ? size.height : size.width) - gap * CGFloat(count - 1)) / CGFloat(count)
            guard length > 0 else { return }
            let lit = value > 0.01 ? max(1, Int((min(value, 1) * Double(count)).rounded())) : 0
            for index in 0..<count {
                let offset = CGFloat(index) * (length + gap)
                let rect = vertical
                    ? CGRect(x: 0, y: size.height - offset - length, width: size.width, height: length)
                    : CGRect(x: offset, y: 0, width: length, height: size.height)
                context.fill(Path(rect), with: .color(index < lit ? t.paint(color) : t.faint))
            }
        }
    }
}

// MARK: Edit mode

/// State of the dock itself that is not saved: edit mode and the open tile popover.
@MainActor
final class DockUI: ObservableObject {
    static let shared = DockUI()

    @Published var editing = false {
        didSet { if editing { HoverCards.shared.close() } }
    }
    /// The tile whose popover is open, if any. The dock stays up while it is.
    @Published var popover: String? {
        // A tile's popover opens where a card would stand.
        didSet {
            if let popover, popover != HoverCards.volume { HoverCards.shared.close() }
            watchClicks()
        }
    }
    /// Hears clicks in other apps while a popover is open. macOS closes it only for clicks in Perch.
    private var clickMonitor: Any?
    @Published var draggingTile: String?
    /// True while auto-hide has the dock off the screen. Animations rest then.
    @Published var hidden = false
    private var lastDismiss: (id: String, at: Date) = ("", .distantPast)

    private init() {}

    /// Opens or closes a tile's popover. A click on the tile while its popover is open has
    /// already dismissed it, so that click must not open it again.
    func toggle(_ id: String) {
        if popover == id {
            popover = nil
        } else if !(lastDismiss.id == id && Date().timeIntervalSince(lastDismiss.at) < 0.25) {
            popover = id
        }
    }

    private func watchClicks() {
        if popover != nil, clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.popover = nil }
            }
        } else if popover == nil, let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
    }

    func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { self.popover == id },
            set: { open in
                if open {
                    self.popover = id
                } else if self.popover == id {
                    self.popover = nil
                    self.lastDismiss = (id, Date())
                }
            }
        )
    }
}

extension View {
    /// A popover above a tile, tracked by DockUI so the dock does not hide under it.
    func tilePopover<Panel: View>(_ id: String, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        modifier(TilePopover(id: id, panel: panel))
    }
}

/// Watches DockUI by itself: a view that only sets the popover is not drawn again, so its popover
/// would never come, and the dock and the panel would stay open for it.
private struct TilePopover<Panel: View>: ViewModifier {
    let id: String
    let panel: () -> Panel
    @ObservedObject private var ui = DockUI.shared

    init(id: String, panel: @escaping () -> Panel) {
        self.id = id
        self.panel = panel
    }

    func body(content: Content) -> some View {
        content
            .popover(isPresented: ui.binding(for: id), arrowEdge: .top, content: panel)
            // With its button gone, nothing else could say that it is closed.
            .onDisappear { if ui.popover == id { ui.popover = nil } }
    }
}

/// The menu entries every tile has.
struct TileMenu: View {
    let spec: TileSpec
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared

    var body: some View {
        if spec.kind.sizes.count > 1 {
            Picker("Size", selection: Binding(
                get: { spec.size },
                set: { size in store.edit(spec.id) { $0.size = size } }
            )) {
                ForEach(spec.kind.sizes) { size in
                    Text(size.title).tag(size)
                }
            }
            .pickerStyle(.inline)
            Divider()
        }
        Button("Move Left") { store.move(spec.id, by: -1) }
        Button("Move Right") { store.move(spec.id, by: 1) }
        Button(spec.kind == .app ? "Remove from Dock" : "Remove " + spec.kind.title) { store.remove(spec.id) }
        Divider()
        if NotchStore.shared.has(spec.id) {
            // A tile of the notch panel: the layout store passes the changes above on to the panel's own list.
            Menu("Replace With") {
                ForEach(TileCategory.allCases) { category in
                    let kinds = NotchStore.kinds.filter { $0.category == category && $0 != .folder }
                    if !kinds.isEmpty {
                        Menu(category.title) {
                            ForEach(kinds) { kind in
                                Button(kind.title) { NotchStore.shared.replace(spec.id, with: kind) }
                            }
                        }
                    }
                }
            }
            Button(NotchStore.shared.editing ? "Done Rearranging" : "Rearrange Widgets") { NotchStore.shared.editing.toggle() }
            Button("Panel Settings…") {
                NotchController.shared.collapseAll()
                AppDelegate.shared?.showSettings(pane: .notch)
            }
        } else {
            Button(ui.editing ? "Done Editing" : "Edit Dock") { ui.editing.toggle() }
            Button("Add Widgets…") { Library.shared.show() }
            Button("Perch Settings…") { AppDelegate.shared?.showSettings() }
        }
    }
}

/// Edit-mode behavior of one tile: it gets an outline with the tile's corners and a round remove button and can be dragged to
/// a new place. It does not wiggle: that is the phone's gesture, and the Mac's widgets stay still. Outside edit mode only apps and gaps move: like the icons of a dock they can be
/// dragged at any time, and dragged up and off the bar to remove them.
struct TileEditing: ViewModifier {
    let spec: TileSpec
    let h: CGFloat
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var model = DockModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tile) private var t
    @State private var pointer: CGFloat = 0
    @State private var consumed: CGFloat = 0
    @State private var removing = false

    /// An app or a gap of the dock's current Space.
    private var loose: Bool {
        TileKind.appsAndGaps.contains(spec.kind) && store.tiles.contains { $0.id == spec.id }
    }

    func body(content: Content) -> some View {
        let dragging = ui.draggingTile == spec.id
        content
            .allowsHitTesting(!ui.editing)
            .overlay {
                if ui.editing {
                    Film.shape(t.radius)
                        .strokeBorder(t.fg.opacity(0.45), lineWidth: 1)
                        .contentShape(Rectangle())
                }
            }
            .overlay(alignment: .topLeading) {
                if ui.editing {
                    Button { store.remove(spec.id) } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Film.onInk)
                            .frame(width: 17, height: 17)
                            .background(Film.ink, in: Circle())
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
                            .contentShape(Circle().inset(by: -4))
                    }
                    .buttonStyle(.plain)
                    .offset(x: -5, y: -5)
                    .accessibilityLabel("Remove " + spec.kind.title)
                    .transition(.opacity)
                }
            }
            .opacity(removing ? 0.4 : 1)
            .overlay(alignment: .top) {
                if removing { NameBubble(text: "Remove").offset(y: -30) }
            }
            .offset(x: pointer - consumed, y: dragging ? -5 : 0)
            .zIndex(dragging ? 3 : 0)
            .animation(.easeOut(duration: 0.14), value: dragging)
            .animation(.easeOut(duration: 0.12), value: removing)
            .gesture(ui.editing || loose ? drag : nil)
    }

    private func width(of tile: TileSpec) -> CGFloat {
        tile.kind == .apps ? model.appsWidth(size: h, spacing: prefs.spacing) : tile.width(h)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                if ui.draggingTile != spec.id {
                    ui.draggingTile = spec.id
                    PreviewController.shared.close()
                    HoverCards.shared.close()
                }
                pointer = value.translation.width
                removing = !ui.editing && loose && -value.translation.height > h * 1.5
                for _ in 0..<4 {
                    var step: CGFloat = 0
                    withAnimation(DockDrag.settle) {
                        step = store.reorderStep(spec.id, offset: pointer - consumed, spacing: prefs.spacing, width: width)
                        consumed += step
                    }
                    if step == 0 { break }
                }
            }
            .onEnded { _ in
                let remove = removing
                withAnimation(DockDrag.settle) {
                    pointer = 0
                    consumed = 0
                    removing = false
                }
                ui.draggingTile = nil
                if remove { store.remove(spec.id) }
            }
    }
}

/// Picks the view of a tile.
struct TileContent: View {
    let spec: TileSpec

    var body: some View {
        switch spec.kind {
        case .dotClock: DotClockTile(spec: spec)
        case .digitalClock: DigitalClockTile(spec: spec)
        case .numeralClock: NumeralClockTile(spec: spec)
        case .timeConverter: TimeConverterTile(spec: spec)
        case .date: DateTile(spec: spec)
        case .monthGrid: MonthGridTile(spec: spec)
        case .daysLeft: DaysLeftTile(spec: spec)
        case .daylight: DaylightTile(spec: spec)
        case .events: EventsTile(spec: spec)
        case .monitor: MonitorTile(spec: spec)
        case .cpu: CPUTile(spec: spec)
        case .ram: MemoryTile(spec: spec)
        case .network: NetworkTile(spec: spec)
        case .disk: DiskTile(spec: spec)
        case .battery: BatteryTile(spec: spec)
        case .topMemory: TopAppsTile(spec: spec, byMemory: true)
        case .topCPU: TopAppsTile(spec: spec, byMemory: false)
        case .music: MusicTile(spec: spec)
        case .pomodoro: PomodoroTile(spec: spec)
        case .sounds: SoundsTile(spec: spec)
        case .focus: FocusTile(spec: spec)
        case .toggles: TogglesTile(spec: spec)
        case .screenTime: ScreenTimeTile(spec: spec)
        case .tally: TallyTile(spec: spec)
        case .listening: ListeningTile(spec: spec)
        case .weather: WeatherTile(spec: spec)
        case .activeApps: ActiveAppsTile(spec: spec)
        case .appGroup: AppGroupTile(spec: spec)
        case .folder, .downloads: FolderTile(spec: spec)
        case .shelf: ShelfTile(spec: spec)
        case .shortcuts: ShortcutsTile(spec: spec)
        case .trash: TrashTile(spec: spec)
        case .app: SoloAppTile(spec: spec)
        case .link: LinkTile(spec: spec)
        case .spacer: SpacerBlock(spec: spec)
        case .apps: EmptyView()
        }
    }
}
