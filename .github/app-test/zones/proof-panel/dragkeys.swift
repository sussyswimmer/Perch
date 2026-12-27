import AppKit
// Temporary: a window of the calculator's kind without Perch, a panel that takes keys while another app is in front.
// Says where the keys go after a drag inside it. dragkeys none|make|anew|late : what the window does once the drag is over.
setvbuf(stdout, nil, _IOLBF, 0)
let mode = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "none"
let began = Date()
@MainActor func say(_ s: String) { print(String(format: "%5.2f", Date().timeIntervalSince(began)), s, "| counts as key:", panel.isKeyWindow, "|", view.string.replacingOccurrences(of: "\n", with: "/")) }
final class Panel: NSPanel { override var canBecomeKey: Bool { true } }
final class Words: NSTextView {
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let done = super.performDragOperation(sender)
        say("dropped")
        if mode == "make" { DispatchQueue.main.async { MainActor.assumeIsolated { panel.makeKey() } } }
        if mode == "anew" { back(0.1) }
        if mode == "late" { back(0.5) }
        return done
    }
    func back(_ wait: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { MainActor.assumeIsolated { say("before"); if panel.isKeyWindow { panel.resignKey() }; panel.orderFrontRegardless(); panel.makeKey(); say("after") } }
    }
}
NSApplication.shared.setActivationPolicy(.accessory)
let panel = Panel(contentRect: NSRect(x: 1100, y: 420, width: 420, height: 260), styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
panel.title = "Drag"; panel.hidesOnDeactivate = false
let view = Words(frame: NSRect(x: 0, y: 0, width: 420, height: 260))
view.font = .monospacedSystemFont(ofSize: 20, weight: .regular); view.string = "alpha\nbeta\ngamma\ndelta\n"; view.allowsUndo = true
panel.contentView = view
panel.orderFrontRegardless(); panel.makeKey(); panel.makeFirstResponder(view)
var last = ""
let watch = Timer(timeInterval: 0.05, repeats: true) { _ in MainActor.assumeIsolated { let now = view.string + String(panel.isKeyWindow); if now != last { last = now; say("changed") } } }
RunLoop.main.add(watch, forMode: .common)
NSApplication.shared.run()
