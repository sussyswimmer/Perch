import AppKit
import ApplicationServices
// Temporary: keys pressed with a modifier on the right side, the taps of Perch and when they are made anew,
// a stream of keys that shows what is lost or comes twice, the switches in Perch's Settings, one of two copies.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func now() -> Double { Date().timeIntervalSince1970 }
func stamp(_ t: Double = now()) -> String { String(format: "%.3f", t) }
func nap(_ s: Double) { if s > 0 { usleep(useconds_t(s * 1_000_000)) } }
/// Waits to the thousandth of a second: a short sleep takes much longer on these Macs.
func spin(_ s: Double) { let end = CFAbsoluteTimeGetCurrent() + s; while CFAbsoluteTimeGetCurrent() < end {} }
let source = CGEventSource(stateID: .hidSystemState)
let modifiers: [Int: UInt64] = [54: 0x100010, 55: 0x100008, 61: 0x80040, 58: 0x80020, 59: 0x40001, 62: 0x42000, 56: 0x20002, 60: 0x20004]
var held: UInt64 = 0
func send(_ code: Int, _ down: Bool, again: Bool = false) {
    guard let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down) else { return }
    if let bits = modifiers[code] {
        held = down ? held | bits : held & ~bits
        // The other key of the same kind may still be down.
        for (k, b) in modifiers where k != code && held & b & 0xFFFF != 0 { held |= b }
        e.type = .flagsChanged
        e.flags = CGEventFlags(rawValue: held | 0x100)
    } else {
        e.flags = CGEventFlags(rawValue: held | ((123...126).contains(code) ? 0xA00000 : 0))
        if again { e.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    }
    e.post(tap: .cghidEventTap)
    print("\(down ? "down" : "up") \(code) \(stamp())")
}
// MARK: taps
struct One: Equatable { var id: UInt32; var on: Bool; var mask: UInt64; var latency: Float }
func perchs() -> Set<pid_t> { Set(NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").map(\.processIdentifier)) }
func taps(of pids: Set<pid_t>) -> [One] {
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n)
    var l = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n) + 8); CGGetEventTapList(UInt32(l.count), &l, &n)
    return l.prefix(Int(n)).filter { pids.contains($0.tappingProcess) && $0.options == .defaultTap }.map { One(id: $0.eventTapID, on: $0.enabled, mask: $0.eventsOfInterest, latency: $0.maxUsecLatency) }
}
func show(_ l: [One]) -> String { l.map { String($0.id, radix: 16) + ":" + String($0.mask, radix: 16) + ($0.on ? "" : "(off)") }.joined(separator: " ") }
// MARK: Accessibility
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { if let s = attr(e, n) as? String { return s }; return (attr(e, n) as? NSNumber)?.stringValue ?? "" }
func rect(_ e: AXUIElement) -> CGRect { var p = CGPoint.zero, s = CGSize.zero; if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return CGRect(origin: p, size: s) }
/// The switch in the row of a text in Perch's Settings.
func toggle(_ name: String) -> AXUIElement? {
    guard let p = NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").first else { return nil }
    let app = AXUIElementCreateApplication(p.processIdentifier); AXUIElementSetMessagingTimeout(app, 3)
    var queue = (attr(app, "AXWindows") as? [AXUIElement] ?? []).filter { text($0, "AXTitle").contains("Settings") }, n = 0
    var labels: [CGRect] = [], boxes: [(AXUIElement, CGRect)] = []
    while !queue.isEmpty, n < 6000 {
        let e = queue.removeFirst(); n += 1
        let role = text(e, "AXRole")
        if role == "AXCheckBox" || role == "AXSwitch" || text(e, "AXSubrole") == "AXSwitch" {
            if text(e, "AXTitle") == name || text(e, "AXDescription") == name { return e }
            boxes.append((e, rect(e)))
        } else if role == "AXStaticText", text(e, "AXValue") == name || text(e, "AXDescription") == name || text(e, "AXTitle") == name { labels.append(rect(e)) }
        queue += attr(e, "AXChildren") as? [AXUIElement] ?? []
    }
    let near = labels.flatMap { l in boxes.filter { $0.1.minX > l.minX }.map { (abs($0.1.midY - l.midY), $0.0) } }.min { $0.0 < $1.0 }
    guard let near, near.0 < 30 else { return nil }
    return near.1
}
final class Heard { var got: [Int64: [Double]] = [:]; var order: [Int64] = []; var fell = 0; var port: CFMachPort? }

switch a.first ?? "" {
case "seq":
    // The first key a program makes takes a fifth of a second, which would be a part of the hold.
    for code in [54, 12, 123] as [CGKeyCode] { _ = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true)?.flags }; _ = stamp()
    // seq +54 w0.05 t12 r12:1.5 -54 : keys down and up, a wait, a tap, a key held with its repeats
    for t in a.dropFirst() {
        let rest = String(t.dropFirst())
        switch t.first {
        case "+": send(Int(rest)!, true); nap(0.012)
        case "-": send(Int(rest)!, false); nap(0.012)
        case "w": nap(Double(rest)!)
        case "t": send(Int(rest)!, true); nap(0.03); send(Int(rest)!, false); nap(0.012)
        case "r":
            let p = rest.split(separator: ":"), code = Int(p[0])!, end = now() + Double(p[1])!
            send(code, true); nap(0.4)
            while now() < end { let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: true); e?.flags = CGEventFlags(rawValue: held); e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1); e?.post(tap: .cghidEventTap); nap(0.08) }
            send(code, false); nap(0.012)
        default: print("? \(t)")
        }
    }
    print("end \(stamp())")
case "taps": print(show(taps(of: perchs())))
case "tapwatch": // tapwatch FILE : a line each time a tap of Perch comes, goes, or is switched on or off. made N counts those that are new
    let file = a[1]; FileManager.default.createFile(atPath: file, contents: nil)
    guard let log = FileHandle(forWritingAtPath: file) else { exit(1) }
    var was: [One] = [], pids = perchs(), beat = 0
    while true {
        autoreleasepool {
            beat += 1; if beat % 200 == 0 || pids.isEmpty { CFRunLoopRunInMode(.defaultMode, 0.001, false); pids = perchs() }
            // Perch's own question whether it may have a tap comes and goes at once and is none.
            let l = taps(of: pids).filter { $0.mask != 0x400 }
            if l.map(\.id) != was.map(\.id) || l.map(\.on) != was.map(\.on) {
                let fresh = l.filter { one in !was.contains { $0.id == one.id } }.count
                log.write("\(stamp()) made \(fresh) of \(l.count) \(show(l))\n".data(using: .utf8)!); was = l
            }
        }
        usleep(4_000)
    }
case "stream": // stream SECONDS GAPMS : a letter again and again, each with a number, and which of them came out at the other end, how often and in which order
    let box = Heard()
    box.port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: { _, type, e, info in
        let box = Unmanaged<Heard>.fromOpaque(info!).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { box.fell += 1; if let p = box.port { CGEvent.tapEnable(tap: p, enable: true) }; return nil }
        let mark = e.getIntegerValueField(.eventSourceUserData)
        if mark >= 7_000_000 { box.got[mark, default: []].append(now()); box.order.append(mark) }
        return Unmanaged.passUnretained(e)
    }, userInfo: Unmanaged.passUnretained(box).toOpaque())
    guard let port = box.port else { print("no tap"); exit(1) }
    let ear = Thread { CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes); CGEvent.tapEnable(tap: port, enable: true); CFRunLoopRun() }
    ear.qualityOfService = .userInteractive; ear.start(); nap(0.3)
    var sent: [Int64: Double] = [:], k = Int64(7_000_000); let end = now() + Double(a[1])!, gap = Double(a[2])! / 1000
    print("from \(stamp())")
    while now() < end {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: 7, keyDown: down); e?.flags = []
            if down { e?.setIntegerValueField(.eventSourceUserData, value: k); sent[k] = now(); k += 1 }
            e?.post(tap: .cghidEventTap); spin(gap / 2)
        }
    }
    print("to \(stamp())"); nap(2.5)
    let lost = sent.keys.filter { box.got[$0] == nil }.sorted(), twice = box.got.filter { $0.value.count > 1 }.keys.sorted()
    let mixed = zip(box.order, box.order.dropFirst()).filter { $0 > $1 }.count, late = sent.compactMap { m, t in box.got[m]?.first.map { ($0 - t) * 1000 } }.sorted()
    print("sent \(sent.count) arrived \(box.got.count) lost \(lost.count) twice \(twice.count) out of order \(mixed) middle \(late.isEmpty ? "-" : String(format: "%.1f", late[late.count / 2])) ms longest \(late.isEmpty ? "-" : String(format: "%.0f", late.last!)) ms, the listening tap fell \(box.fell) times")
    for m in lost.prefix(40) { print("lost \(stamp(sent[m]!))") }
    for m in twice.prefix(40) { print("twice \(stamp(sent[m]!))") }
case "quit": // quit PID : that one copy is asked to quit, as from its menu
    guard let r = NSRunningApplication(processIdentifier: pid_t(a[1])!) else { print("no such program"); exit(1) }
    print("asked \(r.terminate())")
case "pids": print(perchs().sorted().map(String.init).joined(separator: " "))
case "switch": // switch TEXT [press | times N GAP] : the switch beside a text in Settings. Prints 0 or 1, or none
    guard let t = toggle(a[1]) else { print("none"); exit(1) }
    if a.count > 2, a[2] == "press" { let e = AXUIElementPerformAction(t, "AXPress" as CFString).rawValue; print("pressed \(stamp()) answer \(e)"); exit(e == 0 ? 0 : 1) }
    if a.count > 2, a[2] == "times" { for i in 0..<Int(a[3])! { let e = AXUIElementPerformAction(t, "AXPress" as CFString).rawValue; print("pressed \(stamp()) \(i) answer \(e)"); nap(Double(a[4])!) } }
    print(text(t, "AXValue"))
default: print("? \(a)"); exit(2)
}
