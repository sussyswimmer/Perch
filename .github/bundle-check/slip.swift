import AppKit
import SwiftUI

// Temporary: which ways to take a click survive a pointer that slips between down and up?
final class Host<C: View>: NSHostingView<C> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }
final class Panel: NSPanel { override var canBecomeKey: Bool { true } }

@MainActor final class Tally: ObservableObject {
    static let shared = Tally()
    var hits: [String: Int] = [:], drags: [String: Int] = [:]
}
@MainActor func hit(_ n: String) { Tally.shared.hits[n, default: 0] += 1 }
@MainActor func dragged(_ n: String) { Tally.shared.drags[n, default: 0] += 1 }

struct Box: View {
    let n: String
    var body: some View { Color.blue.frame(width: 56, height: 56).contentShape(Rectangle()) }
}

/// The candidate: a press that ends on the view counts, however it wandered.
struct Press: ViewModifier {
    let action: () -> Void
    @State private var size = CGSize.zero
    func body(content: Content) -> some View {
        content
            .background(GeometryReader { g in Color.clear.onAppear { size = g.size }.onChange(of: g.size) { _, s in size = s } })
            .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onEnded { v in
                if CGRect(origin: .zero, size: size).contains(v.location) { action() }
            })
    }
}

let names = ["tap", "tap+onDrag", "tap+drag4", "tap+drag12", "press", "press+onDrag", "press+drag4", "button", "button+onDrag", "longpress"]

struct Row: View {
    var body: some View {
        HStack(spacing: 14) {
            Box(n: "0").onTapGesture { hit(names[0]) }
            Box(n: "1").onTapGesture { hit(names[1]) }.onDrag { dragged(names[1]); return NSItemProvider(object: "x" as NSString) }
            Box(n: "2").onTapGesture { hit(names[2]) }.gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onEnded { _ in dragged(names[2]) })
            Box(n: "3").onTapGesture { hit(names[3]) }.gesture(DragGesture(minimumDistance: 12, coordinateSpace: .global).onEnded { _ in dragged(names[3]) })
            Box(n: "4").modifier(Press { hit(names[4]) })
            Box(n: "5").modifier(Press { hit(names[5]) }).onDrag { dragged(names[5]); return NSItemProvider(object: "x" as NSString) }
            Box(n: "6").modifier(Press { hit(names[6]) }).gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onEnded { _ in dragged(names[6]) })
            Button { hit(names[7]) } label: { Box(n: "7") }.buttonStyle(.plain)
            Button { hit(names[8]) } label: { Box(n: "8") }.buttonStyle(.plain).onDrag { dragged(names[8]); return NSItemProvider(object: "x" as NSString) }
            Box(n: "9").onLongPressGesture(minimumDuration: 0, maximumDistance: 40) { hit(names[9]) }
        }
    }
}

@MainActor func post(_ t: CGEventType, _ p: CGPoint) {
    let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
    if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
    e?.post(tap: .cghidEventTap)
}
func pause(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

@MainActor func run() async {
    let width = CGFloat(names.count) * 70 - 14
    let panel = Panel(contentRect: NSRect(x: 60, y: 300, width: width, height: 56), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = .statusBar; panel.hidesOnDeactivate = false
    let host = Host(rootView: Row()); host.sizingOptions = []
    panel.contentView = host; panel.orderFrontRegardless()
    await pause(1.5)
    let top = NSScreen.screens[0].frame.maxY
    print("macOS", ProcessInfo.processInfo.operatingSystemVersionString)
    for (label, hold) in [("fast", 0.05), ("slow", 0.35)] {
        for d in [0, 2, 4, 5, 6, 8, 12, 18] {
            Tally.shared.hits = [:]; Tally.shared.drags = [:]
            for i in names.indices {
                for _ in 0..<2 {
                    let p = CGPoint(x: panel.frame.minX + CGFloat(i) * 70 + 20, y: top - panel.frame.midY)
                    post(.mouseMoved, p); await pause(0.04)
                    post(.leftMouseDown, p); await pause(hold)
                    if d > 0 { for s in 1...4 { post(.leftMouseDragged, CGPoint(x: p.x + CGFloat(d * s) / 4, y: p.y)); await pause(0.012) } }
                    post(.leftMouseUp, CGPoint(x: p.x + CGFloat(d), y: p.y)); await pause(0.6)
                }
            }
            print(label, "slip \(d)pt:", names.map { "\($0) \(Tally.shared.hits[$0] ?? 0)/2" + ((Tally.shared.drags[$0] ?? 0) > 0 ? " (drag \(Tally.shared.drags[$0]!))" : "") }.joined(separator: " | "))
        }
    }
    exit(0)
}

@main @MainActor struct Main {
    static func main() {
        setvbuf(stdout, nil, _IONBF, 0)
        NSApplication.shared.setActivationPolicy(.accessory)
        Task { @MainActor in await run() }
        NSApplication.shared.run()
    }
}
