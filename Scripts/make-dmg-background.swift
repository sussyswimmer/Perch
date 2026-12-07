// Draws the picture behind the Perch disk image window in the Perch line style, the look of the
// Perch film: a black ground, a few hairlines that rise out of a full-width base line, pass behind
// Perch and run level off the right edge behind the Applications folder, chrome light on them,
// and the prompt in clear black under the base line. Run through Scripts/make-dmg.sh.
//
// Usage: make-dmg-background <folder> [--preview]
// Writes background.png (1x), background@2x.png and layout.json (where Finder puts the icons).
// With --preview it writes preview.png instead: the window with the icons drawn in.
//
// Finder draws icon labels black on any picture background, even in Dark Mode (seen on macOS 27,
// also with the stored background colour set to black). On this ground they vanish, which leaves
// the icons and the prompt. Where a system draws them white, they read on the black.
import AppKit
import CoreGraphics
import Foundation
import ImageIO

// MARK: Layout

/// Points, y down from the top of the window, as Finder places icons. make-dmg.sh hands the icon
/// positions to dmgbuild through layout.json, so the picture and the icons cannot drift apart.
struct Layout: Codable {
    var width: CGFloat = 640
    /// Finder's window adds its 28-point title bar on top of this (dmg-settings.py). With Finder's
    /// tab bar switched on it also adds a 40-point tab bar and the picture's last 40 points are
    /// cut off, so everything stays above 352.
    var height: CGFloat = 400
    var iconSize: CGFloat = 128
    var textSize: CGFloat = 13
    var appX: CGFloat = 176
    var folderX: CGFloat = 464
    var iconY: CGFloat = 184
    /// The base line, full width, that the icons stand on. No line goes below it.
    var horizon: CGFloat = 238
    /// The rise: the lowest line runs level at this height to the right of the bend and falls
    /// away to the left at this slope until it meets the base line.
    var level: CGFloat = 184
    var bend: CGFloat = 318
    var slope: CGFloat = 0.34
    var lineCount = 5
    var lineSpacing: CGFloat = 9
    var promptY: CGFloat = 278
}
let layout = Layout()

// MARK: Small math

@inline(__always) func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
@inline(__always) func hash(_ i: Int) -> Float {
    var x = UInt32(truncatingIfNeeded: i) &* 0x9E37_79B1
    x ^= x >> 15; x = x &* 0x85EB_CA77; x ^= x >> 13; x = x &* 0xC2B2_AE35; x ^= x >> 16
    return Float(x & 0xFFFF) / 65535
}

// MARK: The rise

let step: Float = 0.25
let reach = Float(layout.lineSpacing) * Float(layout.lineCount - 1) + 2
let profileFrom: Float = -240
let profileTo = Float(layout.width) + 240
/// Height of the lowest line at every quarter point: level right of the bend, a straight fall to
/// the left of it, calmed so the bend is one smooth curve.
let profile: [Float] = {
    var raw: [Float] = []
    var x = profileFrom
    while x <= profileTo {
        let bend = Float(layout.bend)
        raw.append(x >= bend ? Float(layout.level) : Float(layout.level) + (bend - x) * Float(layout.slope))
        x += step
    }
    let r = 110
    var calm = raw
    for _ in 0..<2 {
        let source = calm
        for i in source.indices {
            let lo = max(0, i - r), hi = min(source.count - 1, i + r)
            var sum: Float = 0
            for j in lo...hi { sum += source[j] }
            calm[i] = sum / Float(hi - lo + 1)
        }
    }
    return calm
}()
@inline(__always) func profileY(_ x: Float) -> Float {
    let f = min(max((x - profileFrom) / step, 0), Float(profile.count - 2))
    let i = Int(f), u = f - Float(i)
    return profile[i] * (1 - u) + profile[i + 1] * u
}
/// Signed distance above the lowest line (negative below it), and how far along it, as an x.
@inline(__always) func field(_ px: Float, _ py: Float) -> (d: Float, s: Float) {
    let lo = max(0, Int((px - reach - 2 - profileFrom) / step))
    let hi = min(profile.count - 2, Int((px + reach + 2 - profileFrom) / step))
    var best = Float.greatestFiniteMagnitude, along = px
    var i = lo
    while i <= hi {
        let ax = profileFrom + Float(i) * step, ay = profile[i]
        let ex = step, ey = profile[i + 1] - ay
        let t = clamp01(((px - ax) * ex + (py - ay) * ey) / (ex * ex + ey * ey))
        let dx = px - (ax + ex * t), dy = py - (ay + ey * t)
        let dd = dx * dx + dy * dy
        if dd < best { best = dd; along = ax + ex * t }
        i += 1
    }
    let d = best.squareRoot()
    return (py <= profileY(px) ? d : -d, along)
}

// MARK: The light

struct Pool { var s: Float, d: Float, ws: Float, wd: Float, gain: Float }
let pools: [Pool] = [
    // Gathered on the bend, where the lines turn toward the folder.
    Pool(s: Float(layout.bend) - 6, d: 15, ws: 34, wd: 11, gain: 1.05),
    // Behind Perch's icon, so its dark plate stands out against lit lines.
    Pool(s: Float(layout.appX) + 40, d: 20, ws: 46, wd: 12, gain: 0.72),
    // Faint, on the level lines past the folder.
    Pool(s: 580, d: 14, ws: 60, wd: 10, gain: 0.34),
]
@inline(__always) func light(_ s: Float, _ d: Float, spread: Float = 1) -> Float {
    var sum: Float = 0
    for p in pools {
        let a = (s - p.s) / (p.ws * spread), b = (d - p.d) / (p.wd * spread)
        sum += p.gain * expf(-a * a - b * b)
    }
    return sum
}

/// Brightness at one point: hairlines at rest about 13% white that brighten where light passes
/// near, a dark gap above each, and grainy chrome light on the slats between them. Nothing on or
/// under the base line.
func shade(_ px: Float, _ py: Float, footprint fp: Float, grain g: Float) -> Float {
    let above = clamp01((Float(layout.horizon) - 0.75 - py) / fp + 0.5)
    guard above > 0 else { return 0 }
    let (d, s) = field(px, py)
    guard d > -1, d < reach else { return 0 }
    let spacing = Float(layout.lineSpacing)
    let k = (d / spacing).rounded()
    let off = d - k * spacing
    let line: Float = 0.45, gap: Float = 1.6
    let valid = k >= 0 && k < Float(layout.lineCount)
    let onLine = valid ? clamp01((line / 2 + fp / 2 - abs(off)) / fp) : 0
    let inGap = valid && off > 0 ? clamp01((line / 2 + gap + fp / 2 - off) / fp) : 0

    let I = light(s, d), wide = light(s, d, spread: 2.4)
    var slat = d > 0 && d < spacing * Float(layout.lineCount - 1) ? powf(clamp01(I), 1.5) * (0.55 + 0.9 * g) : 0
    slat *= 1 - inGap
    let rim = min(1, 0.13 + 0.95 * wide)
    return max(slat, rim * onLine) * above
}

// MARK: Drawing

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
func white(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }

func render(scale sc: CGFloat, preview: Bool = false) -> CGImage {
    let w = Int(layout.width * sc), h = Int(layout.height * sc)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // The lines and the light, pixel by pixel, with fine grain on the light. The ground is black.
    let buffer = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    let fp = Float(1 / sc)
    DispatchQueue.concurrentPerform(iterations: h) { row in
        for col in 0..<w {
            let px = (Float(col) + 0.5) / Float(sc), py = (Float(row) + 0.5) / Float(sc)
            let v = shade(px, py, footprint: fp, grain: hash(row * w + col))
            let byte = UInt8(clamp01(v) * 255 + 0.5)
            let i = (row * w + col) * 4
            buffer[i] = byte; buffer[i + 1] = byte; buffer[i + 2] = byte; buffer[i + 3] = 255
        }
    }

    // From here on, y runs down.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: sc, y: -sc)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

    // The base line, one pixel, with a light passing along it toward the folder.
    let pass = CGGradient(colorsSpace: srgb, colors: [white(0.16), white(0.16), white(0.62), white(0.16), white(0.16)] as CFArray,
                          locations: [0, 0.38, 0.6, 0.84, 1])!
    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: layout.horizon - 0.5 / sc, width: layout.width, height: 1 / sc))
    ctx.drawLinearGradient(pass, start: .zero, end: CGPoint(x: layout.width, y: 0), options: [])
    ctx.restoreGState()

    // The prompt, in clear black under the base line.
    let centred = NSMutableParagraphStyle()
    centred.alignment = .center
    let prompt = NSAttributedString(string: "Drag Perch into Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .medium),
        .foregroundColor: NSColor(white: 1, alpha: 0.64),
        .kern: 0.1,
        .paragraphStyle: centred,
    ])
    let size = prompt.size()
    prompt.draw(in: CGRect(x: 0, y: layout.promptY - size.height / 2, width: layout.width, height: size.height + 2))

    if preview { drawIcons() }
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

/// For the preview only: the two icons, roughly as Finder draws them (its labels are black, so
/// they vanish on this ground and are left out).
func drawIcons() {
    let app = NSImage(contentsOfFile: "Resources/AppIcon.icns") ?? NSImage()
    let folder = NSWorkspace.shared.icon(forFile: "/Applications")
    let s = layout.iconSize
    for (icon, x) in [(app, layout.appX), (folder, layout.folderX)] {
        icon.draw(in: CGRect(x: x - s / 2, y: layout.iconY - s / 2, width: s, height: s), from: .zero,
                  operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

func writePNG(_ image: CGImage, _ path: String, dpi: Int) {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { fatalError("cannot write \(path)") }
    CGImageDestinationAddImage(dest, image, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { fatalError("cannot write \(path)") }
}

// MARK: Output

let args = CommandLine.arguments
guard args.count > 1 else {
    FileHandle.standardError.write(Data("usage: make-dmg-background <folder> [--preview]\n".utf8))
    exit(64)
}
let folder = args[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
if args.contains("--preview") {
    writePNG(render(scale: 2, preview: true), folder + "/preview.png", dpi: 144)
} else {
    writePNG(render(scale: 1), folder + "/background.png", dpi: 72)
    writePNG(render(scale: 2), folder + "/background@2x.png", dpi: 144)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(layout).write(to: URL(fileURLWithPath: folder + "/layout.json"))
}
