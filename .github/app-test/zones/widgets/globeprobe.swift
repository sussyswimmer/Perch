import AppKit
import SwiftUI
// The app's own globe in a small window. globeprobe plain|card ; prints what the pointer does to it.
func say(_ s: String) { print(s) }
struct TileStyle { var fg = Color.white; var dim = Color.gray; var look = Look() }
struct Look { var barColors: [Color] = [.black] }
private struct TileKey: EnvironmentKey { static let defaultValue = TileStyle() }
extension EnvironmentValues { var tile: TileStyle { get { self[TileKey.self] } set { self[TileKey.self] = newValue } } }
enum CardInk { static func sun(_ t: TileStyle, _ c: Double = 3) -> Color { .yellow }; static func red(_ t: TileStyle, _ c: Double = 4.5) -> Color { .red } }
final class WheelSteps {
    private var monitor: Any?
    func start(_ step: @escaping (Int) -> Void) { say("  hover in"); stop(quiet: true); monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in say("  scrolled"); step(1); return nil } }
    func stop() { stop(quiet: false) }
    private func stop(quiet: Bool) { if !quiet { say("  hover out") }; if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
}
final class Panel: NSPanel { override var canBecomeKey: Bool { true } }
final class Host<C: View>: NSHostingView<C> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }
struct Box: View { let name: String; var body: some View { Text(name).foregroundStyle(.white).frame(width: 157, height: 52).background(Color.white.opacity(0.08)).onHoverAlways { say("  box " + name + ($0 ? " in" : " out")) } } }
struct Inside: View {
    let rich: Bool
    @State private var pointed: WorldPlace?
    @State private var text = ""
    var body: some View {
        if rich { TimelineView(.periodic(from: Calendar.current.startOfDay(for: Date()), by: 60)) { _ in inner } } else { inner }
    }
    @ViewBuilder private var boxes: some View {
        if rich { LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) { ForEach(0..<4, id: \.self) { Box(name: "\($0)") } } } else { Box(name: "0"); Box(name: "2") }
    }
    private var inner: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                if rich { Color.gray.frame(width: 104, height: 54).help("Drag").frame(height: 64) } else { Spacer().frame(height: 64) }
                boxes; Spacer(minLength: 0); if rich { TextField("Add", text: $text).textFieldStyle(.plain) }
            }.frame(width: 322, alignment: .leading)
            VStack(spacing: 8) {
                GlobeView(home: WorldPlace(zone: "GMT", name: "GMT", latitude: 0, longitude: 0), places: [], selected: nil, date: Date(), pointed: $pointed) { say("  clicked " + $0.name) }
                Text(pointed?.name ?? "nothing").foregroundStyle(.white).frame(height: 16)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(18).onChange(of: pointed) { _, p in say("  points at " + (p == nil ? "nothing" : "a place")) }
    }
}
struct Grow: Shape {
    var height: CGFloat
    var animatableData: CGFloat { get { height } set { height = newValue } }
    func path(in rect: CGRect) -> Path { height > 0.5 ? Path(roundedRect: CGRect(x: 326, y: 340 - height, width: 604, height: height), cornerRadius: min(22, height / 2)) : Path() }
}
@MainActor final class Cards: ObservableObject { static let shared = Cards(); @Published var card = false; @Published var open = false }
struct Root: View {
    let rich: Bool
    @ObservedObject private var cards = Cards.shared
    var body: some View {
        ZStack(alignment: .topLeading) { Color.clear; if cards.card { card } }.ignoresSafeArea()
    }
    private var card: some View {
        let open = cards.open
        return GeometryReader { room in
            let shape = Grow(height: open ? 292 : 0)
            ZStack(alignment: .topLeading) {
                shape.fill(.black).allowsHitTesting(false)
                ZStack(alignment: .topLeading) { Inside(rich: rich).frame(width: 604, height: 292).id("a").transition(.opacity) }
                    .frame(width: 604, height: 292)
                    .background { Color.clear.onHoverAlways { say("  pane " + ($0 ? "in" : "out")) }.padding(.bottom, -8) }
                    .opacity(open ? 1 : 0).blur(radius: open ? 0 : 6).offset(x: 326, y: 48)
                    .frame(width: room.size.width, height: room.size.height, alignment: .topLeading).mask(shape)
            }
        }
    }
}
@main struct Main {
    @MainActor static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let high = NSScreen.screens[0].frame.height
        let mode = CommandLine.arguments.last ?? ""
        let whole = NSRect(x: 0, y: high - 661 - 378, width: NSScreen.screens[0].frame.width, height: 378)
        let p = Panel(contentRect: mode.contains("resized") ? NSRect(x: 0, y: 0, width: 800, height: 400) : whole, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1); p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = false; p.hidesOnDeactivate = false; p.becomesKeyOnlyIfNeeded = true
        let h = Host(rootView: Root(rich: mode.contains("rich"))); h.sizingOptions = []; p.contentView = h
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            p.setFrame(whole, display: true); Cards.shared.card = true; p.orderFrontRegardless()
            DispatchQueue.main.async { withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { Cards.shared.open = true } }
        }
        app.run()
    }
}
