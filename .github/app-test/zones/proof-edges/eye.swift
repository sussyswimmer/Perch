import AppKit
import ApplicationServices
import Carbon.HIToolbox
// Temporary: what puppet does not have. Right-hand modifiers, the cards of the switcher, exact
// frames, the state of the keys, the taps there are, and how long an event takes to arrive.
setvbuf(stdout, nil, _IOLBF, 0)
alarm(90) // nothing here takes longer; a hand that stands still is let go
let args = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(max(s, 0) * 1_000_000)) }
@_silgen_name("_AXUIElementGetWindow") func AXGetWindow(_ e: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
@_silgen_name("CGSMainConnectionID") func CGSMain() -> Int32
@_silgen_name("CGSCopyManagedDisplaySpaces") func CGSSpaces(_ c: Int32) -> CFArray?
let src = CGEventSource(stateID: .hidSystemState)
let codes: [String: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "=": 24, "-": 27, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, "tab": 48, "space": 49, "`": 50, "delete": 51, "esc": 53, "left": 123, "right": 124, "down": 125, "up": 126, "f13": 105]
let arrows: UInt64 = CGEventFlags.maskSecondaryFn.rawValue | CGEventFlags.maskNumericPad.rawValue
func post(_ code: CGKeyCode, _ down: Bool, _ flags: UInt64) {
    let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
    e?.flags = CGEventFlags(rawValue: flags | ((123...126).contains(code) ? arrows : 0)); e?.post(tap: .cghidEventTap)
}
func tap(_ code: CGKeyCode, _ flags: UInt64) { post(code, true, flags); nap(0.03); post(code, false, flags); nap(0.03) }
let cmd = CGEventFlags.maskCommand.rawValue | 8, shift = CGEventFlags.maskShift.rawValue | 2, ropt = CGEventFlags.maskAlternate.rawValue | 0x40, ctrl = CGEventFlags.maskControl.rawValue | 1
func mouse(_ t: CGEventType, _ p: CGPoint, _ f: UInt64 = 0) { let e = CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: t == .rightMouseDown || t == .rightMouseUp ? .right : .left); if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }; e?.flags = CGEventFlags(rawValue: f); e?.post(tap: .cghidEventTap) }
func glide(_ to: CGPoint, _ f: UInt64 = 0, steps: Int = 12) { let from = CGEvent(source: nil)?.location ?? to; for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); mouse(.mouseMoved, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k), f); nap(0.012) } }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func rect(_ e: AXUIElement) -> CGRect { var p = CGPoint.zero, s = CGSize.zero; if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return CGRect(origin: p, size: s) }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func running(_ name: String) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.localizedName == name || $0.bundleIdentifier == name } }
func windows(_ name: String) -> [AXUIElement] { running(name).map { attr(AXUIElementCreateApplication($0.processIdentifier), "AXWindows") as? [AXUIElement] ?? [] } ?? [] }
func window(_ app: String, _ title: String) -> AXUIElement? { windows(app).first { text($0, "AXTitle") == title } ?? (title == "*" ? windows(app).first : nil) }
func number(_ e: AXUIElement) -> CGWindowID { var id = CGWindowID(0); _ = AXGetWindow(e, &id); return id }
func whole(_ r: CGRect) -> String { [r.minX, r.minY, r.width, r.height].map { $0 == $0.rounded() ? String(Int($0)) : String(Double($0)) }.joined(separator: " ") }
struct Win { var id: Int; var pid: Int; var app: String; var title: String; var frame: CGRect; var layer: Int }
func list(_ all: Bool = false) -> [Win] {
    (CGWindowListCopyWindowInfo(all ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).map { w in
        let b = CGRect(dictionaryRepresentation: w["kCGWindowBounds"] as! CFDictionary) ?? .zero
        return Win(id: w["kCGWindowNumber"] as? Int ?? 0, pid: w["kCGWindowOwnerPID"] as? Int ?? 0, app: w["kCGWindowOwnerName"] as? String ?? "?", title: w["kCGWindowName"] as? String ?? "", frame: b, layer: w["kCGWindowLayer"] as? Int ?? 0)
    }
}
/// The app in front, its window with the keys, and the window on top of all.
func front() -> (app: String, title: String, id: Int, top: Int, topApp: String) {
    let app = NSWorkspace.shared.frontmostApplication
    var title = "-", id = 0
    if let app { let e = AXUIElementCreateApplication(app.processIdentifier); if let w = attr(e, "AXFocusedWindow") { title = text(w as! AXUIElement, "AXTitle"); id = Int(number(w as! AXUIElement)) } }
    let top = list().first { $0.layer == 0 && $0.app != "Perch" && $0.frame.width >= 120 && $0.frame.height >= 80 }
    return (app?.localizedName ?? "none", title, id, top?.id ?? 0, top?.app ?? "none")
}
func again(_ words: [String]) -> String { let p = Process(); p.executableURL = Bundle.main.executableURL!; p.arguments = words; let pipe = Pipe(); p.standardOutput = pipe; try? p.run(); let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return String(data: d, encoding: .utf8)!.trimmingCharacters(in: .newlines) }
/// The cards of the switcher as Accessibility tells them: the words, the place, marked or not.
func cards() -> [(label: String, frame: CGRect, marked: Bool)] {
    guard let perch = running("dev.perch.Perch") else { return [] }
    let app = AXUIElementCreateApplication(perch.processIdentifier); AXUIElementSetMessagingTimeout(app, 2)
    var found: [(String, CGRect, Bool)] = []
    var roots = attr(app, "AXWindows") as? [AXUIElement] ?? []; for k in kids(app) where !roots.contains(where: { CFEqual($0, k) }) { roots.append(k) }
    for w in roots {
        let f = rect(w); guard text(w, "AXRole") == "AXWindow", f.width > 500, f.minY > 40, f.maxY < 1000 else { continue }
        var q = [w], here: [(String, CGRect, Bool)] = [], n = 0
        while !q.isEmpty, n < 600 { let e = q.removeFirst(); n += 1; if text(e, "AXRole") == "AXButton", rect(e).height > 60 { here.append((text(e, "AXDescription").isEmpty ? text(e, "AXTitle") : text(e, "AXDescription"), rect(e), (attr(e, "AXSelected") as? Bool) ?? ((attr(e, "AXValue") as? Bool) ?? false))) }; q += kids(e) }
        if here.count > found.count { found = here }
    }
    return found
}
func shotNow(_ name: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", (ProcessInfo.processInfo.environment["OUT"] ?? "/tmp") + "/" + name + ".png"]; try? p.run(); p.waitUntilExit() }
/// Listens at the end of the line for what was posted at its start.
func arrivals(_ n: Int, _ what: String) {
    final class Box { var got: [Int64: Double] = [:] }
    let box = Box()
    let mask: CGEventMask = what == "key" ? 1 << CGEventType.keyDown.rawValue : what == "move" ? 1 << CGEventType.mouseMoved.rawValue : 1 << CGEventType.leftMouseDown.rawValue
    guard let port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: mask, callback: { _, _, e, info in
        let mark = e.getIntegerValueField(.eventSourceUserData)
        if mark >= 7000 { Unmanaged<Box>.fromOpaque(info!).takeUnretainedValue().got[mark] = CFAbsoluteTimeGetCurrent() }
        return Unmanaged.passUnretained(e)
    }, userInfo: Unmanaged.passUnretained(box).toOpaque()) else { print("no tap"); return }
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes); CGEvent.tapEnable(tap: port, enable: true)
    var sent: [Int64: Double] = [:]
    let at = CGEvent(source: nil)?.location ?? .zero
    for k in 0..<n {
        let mark = Int64(7000 + k)
        let e = what == "key" ? CGEvent(keyboardEventSource: src, virtualKey: 105, keyDown: true) : CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: at.x + CGFloat(k % 3), y: at.y), mouseButton: .left)
        e?.flags = []; e?.setIntegerValueField(.eventSourceUserData, value: mark); sent[mark] = CFAbsoluteTimeGetCurrent(); e?.post(tap: .cghidEventTap)
        if what == "key" { let u = CGEvent(keyboardEventSource: src, virtualKey: 105, keyDown: false); u?.flags = []; u?.post(tap: .cghidEventTap) }
        CFRunLoopRunInMode(.defaultMode, 0.04, false)
    }
    let end = CFAbsoluteTimeGetCurrent() + 3; while box.got.count < n, CFAbsoluteTimeGetCurrent() < end { CFRunLoopRunInMode(.defaultMode, 0.05, false) }
    let ms = box.got.map { ($0.value - sent[$0.key]!) * 1000 }.sorted()
    print(what + " sent \(n) arrived \(ms.count) middle \(ms.isEmpty ? "-" : String(format: "%.1f", ms[ms.count / 2])) ms worst \(ms.isEmpty ? "-" : String(format: "%.1f", ms.last!)) ms")
}
let clockNow: DateFormatter = { let c = DateFormatter(); c.dateFormat = "HH:mm:ss.SSS"; return c }()
func stamp() -> String { clockNow.string(from: Date()) }
/// The app in front, asked anew: a program without a run loop is not told of changes.
func frontName() -> String { CFRunLoopRunInMode(.defaultMode, 0.002, false); return NSWorkspace.shared.frontmostApplication?.localizedName ?? "none" }
func place(_ id: CGWindowID) -> CGRect { ((CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first?["kCGWindowBounds"]).flatMap { CGRect(dictionaryRepresentation: $0 as! CFDictionary) } ?? .null }
func pidOf(_ name: String) -> pid_t? {
    var pids = [pid_t](repeating: 0, count: 4096); let n = proc_listallpids(&pids, Int32(pids.count * 4))
    for p in pids.prefix(Int(max(n, 0))) where p > 0 { var b = [CChar](repeating: 0, count: 256); proc_name(p, &b, 256); if String(cString: b) == name { return p } }
    return nil
}
/// When a program began, on the clock of CFAbsoluteTime.
func born(_ p: pid_t) -> Double { var i = proc_bsdinfo(); let n = proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)); return n > 0 ? Double(i.pbi_start_tvsec) + Double(i.pbi_start_tvusec) / 1_000_000 - kCFAbsoluteTimeIntervalSince1970 : 0 }
func screensTop() -> [CGRect] { let h = NSScreen.screens.first?.frame.height ?? 0; return NSScreen.screens.map { CGRect(x: $0.frame.minX, y: h - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height) } }
func areas() -> [CGRect] { let h = NSScreen.screens.first?.frame.height ?? 0; return NSScreen.screens.map { CGRect(x: $0.visibleFrame.minX, y: h - $0.visibleFrame.maxY, width: $0.visibleFrame.width, height: $0.visibleFrame.height) } }
func hot(_ code: CGKeyCode) {
    let opt = CGEventFlags.maskAlternate.rawValue | 0x20, all = cmd | shift | ctrl | opt
    post(59, true, ctrl); post(58, true, ctrl | opt); post(56, true, all & ~cmd); post(55, true, all); nap(0.03); tap(code, all); post(55, false, all & ~cmd); post(56, false, ctrl | opt); post(58, false, ctrl); post(59, false, 0)
}
switch args.first ?? "" {
case "front": let f = front(); print("\(f.app)|\(f.title)|\(f.id)|\(f.top)|\(f.topApp)")
case "hidden": print(running(args[1])?.isHidden ?? false)
case "mins": // mins APP : each window with its name, 1 in the Dock and 0 not, sorted by name
    print(windows(args[1]).filter { !text($0, "AXTitle").isEmpty }.map { text($0, "AXTitle") + "=" + ((attr($0, "AXMinimized") as? Bool ?? false) ? "1" : "0") }.sorted().joined(separator: " "))
case "menuids": // menuids APP : what the entries of its Window menu say about themselves
    guard let a = running(args[1]), let bar = attr(AXUIElementCreateApplication(a.processIdentifier), "AXMenuBar") else { print("none"); exit(1) }
    for top in kids(bar as! AXUIElement).suffix(3) { for menu in kids(top) { for e in kids(menu) where !text(e, "AXTitle").isEmpty { print("\(text(top, "AXTitle")) | \(text(e, "AXTitle")) | id \(text(e, "AXIdentifier")) | mark \(attr(e, "AXMenuItemMarkChar").map { "\($0)" } ?? "-")") } } }
case "glide": // glide CODE APP TITLE SECONDS : the key with all four modifiers, then every place the window takes until then
    guard let w = window(args[2], args[3]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), start = CFAbsoluteTimeGetCurrent(); var seen: [(Double, CGRect)] = []; let press = Process(); press.executableURL = Bundle.main.executableURL!; press.arguments = ["hot", args[1]]; press.standardOutput = FileHandle.nullDevice; try? press.run()
    while CFAbsoluteTimeGetCurrent() - start < Double(args[4])! {
        if let r = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first, let f = CGRect(dictionaryRepresentation: r["kCGWindowBounds"] as! CFDictionary), f != seen.last?.1 { seen.append((CFAbsoluteTimeGetCurrent() - start, f)) }
        nap(0.004)
    }
    for (s, f) in seen { print(String(format: "%.3f", s), whole(f)) }
case "track": // track APP TITLE SECONDS : every place the window takes until then, with the pointer and the button
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), start = CFAbsoluteTimeGetCurrent(); var last = CGRect.null; let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.SSS"
    while CFAbsoluteTimeGetCurrent() - start < Double(args[3])! {
        if let r = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first, let f = CGRect(dictionaryRepresentation: r["kCGWindowBounds"] as! CFDictionary), f != last {
            last = f; let p = CGEvent(source: nil)?.location ?? .zero
            print(clock.string(from: Date()), whole(f), "pointer \(Int(p.x)) \(Int(p.y))", CGEventSource.buttonState(.combinedSessionState, button: .left) ? "down" : "up")
        }
        nap(0.006)
    }
case "list": for w in list(args.contains("all")) where w.layer == 0 { print("\(w.id) \(w.app) \"\(w.title)\" [\(whole(w.frame))]") }
case "frame": if let w = window(args[1], args[2]) { print(whole(rect(w))) } else { print("none"); exit(1) }
case "id": if let w = window(args[1], args[2]) { print(number(w)) } else { print("none"); exit(1) }
case "isset": if let w = window(args[1], args[2]) { print(attr(w, args[3]) as? Bool ?? false) } else { print("none") }
case "attr": if let w = window(args[1], args[2]) { print(args.dropFirst(3).map { n in "\(n)=\(attr(w, n).map { "\($0)" } ?? "-")" }.joined(separator: " ")) } else { print("none") }
case "set": // set APP TITLE x y w h
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    var p = CGPoint(x: Double(args[3])!, y: Double(args[4])!), s = CGSize(width: Double(args[5])!, height: Double(args[6])!)
    for _ in 0..<2 { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!) }
case "put": // put APP TITLE ATTRIBUTE true|false
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    print(AXUIElementSetAttributeValue(w, args[3] as CFString, args[4] == "true" ? kCFBooleanTrue : kCFBooleanFalse).rawValue)
case "raise": // raise APP TITLE
    guard let w = window(args[1], args[2]), let a = running(args[1]) else { print("none"); exit(1) }
    AXUIElementPerformAction(w, "AXRaise" as CFString); AXUIElementSetAttributeValue(w, "AXMain" as CFString, kCFBooleanTrue); AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue); nap(0.3)
case "menu": // menu APP TITLE : chooses an entry of the app's menus by its name
    guard let a = running(args[1]), let bar = attr(AXUIElementCreateApplication(a.processIdentifier), "AXMenuBar") else { print("none"); exit(1) }
    func entry(_ e: AXUIElement, _ depth: Int) -> AXUIElement? {
        for c in attr(e, "AXChildren") as? [AXUIElement] ?? [] {
            if attr(c, "AXRole") as? String == "AXMenuItem", attr(c, "AXTitle") as? String == args[2] { return c }
            if depth < 4, let found = entry(c, depth + 1) { return found }
        }
        return nil
    }
    guard let item = entry(bar as! AXUIElement, 0) else { print("no entry \(args[2])"); exit(1) }
    print("entry pressed", AXUIElementPerformAction(item, "AXPress" as CFString).rawValue)
case "button": // button APP TITLE AXCloseButton : the middle of a window button
    guard let w = window(args[1], args[2]), let b = attr(w, args[3]) else { print("none"); exit(1) }
    let f = rect(b as! AXUIElement); print(Int(f.midX), Int(f.midY))
case "spaces":
    for s in CGSSpaces(CGSMain()) as? [[String: Any]] ?? [] { let now = (s["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int ?? 0; let l = (s["Spaces"] as? [[String: Any]] ?? []).map { "\($0["ManagedSpaceID"] as? Int ?? 0)" + (($0["type"] as? Int) == 4 ? "(full)" : "") }; print("spaces \(l.joined(separator: " ")) now \(now)") }
case "space": post(59, true, ctrl); nap(0.05); tap(codes[args[1]]!, ctrl); post(59, false, 0); nap(1.2)
case "hot": // hot CODE : a key with all four modifiers
    let all = cmd | shift | ctrl | CGEventFlags.maskAlternate.rawValue | 0x20
    post(59, true, ctrl); post(58, true, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); post(56, true, all & ~cmd); post(55, true, all); nap(0.03); tap(CGKeyCode(args[1])!, all); post(55, false, all & ~cmd); post(56, false, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); post(58, false, ctrl); post(59, false, 0)
case "cmdtab": // cmdtab [quiet] tab stab left right up down return esc w q x LETTER sleep:0.3 hover:N click:N shot:NAME cards
    let onscreen = list().filter { w in w.layer == 0 && w.frame.width >= 120 && w.frame.height >= 80 && w.app != "Perch" && NSRunningApplication(processIdentifier: pid_t(w.pid))?.activationPolicy == .regular }
    let quick = args.contains("quick")
    post(55, true, cmd); nap(0.03); var ended = false
    var last = "", lastID = 0
    func look(_ show: Bool = false) {
        let c = cards(); if show { for (i, x) in c.enumerated() { print("  card \(i)\(x.marked ? " MARKED" : "") \(x.label) [\(whole(x.frame))]") } }
        if let i = c.firstIndex(where: \.marked) { last = c[i].label; lastID = i < onscreen.count ? onscreen[i].id : 0; print("  marked \(i) of \(c.count): \(last)" + (lastID > 0 ? " (window \(lastID))" : "")) } else { print("  no card is marked, \(c.count) cards") }
    }
    for a in args.dropFirst() where a != "quick" {
        let p = a.split(separator: ":", maxSplits: 1).map(String.init)
        switch p[0] {
        case "tab": tap(48, cmd); if !quick { nap(0.25) }
        case "stab": post(56, true, cmd | shift); tap(48, cmd | shift); post(56, false, cmd); if !quick { nap(0.25) }
        case "sleep": nap(Double(p[1])!)
        case "cards": look(true)
        case "shot": shotNow(p[1])
        case "hover", "click":
            let c = cards(); let i = Int(p[1])!; guard c.indices.contains(i) else { print("  no card \(i)"); break }
            glide(CGPoint(x: c[i].frame.midX, y: c[i].frame.midY - 10), cmd); nap(0.25); look()
            if p[0] == "click" { let q = CGPoint(x: c[i].frame.midX, y: c[i].frame.midY - 10); mouse(.leftMouseDown, q, cmd); nap(0.05); mouse(.leftMouseUp, q, cmd); nap(0.4) }
        case "return", "esc": look(); tap(codes[p[0]]!, cmd); ended = true; nap(0.3)
        case "key": tap(CGKeyCode(p[1])!, cmd); nap(0.25)
        case "long": // long:CODE,SECONDS : held down, with the repeats a keyboard sends (first after 0.5 s, then every 0.09 s)
            let v = p[1].split(separator: ",").map(String.init), code = CGKeyCode(v[0])!, end = CFAbsoluteTimeGetCurrent() + Double(v[1])!
            post(code, true, cmd); nap(0.5)
            while CFAbsoluteTimeGetCurrent() < end { let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true); e?.flags = CGEventFlags(rawValue: cmd); e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); e?.post(tap: .cghidEventTap); nap(0.09) }
            post(code, false, cmd); nap(0.3)
        default: if let c = codes[p[0]] { tap(c, cmd); if !quick { nap(0.25) } } else { print("  ? \(a)") }
        }
    }
    if !quick, !ended { look() }
    post(55, false, 0); nap(1.0)
    let f = again(["front"]); print("  now \(f)")
    if !last.isEmpty { let g = f.components(separatedBy: "|"); let ok = lastID > 0 ? (Int(g[2]) == lastID && Int(g[3]) == lastID) : last == g[0] || last == g[0] + ", " + g[1]; print(ok ? "  RIGHT" : "  WRONG") }
case "ring": // ring [KEY | shift+KEY | two:K,K | sleep:S | aim:DX,DY | click | sclick | rclick | shot:NAME | esc] ... with Right Option held
    var extra: UInt64 = 0
    post(61, true, ropt); nap(0.28)
    for a in args.dropFirst() {
        let p = a.split(separator: ":", maxSplits: 1).map(String.init)
        switch p[0] {
        case "sleep": nap(Double(p[1])!)
        case "aim": let v = p[1].split(separator: ",").map { CGFloat(Double($0)!) }; let o = CGEvent(source: nil)!.location; glide(CGPoint(x: o.x + v[0], y: o.y + v[1]), ropt); nap(0.15)
        case "click", "sclick": let o = CGEvent(source: nil)!.location; extra = a == "sclick" ? shift : 0; mouse(.leftMouseDown, o, ropt | extra); nap(0.04); mouse(.leftMouseUp, o, ropt | extra); nap(0.15)
        case "rclick": let o = CGEvent(source: nil)!.location; mouse(.rightMouseDown, o, ropt); nap(0.04); mouse(.rightMouseUp, o, ropt); nap(0.15)
        case "two": let k = p[1].split(separator: ",").map { codes[String($0)]! }; for c in k { post(c, true, ropt); nap(0.05) }; for c in k { post(c, false, ropt); nap(0.03) }; nap(0.12)
        case "shot": shotNow(p[1])
        default:
            if a.hasPrefix("shift+") { post(56, true, ropt | shift); tap(codes[String(a.dropFirst(6))]!, ropt | shift); post(56, false, ropt) } else if let c = codes[a] { tap(c, ropt) } else { print("? \(a)") }
            nap(0.12)
        }
    }
    post(61, false, 0); nap(0.9)
case "opt": // opt SECONDS KEY : Right Option held that long, then a key, as when a sign is typed
    post(61, true, ropt); nap(Double(args[1])!); for k in args.dropFirst(2) { tap(codes[k]!, ropt) }; nap(0.05); post(61, false, 0); nap(0.9)
case "mods": // mods ctrl+opt x1 y1 x2 y2 [shift] : the pointer moves with keys held, no button
    let f: UInt64 = ctrl | CGEventFlags.maskAlternate.rawValue | 0x20 | (args.contains("shift") ? shift : 0)
    let a = CGPoint(x: Double(args[1])!, y: Double(args[2])!), b = CGPoint(x: Double(args[3])!, y: Double(args[4])!)
    glide(a); nap(0.1); post(59, true, ctrl); post(58, true, ctrl | CGEventFlags.maskAlternate.rawValue | 0x20); if args.contains("shift") { post(56, true, f) }
    mouse(.mouseMoved, a, f); nap(0.2); glide(b, f, steps: 40); nap(0.3); if args.contains("shift") { post(56, false, f & ~shift) }; post(58, false, ctrl); post(59, false, 0); nap(0.4)
case "taps":
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n); var l = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &l, &n)
    for t in l.prefix(Int(n)) { let who = NSRunningApplication(processIdentifier: t.tappingProcess)?.localizedName ?? "pid \(t.tappingProcess)"; if args.count > 1, who != args[1] { continue }; print("tap \(t.eventTapID) \(who) \(t.options == .defaultTap ? "ACTIVE" : "listens") \(t.enabled ? "on" : "off") events \(String(t.eventsOfInterest, radix: 16)) latency \(Int(t.minUsecLatency))/\(Int(t.avgUsecLatency))/\(Int(t.maxUsecLatency)) us") }
case "state":
    var down: [String] = []; for s in [CGEventSourceStateID.combinedSessionState, .hidSystemState] { for k in 0..<128 where CGEventSource.keyState(s, key: CGKeyCode(k)) { down.append("\(s == .hidSystemState ? "hid" : "session"):\(k)") } }
    let buttons = CGEventSource.buttonState(.combinedSessionState, button: .left)
    print("keys down \(down) flags \(String(CGEventSource.flagsState(.combinedSessionState).rawValue & 0xFFFF0000, radix: 16)) button \(buttons) secure \(IsSecureEventInputEnabled())")
case "arrive": arrivals(Int(args[2])!, args[1])
case "watch": // watch SECONDS : what is in front, Perch's windows, and how long Perch takes to answer
    let start = CFAbsoluteTimeGetCurrent(); var front = "", shown = "", asked = 0.0
    while CFAbsoluteTimeGetCurrent() - start < Double(args[1])! {
        let f = frontName(); if f != front { front = f; print(stamp(), "front", f) }
        let mine = list().filter { $0.app == "Perch" }.map { "\"\($0.title)\" layer \($0.layer) [\(whole($0.frame))]" }.sorted().joined(separator: ", ")
        if mine != shown { shown = mine; print(stamp(), "Perch shows", mine.isEmpty ? "nothing" : mine) }
        if CFAbsoluteTimeGetCurrent() - asked > 0.2, let p = pidOf("Perch") {
            asked = CFAbsoluteTimeGetCurrent(); let e = AXUIElementCreateApplication(p); AXUIElementSetMessagingTimeout(e, 6); var v: CFTypeRef?; let r = AXUIElementCopyAttributeValue(e, "AXRole" as CFString, &v)
            let ms = (CFAbsoluteTimeGetCurrent() - asked) * 1000; if ms > 60 || r != .success { print(stamp(), String(format: "Perch answered after %.0f ms, code %d", ms, r.rawValue)) }
        }
        nap(0.03)
    }
case "press": // press CODE APP TITLE SECONDS : one press, then when the window begins to move and where it ends
    guard let w = window(args[2], args[3]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), from = place(id), f0 = frontName(); hot(CGKeyCode(args[1])!); let at = CFAbsoluteTimeGetCurrent(); var began: Double?, fronts = [f0]
    print(stamp(), "pressed, in front \(f0), window at \(whole(from))")
    while CFAbsoluteTimeGetCurrent() - at < Double(args[4])! { if began == nil, place(id) != from { began = CFAbsoluteTimeGetCurrent() - at }; let f = frontName(); if f != fronts.last { fronts.append(f) }; nap(0.01) }
    print(began.map { String(format: "moved after %.2f s", $0) } ?? "did not move", "ends at \(whole(place(id))), in front \(fronts.joined(separator: " then "))")
case "early": // early APP TITLE CODE DELAY : opens Perch behind the window, then one single press that long after the program began, while it may still be starting
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), from = place(id), opened = CFAbsoluteTimeGetCurrent()
    let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-g", "-a", "/Applications/Perch.app"]; try? open.run()
    var its: pid_t = 0; while its == 0, CFAbsoluteTimeGetCurrent() - opened < 10 { its = pidOf("Perch") ?? 0; nap(0.01) }
    guard its != 0 else { print("Perch did not begin"); exit(1) }
    let birth = born(its); nap(birth + Double(args[4])! - CFAbsoluteTimeGetCurrent())
    let f0 = frontName(); hot(CGKeyCode(args[3])!); let at = CFAbsoluteTimeGetCurrent(); var began: Double?, fronts = [f0]
    print(stamp(), String(format: "pressed %.2f s after the program began,", at - birth), "in front \(f0), window at \(whole(from))")
    let line = DispatchQueue(label: "answer"), here = its
    line.async {
        let e = AXUIElementCreateApplication(here); AXUIElementSetMessagingTimeout(e, 8); var v: CFTypeRef?; let r = AXUIElementCopyAttributeValue(e, "AXRole" as CFString, &v)
        print(stamp(), String(format: "Perch was ready %.0f ms after the press, code %d", (CFAbsoluteTimeGetCurrent() - at) * 1000, r.rawValue))
    }
    let long = args.count > 5 ? Double(args[5])! : 4.5; var last = from, since = at, told = from      // each place the window stands at for a moment
    while CFAbsoluteTimeGetCurrent() - at < long { let q = place(id); if q != last { last = q; since = CFAbsoluteTimeGetCurrent() } else if q != told, CFAbsoluteTimeGetCurrent() - since > 0.25 { told = q; print(stamp(), String(format: "stands from %.2f s after the press at", since - at), whole(q)) }; if began == nil, q != from { began = CFAbsoluteTimeGetCurrent() - at }; let f = frontName(); if f != fronts.last { fronts.append(f); print(stamp(), String(format: "in front %@ %.2f s after the press", f, CFAbsoluteTimeGetCurrent() - at)) }; nap(0.01) }
    print(began.map { String(format: "moved %.2f s after the press", $0) } ?? "did not move", "ends at \(whole(place(id))), in front \(fronts.joined(separator: " then "))")
case "first": // first APP TITLE CODE MARKCODE SECONDS : opens Perch behind the window, then presses until the window moves, five times in a row
    guard let w = window(args[1], args[2]), let a = running(args[1]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), code = CGKeyCode(args[3])!, mark = CGKeyCode(args[4])!; var p = CGPoint(x: 303, y: 207), s = CGSize(width: 701, height: 503), n = 0, lost = 0, late = 0, good = 0, birth = 0.0, first = 0.0
    let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-g", "-a", "/Applications/Perch.app"]; try? open.run()
    let start = CFAbsoluteTimeGetCurrent()
    while CFAbsoluteTimeGetCurrent() - start < Double(args[5])!, good < 5 {
        if birth == 0 { if let q = pidOf("Perch") { birth = born(q); print(stamp(), "the program began \(String(format: "%.2f", CFAbsoluteTimeGetCurrent() - birth)) s ago") } }
        let f = frontName(); if f != args[1] { print(stamp(), "in front was \(f), taken back"); AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue); nap(0.25) }
        if whole(place(id)) != "303 207 701 503" { for _ in 0..<2 { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!) }; nap(0.12) }
        let from = place(id), f0 = frontName(); hot(code); let at = CFAbsoluteTimeGetCurrent(); var began: Double?; n += 1
        while CFAbsoluteTimeGetCurrent() - at < 0.4 { if place(id) != from { began = CFAbsoluteTimeGetCurrent() - at; break }; nap(0.008) }
        let since = birth == 0 ? "not begun" : String(format: "%.2f s", at - birth)
        if let began { good += 1; if first == 0 { first = at - birth }; print(stamp(), "press \(n) at \(since): moved after", String(format: "%.2f s", began)); var l = CGRect.null; for _ in 0..<40 { let q = place(id); if q == l { break }; l = q; nap(0.06) }; nap(0.15) }
        else { lost += 1; if good > 0 { late += 1 }; print(stamp(), "press \(n) at \(since): nothing, in front \(f0) then \(frontName()), window \(whole(from)) then \(whole(place(id)))"); good = 0 }
        hot(mark)
    }
    print(String(format: "RESULT first=%.2f presses=%d lost=%d lostlater=%d inarow=%d", first, n, lost, late, good)); if good < 5 { exit(1) }
case "underway": // underway APP TITLE DISTANCE SECONDS : waits until the window has gone that far, as the window server has it, then says where it is
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), from = place(id), start = CFAbsoluteTimeGetCurrent()
    while CFAbsoluteTimeGetCurrent() - start < Double(args[4])! { let q = place(id); if abs(q.minX - from.minX) + abs(q.minY - from.minY) > Double(args[3])! { break }; nap(0.004) }
    print(whole(place(id)))
case "two": // two CODE1 PAUSE CODE2 APP TITLE : one key right after the other, with the place of the window when the second one goes down
    guard let w = window(args[4], args[5]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), from = place(id), f0 = frontName(), c2 = CGKeyCode(args[3])!; hot(CGKeyCode(args[1])!); let at = CFAbsoluteTimeGetCurrent(); nap(Double(args[2])!)
    let opt = CGEventFlags.maskAlternate.rawValue | 0x20, all = cmd | shift | ctrl | opt
    post(59, true, ctrl); post(58, true, ctrl | opt); post(56, true, all & ~cmd); post(55, true, all); nap(0.02); let mid = place(id); post(c2, true, all); let gone = CFAbsoluteTimeGetCurrent() - at; nap(0.03); post(c2, false, all); post(55, false, all & ~cmd); post(56, false, ctrl | opt); post(58, false, ctrl); post(59, false, 0)
    print("in front \(f0), from \(whole(from))"); print("between: \(whole(mid))"); print(String(format: "the second key %.3f s after the first", gone)); nap(1.3); print("ends at \(whole(place(id)))")
case "risen": // risen APP TITLE CODE DELAY : opens Perch behind the app in front, brings APP to the front that long after the program began, then one single press
    guard let w = window(args[1], args[2]), let a = running(args[1]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), from = place(id), opened = CFAbsoluteTimeGetCurrent(), old = frontName()
    let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-g", "-a", "/Applications/Perch.app"]; try? open.run()
    var its: pid_t = 0; while its == 0, CFAbsoluteTimeGetCurrent() - opened < 10 { its = pidOf("Perch") ?? 0; nap(0.01) }
    guard its != 0 else { print("Perch did not begin"); exit(1) }
    let birth = born(its); nap(birth + Double(args[4])! - CFAbsoluteTimeGetCurrent()); let before = frontName()
    AXUIElementPerformAction(w, "AXRaise" as CFString); AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue)
    let raised = CFAbsoluteTimeGetCurrent(); while frontName() != args[1], CFAbsoluteTimeGetCurrent() - raised < 1 { nap(0.01) }
    let f0 = frontName(); hot(CGKeyCode(args[3])!); let at = CFAbsoluteTimeGetCurrent(); var began: Double?, fronts = [f0]
    print(stamp(), String(format: "at first in front \(old), then \(before); raised %.2f s and pressed %.2f s after the program began,", raised - birth, at - birth), "in front \(f0), window at \(whole(from))")
    let line = DispatchQueue(label: "answer"), here = its
    line.async {
        let e = AXUIElementCreateApplication(here); AXUIElementSetMessagingTimeout(e, 8); var v: CFTypeRef?; let r = AXUIElementCopyAttributeValue(e, "AXRole" as CFString, &v)
        print(stamp(), String(format: "Perch was ready %.0f ms after the press, code %d", (CFAbsoluteTimeGetCurrent() - at) * 1000, r.rawValue))
    }
    while CFAbsoluteTimeGetCurrent() - at < 7 { if began == nil, place(id) != from { began = CFAbsoluteTimeGetCurrent() - at }; let f = frontName(); if f != fronts.last { fronts.append(f); print(stamp(), String(format: "in front %@ %.2f s after the press", f, CFAbsoluteTimeGetCurrent() - at)) }; nap(0.01) }
    print(began.map { String(format: "moved %.2f s after the press", $0) } ?? "did not move", "ends at \(whole(place(id))), in front \(fronts.joined(separator: " then "))")
case "each": // each APP TITLE CODE LOG SECONDS : opens Perch behind the window and presses again and again. Each press ends in one of three ways: the window moves, however late; the app gets the key; or nothing
    guard let w = window(args[1], args[2]), let a = running(args[1]) else { print("none"); exit(1) }
    let id = CGWindowID(number(w)), code = CGKeyCode(args[3])!; var p = CGPoint(x: 303, y: 207), s = CGSize(width: 701, height: 503), n = 0, moved = 0, past = 0, lost = 0, late = 0, other = 0, birth = 0.0, first = 0.0
    func typed() -> Int { ((try? String(contentsOfFile: args[4], encoding: .utf8)) ?? "").components(separatedBy: "KEY \(code) ").count - 1 }
    let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-g", "-a", "/Applications/Perch.app"]; try? open.run()
    let start = CFAbsoluteTimeGetCurrent()
    while CFAbsoluteTimeGetCurrent() - start < Double(args[5])!, moved < 7 {
        if birth == 0 { if let q = pidOf("Perch") { birth = born(q); print(stamp(), "the program began \(String(format: "%.2f", CFAbsoluteTimeGetCurrent() - birth)) s ago") } }
        if frontName() != args[1] { print(stamp(), "in front was \(frontName()), taken back"); nap(0.7); let t = CFAbsoluteTimeGetCurrent(); AXUIElementSetAttributeValue(AXUIElementCreateApplication(a.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue); while frontName() != args[1], CFAbsoluteTimeGetCurrent() - t < 1 { nap(0.01) } }
        for _ in 0..<10 where whole(place(id)) != "303 207 701 503" { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!); nap(0.12) }
        let from = place(id), f0 = frontName(), b = typed(); hot(code); let at = CFAbsoluteTimeGetCurrent(); var how = ""; n += 1
        while CFAbsoluteTimeGetCurrent() - at < 7 { if place(id) != from { how = "moved"; break }; if typed() > b { how = "went to the app"; break }; nap(0.01) }
        let took = CFAbsoluteTimeGetCurrent() - at
        if how == "moved" { moved += 1; if first == 0 { first = at - birth }; if took > 0.45 { late += 1 }; var l = CGRect.null; for _ in 0..<40 { let q = place(id); if q == l { break }; l = q; nap(0.06) }; nap(0.15) }
        else if how.isEmpty { if f0 == args[1] { lost += 1 } else { other += 1 } } else { past += 1 }
        print(stamp(), "press \(n) at " + (birth == 0 ? "not begun" : String(format: "%.2f s", at - birth)) + ": " + (how.isEmpty ? "nothing" : how) + String(format: " after %.2f s, in front \(f0) then \(frontName())", took))
    }
    print(String(format: "RESULT first=%.2f presses=%d moved=%d late=%d past=%d lost=%d other=%d", first, n, moved, late, past, lost, other))
case "reach": // reach APP TITLE : 0 when enough of the title bar is in the free part of a screen. whole APP TITLE : all of the window is
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let f = rect(w), bar = CGRect(x: f.minX, y: f.minY, width: f.width, height: 28); print(whole(f)); exit(areas().contains { let c = $0.intersection(bar); return !c.isNull && c.width >= min(100, f.width) && c.height >= 18 } ? 0 : 1)
case "whole":
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let f = rect(w); print(whole(f)); exit(areas().contains { $0.insetBy(dx: -1, dy: -1).contains(f) } ? 0 : 1)
case "strip": // strip APP TITLE : how wide the part of the window is that shows, on the screen with most of it
    guard let w = window(args[1], args[2]) else { print("none"); exit(1) }
    let f = rect(w), parts: [CGFloat] = screensTop().map { (one: CGRect) -> CGFloat in let c = one.intersection(f); return c.isNull ? 0 : c.width }
    print(Int((parts.max() ?? 0).rounded()))
case "areas": for a in areas() { print(whole(a)) }
case "secure": EnableSecureEventInput(); print("secure on \(IsSecureEventInputEnabled())"); nap(Double(args[1])!); DisableSecureEventInput(); print("secure off")
case "input":
    let l = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
    guard let s = l.first(where: { Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty($0, kTISPropertyInputSourceID)).takeUnretainedValue() as String == args[1] }) else { print("no \(args[1])"); exit(1) }
    print("input \(args[1])", TISEnableInputSource(s), TISSelectInputSource(s)); nap(0.6)
case "type": for k in args.dropFirst() { tap(codes[k]!, 0); nap(0.03) }
case "code": for k in args.dropFirst() { tap(CGKeyCode(k)!, 0) }
default: print("? \(args)"); exit(2)
}
