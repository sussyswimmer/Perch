import AppKit
import ApplicationServices

// Temporary: puts text, pictures and files on the clipboard, presses an item of an open menu, closes the windows of Perch.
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
switch a.first ?? "" {
case "text": let t0 = Date(); board.clearContents(); let t1 = Date(); board.setString(a[1], forType: .string); if a.count > 2 { print("clear \(Int(t1.timeIntervalSince(t0) * 1000)) ms, write \(Int(Date().timeIntervalSince(t1) * 1000)) ms") }
case "files": board.clearContents(); let kept = board.writeObjects(a.dropFirst().map { URL(fileURLWithPath: $0) as NSURL }); nap(0.5); print("files", kept, board.types?.map(\.rawValue) ?? [])
case "boardfile": // the first file on the pasteboard
    print((board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first?.path ?? "none")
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
case "closeall": // presses the close button of every window Perch has
    for r in NSWorkspace.shared.runningApplications where r.bundleIdentifier == "dev.perch.Perch" {
        let e = AXUIElementCreateApplication(r.processIdentifier); var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, "AXWindows" as CFString, &v)
        for w in v as? [AXUIElement] ?? [] { var b: CFTypeRef?; if AXUIElementCopyAttributeValue(w, "AXCloseButton" as CFString, &b) == .success, let b { print("closing", attr(w, "AXTitle"), AXUIElementPerformAction(b as! AXUIElement, "AXPress" as CFString).rawValue) } }
    }
case "photo": // photo png|tiff W H : a picture a third of which is noise, so it packs like a photo
    let w = Int(n(2)), h = Int(n(3)); let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(CGColor(srgbRed: 0.1, green: 0.4, blue: 0.9, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.draw(noise(w / 2, h / 2), in: CGRect(x: 0, y: 0, width: w / 2, height: h / 2))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!); let type: NSPasteboard.PasteboardType = a[1] == "png" ? .png : .tiff
    guard let data = a[1] == "png" ? rep.representation(using: .png, properties: [:]) : rep.tiffRepresentation else { print("no data"); exit(1) }
    board.declareTypes([type], owner: nil); board.setData(data, forType: type); print(a[1], "bytes", data.count)
case "boardimage": // the picture on the pasteboard, in pixels
    let i = (board.readObjects(forClasses: [NSImage.self]) as? [NSImage])?.first?.representations.first; print(i.map { "\($0.pixelsWide)x\($0.pixelsHigh)" } ?? "none", board.types?.map(\.rawValue) ?? [])
default: print("unknown", a); exit(1)
}
