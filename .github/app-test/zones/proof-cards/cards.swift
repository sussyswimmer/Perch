import AppKit
// Temporary: small tools for the proof of the hover cards. Points count from the top left.
// cards behind                      : a window of another program over the whole screen, writes down what it gets
// cards map X0 Y0 X1 Y1 STEP NUMBER : which window takes a click at each point; C is window NUMBER
// cards place                       : puts the second display to the right of the first
// cards wheel X Y NOTCHES           : turns the wheel of a plain mouse
// cards pin FILE X0 Y0 X1 Y1        : the middle of the red pin in that part of a picture
// cards works APP                   : the processes that work for an app but are not in it
setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func n(_ i: Int) -> Int { args.indices.contains(i) ? Int(args[i]) ?? 0 : 0 }
let app = NSApplication.shared
let high = NSScreen.screens[0].frame.height
func here(_ e: NSEvent) -> String { let p = NSEvent.mouseLocation; return "\(Int(p.x)),\(Int(high - p.y))" }
final class Back: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func draw(_ r: NSRect) { NSColor(white: 0.93, alpha: 1).setFill(); r.fill() }
    override func mouseDown(with e: NSEvent) { print("click \(here(e))") }
    override func rightMouseDown(with e: NSEvent) { print("right click \(here(e))") }
    override func scrollWheel(with e: NSEvent) { print("scroll") }
    override func keyDown(with e: NSEvent) { print("key \(e.characters ?? "?")") }
}
final class Win: NSWindow { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { true } }
switch args[1] {
case "behind":
    app.setActivationPolicy(.regular)
    let w = Win(contentRect: NSRect(x: 0, y: 0, width: NSScreen.screens[0].frame.width, height: high - 40), styleMask: [.borderless], backing: .buffered, defer: false)
    let v = Back(frame: w.frame); w.contentView = v; w.makeKeyAndOrderFront(nil); w.makeFirstResponder(v)
    app.activate(ignoringOtherApps: true)
    withExtendedLifetime(w) { app.run() }
case "map":
    var letters: [Int: Character] = [n(7): "C", 0: "."], pool = Array("abdefghijk"), counts: [Character: Int] = [:]
    for y in stride(from: n(3), through: n(5), by: n(6)) {
        var line = ""
        for x in stride(from: n(2), through: n(4), by: n(6)) {
            let k = NSWindow.windowNumber(at: NSPoint(x: CGFloat(x), y: high - CGFloat(y)), belowWindowWithWindowNumber: 0)
            if letters[k] == nil { letters[k] = pool.isEmpty ? "?" : pool.removeFirst() }
            let c = letters[k]!; line.append(c); counts[c, default: 0] += 1
        }
        print("   " + line)
    }
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for (k, c) in letters where counts[c] != nil {
        let w = all.first { $0[kCGWindowNumber as String] as? Int == k }
        print("   \(c) = \(counts[c]!) points, \(w?[kCGWindowOwnerName as String] as? String ?? "-") layer \(w?[kCGWindowLayer as String] as? Int ?? -1)")
    }
case "place": // the second display goes to the right of the first
    let main = CGMainDisplayID(); var ids = [CGDirectDisplayID](repeating: 0, count: 8), c: UInt32 = 0
    CGGetActiveDisplayList(8, &ids, &c); let m = CGDisplayBounds(main)
    guard let other = ids.prefix(Int(c)).first(where: { $0 != main }) else { print("one display"); exit(1) }
    var config: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&config); CGConfigureDisplayOrigin(config, other, Int32(m.width), 0)
    print("placed", CGCompleteDisplayConfiguration(config, .forSession).rawValue, CGDisplayBounds(other))
case "wheel":
    let p = CGPoint(x: n(2), y: n(3))
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); usleep(80_000)
    for _ in 0..<abs(n(4)) { CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: n(4) > 0 ? 1 : -1, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap); usleep(60_000) }
case "pin":
    guard let r = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: args[2]))) ?? Data()) else { print("no picture"); exit(1) }
    var sx = 0, sy = 0, c = 0
    for y in n(4)..<n(6) { for x in n(3)..<n(5) { if let q = r.colorAt(x: x, y: y), q.redComponent > 0.75, q.greenComponent < 0.5, q.blueComponent < 0.62 { sx += x; sy += y; c += 1 } } }
    print(c == 0 ? "no pin" : String(format: "pin %.1f %.1f (%d points)", Double(sx) / Double(c), Double(sy) / Double(c), c))
case "works":
    typealias Ask = @convention(c) (pid_t) -> pid_t
    guard let s = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { print("not known"); exit(1) }
    let ask = unsafeBitCast(s, to: Ask.self)
    func path(_ p: pid_t) -> String { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(p, &b, 4096) > 0 ? String(cString: b) : "" }
    var pids = [pid_t](repeating: 0, count: 4096); let k = Int(proc_listallpids(&pids, Int32(4 * 4096)))
    for p in pids.prefix(max(k, 0)) where p > 0 {
        let a = path(p), b = path(ask(p))
        if a.contains("/\(args[2]).app/") || b.contains("/\(args[2]).app/") { print(p, a.components(separatedBy: "/").last ?? "", "for", b.components(separatedBy: "/").last ?? "") }
    }
default: print("?")
}
