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

/// The candidate: a press that ends on the view, and not far from where it began, is a click.
struct Press: ViewModifier {
    var far: CGFloat = 16
    var plain = false
    let action: () -> Void
    @State private var size = CGSize.zero
    func body(content: Content) -> some View {
        let press = DragGesture(minimumDistance: 0, coordinateSpace: .local).onEnded { v in
            if hypot(v.translation.width, v.translation.height) <= far, CGRect(origin: .zero, size: size).contains(v.location) { action() }
        }
        let sized = content.background(GeometryReader { g in Color.clear.onAppear { size = g.size }.onChange(of: g.size) { _, s in size = s } })
        if plain { sized.gesture(press) } else { sized.simultaneousGesture(press) }
    }
}

let names = ["tap+onDrag", "press+onDrag", "gesturepress+onDrag", "onDrag+press", "tap+drag6", "press+simdrag6", "drag6+press", "combined", "press", "tap"]
@MainActor func item(_ i: Int) -> NSItemProvider { dragged(names[i]); return NSItemProvider(object: "x" as NSString) }
@MainActor func six(_ i: Int) -> some Gesture {
    DragGesture(minimumDistance: 6, coordinateSpace: .global).onEnded { _ in dragged(names[i]) }
}

struct Combined: ViewModifier {
    @State private var moved = false
    func body(content: Content) -> some View {
        content.gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { v in if hypot(v.translation.width, v.translation.height) > 6 { moved = true } }
            .onEnded { v in
                if moved { dragged(names[7]) }
                if hypot(v.translation.width, v.translation.height) <= 16 { hit(names[7]) }
                moved = false
            })
    }
}

struct Row: View {
    var body: some View {
        HStack(spacing: 14) {
            Box(n: "0").onTapGesture { hit(names[0]) }.onDrag { item(0) }
            Box(n: "1").modifier(Press { hit(names[1]) }).onDrag { item(1) }
            Box(n: "2").modifier(Press(plain: true) { hit(names[2]) }).onDrag { item(2) }
            Box(n: "3").onDrag { item(3) }.modifier(Press { hit(names[3]) })
            Box(n: "4").onTapGesture { hit(names[4]) }.gesture(six(4))
            Box(n: "5").modifier(Press { hit(names[5]) }).simultaneousGesture(six(5))
            Box(n: "6").gesture(six(6)).modifier(Press { hit(names[6]) })
            Box(n: "7").modifier(Combined())
            Box(n: "8").modifier(Press { hit(names[8]) })
            Box(n: "9").onTapGesture { hit(names[9]) }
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
    // How far, over how many steps, and how long each step lasts. The pointer goes up, off the row.
    for (label, d, steps, each) in [("still", 0, 0, 0.0), ("slip", 5, 4, 0.012), ("slip", 8, 4, 0.012), ("slip", 12, 4, 0.012), ("slow slip", 8, 8, 0.03), ("pull", 20, 8, 0.03), ("pull", 60, 12, 0.04), ("pull", 140, 14, 0.05)] {
        Tally.shared.hits = [:]; Tally.shared.drags = [:]
        for i in names.indices {
            for _ in 0..<2 {
                let p = CGPoint(x: panel.frame.minX + CGFloat(i) * 70 + 28, y: top - panel.frame.midY)
                post(.mouseMoved, p); await pause(0.05)
                post(.leftMouseDown, p); await pause(0.08)
                if steps > 0 { for s in 1...steps { post(.leftMouseDragged, CGPoint(x: p.x, y: p.y - CGFloat(d) * CGFloat(s) / CGFloat(steps))); await pause(each) } }
                post(.leftMouseUp, CGPoint(x: p.x, y: p.y - CGFloat(d))); await pause(0.9)
            }
        }
        print(label, "\(d)pt:", names.map { "\($0) \(Tally.shared.hits[$0] ?? 0)/2" + ((Tally.shared.drags[$0] ?? 0) > 0 ? " (drag \(Tally.shared.drags[$0]!))" : "") }.joined(separator: " | "))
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
