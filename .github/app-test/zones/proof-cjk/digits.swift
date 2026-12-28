import AppKit
import Vision
// Temporary: digits X WIDTH PICTURE... : the numbers Vision reads in one column of pictures of the launcher, one line for each picture.
let a = Array(CommandLine.arguments.dropFirst())
for f in a.dropFirst(2) {
    guard let image = NSImage(contentsOfFile: f)?.cgImage(forProposedRect: nil, context: nil, hints: nil), let part = image.cropping(to: CGRect(x: Int(a[0])!, y: 67, width: Int(a[1])!, height: 363)) else { print("no picture"); continue }
    let wide = part.width * 4, high = part.height * 4
    guard let c = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { print("no room"); continue }
    c.interpolationQuality = .high
    c.draw(part, in: CGRect(x: 0, y: 0, width: wide, height: high))
    guard let large = c.makeImage() else { print("nothing drawn"); continue }
    let ask = VNRecognizeTextRequest()
    ask.recognitionLevel = .accurate; ask.usesLanguageCorrection = false; ask.recognitionLanguages = ["en-US"]
    try? VNImageRequestHandler(cgImage: large).perform([ask])
    print((ask.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "))
}
