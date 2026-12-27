import AppKit
import ApplicationServices
// Small tools of the dock zone: context menus, clicks that slip, where displays are, test files.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(s * 1_000_000)) }
func n(_ i: Int) -> CGFloat { guard a.indices.contains(i), let d = Double(a[i]) else { print("a number is missing:", a); exit(1) }; return CGFloat(d) }
let source = CGEventSource(stateID: .hidSystemState)
func post(_ t: CGEventType, _ p: CGPoint) {
    let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
    if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
    e?.post(tap: .cghidEventTap)
}
func here() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
func slide(_ t: CGEventType, _ b: CGPoint, _ secs: Double) {
    let a = here(), steps = max(Int(secs / 0.015), 4)
    for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); post(t, CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)); nap(0.015) }
}
func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func box(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
struct Item { var title: String; var rect: CGRect; var on: Bool }
/// The open menus, the deepest first: each with its items.
func menus() -> [[Item]] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var out: [[Item]] = []
    for w in list where w["kCGWindowLayer"] as? Int == 101 {
        let b = w["kCGWindowBounds"] as? [String: CGFloat] ?? [:]
        let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        var menu: AXUIElement?
        for y in stride(from: r.minY + 8, to: r.maxY, by: 7) {
            var e: AXUIElement?
            AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(r.midX), Float(y), &e)
            guard let e, attr(e, "AXRole") as? String == "AXMenuItem", let up = attr(e, "AXParent") else { continue }
            menu = (up as! AXUIElement); break
        }
        guard let menu else { continue }
        out.append((attr(menu, "AXChildren") as? [AXUIElement] ?? []).map { Item(title: attr($0, "AXTitle") as? String ?? "", rect: box($0), on: attr($0, "AXEnabled") as? Bool ?? true) })
    }
    return out
}
switch a.first ?? "" {
case "items": for m in menus() { print("menu:", m.map { $0.title.isEmpty ? "-" : ($0.on ? "" : "(off) ") + $0.title }.joined(separator: " | ")) }
case "menu": // menu A [B [C]]: goes through the open menu and clicks the last one
    var trail: [String] = []
    for (i, want) in a.dropFirst().enumerated() {
        var hit: Item?
        for _ in 0..<12 {
            hit = menus().flatMap { $0 }.first { $0.title.lowercased().hasPrefix(want.lowercased()) && !trail.contains($0.title) && $0.rect.width > 0 }
            if hit != nil { break }; nap(0.1)
        }
        guard let hit else { print("no menu item \"\(want)\"; saw", menus().map { $0.map(\.title).filter { !$0.isEmpty } }); let p = here(); _ = p; exit(1) }
        let p = CGPoint(x: hit.rect.midX, y: hit.rect.midY)
        slide(.mouseMoved, CGPoint(x: i == 0 ? here().x : p.x, y: i == 0 ? p.y : here().y), 0.12); slide(.mouseMoved, p, 0.15); nap(0.15)
        trail.append(hit.title)
        if i == a.count - 2 { post(.leftMouseDown, p); nap(0.05); post(.leftMouseUp, p) } else { nap(0.45) }
    }
    print("menu:", trail.joined(separator: " > "))
case "slip": // slip x y dx dy: a click whose pointer moves a little while the button is down
    let p = CGPoint(x: n(1), y: n(2)), q = CGPoint(x: p.x + n(3), y: p.y + n(4))
    slide(.mouseMoved, p, 0.2); nap(0.2); post(.leftMouseDown, p); nap(0.03); post(.leftMouseDragged, CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)); nap(0.02); post(.leftMouseDragged, q); nap(0.03); post(.leftMouseUp, q)
case "path": // path secs x1 y1 x2 y2 …: button down at the first, up at the last, half a second at each stop
    guard a.count % 2 == 0, a.count > 5 else { print("a place is missing:", a); exit(1) }
    let pts = stride(from: 2, to: a.count - 1, by: 2).map { CGPoint(x: n($0), y: n($0 + 1)) }
    slide(.mouseMoved, pts[0], 0.3); nap(0.25); post(.leftMouseDown, pts[0]); nap(0.4)
    slide(.leftMouseDragged, CGPoint(x: pts[0].x + 8, y: pts[0].y - 8), 0.15)
    for p in pts.dropFirst() { slide(.leftMouseDragged, p, Double(a[1])!); nap(0.6) }
    post(.leftMouseUp, pts.last!); nap(0.3)
case "place": // place below|right|left|above: where the second display is
    let main = CGMainDisplayID(); var ids = [CGDirectDisplayID](repeating: 0, count: 8), c: UInt32 = 0
    CGGetActiveDisplayList(8, &ids, &c); let m = CGDisplayBounds(main)
    guard let other = ids.prefix(Int(c)).first(where: { $0 != main }) else { print("one display"); exit(1) }
    let o = CGDisplayBounds(other); var x = Int32(m.width), y: Int32 = 0
    if a[1] == "below" { x = Int32((m.width - o.width) / 2); y = Int32(m.height) }; if a[1] == "left" { x = -Int32(o.width) }; if a[1] == "above" { x = 0; y = -Int32(o.height) }
    var config: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&config); CGConfigureDisplayOrigin(config, other, x, y)
    print("placed", a[1], CGCompleteDisplayConfiguration(config, .forSession).rawValue, CGDisplayBounds(other))
case "hits": // hits y [x0 x1]: whose window a click would reach, along a line
    let y = n(1), main = CGDisplayBounds(CGMainDisplayID()), from = a.count > 3 ? n(2) : main.minX, to = a.count > 3 ? n(3) : main.maxX
    _ = NSApplication.shared
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var owner: [Int: String] = [:]
    for w in list { owner[w["kCGWindowNumber"] as? Int ?? 0] = (w["kCGWindowOwnerName"] as? String ?? "?") + " " + String(w["kCGWindowLayer"] as? Int ?? 0) }
    var runs: [(String, CGFloat, CGFloat)] = []
    for x in stride(from: from, to: to, by: 3) {
        let id = NSWindow.windowNumber(at: NSPoint(x: x, y: main.height - y), belowWindowWithWindowNumber: 0), who = owner[id] ?? "none"
        if runs.last?.0 == who { runs[runs.count - 1].2 = x } else { runs.append((who, x, x)) }
    }
    print("y \(Int(y)):", runs.map { "\($0.0) \(Int($0.1))-\(Int($0.2))" }.joined(separator: ", "))
case "arrow": // arrow left|right mod mod…: as from a keyboard, with the flags an arrow key carries of its own
    let codes: [String: CGKeyCode] = ["cmd": 55, "shift": 56, "opt": 58, "ctrl": 59], bits: [String: CGEventFlags] = ["cmd": .maskCommand, "shift": .maskShift, "opt": .maskAlternate, "ctrl": .maskControl]
    var held = CGEventFlags(); let mods = a.dropFirst(2)
    for m in mods { held.insert(bits[m]!); let e = CGEvent(keyboardEventSource: source, virtualKey: codes[m]!, keyDown: true); e?.flags = held; e?.post(tap: .cghidEventTap); nap(0.03) }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: a[1] == "left" ? 123 : 124, keyDown: down); e?.flags = held.union([.maskSecondaryFn, .maskNumericPad]); e?.post(tap: .cghidEventTap); nap(0.04) }
    for m in mods.reversed() { held.remove(bits[m]!); let e = CGEvent(keyboardEventSource: source, virtualKey: codes[m]!, keyDown: false); e?.flags = held; e?.post(tap: .cghidEventTap); nap(0.03) }
case "same": // same A B: how many pixels of two pictures differ, in percent
    guard let p = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: a[1]))) ?? Data()), let q = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: a[2]))) ?? Data()) else { print("no picture"); exit(1) }
    var diff = 0, all = 0
    for y in stride(from: 0, to: min(p.pixelsHigh, q.pixelsHigh), by: 2) { for x in stride(from: 0, to: min(p.pixelsWide, q.pixelsWide), by: 2) {
        all += 1; guard let c = p.colorAt(x: x, y: y), let d = q.colorAt(x: x, y: y) else { continue }
        if abs(c.redComponent - d.redComponent) + abs(c.greenComponent - d.greenComponent) + abs(c.blueComponent - d.blueComponent) > 0.1 { diff += 1 } } }
    print(String(format: "%.2f%% differ", Double(diff) * 100 / Double(max(all, 1))))
default: print("?"); exit(1)
}
