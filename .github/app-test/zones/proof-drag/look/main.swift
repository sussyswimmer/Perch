import AppKit
import Vision
// Temporary: reads and draws icons. ws PATH OUT [SIDE] | ours PATH OUT DATE LOCALE 0|1 | page PATH OUT 0|1 | reps PATH | ocr PNG x y w h | pads PNG x y w h WORD | mean PNG x y w h | icns FILE OUT
setvbuf(stdout, nil, _IOLBF, 0)
let a = Array(CommandLine.arguments.dropFirst())
func save(_ i: CGImage, _ to: String) { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: to)) }
func big(_ i: NSImage, _ side: Int = 512) -> CGImage? {
    guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    var b = CGRect(x: 0, y: 0, width: side, height: side)
    guard let p = i.cgImage(forProposedRect: &b, context: nil, hints: nil) else { return nil }
    c.interpolationQuality = .high; c.draw(p, in: CGRect(x: 0, y: 0, width: side, height: side)); return c.makeImage()
}
func part(_ f: String, _ r: ArraySlice<String>) -> CGImage? {
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: f)), let i = NSBitmapImageRep(data: d)?.cgImage else { return nil }
    let n = r.compactMap { Double($0) }; return n.count == 4 ? i.cropping(to: CGRect(x: n[0], y: n[1], width: n[2], height: n[3])) : i
}
func grey(_ i: CGImage) -> [[Double]] {
    let r = NSBitmapImageRep(cgImage: i)
    return (0..<r.pixelsHigh).map { y in (0..<r.pixelsWide).map { x in r.colorAt(x: x, y: y).map { Double($0.redComponent + $0.greenComponent + $0.blueComponent) / 3 } ?? 0 } }
}
/// What stands in a picture, and where, from its top left. It is read six times as large, on grey: Vision passes over the smallest letters.
func read(_ i: CGImage) -> [(String, CGRect)] {
    let k = 6, w = i.width * k + 80, h = i.height * k + 80
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setFillColor(gray: 0.5, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 40, y: 40, width: i.width * k, height: i.height * k))
    let q = VNRecognizeTextRequest(); q.recognitionLevel = .accurate; q.usesLanguageCorrection = false; q.recognitionLanguages = ["en-US", "fr-FR"]
    do { try VNImageRequestHandler(cgImage: c.makeImage()!, options: [:]).perform([q]) } catch { print("OCR FAILED", error) }
    return (q.results ?? []).compactMap { r in
        guard let t = r.topCandidates(1).first?.string else { return nil }
        let b = r.boundingBox
        return (t, CGRect(x: (b.minX * CGFloat(w) - 40) / CGFloat(k), y: ((1 - b.maxY) * CGFloat(h) - 40) / CGFloat(k), width: b.width * CGFloat(w) / CGFloat(k), height: b.height * CGFloat(h) / CGFloat(k)))
    }
}
switch a.first ?? "" {
case "ws": if let i = big(NSWorkspace.shared.icon(forFile: a[1]), a.count > 3 ? Int(a[3])! : 512) { save(i, a[2]); print("saved", a[2]) } else { print("no picture of", a[1]) }
case "reps": print(NSWorkspace.shared.icon(forFile: a[1]).representations.map { "\($0.pixelsWide)x\($0.pixelsHigh) at \(Int($0.size.width))" })
case "res": if let i = Bundle(path: a[1])?.image(forResource: a[2]), let c = big(i) { save(c, a[3]); print("saved", a[2], i.size) } else { print("no picture", a[2]) }
case "icns": if let i = NSImage(contentsOfFile: a[1]), let c = big(i, 1024) { save(c, a[2]); print("saved", a[2]) } else { print("cannot read", a[1]) }
case "ours":
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
    let w = CalendarIcon.words(f.date(from: a[3])!, locale: Locale(identifier: a[4]), weekly: a[5] == "1")
    if let i = CalendarIcon.draw(w, on: NSWorkspace.shared.icon(forFile: a[1]), weekly: a[5] == "1"), let c = big(i) { save(c, a[2]); print("drawn", w, a[2]) } else { print("NOT DRAWN", w) }
case "today": // today PATH OUT 0|1: as Perch draws it with the language, calendar and digits set now, and what it would write with the language alone
    let w = a[3] == "1", plain = NSWorkspace.shared.icon(forFile: a[1]), alone = Locale(identifier: Locale.preferredLanguages.first ?? "en")
    print("languages", Locale.preferredLanguages.prefix(2), "current", Locale.current.identifier, "calendar", Calendar.current.identifier, "->", CalendarIcon.locale.identifier)
    print("  writes", CalendarIcon.words(Date(), locale: CalendarIcon.locale, weekly: w), "the language alone", CalendarIcon.words(Date(), locale: alone, weekly: w))
    if let i = CalendarIcon.today(on: plain), let c = big(i) { save(c, a[2]) } else { print("  NOT DRAWN") }
case "nearest": // nearest PNG x y w h A B: the place in there where an icon of 16 to 24 points looks most like one of two pictures, and how far off each of them is there
    guard let i = part(a[1], a[2...5]) else { print("NO PICTURE"); exit(1) }
    let g = grey(i); var best = (x: 0, y: 0, a: 9.0, b: 9.0)
    func small(_ f: String, _ side: Int) -> [[Double]]? {
        guard let i = part(f, []), let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(gray: 0.2, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: side, height: side)); c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: side, height: side)); return c.makeImage().map(grey)
    }
    for side in 16...24 {
        guard let p = small(a[6], side), let q = small(a[7], side), i.height > side, i.width > side else { continue }
        for y in 0..<(i.height - side) { for x in 0..<min(60, i.width - side) {
            var d = 0.0, e = 0.0
            for v in 0..<side { for u in 0..<side { d += abs(g[y + v][x + u] - p[v][u]); e += abs(g[y + v][x + u] - q[v][u]) } }
            d /= Double(side * side); e /= Double(side * side)
            if min(d, e) < min(best.a, best.b) { best = (x, y, d, e) }
        } }
    }
    print(best.x, best.y, String(format: "%.4f %.4f", best.a, best.b))
case "ocr":
    guard let i = part(a[1], a.dropFirst(2)) else { print("NO PICTURE"); exit(1) }
    print(read(i).map { $0.0 }.joined(separator: " | "))
case "pads": // PNG x y w h WORD : the pane of the name with this word: how much of it is free left and right of the letters, where it begins and ends, and what it says
    guard let i = part(a[1], a[2...5]), let hit = read(i).first(where: { $0.0.lowercased().contains(a[6].lowercased()) }) else { print("-1 -1 -1 -1 nothing"); exit(1) }
    let g = grey(i), b = hit.1, rows = max(0, Int(b.midY) - 7)..<min(i.height, Int(b.midY) + 7)
    func column(_ x: Int, _ over: Double) -> Int { rows.filter { g[$0][x] > over }.count }
    func pane(_ x: Int) -> Bool { x >= 0 && x < i.width && column(x, 0.12) >= rows.count - 2 }
    var x0 = min(max(Int(b.minX) + 2, 0), i.width - 1), x1 = min(max(Int(b.maxX) - 2, 0), i.width - 1)
    while pane(x0 - 1) { x0 -= 1 }; while pane(x1 + 1) { x1 += 1 }
    let text = (x0...max(x0, x1)).filter { column($0, 0.6) > 0 }
    print((text.first ?? x0) - x0, x1 - (text.last ?? x1), x0, x1, hit.0)
case "mean":
    guard let i = part(a[1], a.dropFirst(2)) else { print("-1 -1 -1"); exit(1) }
    let r = NSBitmapImageRep(cgImage: i); var s = [0.0, 0.0, 0.0]
    for y in 0..<r.pixelsHigh { for x in 0..<r.pixelsWide { if let c = r.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) { s[0] += c.redComponent; s[1] += c.greenComponent; s[2] += c.blueComponent } } }
    print(s.map { String(format: "%.2f", $0 / Double(r.pixelsHigh * r.pixelsWide)) }.joined(separator: " "))
default: print("?"); exit(1)
}
