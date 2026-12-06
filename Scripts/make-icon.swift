// Draws the Perch app icon, the bird on its perch, and writes it as an .icns file.
// Run through Scripts/make-icon.sh, which compiles this file together with
// Sources/Perch/PerchMark.swift, where the bird and the icon are drawn.
// Usage: make-icon <output.icns> [preview.png] [folder for the web page icons]
import CoreGraphics
import Foundation
import ImageIO

func png(side: Int, rounded: Bool = true) -> Data {
    guard
        let image = PerchMark.iconImage(side: side, rounded: rounded),
        let data = CFDataCreateMutable(nil, 0),
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
    else { fatalError("could not create icon image") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("could not encode PNG") }
    return data as Data
}

func bigEndian(_ value: UInt32) -> Data {
    withUnsafeBytes(of: value.bigEndian) { Data($0) }
}

let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    FileHandle.standardError.write(Data("usage: make-icon <output.icns> [preview.png] [web icon folder]\n".utf8))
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
    let data = cache[entry.side] ?? png(side: entry.side)
    cache[entry.side] = data
    body.append(Data(entry.type.utf8))
    body.append(bigEndian(UInt32(data.count + 8)))
    body.append(data)
}
var file = Data("icns".utf8)
file.append(bigEndian(UInt32(body.count + 8)))
file.append(body)
try file.write(to: URL(fileURLWithPath: arguments[1]))

if arguments.count > 2, let preview = cache[512] {
    try preview.write(to: URL(fileURLWithPath: arguments[2]))
}

// The project page's icons. The Home Screen icon fills its square: the phone rounds the corners.
if arguments.count > 3 {
    let folder = URL(fileURLWithPath: arguments[3])
    try png(side: 256).write(to: folder.appendingPathComponent("icon.png"))
    try png(side: 64).write(to: folder.appendingPathComponent("favicon.png"))
    try png(side: 180, rounded: false).write(to: folder.appendingPathComponent("apple-touch-icon.png"))
}
