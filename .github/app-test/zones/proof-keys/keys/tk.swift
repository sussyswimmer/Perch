import AppKit
import ApplicationServices
// Temporary: the eyes and the hand of this zone. Everything it reads comes out as JSON. Coordinates from the top left, in points.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(s * 1_000_000)) }
func n(_ i: Int) -> CGFloat { guard a.indices.contains(i), let d = Double(a[i]) else { print("a number is missing:", a); exit(1) }; return CGFloat(d) }
func out(_ x: Any) { print(String(data: try! JSONSerialization.data(withJSONObject: x, options: [.sortedKeys]), encoding: .utf8)!) }
let source = CGEventSource(stateID: .hidSystemState)
var flags = CGEventFlags()      // the keys held down with the mouse
func post(_ t: CGEventType, _ p: CGPoint) {
    let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
    e?.flags = flags
    if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
    e?.post(tap: .cghidEventTap)
}
func escape() { for down in [true, false] { CGEvent(keyboardEventSource: source, virtualKey: 53, keyDown: down)?.post(tap: .cghidEventTap); nap(0.03) } }
func here() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
func slide(_ t: CGEventType, _ b: CGPoint, _ secs: Double) {
    let a = here(), steps = max(Int(secs / 0.015), 4)
    for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); post(t, CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)); nap(0.015) }
}
func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func point(_ v: AnyObject?) -> CGPoint { var p = CGPoint.zero; if let v, CFGetTypeID(v) == AXValueGetTypeID() { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; return p }
func size(_ v: AnyObject?) -> CGSize { var s = CGSize.zero; if let v, CFGetTypeID(v) == AXValueGetTypeID() { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return s }
func box(_ e: AXUIElement) -> CGRect { CGRect(origin: point(attr(e, "AXPosition")), size: size(attr(e, "AXSize"))) }
func words(_ v: AnyObject?) -> String {
    guard let v, CFGetTypeID(v) != AXValueGetTypeID() else { return "" }
    if let s = v as? String { return s }
    if let s = v as? NSAttributedString { return s.string }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}
func windows() -> [[String: Any]] {
    (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).map { w in
        let b = w["kCGWindowBounds"] as? [String: CGFloat] ?? [:]
        return ["owner": w["kCGWindowOwnerName"] as? String ?? "?", "pid": w["kCGWindowOwnerPID"] as? Int ?? 0, "num": w["kCGWindowNumber"] as? Int ?? 0,
                "name": w["kCGWindowName"] as? String ?? "", "layer": w["kCGWindowLayer"] as? Int ?? 0, "alpha": w["kCGWindowAlpha"] as? Double ?? 1,
                "x": Int(b["X"] ?? 0), "y": Int(b["Y"] ?? 0), "w": Int(b["Width"] ?? 0), "h": Int(b["Height"] ?? 0)]
    }
}
/// What a drag carries: how often the pasteboard of drags was filled, and the files in it.
func board() -> [String: Any] {
    let p = NSPasteboard(name: .drag)
    let urls = p.readObjects(forClasses: [NSURL.self], options: nil) as? [NSURL] ?? []
    var raw: [[String: String]] = []
    for i in p.pasteboardItems ?? [] { var d: [String: String] = [:]; for t in i.types { let v = i.data(forType: t); d[t.rawValue] = v.map { "\($0.count) bytes " + (String(data: $0.prefix(200), encoding: .utf8) ?? "") } ?? "nothing" }; raw.append(d) }
    return ["count": p.changeCount, "files": urls.map { ($0.filePathURL ?? $0 as URL).path }, "raw": raw, "types": (p.types ?? []).map(\.rawValue)]
}
struct Item { var title: String; var rect: CGRect; var on: Bool }
/// The open menus, the deepest first: each with its items.
func menus() -> [[Item]] {
    var out: [[Item]] = []
    for w in windows() where w["layer"] as? Int == 101 {
        let r = CGRect(x: w["x"] as! Int, y: w["y"] as! Int, width: w["w"] as! Int, height: w["h"] as! Int)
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
func displays() -> [(id: CGDirectDisplayID, frame: CGRect)] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 8), c: UInt32 = 0
    CGGetActiveDisplayList(8, &ids, &c)
    return ids.prefix(Int(c)).map { ($0, CGDisplayBounds($0)) }.sorted { $0.0 == CGMainDisplayID() && $1.0 != CGMainDisplayID() }
}
switch a.first ?? "" {
case "wins": out(windows())
case "board": out(board())
case "screens": out(displays().map { ["id": Int($0.id), "x": Int($0.frame.minX), "y": Int($0.frame.minY), "w": Int($0.frame.width), "h": Int($0.frame.height)] })
case "tree": // tree PID [SKIP TITLE] : every element of every window of the app
    let root = AXUIElementCreateApplication(pid_t(n(1))); AXUIElementSetMessagingTimeout(root, 4)
    let keys = ["AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXValue", "AXHelp", "AXPosition", "AXSize", "AXEnabled", "AXChildren"]
    var list = attr(root, "AXWindows") as? [AXUIElement] ?? []
    for k in attr(root, "AXChildren") as? [AXUIElement] ?? [] where !list.contains(where: { CFEqual($0, k) }) { list.append(k) }
    var rows: [[String: Any]] = [], win = -1
    func walk(_ e: AXUIElement, _ depth: Int) {
        guard rows.count < 6000, depth < 40 else { return }
        var v: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(e, keys as CFArray, AXCopyMultipleAttributeOptions(rawValue: 0), &v) == .success, let v = v as? [AnyObject], v.count == keys.count else { return }
        let role = words(v[0])
        if role == "AXMenuBar" { return }
        if depth == 0 { win += 1 }
        if depth == 0, a.count > 2, words(v[2]) == a[2] { return }
        let p = point(v[6]), s = size(v[7])
        rows.append(["win": win, "depth": depth, "role": role, "sub": words(v[1]), "title": words(v[2]), "desc": words(v[3]), "value": words(v[4]), "help": words(v[5]),
                     "x": Int(p.x), "y": Int(p.y), "w": Int(s.width), "h": Int(s.height), "on": (v[8] as? Bool) ?? true])
        for k in v[9] as? [AXUIElement] ?? [] { walk(k, depth + 1) }
    }
    for w in list { walk(w, 0) }
    out(rows)
case "closewin": // closewin PID TITLE
    let root = AXUIElementCreateApplication(pid_t(n(1))); AXUIElementSetMessagingTimeout(root, 4)
    for w in attr(root, "AXWindows") as? [AXUIElement] ?? [] where words(attr(w, "AXTitle")) == a[2] {
        guard let b = attr(w, "AXCloseButton") else { continue }
        print("closed", AXUIElementPerformAction(b as! AXUIElement, "AXPress" as CFString).rawValue); exit(0)
    }
    print("no window \(a[2])"); exit(1)
case "items": out(menus().map { $0.map { ["title": $0.title, "on": $0.on] as [String: Any] } })
case "menu": // menu A [B [C]]: goes through the open menu and clicks the last one
    var trail: [String] = []
    for (i, want) in a.dropFirst().enumerated() {
        var hit: Item?
        for _ in 0..<12 {
            hit = menus().flatMap { $0 }.first { $0.title.lowercased().hasPrefix(want.lowercased()) && !trail.contains($0.title) && $0.rect.width > 0 }
            if hit != nil { break }; nap(0.1)
        }
        guard let hit else { print("no menu item \"\(want)\"; saw", menus().map { $0.map(\.title).filter { !$0.isEmpty } }); exit(1) }
        let p = CGPoint(x: hit.rect.midX, y: hit.rect.midY)
        slide(.mouseMoved, CGPoint(x: i == 0 ? here().x : p.x, y: i == 0 ? p.y : here().y), 0.12); slide(.mouseMoved, p, 0.15); nap(0.15)
        trail.append(hit.title)
        if i == a.count - 2 { post(.leftMouseDown, p); nap(0.05); post(.leftMouseUp, p) } else { nap(0.45) }
    }
    print("menu:", trail.joined(separator: " > "))
case "drag": // drag SECS PICTURE|- DISPLAY x1 y1 x2 y2 …: down at the first, up at the last, a rest at each stop; the picture is taken before the button comes up
    guard a.count % 2 == 0, a.count > 7 else { print("a place is missing:", a); exit(1) }
    let pts = stride(from: 4, to: a.count - 1, by: 2).map { CGPoint(x: n($0), y: n($0 + 1)) }
    let before = board()
    slide(.mouseMoved, pts[0], 0.3); nap(0.25); post(.leftMouseDown, pts[0]); nap(0.4)
    slide(.leftMouseDragged, CGPoint(x: pts[0].x + 8, y: pts[0].y - 8), 0.15)
    let env = ProcessInfo.processInfo.environment
    for (i, p) in pts.dropFirst().enumerated() {
        slide(.leftMouseDragged, p, Double(a[1])!); nap(0.35)
        // AT1: a command that runs while the button is held at the first stop
        if i == 0, let c = env["AT1"] { let s = Process(); s.executableURL = URL(fileURLWithPath: "/bin/bash"); s.arguments = ["-c", c]; s.standardOutput = FileHandle.standardError; try? s.run(); s.waitUntilExit(); FileHandle.standardError.write("AT1 exit \(s.terminationStatus)\n".data(using: .utf8)!); nap(0.9); post(.leftMouseDragged, CGPoint(x: p.x + 1, y: p.y)); nap(0.1) }
    }
    let q = pts.last!; post(.leftMouseDragged, CGPoint(x: q.x + 1, y: q.y)); nap(0.1); post(.leftMouseDragged, q); nap(0.25)
    let opt = ProcessInfo.processInfo.environment["OPT"] == "1"
    if opt { flags = .maskAlternate; let e = CGEvent(keyboardEventSource: source, virtualKey: 58, keyDown: true); e?.flags = flags; e?.post(tap: .cghidEventTap); nap(0.1); post(.leftMouseDragged, CGPoint(x: q.x + 1, y: q.y)); nap(0.15); post(.leftMouseDragged, q); nap(0.2) }
    let held: [String: Any] = ProcessInfo.processInfo.environment["BLIND"] == "1" ? (["count": NSPasteboard(name: .drag).changeCount, "files": [String](), "raw": [String](), "types": [String]()] as [String: Any]) : board()
    if a[2] != "-" { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-D" + a[3], a[2]]; try? p.run(); p.waitUntilExit() }
    if env["CANCEL"] == "1" { escape(); nap(0.5); post(.leftMouseDragged, CGPoint(x: q.x + 1, y: q.y)); nap(0.2) }
    post(.leftMouseUp, q)
    if let s = ProcessInfo.processInfo.environment["ESC_AFTER"], let t = Double(s) { nap(t); escape(); nap(0.6) } else { nap(0.4) }
    if opt { flags = []; let e = CGEvent(keyboardEventSource: source, virtualKey: 58, keyDown: false); e?.flags = []; e?.post(tap: .cghidEventTap) }
    out(["before": before["count"]!, "held": held["count"]!, "files": held["files"]!, "raw": held["raw"]!, "types": held["types"]!])
case "burst": // burst x1 y1 x2 y2 x3 y3 x4 y4 : a drag from 1 to 2 and, as soon as the button is up, one from 3 to 4
    let c = stride(from: 1, to: a.count - 1, by: 2).map { CGPoint(x: n($0), y: n($0 + 1)) }
    guard c.count == 4 else { print("four places"); exit(1) }
    var seen: [Int] = [board()["count"] as! Int]
    func pull(_ p: CGPoint, _ q: CGPoint) -> [String: Any] {
        slide(.mouseMoved, p, 0.1); nap(0.04); post(.leftMouseDown, p); nap(0.1); slide(.leftMouseDragged, CGPoint(x: p.x + 8, y: p.y - 8), 0.08); slide(.leftMouseDragged, q, 0.3); post(.leftMouseDragged, CGPoint(x: q.x + 1, y: q.y)); nap(0.12)
        let b = board(); seen.append(b["count"] as! Int); post(.leftMouseUp, q); return b
    }
    let one = pull(c[0], c[1]), two = pull(c[2], c[3]); nap(0.4)
    out(["counts": seen, "before": seen[1], "held": seen[2], "first": one["files"]!, "files": two["files"]!, "types": two["types"]!])
case "flick": // flick SECS x1 y1 x2 y2 : one quick pull, let go at once
    let p1 = CGPoint(x: n(2), y: n(3)), p2 = CGPoint(x: n(4), y: n(5)), was = NSPasteboard(name: .drag).changeCount
    slide(.mouseMoved, p1, 0.2); nap(0.2); post(.leftMouseDown, p1); nap(0.06); slide(.leftMouseDragged, p2, Double(a[1])!); post(.leftMouseUp, p2); nap(0.6)
    let b = board(); out(["before": was, "held": b["count"]!, "files": b["files"]!, "raw": b["raw"]!, "types": b["types"]!])
case "copyfiles": NSPasteboard.general.clearContents(); print("copied", NSPasteboard.general.writeObjects(a.dropFirst().map { URL(fileURLWithPath: $0) as NSURL }))
case "copytext": NSPasteboard.general.clearContents(); print("copied", NSPasteboard.general.setString(a[1], forType: .string))
case "copypicture": // a picture, not a file
    let i = NSImage(size: NSSize(width: 160, height: 90)); i.lockFocus(); NSColor.systemRed.setFill(); NSRect(x: 0, y: 0, width: 160, height: 90).fill(); i.unlockFocus()
    NSPasteboard.general.clearContents(); let png = NSBitmapImageRep(data: i.tiffRepresentation!)!.representation(using: .png, properties: [:])!; print("copied", NSPasteboard.general.setData(png, forType: .png))
case "escape": escape(); print("pressed")
case "glide": // glide x y secs: to there in so many seconds, whatever a step takes
    let from = here(), to = CGPoint(x: n(1), y: n(2)), secs = Double(n(3)), start = Date()
    while true { let k = min(CGFloat(Date().timeIntervalSince(start) / secs), 1); post(.mouseMoved, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)); if k >= 1 { break }; nap(0.012) }
    print(String(format: "from %.0f,%.0f to %.0f,%.0f in %.2f s", from.x, from.y, to.x, to.y, Date().timeIntervalSince(start)))
case "under": // under x y [x y …]: the window a press there would go to
    _ = NSApplication.shared
    let all = windows(), h = CGDisplayBounds(CGMainDisplayID()).height
    for i in stride(from: 1, to: a.count - 1, by: 2) {
        let hit = NSWindow.windowNumber(at: NSPoint(x: n(i), y: h - n(i + 1)), belowWindowWithWindowNumber: 0)
        let w = all.first { $0["num"] as? Int == hit }
        print("\(w?["owner"] as? String ?? "?"):\(w?["layer"] as? Int ?? -1)", terminator: " ")
    }
    print("")
case "place": // place right|below|base : where the other display is. place main : the other display becomes the main one, and the main one goes to its right
    let all = displays()
    guard all.count > 1 else { print("one display"); exit(1) }
    let (main, m) = all[0], (other, o) = all[1]
    var config: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&config)
    switch a[1] {
    case "below": CGConfigureDisplayOrigin(config, other, Int32((m.width - o.width) / 2), Int32(m.height))
    case "far": CGConfigureDisplayOrigin(config, other, Int32(m.width), 120)
    case "base": // the 1920x1080 one, which the Mac has of its own, is the main one again
        guard let own = all.first(where: { $0.frame.size == CGSize(width: 1920, height: 1080) }) else { print("no display of 1920x1080"); exit(1) }
        for d in all { CGConfigureDisplayOrigin(config, d.id, d.id == own.id ? 0 : 1920, 0) }
    case "main": CGConfigureDisplayOrigin(config, other, 0, 0); CGConfigureDisplayOrigin(config, main, Int32(o.width), 0)
    default: CGConfigureDisplayOrigin(config, other, Int32(m.width), 0)
    }
    print("placed", a[1], CGCompleteDisplayConfiguration(config, .forSession).rawValue)
case "same": // same A B [x y w h]: how many pixels of two pictures differ, in percent, in all or in a part of them
    guard let p = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: a[1]))) ?? Data()), let q = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: a[2]))) ?? Data()) else { print("no picture"); exit(1) }
    let r = a.count > 6 ? CGRect(x: n(3), y: n(4), width: n(5), height: n(6)) : CGRect(x: 0, y: 0, width: min(p.pixelsWide, q.pixelsWide), height: min(p.pixelsHigh, q.pixelsHigh))
    var diff = 0, all = 0
    for y in stride(from: Int(r.minY), to: Int(r.maxY), by: 1) { for x in stride(from: Int(r.minX), to: Int(r.maxX), by: 1) {
        guard let c = p.colorAt(x: x, y: y), let d = q.colorAt(x: x, y: y) else { continue }
        all += 1
        if abs(c.redComponent - d.redComponent) + abs(c.greenComponent - d.greenComponent) + abs(c.blueComponent - d.blueComponent) > 0.1 { diff += 1 } } }
    print(String(format: "%.2f", Double(diff) * 100 / Double(max(all, 1))))
case "bright": // bright PICTURE x y w h: the brightest point there, 0 to 1
    guard let p = NSBitmapImageRep(data: (try? Data(contentsOf: URL(fileURLWithPath: a[1]))) ?? Data()) else { print("0"); exit(1) }
    var top = 0.0
    for y in Int(n(3))..<Int(n(3) + n(5)) { for x in Int(n(2))..<Int(n(2) + n(4)) { if let c = p.colorAt(x: x, y: y) { top = max(top, Double(min(c.redComponent, c.greenComponent, c.blueComponent))) } } }
    print(String(format: "%.2f", top))
case "motion": print("less motion:", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
case "arrow": // arrow left|right mod mod…: as from a keyboard, with the flags an arrow key carries of its own
    let codes: [String: CGKeyCode] = ["cmd": 55, "shift": 56, "opt": 58, "ctrl": 59], bits: [String: CGEventFlags] = ["cmd": .maskCommand, "shift": .maskShift, "opt": .maskAlternate, "ctrl": .maskControl]
    var held = CGEventFlags(); let mods = a.dropFirst(2)
    for m in mods { held.insert(bits[m]!); let e = CGEvent(keyboardEventSource: source, virtualKey: codes[m]!, keyDown: true); e?.flags = held; e?.post(tap: .cghidEventTap); nap(0.03) }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: a[1] == "left" ? 123 : 124, keyDown: down); e?.flags = held.union([.maskSecondaryFn, .maskNumericPad]); e?.post(tap: .cghidEventTap); nap(0.04) }
    for m in mods.reversed() { held.remove(bits[m]!); let e = CGEvent(keyboardEventSource: source, virtualKey: codes[m]!, keyDown: false); e?.flags = held; e?.post(tap: .cghidEventTap); nap(0.03) }
case "downs": print(CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)) // how many keys were pressed so far
case "race": // race OWNER x y SECONDS PAUSE : a click there a moment after that app has come in front
    let end = Date().addingTimeInterval(Double(n(4))), begun = Date()
    while NSWorkspace.shared.frontmostApplication?.localizedName != a[1] {
        if Date() > end { print("never"); exit(1) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    let q = CGPoint(x: n(2), y: n(3)), after = Date().timeIntervalSince(begun)
    nap(Double(n(5))); post(.mouseMoved, q); nap(0.03); post(.leftMouseDown, q); nap(0.04); post(.leftMouseUp, q)
    print(String(format: "clicked, in front after %.2f s", after))
case "full": // full PID true|false : the first window of the app fills the screen, or no longer
    let root = AXUIElementCreateApplication(pid_t(n(1)))
    guard let w = (attr(root, "AXWindows") as? [AXUIElement])?.first else { print("no window"); exit(1) }
    print("full", AXUIElementSetAttributeValue(w, "AXFullScreen" as CFString, a[2] == "true" ? kCFBooleanTrue : kCFBooleanFalse).rawValue)
default: print("?"); exit(1)
}
