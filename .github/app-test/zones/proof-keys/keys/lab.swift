import AppKit
// Temporary: a small app of its own with a dock, a panel over the display and one at the top, all of the kind Perch has.
// lab HOW LOG : the dock takes the keys as after a click, then the large panel, then that goes away in the way HOW says. What is typed
// from then on and comes here is written down.
let how = CommandLine.arguments[1], log = CommandLine.arguments[2]
FileManager.default.createFile(atPath: log, contents: nil)
let out = FileHandle(forWritingAtPath: log)
func say(_ s: String) { out?.write((s + "\n").data(using: .utf8)!) }
final class Panel: NSPanel {
    var takes = true, called = ""
    override var canBecomeKey: Bool { takes }
    override func becomeKey() { super.becomeKey(); say("KEYS \(called)") }
    override func resignKey() { super.resignKey(); say("NO KEYS \(called)") }
}
@MainActor func make(_ name: String, _ r: NSRect, _ level: Int) -> Panel {
    let p = Panel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.called = name; p.level = NSWindow.Level(rawValue: level); p.backgroundColor = NSColor(white: 0.2, alpha: 0.5); p.isOpaque = false; p.hidesOnDeactivate = false
    p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; p.orderFrontRegardless(); return p
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
@MainActor func after(_ s: Double, _ f: @escaping @MainActor () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { MainActor.assumeIsolated { f() } } }
MainActor.assumeIsolated { after(0.5) {
    let all = NSScreen.screens[0].frame, dock = make("dock", NSRect(x: 600, y: 20, width: 700, height: 70), 20), top = make("top", NSRect(x: 700, y: all.maxY - 60, width: 500, height: 60), 27)
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in say("KEY \(e.keyCode)"); return e }
    if how.contains("top") { top.makeKey() }
    after(0.3) {
        dock.makeKey()
        after(0.3) {
            let large = make("large", all, 19); large.makeKey()
            if how.contains("thrice") { for _ in 0..<3 { large.resignKey(); large.makeKey() } }
            after(0.5) {
                if how.contains("second") { dock.makeKey() } // the second click on the tile
                if how.contains("late") { large.makeKey() }
                after(0.34) {
                    let front = NSWorkspace.shared.frontmostApplication
                    say("before: active \(app.isActive), in front \(front?.localizedName ?? "-"), keys at \((app.keyWindow as? Panel)?.called ?? "none")")
                    if how.contains("back"), app.keyWindow === dock { large.makeKey() }
                    if how.contains("refuse") { dock.takes = false; DispatchQueue.main.async { MainActor.assumeIsolated { dock.takes = true } } }
                    if how.contains("all") { top.takes = false; DispatchQueue.main.async { MainActor.assumeIsolated { top.takes = true } } }
                    large.orderOut(nil)
                    if how.contains("front") { front?.activate(options: []) }
                    if how.contains("rest") { app.deactivate() }
                    after(0.4) { say("READY active \(app.isActive), in front \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "-"), keys at \((app.keyWindow as? Panel)?.called ?? "none")") }
                    after(4) { exit(0) }
                }
            }
        }
    }
} }
app.run()
