import AppKit
import CoreAudio
import ApplicationServices
import PDFKit
import SwiftUI
// Temporary: what has the keyboard, what the dictation bubble and the notices say and when, the letters a notice has room for.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func text(_ e: AXUIElement, _ n: String) -> String { attr(e, n) as? String ?? "" }
func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
func rect(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func app(_ bundle: String) -> AXUIElement? {
    guard let r = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { return nil }
    let e = AXUIElementCreateApplication(r.processIdentifier); AXUIElementSetMessagingTimeout(e, 1); return e
}
func flat(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\t", with: " ") }
func now() -> String { String(format: "%.3f", Date().timeIntervalSince1970) }
func roots(_ e: AXUIElement) -> [AXUIElement] {
    var all = attr(e, "AXWindows") as? [AXUIElement] ?? []
    for k in kids(e) where !all.contains(where: { CFEqual($0, k) }) { all.append(k) }
    return all
}
/// Every text under an element, in the order it is read.
func words(_ e: AXUIElement, most: Int = 160) -> [String] {
    var out: [String] = [], queue = [e], n = 0
    while !queue.isEmpty, n < most {
        let e = queue.removeFirst(); n += 1
        for name in ["AXDescription", "AXTitle", "AXValue"] { let s = text(e, name); if !s.isEmpty { out.append(flat(s)) } }
        queue += kids(e)
    }
    return out
}
/// What has the keyboard: as the whole Mac says it, else as the app in front says it, and the two answers.
func focused() -> (AXUIElement?, String) {
    let all = AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(all, 1)
    var one: CFTypeRef?, two: CFTypeRef?
    let first = AXUIElementCopyAttributeValue(all, "AXFocusedUIElement" as CFString, &one).rawValue; var second: Int32 = -1
    if let front = NSWorkspace.shared.frontmostApplication {
        let e = AXUIElementCreateApplication(front.processIdentifier); AXUIElementSetMessagingTimeout(e, 1)
        second = AXUIElementCopyAttributeValue(e, "AXFocusedUIElement" as CFString, &two).rawValue
    }
    return ((one ?? two).map { $0 as! AXUIElement }, "all \(first) app \(second)")
}
func owner(_ e: AXUIElement) -> String { var p: pid_t = 0; AXUIElementGetPid(e, &p); return NSRunningApplication(processIdentifier: p)?.localizedName ?? "pid \(p)" }
struct Row: View {
    let symbol: String, title: String, detail: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 20))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1).fixedSize()
                Text(detail).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize()
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 20)
    }
}
switch a.first ?? "" {
case "focus": // the app in front and what has the keyboard, as macOS names it
    _ = NSApplication.shared
    let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"
    let (found, codes) = focused()
    guard let e = found else { print("front=\(front) owner=none role=none sub= takes=0 (\(codes)) value="); exit(0) }
    var can = DarwinBoolean(false); let ok = AXUIElementIsAttributeSettable(e, "AXSelectedTextRange" as CFString, &can) == .success && can.boolValue
    print("front=\(front) owner=\(owner(e)) role=\(text(e, "AXRole")) sub=\(text(e, "AXSubrole")) takes=\(ok ? 1 : 0) (\(codes)) value=\(flat(text(e, "AXValue")).suffix(300))")
case "watch": // watch FILE : each time the bubble, the notch or the floating windows change, one line with the time
    FileManager.default.createFile(atPath: a[1], contents: nil)
    guard let log = FileHandle(forWritingAtPath: a[1]) else { exit(1) }
    func put(_ s: String) { log.write((now() + " " + s + "\n").data(using: .utf8)!) }
    var pill = "", notch = "", frames = ""
    while true {
        autoreleasepool {
            var p = "none", said: [String] = []
            if let perch = app("dev.perch.Perch") {
                for w in roots(perch) {
                    let name = text(w, "AXTitle") + text(w, "AXDescription")
                    if name == "Dictation" { if let s = words(w).first(where: { $0 != "Dictation" }) { p = s } } else {
                        let f = rect(w)
                        if f.minY < 5, f.height > 100, f.height < 500, text(w, "AXSubrole") != "AXStandardWindow" { said += words(w, most: 60) }
                    }
                }
            }
            if p != pill { pill = p; put("pill " + p) }
            let s = said.joined(separator: " | "); if s != notch { notch = s; put("notch " + s) }
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            let f = list.filter { $0["kCGWindowOwnerName"] as? String == "Perch" && [25, 999].contains($0["kCGWindowLayer"] as? Int ?? 0) }.map { w -> String in
                let b = w["kCGWindowBounds"] as? [String: CGFloat] ?? [:]
                return "\(w["kCGWindowLayer"] ?? 0)#\(w["kCGWindowNumber"] ?? 0):\(Int(b["X"] ?? 0)),\(Int(b["Y"] ?? 0)),\(Int(b["Width"] ?? 0))x\(Int(b["Height"] ?? 0))"
            }.sorted().joined(separator: " ")
            if f != frames { frames = f; put("frames " + (f.isEmpty ? "none" : f)) }
        }
        usleep(60_000)
    }
case "fields": // fields BUNDLE : the fields and texts one can write in, with their place
    guard let top = app(a[1]) else { print("(not running)"); exit(1) }
    var queue = roots(top), n = 0
    while !queue.isEmpty, n < 5000 {
        let e = queue.removeFirst(); n += 1; let role = text(e, "AXRole")
        if ["AXTextField", "AXTextArea", "AXSecureTextField", "AXComboBox"].contains(role) { let f = rect(e); print("\(role) sub=\(text(e, "AXSubrole")) at \(Int(f.midX)) \(Int(f.midY)) size \(Int(f.width))x\(Int(f.height)) name=\(text(e, "AXTitle"))/\(text(e, "AXDescription"))/\(text(e, "AXPlaceholderValue")) value=\(flat(text(e, "AXValue")).prefix(60))") }
        if role == "AXMenuBar" { continue }
        queue += kids(e)
    }
case "room": // room FILE : SYMBOL|TITLE|DETAIL a line. How wide the row of a notice wants to be; it has 320
    _ = NSApplication.shared
    var over = 0, n = 0
    for line in ((try? String(contentsOfFile: a[1], encoding: .utf8)) ?? "").split(separator: "\n") {
        let p = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init); guard p.count >= 3 else { continue }
        let wide = MainActor.assumeIsolated { NSHostingView(rootView: Row(symbol: p[0], title: p[1], detail: p[2])).fittingSize.width }
        n += 1; if wide > 320 { over += 1 }
        print(String(format: "  %@ %5.1f of 320  ", wide > 320 ? "CUT " : "fits", Double(wide)) + p[1] + " / " + p[2])
    }
    print("rows \(n), wider than the notice \(over)")
case "pdf": // pdf FILE : three pages with words, a field to fill in on the first
    let url = URL(fileURLWithPath: a[1]); var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let c = CGContext(url as CFURL, mediaBox: &box, nil) else { exit(1) }
    for n in 1...3 {
        c.beginPDFPage(nil); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        ("Page \(n) of a letter about the garden" as NSString).draw(at: NSPoint(x: 60, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 24)]); c.endPDFPage()
    }
    c.closePDF()
    guard let d = PDFDocument(url: url), let page = d.page(at: 0) else { exit(1) }
    let f = PDFAnnotation(bounds: CGRect(x: 60, y: 560, width: 480, height: 40), forType: .widget, withProperties: nil)
    f.widgetFieldType = .text; f.fieldName = "formone"; f.backgroundColor = NSColor(calibratedRed: 0.85, green: 0.9, blue: 1, alpha: 1); f.font = .systemFont(ofSize: 18); page.addAnnotation(f)
    print("pdf written:", d.write(to: url))
case "grab": // grab FILE : the main display from the window server itself, without the capture service
    typealias Make = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let lib = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW), let s = dlsym(lib, "CGWindowListCreateImage") else { print("no such call"); exit(1) }
    guard let im = unsafeBitCast(s, to: Make.self)(CGDisplayBounds(CGMainDisplayID()), 1, 0, 0)?.takeRetainedValue() else { print("no picture"); exit(1) }
    try? NSBitmapImageRep(cgImage: im).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[1])); print("grabbed \(im.width)x\(im.height)")
case "sounds": // each process with sound: does it play, where is it, whom does it work for; and where Safari is
    typealias Ask = @convention(c) (pid_t) -> pid_t
    let ask = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: Ask.self) }
    func place(_ p: pid_t) -> String { var b = [CChar](repeating: 0, count: 4096); return proc_pidpath(p, &b, 4096) > 0 ? String(cString: b) : "?" }
    func value(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> Int32 {
        var at = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), v = Int32(-1), n = UInt32(4)
        AudioObjectGetPropertyData(o, &at, 0, nil, &n, &v); return v
    }
    var at = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), size = UInt32(0)
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size)
    var objects = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &objects)
    for o in objects {
        let p = value(o, kAudioProcessPropertyPID), boss = ask?(p) ?? -1
        print("  sound \(o) pid \(p) plays \(value(o, kAudioProcessPropertyIsRunningOutput)) \(place(p)) FOR \(boss) \(place(boss))")
    }
    for r in NSWorkspace.shared.runningApplications where r.bundleIdentifier == "com.apple.Safari" { print("  Safari pid \(r.processIdentifier) kind \(r.activationPolicy.rawValue) at \(r.bundleURL?.path ?? "?"), runs from \(place(r.processIdentifier))") }
case "hold": // hold FILE : right Command goes down and stays down until the file is gone
    let keys = CGEventSource(stateID: .hidSystemState), until = Date().addingTimeInterval(45)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: keys, virtualKey: 54, keyDown: down)!; e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: down ? 0x100010 : 0); e.post(tap: .cghidEventTap)
        while down, FileManager.default.fileExists(atPath: a[1]), Date() < until { usleep(15_000) }
    }
    usleep(300_000); print(String(CGEventSource.flagsState(.combinedSessionState).rawValue, radix: 16)) // the keys that macOS says are down now
default: print("?"); exit(2)
}
