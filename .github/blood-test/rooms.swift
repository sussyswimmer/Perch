import AppKit
import ApplicationServices
// Temporary: what cleaner.sh and displays.sh need besides puppet.
//   rooms clicks X1 Y1 X2 Y2       two clicks a few milliseconds apart, as fast as no hand is
//   rooms place right|below        where the second display is
//   rooms full APP on|off          its front window in full screen, as the green button does
//   rooms items                    the open menus, the deepest first
//   rooms menu A [B]               goes through the open menus by their first words and clicks the last item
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
func slide(_ b: CGPoint, _ secs: Double) {
    let a = here(), steps = max(Int(secs / 0.015), 4)
    for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); post(.mouseMoved, CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)); nap(0.015) }
}
func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func box(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
struct Item { var title: String; var rect: CGRect; var on: Bool }
func menus() -> [[Item]] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var out: [[Item]] = []
    for w in list where w["kCGWindowLayer"] as? Int == 101 {
        let b = w["kCGWindowBounds"] as? [String: CGFloat] ?? [:], r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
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
case "clicks":
    let p = CGPoint(x: n(1), y: n(2)), q = CGPoint(x: n(3), y: n(4))
    slide(p, 0.1); nap(0.1)
    for s in [p, q] { post(.mouseMoved, s); nap(0.002); post(.leftMouseDown, s); nap(0.002); post(.leftMouseUp, s); nap(0.002) }
case "place":
    let main = CGMainDisplayID(); var ids = [CGDirectDisplayID](repeating: 0, count: 8), c: UInt32 = 0
    CGGetActiveDisplayList(8, &ids, &c)
    guard let other = ids.prefix(Int(c)).first(where: { $0 != main }) else { print("one display"); exit(1) }
    let m = CGDisplayBounds(main), o = CGDisplayBounds(other), below = a.count > 1 && a[1] == "below"
    var config: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&config)
    CGConfigureDisplayOrigin(config, other, below ? Int32((m.width - o.width) / 2) : Int32(m.width), below ? Int32(m.height) : 0)
    print("placed", CGCompleteDisplayConfiguration(config, .forSession).rawValue, CGDisplayBounds(other))
case "full":
    guard a.count > 2, let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == a[1] }), let w = (attr(AXUIElementCreateApplication(app.processIdentifier), "AXWindows") as? [AXUIElement])?.first else { print("no window of that app"); exit(1) }
    print("full screen", a[2], AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, NSNumber(value: a[2] == "on")).rawValue)
case "items": for m in menus() { print("menu:", m.map { $0.title.isEmpty ? "-" : ($0.on ? "" : "(off) ") + $0.title }.joined(separator: " | ")) }
case "menu":
    var trail: [String] = []
    for (i, want) in a.dropFirst().enumerated() {
        var hit: Item?
        for _ in 0..<15 {
            hit = menus().flatMap { $0 }.first { $0.title.lowercased().hasPrefix(want.lowercased()) && !trail.contains($0.title) && $0.rect.width > 0 }
            if hit != nil { break }; nap(0.1)
        }
        guard let hit else { print("no menu item \"\(want)\"; saw", menus().map { $0.map(\.title).filter { !$0.isEmpty } }); exit(1) }
        let p = CGPoint(x: hit.rect.midX, y: hit.rect.midY)
        // First along one edge, then across: a slanted way would leave the item whose menu is open.
        slide(CGPoint(x: i == 0 ? here().x : p.x, y: i == 0 ? p.y : here().y), 0.12); slide(p, 0.15); nap(0.15); trail.append(hit.title)
        if i == a.count - 2 { post(.leftMouseDown, p); nap(0.05); post(.leftMouseUp, p) } else { nap(0.45) }
    }
    print("menu:", trail.joined(separator: " > "))
default: print("unknown:", a); exit(1)
}
