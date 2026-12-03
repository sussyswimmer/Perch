// Draws the Perch app icon and writes it as an .icns file. Run through Scripts/make-icon.sh.
// Usage: make-icon <output.icns> [preview.png]
import CoreGraphics
import Foundation
import ImageIO

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
}

/// Renders the icon at the given pixel size and returns PNG data.
func renderPNG(side: Int) -> Data {
    let context = CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // All coordinates below are on a 1024-unit canvas.
    context.interpolationQuality = .high
    context.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)

    func fillRounded(_ rect: CGRect, radius: CGFloat, _ fill: CGColor) {
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(fill)
        context.fillPath()
    }

    // Background plate with a diagonal gradient.
    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    context.saveGState()
    context.addPath(CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil))
    context.clip()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [color(20, 30, 58), color(36, 98, 124)] as CFArray,
        locations: [0, 1]
    )!
    context.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: [])
    context.restoreGState()

    // Dock bar.
    fillRounded(CGRect(x: 180, y: 250, width: 664, height: 200), radius: 64, color(255, 255, 255, 0.2))

    // Three tiles; the middle one sits higher, perched above the bar.
    fillRounded(CGRect(x: 226, y: 290, width: 164, height: 164), radius: 42, color(244, 114, 94))
    fillRounded(CGRect(x: 430, y: 372, width: 164, height: 164), radius: 42, color(250, 196, 84))
    fillRounded(CGRect(x: 634, y: 290, width: 164, height: 164), radius: 42, color(108, 214, 178))

    // Running-app dots.
    for x in [308.0, 512.0, 716.0] {
        context.setFillColor(color(255, 255, 255, 0.85))
        context.fillEllipse(in: CGRect(x: x - 9, y: 262, width: 18, height: 18))
    }

    let data = NSMutableData()
    guard
        let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
    else { fatalError("could not create icon image") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("could not encode PNG") }
    return data as Data
}

func bigEndian(_ value: UInt32) -> Data {
    withUnsafeBytes(of: value.bigEndian) { Data($0) }
}

guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write(Data("usage: make-icon <output.icns> [preview.png]\n".utf8))
    exit(64)
}

// ICNS container: "icns" + total length, then one typed PNG entry per size.
let entries: [(type: String, side: Int)] = [
    ("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64), ("ic07", 128),
    ("ic13", 256), ("ic08", 256), ("ic14", 512), ("ic09", 512), ("ic10", 1024),
]
var cache: [Int: Data] = [:]
var body = Data()
for entry in entries {
    let png = cache[entry.side] ?? renderPNG(side: entry.side)
    cache[entry.side] = png
    body.append(Data(entry.type.utf8))
    body.append(bigEndian(UInt32(png.count + 8)))
    body.append(png)
}
var file = Data("icns".utf8)
file.append(bigEndian(UInt32(body.count + 8)))
file.append(body)
try file.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

if CommandLine.arguments.count > 2, let preview = cache[512] {
    try preview.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
