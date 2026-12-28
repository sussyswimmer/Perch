import AppKit
import SwiftUI
// Temporary: how long macOS takes to make the picture of an app's icon, and whether one drawn ahead helps a SwiftUI view that shows it after.
let folder = ["/System/Applications", "/System/Applications/Utilities"]
let apps = folder.flatMap { dir in ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".app") }.sorted().map { dir + "/" + $0 } }
let scale = NSScreen.main?.backingScaleFactor ?? 1
func context(_ side: CGFloat) -> CGContext { CGContext(data: nil, width: Int(side * scale), height: Int(side * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! }
func ms(_ what: () -> Void) -> Int { let t = CFAbsoluteTimeGetCurrent(); what(); return Int((CFAbsoluteTimeGetCurrent() - t) * 1000) }
func draw(_ path: String, _ side: CGFloat) -> Int {
    ms {
        let c = context(side); c.scaleBy(x: scale, y: scale); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side)); NSGraphicsContext.restoreGraphicsState()
    }
}
@MainActor func show(_ path: String, _ side: CGFloat) -> Int {
    ms {
        let r = ImageRenderer(content: Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high).frame(width: side, height: side)); r.scale = scale
        if let i = r.cgImage { context(side).draw(i, in: CGRect(x: 0, y: 0, width: side * scale, height: side * scale)) }
    }
}
MainActor.assumeIsolated {
    guard apps.count >= 32 else { print("only \(apps.count) apps"); return }
    let a = Array(apps[0..<8]), b = Array(apps[8..<16]), c = Array(apps[16..<24]), d = Array(apps[24..<32])
    print("icons at scale \(scale), milliseconds each")
    print("a view at 23, never drawn at that size:", a.map { show($0, 23) }, "again:", a.map { show($0, 23) })
    print("drawn at 25:", b.map { draw($0, 25) }, "then a view at 25:", b.map { show($0, 25) })
    print("drawn at 48:", c.map { draw($0, 48) }, "then a view at 27:", c.map { show($0, 27) })
    print("a view at 32, the size macOS hands an icon out in:", d.map { show($0, 32) }, "then a view at 29:", d.map { show($0, 29) })
}
