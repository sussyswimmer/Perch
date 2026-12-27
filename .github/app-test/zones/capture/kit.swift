import AppKit
import CoreImage

// Temporary: a test card for the screenshot tool and small helpers for the zone script.
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
func arg(_ i: Int) -> String { args.indices.contains(i) ? args[i] : "" }
func die(_ s: String) -> Never { print("kit: " + s); exit(1) }

struct Pic { let w: Int, h: Int, px: [UInt8], dpi: Double, space: String }

/// The bytes of a picture as they are in the file, no colour conversion: R G B A.
func raw(_ image: CGImage) -> [UInt8] {
    let space = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
    var out = [UInt8](repeating: 0, count: image.width * image.height * 4)
    out.withUnsafeMutableBytes { p in
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let c = CGContext(data: p.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space.model == .rgb ? space : CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
            ?? CGContext(data: p.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
        c?.interpolationQuality = .none
        c?.setBlendMode(.copy)
        c?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return out
}
func load(_ path: String) -> Pic {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil) else { die("cannot read \(path)") }
    let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
    return Pic(w: im.width, h: im.height, px: raw(im), dpi: (p?[kCGImagePropertyDPIWidth] as? Double) ?? 72, space: (im.colorSpace?.name as String?) ?? "unnamed")
}
func write(_ image: CGImage, _ path: String, scale: CGFloat = 1) {
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
/// The colour of the test card at a pixel: it says where the pixel is.
func code(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) { (UInt8(x & 255), UInt8(y & 255), UInt8(((x >> 8) & 15) << 4 | ((y >> 8) & 15))) }
func place(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> (Int, Int) { (Int(r) | Int(b >> 4) << 8, Int(g) | Int(b & 15) << 8) }
func card(_ w: Int, _ h: Int, space: CGColorSpace) -> CGImage {
    var bytes = [UInt8](repeating: 255, count: w * h * 4)
    for y in 0..<h { for x in 0..<w { let c = code(x, y), i = (y * w + x) * 4; bytes[i] = c.0; bytes[i + 1] = c.1; bytes[i + 2] = c.2 } }
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}
func say(_ s: String) {
    print(s)
    if let log = logFile { log.seekToEndOfFile(); log.write((s + "\n").data(using: .utf8)!) }
}
var logFile: FileHandle?

final class CardView: NSView {
    var image: CGImage?
    var name = "card"
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.contents = image; layer?.contentsGravity = .resize; layer?.magnificationFilter = .nearest; layer?.minificationFilter = .nearest }
    private func at() -> String { let m = NSEvent.mouseLocation; return "\(Int(m.x)) \(Int((NSScreen.screens[0].frame.height - m.y).rounded(.down)))" }
    override func mouseDown(with event: NSEvent) { say("\(name) down \(at())") }
    override func mouseUp(with event: NSEvent) { say("\(name) up \(at())") }
    override func rightMouseDown(with event: NSEvent) { say("\(name) rightdown \(at())") }
    override func scrollWheel(with event: NSEvent) { say("\(name) scroll") }
    override func keyDown(with event: NSEvent) { say("\(name) key \(event.keyCode) \(event.characters ?? "")") }
}
final class CardWindow: NSWindow { override var canBecomeKey: Bool { true } }

/// Lines of text with a coded column at the left: the colour of its rows says which row it is.
final class LongView: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        NSColor.white.setFill(); dirty.fill()
        let c = NSGraphicsContext.current!.cgContext
        let own = window?.colorSpace?.cgColorSpace ?? CGColorSpaceCreateDeviceRGB()
        for y in Int(dirty.minY)..<Int(dirty.maxY.rounded(.up)) {
            c.setFillColor(CGColor(colorSpace: own, components: [CGFloat(y & 255) / 255, CGFloat((y >> 8) * 12) / 255, CGFloat((y * 73) & 255) / 255, 1])!)
            c.fill(CGRect(x: 0, y: y, width: 60, height: 1))
        }
        for n in Int(dirty.minY / 40)...Int(dirty.maxY / 40) {
            let s = "Row \(n) " + String(repeating: "word\(n * 7919 % 1000) ", count: 5 + n % 6)
            (s as NSString).draw(at: NSPoint(x: 80, y: CGFloat(n) * 40 + 8), withAttributes: [.font: NSFont.systemFont(ofSize: 17), .foregroundColor: NSColor.black])
        }
    }
}

switch arg(0) {
case "card":
    // card LOG [titled] [long]: the card on every display, clicks and keys written to LOG
    let app = NSApplication.shared
    app.setActivationPolicy(args.contains("regular") ? .regular : .accessory)
    FileManager.default.createFile(atPath: arg(1), contents: nil); logFile = FileHandle(forWritingAtPath: arg(1))
    var keep: [NSWindow] = []
    if !args.contains("nocard") {
        for (n, s) in NSScreen.screens.enumerated() {
            let w = CardWindow(contentRect: s.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.colorSpace = s.colorSpace; w.title = "Card \(n)"
            w.collectionBehavior = [.canJoinAllSpaces]
            let v = CardView(frame: NSRect(origin: .zero, size: s.frame.size)); v.wantsLayer = true; v.name = "card\(n)"
            v.image = card(Int(s.frame.width * s.backingScaleFactor), Int(s.frame.height * s.backingScaleFactor), space: s.colorSpace?.cgColorSpace ?? CGColorSpaceCreateDeviceRGB())
            w.contentView = v; w.setFrame(s.frame, display: true); w.orderFrontRegardless(); keep.append(w)
            say("card \(n) \(s.frame) scale \(s.backingScaleFactor) space \(s.colorSpace?.localizedName ?? "?")")
        }
    }
    let top = NSScreen.screens[0].frame.height
    if args.contains("titled") {
        let w = NSWindow(contentRect: NSRect(x: 1200, y: top - 560, width: 500, height: 300), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = "Titled"; w.isReleasedWhenClosed = false; w.colorSpace = NSScreen.screens[0].colorSpace
        let v = CardView(frame: NSRect(x: 0, y: 0, width: 500, height: 300)); v.wantsLayer = true; v.name = "titled"
        let k = Int(NSScreen.screens[0].backingScaleFactor)
        v.image = card(500 * k, 300 * k, space: NSScreen.screens[0].colorSpace?.cgColorSpace ?? CGColorSpaceCreateDeviceRGB())
        w.contentView = v; w.orderFrontRegardless(); keep.append(w); say("titled window \(w.windowNumber) \(w.frame)")
    }
    if args.contains("long") {
        let w = NSWindow(contentRect: NSRect(x: 100, y: top - 160 - 600, width: 700, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        w.title = "Long"; w.isReleasedWhenClosed = false; w.colorSpace = NSScreen.screens[0].colorSpace
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 700, height: 600)); scroll.hasVerticalScroller = false; scroll.verticalScrollElasticity = .none
        let doc = LongView(frame: NSRect(x: 0, y: 0, width: 700, height: 5000)); scroll.documentView = doc; w.contentView = scroll
        doc.scroll(.zero); w.orderFrontRegardless(); keep.append(w); say("long window \(w.frame)")
    }
    if args.contains("regular") { app.activate(ignoringOtherApps: true); keep.last?.makeKeyAndOrderFront(nil) }
    app.run()
case "info": let p = load(arg(1)); print("\(p.w)x\(p.h) dpi \(Int(p.dpi.rounded())) \(p.space)")
case "where":
    // where FILE: which part of the card a picture shows, and whether every pixel is right
    let p = load(arg(1)); guard p.w > 0 else { die("empty") }
    // The place is told by most pixels, so a corner under a bar does not matter.
    var votes: [String: Int] = [:]
    for n in 0..<200 {
        let x = (n * 7919) % p.w, y = (n * 104729) % p.h, i = (y * p.w + x) * 4, at = place(p.px[i], p.px[i + 1], p.px[i + 2])
        votes["\(at.0 - x) \(at.1 - y)", default: 0] += 1
    }
    let best = votes.max { $0.value < $1.value }!, o = best.key.split(separator: " ").compactMap { Int($0) }
    var wrong = 0, box = (p.w, p.h, -1, -1), worst = 0
    for y in 0..<p.h { for x in 0..<p.w {
        let i = (y * p.w + x) * 4
        guard x + o[0] >= 0, y + o[1] >= 0 else { wrong += 1; continue }
        let c = code(x + o[0], y + o[1])
        let d = max(abs(Int(p.px[i]) - Int(c.0)), abs(Int(p.px[i + 1]) - Int(c.1)), abs(Int(p.px[i + 2]) - Int(c.2)))
        if d > 0 { wrong += 1; worst = max(worst, d); box = (min(box.0, x), min(box.1, y), max(box.2, x), max(box.3, y)) }
    } }
    print("\(p.w)x\(p.h) dpi \(Int(p.dpi.rounded())) from \(o[0]),\(o[1]) votes \(best.value)/200 wrong \(wrong) worst \(worst)" + (wrong > 0 ? " in \(box)" : ""))
case "cmp":
    // cmp A B [bx by]: every pixel of A against B, A's corner at bx,by in B
    let a = load(arg(1)), b = load(arg(2)), bx = Int(arg(3)) ?? 0, by = Int(arg(4)) ?? 0
    guard bx + a.w <= b.w, by + a.h <= b.h else { print("A \(a.w)x\(a.h) does not fit in B \(b.w)x\(b.h) at \(bx),\(by)"); exit(1) }
    var wrong = 0, worst = 0, box = (a.w, a.h, -1, -1)
    for y in 0..<a.h { for x in 0..<a.w {
        let i = (y * a.w + x) * 4, j = ((y + by) * b.w + x + bx) * 4
        let d = (0..<3).map { abs(Int(a.px[i + $0]) - Int(b.px[j + $0])) }.max()!
        if d > 0 { wrong += 1; worst = max(worst, d); box = (min(box.0, x), min(box.1, y), max(box.2, x), max(box.3, y)) }
    } }
    print("\(a.w)x\(a.h) against \(b.w)x\(b.h) differing \(wrong) worst \(worst)" + (wrong > 0 ? " in \(box)" : ""))
case "rows":
    // rows FILE X: the coded column of the long page, read from top to bottom
    let p = load(arg(1)), x = Int(arg(2)) ?? 10
    var last = -1, first = -1, breaks: [String] = [], unread = 0
    for y in 0..<p.h {
        let i = (y * p.w + x) * 4, r = Int(p.px[i]), g = Int((Double(p.px[i + 1]) / 12).rounded()), row = r | g << 8
        if abs(Int(p.px[i + 2]) - ((row * 73) & 255)) > 6 { unread += 1; continue }
        if first < 0 { first = row; breaks.append("starts with row \(row) at \(y)") } else if row != last + 1 { breaks.append("at \(y): row \(last) then \(row)") }
        last = row
    }
    print("\(p.w)x\(p.h) rows \(first) to \(last), unread \(unread); " + breaks.prefix(12).joined(separator: "; "))
case "alpha":
    let p = load(arg(1)); var clear = 0, half = 0
    for i in stride(from: 3, to: p.px.count, by: 4) { if p.px[i] == 0 { clear += 1 } else if p.px[i] < 255 { half += 1 } }
    print("\(p.w)x\(p.h) clear \(clear) partly \(half) corner rgba \(Array(p.px[0..<4]))")
case "px": let p = load(arg(1)), i = ((Int(arg(3)) ?? 0) * p.w + (Int(arg(2)) ?? 0)) * 4; print(p.px[i], p.px[i + 1], p.px[i + 2], p.px[i + 3])
case "differs":
    // differs A B x y w h: how many pixels of that box differ, and the number of distinct colours in A there
    let a = load(arg(1)), b = load(arg(2)); let v = (3...6).map { Int(arg($0)) ?? 0 }; var n = 0; var set = Set<UInt32>()
    guard a.w == b.w, a.h == b.h else { print("sizes \(a.w)x\(a.h) \(b.w)x\(b.h)"); exit(1) }
    for y in v[1]..<min(v[1] + v[3], a.h) { for x in v[0]..<min(v[0] + v[2], a.w) { let i = (y * a.w + x) * 4; if a.px[i] != b.px[i] || a.px[i + 1] != b.px[i + 1] || a.px[i + 2] != b.px[i + 2] { n += 1 }; set.insert(UInt32(a.px[i]) << 16 | UInt32(a.px[i + 1]) << 8 | UInt32(a.px[i + 2])) } }
    print("differ \(n) of \(v[2] * v[3]), colours \(set.count)")
case "pb":
    let b = NSPasteboard.general
    print("types", (b.types ?? []).map(\.rawValue).joined(separator: " "))
    if let s = b.string(forType: .string) { print("string", s.prefix(400)) }
    if let im = NSImage(pasteboard: b) { print("image \(im.size) reps \(im.representations.map { "\($0.pixelsWide)x\($0.pixelsHigh)" })"); if let c = im.cgImage(forProposedRect: nil, context: nil, hints: nil), !arg(1).isEmpty { write(c, arg(1)) } }
case "pbset": NSPasteboard.general.clearContents(); NSPasteboard.general.setString(arg(1), forType: .string)
case "qr":
    let f = CIFilter(name: "CIQRCodeGenerator")!; f.setValue(Data(arg(1).utf8), forKey: "inputMessage")
    let o = f.outputImage!.transformed(by: CGAffineTransform(scaleX: 8, y: 8)); write(CIContext().createCGImage(o, from: o.extent)!, arg(2))
case "text":
    // text WORDS SIZE WIDTH HEIGHT OUT: dark words on white
    let w = Int(arg(3))!, h = Int(arg(4))!
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    var y = CGFloat(h) - CGFloat(Double(arg(2))!) * 1.6
    for line in arg(1).components(separatedBy: "|") { (line as NSString).draw(at: NSPoint(x: 20, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: CGFloat(Double(arg(2))!), weight: .semibold), .foregroundColor: NSColor.black]); y -= CGFloat(Double(arg(2))!) * 1.5 }
    write(c.makeImage()!, arg(5))
case "tall":
    // tall W H OUT: a card of any size as a file
    write(card(Int(arg(1))!, Int(arg(2))!, space: CGColorSpace(name: CGColorSpace.sRGB)!), arg(3))
case "hit":
    // hit x y: the window that would get a click there
    _ = NSApplication.shared
    let top = NSScreen.screens[0].frame.height, x = CGFloat(Double(arg(1))!), y = CGFloat(Double(arg(2))!)
    let n = NSWindow.windowNumber(at: NSPoint(x: x, y: top - y), belowWindowWithWindowNumber: 0)
    let info = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).first { ($0["kCGWindowNumber"] as? Int) == n }
    print("hit \(Int(x)),\(Int(y)): window \(n) of \(info?["kCGWindowOwnerName"] as? String ?? "?") \"\(info?["kCGWindowName"] as? String ?? "")\" layer \(info?["kCGWindowLayer"] ?? "?")")
case "mode2":
    // mode2 W H: the second display shows W by H points with two pixels a point
    var ids = [CGDirectDisplayID](repeating: 0, count: 8), n = UInt32(0); CGGetActiveDisplayList(8, &ids, &n)
    guard let id = ids.prefix(Int(n)).first(where: { $0 != CGMainDisplayID() }) else { die("no second display") }
    let modes = CGDisplayCopyAllDisplayModes(id, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? []
    for m in modes { print("mode \(m.width)x\(m.height) pixels \(m.pixelWidth)x\(m.pixelHeight)") }
    guard let m = modes.first(where: { $0.width == Int(arg(1))! && $0.pixelWidth == Int(arg(1))! * 2 }) else { die("no such mode") }
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config); CGConfigureDisplayWithDisplayMode(config, id, m, nil); print("set", CGCompleteDisplayConfiguration(config, .permanently).rawValue)
case "mod":
    // mod CODE FLAGHEX SECONDS: holds one modifier key down
    let src = CGEventSource(stateID: .hidSystemState), codeN = CGKeyCode(UInt16(arg(1))!), f = UInt64(arg(2), radix: 16)!
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: src, virtualKey: codeN, keyDown: down)!; e.type = .flagsChanged; e.flags = CGEventFlags(rawValue: down ? f : 0); e.post(tap: .cghidEventTap)
        if down { usleep(useconds_t(Double(arg(3))! * 1_000_000)) }
    }
default: die("unknown \(args)")
}
