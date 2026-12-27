import AppKit
import SwiftUI
// cardprobe behind          : a plain window with a text field over the lower half, prints clicks and what is typed
// cardprobe card VARIANT    : a small panel built like a card, prints clicks and pointer moves
setvbuf(stdout, nil, _IOLBF, 0)
func say(_ s: String) { print(s) }
let app = NSApplication.shared
let args = CommandLine.arguments
final class Panel: NSPanel { override var canBecomeKey: Bool { true } }
final class Host<C: View>: NSHostingView<C> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }
final class Back: NSTextView {
    override func mouseDown(with e: NSEvent) { say("BEHIND click"); window?.makeKeyAndOrderFront(nil); super.mouseDown(with: e) }
    override func scrollWheel(with e: NSEvent) { say("BEHIND scroll") }
    override func insertText(_ s: Any, replacementRange: NSRange) { say("BEHIND typed \(s)"); super.insertText(s, replacementRange: replacementRange) }
}
struct Track: NSViewRepresentable {
    let name: String
    func makeNSView(context: Context) -> V { let v = V(); v.name = name; return v }
    func updateNSView(_ v: V, context: Context) {}
    final class V: NSView {
        var name = "", moves = 0
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
        }
        override func mouseEntered(with e: NSEvent) { moves = 0; say("\(name) entered") }
        override func mouseMoved(with e: NSEvent) { moves += 1; if moves == 1 { say("\(name) moved") } }
        override func mouseExited(with e: NSEvent) { say("\(name) left") }
    }
}
struct Card: View {
    let variant: String
    @State private var open = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        let content = VStack(spacing: 20) {
            Button { say("CARD arrow") } label: { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 40, height: 40).contentShape(Rectangle()) }.buttonStyle(.plain)
            Canvas { c, s in c.fill(Path(ellipseIn: CGRect(origin: .zero, size: s)), with: .color(.white.opacity(0.06))) }
                .frame(width: 120, height: 120).contentShape(Circle()).background(Track(name: "GLOBE")).onTapGesture { say("CARD globe") }
        }.frame(width: 300, height: 240).background { Color.clear.background(Track(name: "PANE")) }
        let surface = shape.fill(LinearGradient(colors: [.black, .gray], startPoint: .top, endPoint: .bottom)).frame(width: 300, height: open ? 240 : 0)
        return ZStack(alignment: .topLeading) {
            switch variant {
            case "fillhit": surface
            case "fillshape": surface.contentShape(shape)
            case "filltap": surface.contentShape(shape).onTapGesture { say("CARD surface") }
            default: surface.allowsHitTesting(false)
            }
            if variant == "faint" {
                content.background(Color.black.opacity(0.01)).opacity(open ? 1 : 0).blur(radius: open ? 0 : 6).mask(shape)
            } else {
                content.opacity(open ? 1 : 0).blur(radius: open ? 0 : 6).mask(shape)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation(.spring(response: 0.38)) { open = true } } }
    }
}
var keep: [NSWindow] = []
let high = NSScreen.screens[0].frame.height
if args[1] == "behind" {
    app.setActivationPolicy(.regular)
    let low = args.count > 2 ? CGFloat(Double(args[2]) ?? 900) : 900
    let w = NSWindow(contentRect: NSRect(x: 100, y: high - low, width: 1700, height: low - 200), styleMask: [.titled], backing: .buffered, defer: false)
    let v = Back(frame: NSRect(x: 0, y: 0, width: 1700, height: low - 200)); w.contentView = v; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v)
    keep.append(w); app.activate(ignoringOtherApps: true)
} else {
    app.setActivationPolicy(.accessory)
    // top left corner of the panel at 600,300 of the screen, counted from the top
    let p = Panel(contentRect: NSRect(x: 600, y: high - 300 - 300, width: 500, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isFloatingPanel = true; p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1); p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = false; p.hidesOnDeactivate = false; p.becomesKeyOnlyIfNeeded = true
    let h = Host(rootView: Card(variant: args[2])); h.sizingOptions = []; p.contentView = h; if args[2] == "takesall" { p.ignoresMouseEvents = false }; p.orderFrontRegardless(); keep.append(p)
}
app.run()
