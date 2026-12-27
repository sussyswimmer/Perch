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
struct Inside: View {
    @State private var pointed: WorldPlace?
    var body: some View {
        VStack(spacing: 8) {
            GlobeView(home: WorldPlace(zone: "GMT", name: "GMT", latitude: 0, longitude: 0), places: [], selected: nil, date: Date(), pointed: $pointed) { say("  clicked " + $0.name) }
            Text(pointed?.name ?? "nothing").foregroundStyle(.white).frame(height: 16)
        }
        .frame(width: 240, height: 252)
        .onChange(of: pointed) { _, p in say("  points at " + (p?.name ?? "nothing")) }
    }
}
struct Root: View {
    let card: Bool
    @State private var open = false
    var body: some View {
        GeometryReader { room in
            if card {
                let shape = RoundedRectangle(cornerRadius: 22)
                ZStack(alignment: .topLeading) {
                    shape.fill(.black).frame(width: 260, height: 270).offset(x: 40, y: 20).allowsHitTesting(false)
                    ZStack(alignment: .topLeading) { Inside().padding(9).id("a").transition(.opacity) }
                        .frame(width: 260, height: 270)
                        .opacity(open ? 1 : 0).blur(radius: open ? 0 : 6).offset(x: 40, y: 20)
                        .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                        .mask(Rectangle())
                }
            } else { Inside().padding(9).background(.black).offset(x: 40, y: 20) }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation(.spring(response: 0.38)) { open = true } } }
    }
}
@main struct Main {
    @MainActor static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let high = NSScreen.screens[0].frame.height
        let p = Panel(contentRect: NSRect(x: 600, y: high - 600, width: 500, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1); p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = false; p.hidesOnDeactivate = false; p.becomesKeyOnlyIfNeeded = true
        let h = Host(rootView: Root(card: CommandLine.arguments.last == "card")); h.sizingOptions = []; p.contentView = h; p.orderFrontRegardless()
        app.run()
    }
}
