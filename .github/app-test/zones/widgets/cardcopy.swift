import AppKit
import SwiftUI
// A card built from the app's own shape, host and panel, with a plain content. cardcopy MODE
func say(_ s: String) { print(s) }
@MainActor final class Cards: ObservableObject { static let shared = Cards(); @Published var card = false; @Published var open = false }
struct Inner: View {
    @State private var text = ""
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("11:03 AM").font(.system(size: 29, weight: .medium))
                Button { say("CARD arrow") } label: { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18).contentShape(Rectangle()) }.buttonStyle(.plain)
                Spacer(minLength: 0)
                HStack(spacing: 7) { Image(systemName: "plus").font(.system(size: 10)); TextField("Add city", text: $text, prompt: Text("Add city").foregroundColor(.gray)).textFieldStyle(.plain).font(.system(size: 12)) }.frame(height: 18)
            }.frame(width: 322, alignment: .leading)
            Canvas { c, s in c.fill(Path(ellipseIn: CGRect(origin: .zero, size: s)), with: .color(.white.opacity(0.06))) }.frame(width: 228, height: 228).contentShape(Circle()).onTapGesture { say("CARD globe") }
        }.padding(18).foregroundStyle(.white)
    }
}
struct CardCopy: View {
    let mode: String
    let open: Bool
    var body: some View {
        let size = CGSize(width: 604, height: 292)
        let place = CardPlace(bar: CGRect(x: 326, y: 340, width: 1267, height: 70), tile: CGRect(x: 336, y: 350, width: 120, height: 52), barRadius: 24, room: 1920)
        let fit = place.fit(size.width)
        let shape = CardShape(x: fit.x, width: size.width, height: open ? size.height : 0, left: fit.flushLeft ? 0 : 1, right: fit.flushRight ? 0 : 1, floating: fit.floating, bar: place.bar, barRadius: place.barRadius)
        var edge = shape
        edge.edge = true
        let ground = Color(red: 0.11, green: 0.11, blue: 0.11)
        let line = place.bar.minY - (fit.floating ? 8 : 0)
        return GeometryReader { room in
            ZStack(alignment: .topLeading) {
                if mode == "fillhit" { shape.fill(LinearGradient(colors: [ground, ground], startPoint: .top, endPoint: .bottom)) }
                else if mode == "plainfill" { shape.fill(ground).allowsHitTesting(false) }
                else if mode == "tapfill" { shape.fill(LinearGradient(colors: [ground, ground], startPoint: .top, endPoint: .bottom)).contentShape(shape).onTapGesture {} }
                else { shape.fill(LinearGradient(colors: [ground, ground], startPoint: .top, endPoint: .bottom)).allowsHitTesting(false) }
                let content = ZStack(alignment: .topLeading) { Inner().frame(width: size.width, height: size.height).id("a").transition(.opacity) }
                    .frame(width: size.width, height: size.height)
                    .background { Color.clear.onHoverAlways { _ in }.padding(.bottom, -8) }
                    .opacity(open ? 1 : 0).blur(radius: open || mode == "noblur" ? 0 : 6)
                    .offset(x: fit.x, y: line - size.height)
                    .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                if mode == "nomask" { content } else { content.mask(shape) }
                if mode == "strokehit" { edge.stroke(Color.white.opacity(0.1), lineWidth: 1) }
                else if mode != "nostroke" { edge.stroke(Color.white.opacity(0.1), lineWidth: 1).allowsHitTesting(false) }
            }
        }
    }
}
struct Root: View {
    let mode: String
    @ObservedObject private var cards = Cards.shared
    var body: some View { ZStack(alignment: .topLeading) { Color.clear; if cards.card { CardCopy(mode: mode, open: cards.open) } }.ignoresSafeArea() }
}
@main struct Main {
    @MainActor static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let high = NSScreen.screens[0].frame.height, mode = CommandLine.arguments.last ?? ""
        let whole = NSRect(x: 0, y: high - 661 - 376, width: NSScreen.screens[0].frame.width, height: 376)
        let p = DockPanel(contentRect: mode == "fullsize" ? whole : NSRect(x: 0, y: 0, width: 800, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1); p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = false; p.hidesOnDeactivate = false; p.isMovable = false; p.becomesKeyOnlyIfNeeded = true
        let h = SizingHostingView(rootView: Root(mode: mode)); h.sizingOptions = []; p.contentView = h
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            p.setFrame(whole, display: true); Cards.shared.card = true; p.orderFrontRegardless(); say("WINDOW \(p.windowNumber)")
            DispatchQueue.main.async { withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { Cards.shared.open = true } }
        }
        app.run()
    }
}
