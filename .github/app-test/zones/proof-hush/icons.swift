import AppKit
import SwiftUI
// Temporary: how long macOS takes to make the picture of an app's icon, and whether one drawn ahead helps a SwiftUI view that shows it after.
func apps(_ dir: String) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".app") }.sorted().map { dir + "/" + $0 } }
let scale = NSScreen.main?.backingScaleFactor ?? 1
func context(_ side: CGFloat) -> CGContext { CGContext(data: nil, width: Int(side * scale), height: Int(side * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)! }
func ms(_ what: () -> Void) -> Int { let t = CFAbsoluteTimeGetCurrent(); what(); return Int((CFAbsoluteTimeGetCurrent() - t) * 1000) }
func draw(_ path: String, _ side: CGFloat) -> Int {
    ms {
        let c = context(side); c.scaleBy(x: scale, y: scale); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side)); NSGraphicsContext.restoreGraphicsState()
    }
}
@MainActor func show(_ path: String, _ side: CGFloat, dark: Bool) -> Int {
    var n = 0
    NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
        MainActor.assumeIsolated {
            n = ms {
                let r = ImageRenderer(content: Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high).frame(width: side, height: side).environment(\.colorScheme, dark ? .dark : .light)); r.scale = scale
                if let i = r.cgImage { context(side).draw(i, in: CGRect(x: 0, y: 0, width: side * scale, height: side * scale)) }
            }
        }
    }
    return n
}
func draw(_ path: String, _ side: CGFloat, dark: Bool) -> Int { var n = 0; NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance { n = draw(path, side) }; return n }
MainActor.assumeIsolated {
    // Apps that the launcher does not list: nobody has drawn their icons yet. Then those it lists.
    let new = apps("/System/Library/CoreServices"), listed = apps("/System/Applications")
    guard new.count >= 32, listed.count >= 16 else { print("only \(new.count) and \(listed.count) apps"); return }
    let a = Array(new[0..<8]), b = Array(new[8..<16]), c = Array(new[16..<24]), d = Array(new[24..<32]), e = Array(listed.suffix(16))
    print("icons at scale \(scale), milliseconds each")
    print("new, a light view:", a.map { show($0, 22, dark: false) }, "again:", a.map { show($0, 22, dark: false) }, "then a dark view:", a.map { show($0, 22, dark: true) })
    print("new, a dark view:", b.map { show($0, 22, dark: true) }, "again:", b.map { show($0, 22, dark: true) }, "then a light view:", b.map { show($0, 22, dark: false) })
    print("new, drawn dark:", c.map { draw($0, 22, dark: true) }, "then a dark view:", c.map { show($0, 22, dark: true) }, "then a light view:", c.map { show($0, 22, dark: false) })
    print("new, drawn light:", d.map { draw($0, 22, dark: false) }, "then a dark view:", d.map { show($0, 22, dark: true) })
    print("listed by the launcher, a dark view:", e.map { show($0, 22, dark: true) }, "then a light view:", e.map { show($0, 22, dark: false) })
}
