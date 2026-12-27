import AppKit
import ApplicationServices
import EventKit
import ImageIO
import UniformTypeIdentifiers

// Temporary: small tools for the notch zone. Pasteboard writes, test pictures, events, drags with a stop.
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func nap(_ s: Double) { usleep(useconds_t(s * 1_000_000)) }
func n(_ i: Int) -> CGFloat { CGFloat(Double(a[i]) ?? 0) }
let board = NSPasteboard.general
let source = CGEventSource(stateID: .hidSystemState)
func post(_ t: CGEventType, _ p: CGPoint) {
    let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)
    if t != .mouseMoved { e?.setIntegerValueField(.mouseEventClickState, value: 1) }
    e?.post(tap: .cghidEventTap)
}
func slide(_ t: CGEventType, _ from: CGPoint, _ to: CGPoint, _ secs: Double) {
    let steps = max(Int(secs / 0.02), 4)
    for i in 1...steps { let k = CGFloat(i) / CGFloat(steps); post(t, CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)); nap(0.02) }
}
func here() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
func attr(_ e: AXUIElement, _ k: String) -> String { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v as? String ?? "" }
func box(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero; var v: CFTypeRef?
    if AXUIElementCopyAttributeValue(e, "AXPosition" as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if AXUIElementCopyAttributeValue(e, "AXSize" as CFString, &v) == .success { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func noise(_ w: Int, _ h: Int, alpha: Bool = false) -> CGImage {
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    var x: UInt32 = 2463534242
    for i in 0..<(w * h) { x ^= x << 13; x ^= x >> 17; x ^= x << 5; bytes[i * 4] = UInt8(x & 255); bytes[i * 4 + 1] = UInt8((x >> 8) & 255); bytes[i * 4 + 2] = UInt8((x >> 16) & 255); bytes[i * 4 + 3] = 255 }
    let c = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    return c.makeImage()!
}
/// Red at the top left, green at the top right, blue at the bottom left, white at the bottom right; or a figure on a clear ground.
func corners(_ w: Int, _ h: Int, clear: Bool, person: Bool) -> CGImage {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let W = CGFloat(w), H = CGFloat(h)
    func fill(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ rect: CGRect) { c.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1)); c.fill(rect) }
    if clear { c.clear(CGRect(x: 0, y: 0, width: W, height: H)); fill(1, 0, 0, CGRect(x: W / 4, y: H / 4, width: W / 2, height: H / 2)); return c.makeImage()! }
    if person {
        fill(0.55, 0.75, 0.95, CGRect(x: 0, y: 0, width: W, height: H)); fill(0.35, 0.6, 0.3, CGRect(x: 0, y: 0, width: W, height: H * 0.25))
        c.setFillColor(CGColor(srgbRed: 0.8, green: 0.2, blue: 0.15, alpha: 1)); c.fillEllipse(in: CGRect(x: W * 0.36, y: H * 0.12, width: W * 0.28, height: H * 0.5))
        c.setFillColor(CGColor(srgbRed: 0.95, green: 0.78, blue: 0.62, alpha: 1)); c.fillEllipse(in: CGRect(x: W * 0.41, y: H * 0.56, width: W * 0.18, height: H * 0.24))
        return c.makeImage()!
    }
    fill(1, 0, 0, CGRect(x: 0, y: H / 2, width: W / 2, height: H / 2)); fill(0, 1, 0, CGRect(x: W / 2, y: H / 2, width: W / 2, height: H / 2))
    fill(0, 0, 1, CGRect(x: 0, y: 0, width: W / 2, height: H / 2)); fill(1, 1, 1, CGRect(x: W / 2, y: 0, width: W / 2, height: H / 2))
    return c.makeImage()!
}
func write(_ image: CGImage, _ path: String, _ props: [CFString: Any]) {
    let url = URL(fileURLWithPath: path)
    let type = UTType(filenameExtension: url.pathExtension) ?? .png
    guard let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { print("no destination", path); return }
    CGImageDestinationAddImage(d, image, props as CFDictionary); print(CGImageDestinationFinalize(d) ? "wrote" : "FAILED", (path as NSString).lastPathComponent)
}
func name(_ c: (UInt8, UInt8, UInt8, UInt8)) -> String {
    if c.3 < 40 { return "clear" }
    let (r, g, b) = (Int(c.0), Int(c.1), Int(c.2))
    if r > 180, g > 180, b > 180 { return "white" }; if r < 60, g < 60, b < 60 { return "black" }
    if r > 150, g < 110, b < 110 { return "red" }; if g > 150, r < 140, b < 140 { return "green" }; if b > 150, r < 110, g < 110 { return "blue" }
    return "\(r),\(g),\(b)"
}

switch a.first ?? "" {
case "text": let t0 = Date(); board.clearContents(); let t1 = Date(); board.setString(a[1], forType: .string); if a.count > 2 { print("clear \(Int(t1.timeIntervalSince(t0) * 1000)) ms, write \(Int(Date().timeIntervalSince(t1) * 1000)) ms") }
case "textfile": board.clearContents(); board.setString((try? String(contentsOfFile: a[1], encoding: .utf8)) ?? "", forType: .string)
case "marked": // marked TEXT type…
    let item = NSPasteboardItem(); item.setString(a[1], forType: .string)
    for t in a.dropFirst(2) { item.setString("", forType: NSPasteboard.PasteboardType(t)) }
    board.clearContents(); board.writeObjects([item])
case "files": board.clearContents(); board.writeObjects(a.dropFirst().map { URL(fileURLWithPath: $0) as NSURL })
case "picture": // picture png|tiff|both W H ; the data is ready before the pasteboard is cleared
    let rep = NSBitmapImageRep(cgImage: noise(Int(n(2)), Int(n(3))))
    let png = a[1] != "tiff" ? rep.representation(using: .png, properties: [:]) : nil, tiff = a[1] != "png" ? rep.tiffRepresentation : nil
    let types = (png != nil ? [NSPasteboard.PasteboardType.png] : []) + (tiff != nil ? [.tiff] : [])
    board.declareTypes(types, owner: nil); if let png { print("png bytes", png.count); board.setData(png, forType: .png) }; if let tiff { print("tiff bytes", tiff.count); board.setData(tiff, forType: .tiff) }
case "count": print(board.changeCount)
case "length": print((board.string(forType: .string) ?? "").count)
case "series": // series N delay prefix
    for i in 0..<Int(n(1)) { board.clearContents(); board.setString(a[3] + String(i), forType: .string); nap(Double(a[2])!) }
case "shapes": // one made-up string after another, by number only; the parts are joined here
    let an = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"), hx = Array("0123456789abcdef"), up = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
    func r(_ c: Int, _ s: [Character]) -> String { String((0..<c).map { s[($0 * 7 + 3) % s.count] }) }
    let u = "_", d = "-"
    let list: [String] = [
        "ghp" + u + r(36, an), "github" + u + "pat" + u + r(22, an) + u + r(59, an), "AK" + "IA" + r(16, up), "s" + "k-" + r(48, an), "s" + "k-proj-" + r(60, an) + "_" + r(20, an),
        "s" + "k-ant-api03-" + r(86, an) + d + r(6, an) + "AA", "xo" + "xb-" + r(12, hx) + d + r(12, hx) + d + r(24, an), "ey" + "JhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0." + r(43, an),
        "-----BEGIN RSA PRIV" + "ATE KEY-----\nMIIE\n-----END RSA PRIV" + "ATE KEY-----", "-----BEGIN OPENSSH PRIV" + "ATE KEY-----\nb3Bl\n-----END OPENSSH PRIV" + "ATE KEY-----",
        "-----BEGIN PGP PRIV" + "ATE KEY BLOCK-----\n\nlQOY\n-----END PGP PRIV" + "ATE KEY BLOCK-----", "s" + "k" + u + "live" + u + r(24, an), "s" + "k" + u + "test" + u + r(24, an), "r" + "k" + u + "live" + u + r(24, an), "wh" + "sec" + u + r(32, an),
        "AS" + "IA" + r(16, up), r(20, an) + "/" + r(12, an) + "+" + r(6, an), "xa" + "pp-1-A" + r(10, up) + d + r(13, hx) + d + r(64, hx), "gl" + "pat-" + r(20, an), "np" + "m" + u + r(36, an), "hf" + u + r(34, an), "S" + "G." + r(22, an) + "." + r(43, an),
        "OPENAI" + u + "API" + u + "KEY=s" + "k-proj-" + r(80, an), "\"ghp" + u + r(36, an) + "\"", "Bearer ey" + "JhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0." + r(43, an), "AI" + "za" + r(35, an), "ya" + "29." + r(120, an), "shp" + "at" + u + r(32, hx),
    ]
    for (i, s) in list.enumerated() { board.clearContents(); board.setString(s, forType: .string); nap(0.85); print("shape", i, s.count, s.hashValue == 0 ? "" : "") }
    if a.count > 1 { try? list.joined(separator: "\u{1}").write(toFile: a[1], atomically: true, encoding: .utf8) }
case "image": // image PATH W H orientation gps|- clear|person|-
    var props: [CFString: Any] = [:]
    if a[4] != "1" { props[kCGImagePropertyOrientation] = Int(a[4])! }
    if a[5] == "gps" {
        props[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 59.33, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 18.06, kCGImagePropertyGPSLongitudeRef: "E"] as [CFString: Any]
        props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFMake: "TestCam", kCGImagePropertyTIFFModel: "Model 7"] as [CFString: Any]
        props[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: "2026:01:02 03:04:05", kCGImagePropertyExifLensModel: "Lens 9"] as [CFString: Any]
    }
    write(corners(Int(n(2)), Int(n(3)), clear: a.contains("clear"), person: a.contains("person")), a[1], props)
case "info": // what a picture file really is, and how it looks once turned
    for p in a.dropFirst() {
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil), CGImageSourceGetCount(s) > 0 else { print("NOT A PICTURE", p); continue }
        let q = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] ?? [:]
        let t = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 200] as CFDictionary)
        var looks = "?"
        if let t {
            var px = [UInt8](repeating: 0, count: t.width * t.height * 4)
            let c = CGContext(data: &px, width: t.width, height: t.height, bitsPerComponent: 8, bytesPerRow: t.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(t, in: CGRect(x: 0, y: 0, width: t.width, height: t.height))
            func at(_ x: Int, _ y: Int) -> String { let i = (y * t.width + x) * 4; return name((px[i], px[i + 1], px[i + 2], px[i + 3])) }
            looks = "\(t.width)x\(t.height) TL \(at(5, 5)) TR \(at(t.width - 6, 5)) BL \(at(5, t.height - 6)) BR \(at(t.width - 6, t.height - 6)) middle \(at(t.width / 2, t.height / 2))"
        }
        let exif = q[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:], tiff = q[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        print((p as NSString).lastPathComponent.prefix(60), "|", CGImageSourceGetType(s) as String? ?? "?", "| pixels \(q[kCGImagePropertyPixelWidth] ?? 0)x\(q[kCGImagePropertyPixelHeight] ?? 0) orientation \(q[kCGImagePropertyOrientation] ?? "none") gps \(q[kCGImagePropertyGPSDictionary] != nil) make \(tiff[kCGImagePropertyTIFFMake] ?? "none") taken \(exif[kCGImagePropertyExifDateTimeOriginal] ?? "none") lens \(exif[kCGImagePropertyExifLensModel] ?? "none") | shown", looks)
    }
case "via": // via x1 y1 x2 y2 wait x3 y3 : a drag that stops on the way
    let p1 = CGPoint(x: n(1), y: n(2)), p2 = CGPoint(x: n(3), y: n(4)), p3 = CGPoint(x: n(6), y: n(7))
    slide(.mouseMoved, here(), p1, 0.3); nap(0.2); post(.leftMouseDown, p1); nap(0.35)
    slide(.leftMouseDragged, p1, CGPoint(x: p1.x + 14, y: p1.y + 6), 0.2); slide(.leftMouseDragged, CGPoint(x: p1.x + 14, y: p1.y + 6), p2, 0.8); nap(Double(a[5])!)
    slide(.leftMouseDragged, p2, p3, 0.6); nap(0.6); post(.leftMouseUp, p3); nap(0.3)
case "menu", "menuat": // menu TEXT [hover] : finds an item of an open menu near the pointer and clicks it
    let sys = AXUIElementCreateSystemWide(), m = here(); var found: (AXUIElement, String)?; var seen: [String] = []
    outer: for dx in [12, 40, -40, 140, 260, -140, 380, 500] as [CGFloat] { for i in 0..<110 { let y = m.y + CGFloat(i) * 8 - (i > 70 ? 1100 : 0)
        let x = m.x + dx; if x < 1 || y < 1 { continue }
        var e: AXUIElement?; AXUIElementCopyElementAtPosition(sys, Float(x), Float(y), &e)
        guard let e, attr(e, "AXRole") == "AXMenuItem" else { continue }
        let t = attr(e, "AXTitle"); if !seen.contains(t) { seen.append(t) }
        if t.lowercased().hasPrefix(a[1].lowercased()) { found = (e, t); break outer } } }
    guard let found else { print("no menu item \(a[1]); saw", seen); exit(1) }
    let f = box(found.0), p = CGPoint(x: f.midX, y: f.midY); slide(.mouseMoved, m, CGPoint(x: m.x, y: p.y), 0.15); slide(.mouseMoved, CGPoint(x: m.x, y: p.y), p, 0.15); nap(0.25)
    if a.count < 3 { post(.leftMouseDown, p); nap(0.05); post(.leftMouseUp, p) }; print("menu", found.1, Int(p.x), Int(p.y), "| saw", seen)
case "submenu": // submenu TEXT : an item of a submenu beside the pointer
    let sys = AXUIElementCreateSystemWide(), m = here(); var found: (AXUIElement, String)?; var seen: [String] = []
    outer2: for dx in [120, 160, 200, 260, 320, -120, -160, -220] as [CGFloat] { for i in 0..<90 { let y = m.y - 60 + CGFloat(i) * 8, x = m.x + dx; if x < 1 || y < 1 { continue }
        var e: AXUIElement?; AXUIElementCopyElementAtPosition(sys, Float(x), Float(y), &e)
        guard let e, attr(e, "AXRole") == "AXMenuItem" else { continue }
        let t = attr(e, "AXTitle"); if !seen.contains(t) { seen.append(t) }
        if t.lowercased().hasPrefix(a[1].lowercased()) { found = (e, t); break outer2 } } }
    guard let found else { print("no submenu item \(a[1]); saw", seen); exit(1) }
    let f = box(found.0), p = CGPoint(x: f.midX, y: f.midY); slide(.mouseMoved, m, CGPoint(x: p.x, y: m.y), 0.2); slide(.mouseMoved, CGPoint(x: p.x, y: m.y), p, 0.2); nap(0.2)
    post(.leftMouseDown, p); nap(0.05); post(.leftMouseUp, p); print("submenu", found.1, "| saw", seen)
case "brush": // brush x1 x2 y seconds : passes over the pill at an even pace and says how long it was on it
    let from = n(1), to = n(2), y = n(3), secs = Double(a[4])!, begin = Date(); var into: Date?, out: Date?
    while true {
        let k = min(Date().timeIntervalSince(begin) / secs, 1), x = from + (to - from) * CGFloat(k)
        post(.mouseMoved, CGPoint(x: x, y: y)); let on = x >= 868 && x <= 1052
        if on, into == nil { into = Date() }; if !on, into != nil, out == nil { out = Date() }
        if k >= 1 { break }; nap(0.004)
    }
    print("on the pill for", Int((out ?? Date()).timeIntervalSince(into ?? Date()) * 1000), "ms")
case "events": // events add | list ; asks EventKit
    let store = EKEventStore(); let sem = DispatchSemaphore(value: 0); var ok = false
    store.requestFullAccessToEvents { g, e in ok = g; if let e { print("events:", e.localizedDescription) }; sem.signal() }
    _ = sem.wait(timeout: .now() + 20); print("calendar access", ok)
    guard ok else { exit(1) }
    var cal = store.defaultCalendarForNewEvents
    if cal == nil { let c = EKCalendar(for: .event, eventStore: store); c.title = "Test"; c.source = store.sources.first { $0.sourceType == .local } ?? store.sources.first; do { try store.saveCalendar(c, commit: true); cal = c } catch { print("no calendar:", error.localizedDescription) } }
    guard let cal else { exit(1) }
    let today = Calendar.current.startOfDay(for: Date()), f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"; f.locale = Locale(identifier: "en_US_POSIX")
    func add(_ t: String, _ s: Date, _ e: Date, _ all: Bool = false, _ place: String? = nil) { let v = EKEvent(eventStore: store); v.title = t; v.startDate = s; v.endDate = e; v.isAllDay = all; v.location = place; v.calendar = cal; do { try store.save(v, span: .thisEvent) } catch { print("save", t, error.localizedDescription) } }
    func at(_ d: Int, _ h: Double) -> Date { Calendar.current.date(byAdding: .day, value: d, to: today)!.addingTimeInterval(h * 3600) }
    add("Standup", at(0, 9), at(0, 9.5), false, "Room 4"); add("Review with a rather long name that will not fit", at(0, 10), at(0, 11.5)); add("Overlap A", at(0, 10.25), at(0, 11)); add("Overlap B", at(0, 10.5), at(0, 12)); add("Overlap C", at(0, 10.6), at(0, 10.7))
    add("Holiday", at(0, 0), at(0, 23), true); add("Across midnight", at(0, 22), at(1, 3)); add("Tomorrow 14:00", at(1, 14), at(1, 15)); add("Yesterday 8:00", at(-1, 8), at(-1, 9)); for i in 0..<6 { add("All day \(i)", at(2, 0), at(2, 23), true) }
    for i in 1..<a.count - 0 where i > 1 { let p = a[i].components(separatedBy: "|"); if p.count == 3, let s = f.date(from: p[1]), let e = f.date(from: p[2]) { add(p[0], s, e) } else { print("bad", a[i]) } }
    print("events today", store.events(matching: store.predicateForEvents(withStart: today, end: at(1, 0), calendars: nil)).map { "\($0.title ?? "") \($0.startDate!)" })
case "closeall": // presses the close button of every window Perch has
    for r in NSWorkspace.shared.runningApplications where r.bundleIdentifier == "dev.perch.Perch" {
        let e = AXUIElementCreateApplication(r.processIdentifier); var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, "AXWindows" as CFString, &v)
        for w in v as? [AXUIElement] ?? [] { var b: CFTypeRef?; if AXUIElementCopyAttributeValue(w, "AXCloseButton" as CFString, &b) == .success, let b { print("closing", attr(w, "AXTitle"), AXUIElementPerformAction(b as! AXUIElement, "AXPress" as CFString).rawValue) } }
    }
case "texts": // texts SECONDS : what the notch panel says, each time it changes, with the time
    let end = Date().addingTimeInterval(Double(a[1])!); var last = "", t = DateFormatter(); t.dateFormat = "HH:mm:ss.S"
    while Date() < end {
        var now: [String] = []
        for r in NSWorkspace.shared.runningApplications where r.bundleIdentifier == "dev.perch.Perch" {
            let e = AXUIElementCreateApplication(r.processIdentifier); var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, "AXWindows" as CFString, &v)
            for w in v as? [AXUIElement] ?? [] where box(w).minY == 0 && box(w).height > 300 && box(w).height < 500 {
                var queue = [w]; var seen = 0
                while !queue.isEmpty, seen < 200 {
                    let q = queue.removeFirst(); seen += 1; var k: CFTypeRef?; AXUIElementCopyAttributeValue(q, "AXChildren" as CFString, &k); queue += k as? [AXUIElement] ?? []
                    for n in ["AXTitle", "AXDescription", "AXValue"] { let x = attr(q, n); if !x.isEmpty, !now.contains(x) { now.append(x) } }
                }
            }
        }
        let line = now.filter { $0 != "Perch panel" }.joined(separator: " | "); if line != last { print(t.string(from: Date()), line.isEmpty ? "(nothing)" : String(line.prefix(300))); last = line }
        nap(0.15)
    }
case "hidden": // more made-up strings, by number; the parts are joined here
    let an = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"), hx = Array("0123456789abcdef")
    func r(_ c: Int, _ s: [Character]) -> String { String((0..<c).map { s[($0 * 7 + 3) % s.count] }) }
    let gh = "gh" + "p_" + r(36, an), sk = "s" + "k-" + "proj-" + r(60, an)
    let list: [String] = [
        "# settings of a made-up project\nNAME=bird\nOPENAI_API_KEY=" + sk + "\nGITHUB_TOKEN=" + gh + "\nPORT=8080\n",
        "The build needs this one, " + gh + ", and it goes into the settings page before Friday.",
        "https://example.com/go?next=https%3A%2F%2Fexample.com%2F%3Ftoken%3D" + gh, "aws_" + "secret_access_key = " + r(40, an),
        "{\"name\": \"bird\", \"key\": \"" + sk + "\"}", String(repeating: "a long page of words. ", count: 4000) + gh + String(repeating: " and more words.", count: 400),
    ]
    for (i, s) in list.enumerated() { board.clearContents(); board.setString(s, forType: .string); nap(1.0); print("hidden", i, s.count) }
    try? ([gh, sk] + list).joined(separator: "\u{1}").write(toFile: a[1], atomically: true, encoding: .utf8)
case "photo": // photo png|tiff W H : a picture a third of which is noise, so it packs like a photo
    let w = Int(n(2)), h = Int(n(3)); let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(CGColor(srgbRed: 0.1, green: 0.4, blue: 0.9, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.draw(noise(w / 2, h / 2), in: CGRect(x: 0, y: 0, width: w / 2, height: h / 2))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!); let type: NSPasteboard.PasteboardType = a[1] == "png" ? .png : .tiff
    guard let data = a[1] == "png" ? rep.representation(using: .png, properties: [:]) : rep.tiffRepresentation else { print("no data"); exit(1) }
    board.declareTypes([type], owner: nil); board.setData(data, forType: type); print(a[1], "bytes", data.count)
case "custom": // custom LABEL ACTION : performs an action of its own (as VoiceOver lists it) on the first element whose label holds LABEL
    for r in NSWorkspace.shared.runningApplications where r.bundleIdentifier == "dev.perch.Perch" {
        var queue = [AXUIElementCreateApplication(r.processIdentifier)], seen = 0
        while !queue.isEmpty, seen < 6000 {
            let q = queue.removeFirst(); seen += 1; var k: CFTypeRef?; AXUIElementCopyAttributeValue(q, "AXChildren" as CFString, &k); queue += k as? [AXUIElement] ?? []
            guard attr(q, "AXDescription").contains(a[1]) else { continue }
            var names: CFArray?; AXUIElementCopyActionNames(q, &names); let list = names as? [String] ?? []
            guard let name = list.first(where: { $0.contains(a[2]) }) else { print("no such action on", attr(q, "AXDescription"), list); exit(1) }
            print(attr(q, "AXDescription"), a[2], AXUIElementPerformAction(q, name as CFString).rawValue); exit(0)
        }
    }
    print("no element", a[1]); exit(1)
case "same": // same A.png B.png : how many pixels differ, and in which rows
    func bits(_ p: String) -> (Int, Int, [UInt8])? {
        guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return nil }
        var px = [UInt8](repeating: 0, count: i.width * i.height * 4)
        let c = CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); return (i.width, i.height, px)
    }
    guard let x = bits(a[1]), let y = bits(a[2]), x.0 == y.0, x.1 == y.1 else { print("cannot compare"); exit(1) }
    var count = 0, rows = Set<Int>()
    func off(_ i: Int) -> Int { let p = Int(x.2[i]), q = Int(y.2[i]); return p > q ? p - q : q - p }
    for i in stride(from: 0, to: x.2.count, by: 4) { let d = off(i) + off(i + 1) + off(i + 2); if d > 6 { count += 1; rows.insert(i / 4 / x.0) } }
    print(count, "pixels differ", rows.isEmpty ? "" : "in rows \(rows.min()!) to \(rows.max()!)"); exit(count == 0 ? 0 : 1)
case "ink": // ink FILE : where red letters stand in a picture: left, right, top, bottom
    guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("none"); exit(1) }
    var px = [UInt8](repeating: 0, count: i.width * i.height * 4), xs: [Int] = [], ys: [Int] = []
    let c = CGContext(data: &px, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
    for y in 0..<i.height { for x in 0..<i.width where Int(px[(y * i.width + x) * 4]) - Int(px[(y * i.width + x) * 4 + 1]) > 60 { xs.append(x); ys.append(y) } }
    print(xs.isEmpty ? "none" : "\(xs.min()!) \(xs.max()!) \(ys.min()!) \(ys.max()!)")
case "boardimage": // the picture on the pasteboard, in pixels
    let i = (board.readObjects(forClasses: [NSImage.self]) as? [NSImage])?.first?.representations.first; print(i.map { "\($0.pixelsWide)x\($0.pixelsHigh)" } ?? "none", board.types?.map(\.rawValue) ?? [])
default: print("unknown", a); exit(1)
}
