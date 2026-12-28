import AppKit
import ApplicationServices
// Temporary: opens Perch behind a window and presses a window key at an exact moment. Every 6 ms it notes where the window is and what room macOS's own
// Dock still takes at the foot of the display, both on one clock.
//   begin APP TITLE CODE birth|ready DELAY SECONDS [then CODE PAUSE] [hand x y w h]
// birth: that long after the program began. ready: that long after Perch first answers. then: a second key that long after the first.
// hand: as soon as the window stands at its first place it is moved there, as a hand would. The last line is for the script.
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
@_silgen_name("_AXUIElementGetWindow") func AXGetWindow(_ e: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
func nap(_ s: Double) { if s > 0 { usleep(useconds_t(s * 1_000_000)) } }
func now() -> Double { CFAbsoluteTimeGetCurrent() }
let src = CGEventSource(stateID: .hidSystemState)
func post(_ code: CGKeyCode, _ down: Bool, _ flags: UInt64) { let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down); e?.flags = CGEventFlags(rawValue: flags); e?.post(tap: .cghidEventTap) }
let cmd = CGEventFlags.maskCommand.rawValue | 8, shift = CGEventFlags.maskShift.rawValue | 2, ctrl = CGEventFlags.maskControl.rawValue | 1, opt = CGEventFlags.maskAlternate.rawValue | 0x20
/// A key with all four modifiers. The key itself goes down 4 ms after the call.
func hot(_ code: CGKeyCode) { let all = cmd | shift | ctrl | opt; post(59, true, ctrl); post(58, true, ctrl | opt); post(56, true, all & ~cmd); post(55, true, all); nap(0.004); post(code, true, all); nap(0.03); post(code, false, all); nap(0.01); post(55, false, all & ~cmd); post(56, false, ctrl | opt); post(58, false, ctrl); post(59, false, 0) }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func running(_ name: String) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.localizedName == name } }
func window(_ app: String, _ title: String) -> AXUIElement? { running(app).flatMap { attr(AXUIElementCreateApplication($0.processIdentifier), "AXWindows") as? [AXUIElement] }?.first { attr($0, "AXTitle") as? String == title } }
func place(_ id: CGWindowID) -> CGRect { ((CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first?["kCGWindowBounds"]).flatMap { CGRect(dictionaryRepresentation: $0 as! CFDictionary) } ?? .null }
func ints(_ r: CGRect) -> [Int] { r.isNull ? [] : [r.minX, r.minY, r.width, r.height].map { Int($0.rounded()) } }
func pidOf(_ name: String) -> pid_t? {
    var pids = [pid_t](repeating: 0, count: 4096); let n = proc_listallpids(&pids, Int32(pids.count * 4))
    for p in pids.prefix(Int(max(n, 0))) where p > 0 { var b = [CChar](repeating: 0, count: 256); proc_name(p, &b, 256); if String(cString: b) == name { return p } }
    return nil
}
func born(_ p: pid_t) -> Double { var i = proc_bsdinfo(); let n = proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, Int32(MemoryLayout<proc_bsdinfo>.size)); return n > 0 ? Double(i.pbi_start_tvsec) + Double(i.pbi_start_tvusec) / 1_000_000 - kCFAbsoluteTimeIntervalSince1970 : 0 }
final class Notes: @unchecked Sendable {
    private let lock = NSLock(); private var rooms: [(Double, Int)] = [], answered: Double?
    func room(_ r: Int) { lock.lock(); if rooms.last?.1 != r { rooms.append((now(), r)) }; lock.unlock() }
    func answers() { lock.lock(); answered = answered ?? now(); lock.unlock() }
    var ready: Double? { lock.lock(); defer { lock.unlock() }; return answered }
    var all: [(Double, Int)] { lock.lock(); defer { lock.unlock() }; return rooms }
}
let notes = Notes()
func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "none" }
func set(_ w: AXUIElement, _ r: CGRect) {
    var p = r.origin, s = r.size
    for _ in 0..<2 { AXUIElementSetAttributeValue(w, "AXSize" as CFString, AXValueCreate(.cgSize, &s)!); AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &p)!) }
}
func job() {
    nap(0.5)
    guard args.count >= 6, let w = window(args[0], args[1]), let its = running(args[0]) else { print("no window \(args)"); exit(1) }
    var number = CGWindowID(0); _ = AXGetWindow(w, &number); let id = number
    let from = place(id), code = CGKeyCode(args[2])!, delay = Double(args[4])!, long = Double(args[5])!
    var then: (CGKeyCode, Double)?, hand: CGRect?
    if let k = args.firstIndex(of: "then") { then = (CGKeyCode(args[k + 1])!, Double(args[k + 2])!) }
    if let k = args.firstIndex(of: "hand") { let v = args[(k + 1)...(k + 4)].map { Double($0)! }; hand = CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) }
    guard pidOf("Perch") == nil else { print("Perch runs already"); exit(1) }
    let opened = now(), open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open"); open.arguments = ["-g", "-a", "/Applications/Perch.app"]; try? open.run()
    var perch: pid_t = 0; while perch == 0, now() - opened < 10 { perch = pidOf("Perch") ?? 0; nap(0.005) }
    guard perch != 0 else { print("Perch did not begin"); exit(1) }
    let birth = born(perch), asked = perch
    Thread.detachNewThread {
        let e = AXUIElementCreateApplication(asked); AXUIElementSetMessagingTimeout(e, 10)
        while now() - opened < 20 { var v: CFTypeRef?; if AXUIElementCopyAttributeValue(e, "AXRole" as CFString, &v) == .success { notes.answers(); return }; nap(0.004) }
    }
    if args[3] == "ready" {
        while notes.ready == nil, now() - opened < 15 { nap(0.002) }
        guard let ready = notes.ready else { print("Perch does not answer"); exit(1) }
        // By then the window of Perch's own Settings is in front: the program's comes back first, as after a click on it.
        if delay >= 0.4 { nap(ready + delay - 0.25 - now()); AXUIElementPerformAction(w, "AXRaise" as CFString); AXUIElementSetAttributeValue(AXUIElementCreateApplication(its.processIdentifier), "AXFrontmost" as CFString, kCFBooleanTrue) }
        nap(ready + delay - now())
    } else { nap(birth + delay - now()) }
    let counted = notes.all.last?.1 ?? -1, before = front(), start = place(id); hot(code); let at = now() - 0.04
    var last = start, since = at, told = start, stands: [[Double]] = [], byHand: Double?, second: Double?
    while now() - at < long {
        let q = place(id), t = now()
        if q != last { last = q; since = t }
        else if q != told, t - since > 0.12 {
            told = q; stands.append([((since - at) * 100).rounded() / 100] + ints(q).map(Double.init))
            if let hand, byHand == nil { set(w, hand); byHand = now() - at }
        }
        if let (key, pause) = then, second == nil, t - at >= pause { hot(key); second = t - at }
        nap(0.006)
    }
    let ready = notes.ready.map { ((at - $0) * 1000).rounded() }
    let rooms = notes.all.map { [((($0.0 - at) * 100).rounded() / 100), Double($0.1)] }
    let out: [String: Any] = ["birth": ((at - birth) * 100).rounded() / 100, "ready": ready ?? NSNull(), "room": counted, "front": before, "from": ints(from), "start": ints(start), "stands": stands, "rooms": rooms, "hand": byHand ?? NSNull(), "second": second ?? NSNull(), "end": ints(place(id)), "after": front()]
    print(String(data: (try? JSONSerialization.data(withJSONObject: out, options: .sortedKeys)) ?? Data(), encoding: .utf8)!); exit(0)
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
DispatchQueue.main.async { MainActor.assumeIsolated {
    Timer.scheduledTimer(withTimeInterval: 0.006, repeats: true) { _ in MainActor.assumeIsolated { if let s = NSScreen.screens.first { notes.room(Int((s.visibleFrame.minY - s.frame.minY).rounded())) } } }
    let t = Thread { job() }; t.stackSize = 4 << 20; t.start()
} }
app.run()
