import AVFoundation
import AppKit
import CoreImage
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import Vision

// Icons that move. A GIF, an animated PNG, WebP or HEIC, a short MP4, MOV or M4V, or a folder of
// numbered pictures becomes the icon of an app or folder in the dock. It rests on its first frame,
// plays once each time the pointer comes to it, and rests again: nothing in the dock loops.
//
// Whatever comes in is read once and written down as two files of Perch's own, side by side in
// Application Support/Perch/Icons: <id>.png, the still picture every custom icon has, and
// <id>.film.png, an animated PNG with the frames at the size they play in. The dock, the picker
// (Icons.swift) and an assistant (AssistantServer.swift) all make icons through IconFilm.make.

/// An icon written to the icons folder and not yet given to an app or folder.
struct MadeIcon: Sendable {
    /// The name of the still picture. The film beside it has the name IconFilm.film(of:) gives.
    let name: String
    /// How many frames it plays. 1 for a picture that does not move.
    let frames: Int
    /// How long it plays, in seconds.
    let length: Double
    /// The source was longer than an icon plays, so its end is left out.
    let trimmed: Bool
    /// The last frame looks like the first, so the icon comes to rest without a jump.
    let closes: Bool

    var moves: Bool { frames > 1 }
}

enum IconFilm {
    /// The pixels of a frame: a tile at its largest (96 points), magnified, on a Retina display.
    static let side = 256
    /// The pixels of the still picture.
    static let stillSide = 512
    /// An icon plays this many seconds at most. The rest of a longer film is left out.
    static let longest = 6.0
    /// The most frames an icon keeps: 4 seconds at 30 a second, or 6 at 20. 31 MB while it plays.
    static let mostFrames = 120
    static let rate = 30.0
    /// No side of a film's frames may be longer than this. One still picture may be of any size.
    static let largestSource = 8192

    struct Problem: Error {
        let text: String
    }

    // MARK: Where they are kept

    static var folder: URL { LayoutStore.directory.appendingPathComponent("Icons", isDirectory: true) }

    /// The name of the film that belongs to a still picture.
    static func film(of name: String) -> String {
        (name as NSString).deletingPathExtension + ".film.png"
    }

    static func remove(_ name: String, in folder: URL = folder) {
        for file in [name, film(of: name)] { try? FileManager.default.removeItem(at: folder.appendingPathComponent(file)) }
    }

    /// The still pictures in the folder that have a film beside them.
    static func filmed(in folder: URL = folder) -> Set<String> {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Set(files.filter { $0.hasSuffix(".film.png") }.map { String($0.dropLast(9)) + ".png" })
    }

    // MARK: Reading

    /// True for a file an icon can be made from: by its name, or by what is in it when the name does not say.
    static func reads(_ url: URL) -> Bool {
        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) || type == .icns || type.conforms(to: .movie) { return true }
        return CGImageSourceCreateWithURL(url as CFURL, nil).map { CGImageSourceGetCount($0) > 0 } ?? false
    }

    /// Reads a picture, a film or a folder of pictures and writes it down as an icon.
    /// - Parameters:
    ///   - fps: how many pictures of a folder play in a second. Films and GIFs carry their own times.
    ///   - cutOut: takes the background away. For a picture that does not move.
    static func make(from url: URL, fps: Double? = nil, cutOut: Bool = false, in folder: URL = folder) async throws -> MadeIcon {
        var source = try await frames(of: url, fps: fps)
        if cutOut {
            guard source.small.count == 1 else { throw Problem(text: "Only a picture that does not move can have its background taken away. Draw the film on a transparent background instead.") }
            guard let cut = withoutBackground(source.first), let small = shrunk(cut) else { throw Problem(text: "No subject was found in the picture, so its background stays.") }
            source.first = cut
            source.small = [small]
        }
        // One film is drawn one way: when any frame can be seen through, every frame keeps its own
        // outline, else every frame is cut to the rounded square of a Mac app icon.
        let clear = source.small.contains(where: isClear)
        guard let still = DockModel.iconPicture(source.first, side: stillSide, cut: !clear) else { throw Problem(text: "That picture cannot be used.") }
        let moves = source.small.count > 1
        let drawn = moves ? source.small.compactMap { DockModel.iconPicture($0, side: side, cut: !clear) } : []
        guard !moves || drawn.count == source.small.count else { throw Problem(text: "A frame of the film cannot be used.") }

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Problem(text: "Perch could not make its folder for icons. " + error.localizedDescription)
        }
        let name = UUID().uuidString + ".png"
        guard savePNG(still, to: folder.appendingPathComponent(name)),
              !moves || save(drawn, times: source.times, to: folder.appendingPathComponent(film(of: name)))
        else {
            remove(name, in: folder)
            throw Problem(text: "The icon could not be saved.")
        }
        return MadeIcon(
            name: name, frames: max(drawn.count, 1), length: moves ? source.times.reduce(0, +) : 0, trimmed: source.trimmed,
            closes: !moves || difference(drawn[0], drawn[drawn.count - 1]) < 0.02
        )
    }

    private struct Source {
        /// The first frame, as large as it came.
        var first: CGImage
        /// Every frame that is kept, no larger than it has to be.
        var small: [CGImage]
        var times: [Double] = [0]
        var trimmed = false
    }

    private static func frames(of url: URL, fps: Double?) async throws -> Source {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { throw Problem(text: "There is no file at " + url.path + ".") }
        if isFolder.boolValue { return try numbered(in: url, fps: fps ?? rate) }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true { return try await movie(url) }
        guard !isCutOff(url) else { throw Problem(text: "That picture is not whole: its file ends too early.") }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { throw Problem(text: "That file is not a picture or a film Perch can read.") }
        // An .icns or a TIFF also holds several pictures. Only an animation says how long each stays.
        let delays = (0..<CGImageSourceGetCount(source)).compactMap { delay(of: $0, in: source) }
        guard delays.count > 1, delays.count == CGImageSourceGetCount(source) else {
            guard let image = IconStudio.image(at: url) else { throw Problem(text: "That file is not a picture or a film Perch can read.") }
            return try picture(image)
        }
        // A GIF that gives its frames no time plays them at ten a second, as browsers do.
        let stays = delays.map { $0.isFinite && $0 >= 0.011 ? $0 : 0.1 }
        return try sampled(stays) { CGImageSourceCreateImageAtIndex(source, $0, nil) }
    }

    private static func picture(_ image: CGImage) throws -> Source {
        guard let small = shrunk(image) else { throw Problem(text: "That picture cannot be used.") }
        return Source(first: image, small: [small])
    }

    private static func check(_ width: Int, _ height: Int) throws {
        guard width > 0, height > 0, max(width, height) <= largestSource else {
            throw Problem(text: "The picture is \(width) by \(height). No side may be longer than \(largestSource) pixels.")
        }
    }

    /// Reads the frames of a plan one after the other, and keeps each of them small.
    private static func sampled(_ delays: [Double], frame: (Int) -> CGImage?) throws -> Source {
        let plan = plan(delays)
        var first: CGImage?
        var small: [CGImage] = []
        for pick in plan.picks {
            try autoreleasepool {
                guard let image = frame(pick.index) else { throw Problem(text: "Frame \(pick.index + 1) cannot be read.") }
                try check(image.width, image.height)
                if first == nil { first = image }
                guard let less = shrunk(image) else { throw Problem(text: "Frame \(pick.index + 1) cannot be used.") }
                small.append(less)
            }
        }
        guard let first else { throw Problem(text: "The film has no frames.") }
        return Source(first: first, small: small, times: plan.picks.map(\.time), trimmed: plan.trimmed)
    }

    private static func numbered(in folder: URL, fps: Double) throws -> Source {
        guard fps.isFinite, fps >= 1, fps <= 120 else { throw Problem(text: "The pictures of a folder can play at 1 to 120 a second.") }
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
            .filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard files.count > 1 else { throw Problem(text: "The folder needs at least two pictures, numbered in the order they play, such as frame-001.png.") }
        return try sampled(Array(repeating: 1 / fps, count: files.count)) { isCutOff(files[$0]) ? nil : IconStudio.image(at: files[$0]) }
    }

    private static func isCutOff(_ url: URL) -> Bool {
        (try? Data(contentsOf: url, options: .mappedIfSafe)).map(endsEarly) ?? false
    }

    /// True for a PNG that ends before its picture does, as a download that broke off leaves it.
    /// macOS reads it all the same and leaves the missing part empty.
    static func endsEarly(_ data: Data) -> Bool {
        guard data.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return false }
        // Part after part: four bytes with its length, four with its name, the content, a checksum
        // of four. The last one is named IEND.
        var part = data.startIndex + 8
        while data.endIndex - part >= 8 {
            if data[(part + 4)..<(part + 8)].elementsEqual("IEND".utf8) { return false }
            part += 12 + data[part..<(part + 4)].reduce(0) { $0 << 8 | Int($1) }
        }
        return true
    }

    private static func movie(_ url: URL) async throws -> Source {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (range, natural, nominal, shortest) = try? await track.load(.timeRange, .naturalSize, .nominalFrameRate, .minFrameDuration),
              range.duration.seconds.isFinite, range.duration.seconds > 0
        else { throw Problem(text: "That film cannot be read. Perch plays the MP4, MOV and M4V files that open in QuickTime Player.") }
        try check(Int(abs(natural.width)), Int(abs(natural.height)))
        let length = min(range.duration.seconds, longest)
        // The nominal rate is an average. A screen recording has frames only where something moves, so
        // its shortest frame says how fast it really is.
        let own = max(Double(nominal), shortest.isValid && shortest.seconds > 0 ? 1 / shortest.seconds : 0)
        let native = own > 0 ? own : rate
        let fps = min(native, rate)
        let count = min(max(Int((length * fps).rounded()), 1), mostFrames)
        let step = length / Double(count)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1024, height: 1024)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        // Half a frame of the film after each step begins, so rounding never lands on the frame beside it.
        let times = (0..<count).map { range.start + CMTime(seconds: Double($0) * step + min(step, 1 / native) / 2, preferredTimescale: 60_000) }
        // They come in the order they were asked for, but nothing promises it.
        var found: [Int: CGImage] = [:]
        var first: CGImage?
        for await result in generator.images(for: times) {
            guard case .success(let asked, let image, _) = result, let index = times.firstIndex(of: asked), let less = shrunk(image) else { continue }
            if index == 0 { first = image }
            found[index] = less
        }
        // A film where nothing moves for a while, a screen recording say, can have no picture for that
        // time. The one before it stays up. A film can also say that it is longer than its pictures go.
        // It ends with the last of them.
        guard let first, found[0] != nil, let last = found.keys.max() else { throw Problem(text: "The frames of that film cannot be read.") }
        var small: [CGImage] = []
        var stays: [Double] = []
        for index in 0...last {
            if let image = found[index] {
                small.append(image)
                stays.append(step)
            } else {
                stays[stays.count - 1] += step
            }
        }
        return Source(first: first, small: small, times: stays, trimmed: last == count - 1 && range.duration.seconds > longest + 0.05)
    }

    /// Which frames are kept, and how long each of them stays: all of them while they fit, else as
    /// many as an icon holds, spread evenly over the time it plays.
    static func plan(_ stays: [Double]) -> (picks: [(index: Int, time: Double)], trimmed: Bool) {
        let whole = stays.reduce(0, +)
        let length = min(whole, longest)
        var picks: [(index: Int, time: Double)] = []
        var ends = 0.0
        for (index, stay) in stays.enumerated() where ends < length - 0.0005 {
            picks.append((index, min(stay, length - ends)))
            ends += stay
        }
        let trimmed = whole > longest + 0.05
        guard picks.count > mostFrames else { return (picks, trimmed) }
        let step = length / Double(mostFrames)
        var even: [(index: Int, time: Double)] = []
        var at = 0
        var end = stays[0]
        for slot in 0..<mostFrames {
            // The first frame always stays: it is the picture the icon rests on.
            let time = slot == 0 ? 0 : (Double(slot) + 0.5) * step
            while end < time, at < stays.count - 1 {
                at += 1
                end += stays[at]
            }
            if even.last?.index == at {
                even[even.count - 1].time += step
            } else {
                even.append((at, step))
            }
        }
        return (even, trimmed)
    }

    /// How long a frame of an animated picture stays, or nil when the file does not say.
    private static func delay(of index: Int, in source: CGImageSource) -> Double? {
        guard let all = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else { return nil }
        let places: [(CFString, CFString, CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime),
        ]
        for (dictionary, exact, rounded) in places {
            guard let part = all[dictionary] as? [CFString: Any] else { continue }
            if let time = (part[exact] ?? part[rounded]) as? NSNumber { return time.doubleValue }
        }
        return nil
    }

    // MARK: The film on disk

    private static func save(_ frames: [CGImage], times: [Double], to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, frames.count, nil) else { return false }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 1]] as CFDictionary)
        for (frame, time) in zip(frames, times) {
            CGImageDestinationAddImage(destination, frame, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: time]] as CFDictionary)
        }
        return CGImageDestinationFinalize(destination)
    }

    /// The frames of a film Perch wrote, unpacked and ready to draw.
    static func load(_ url: URL) -> IconReel? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1, count <= mostFrames else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        var frames: [CGImage] = []
        var times: [Double] = []
        for index in 0..<count {
            guard let frame = autoreleasepool(invoking: { CGImageSourceCreateImageAtIndex(source, index, options) }), frame.width <= side, frame.height <= side else { return nil }
            frames.append(frame)
            times.append(delay(of: index, in: source) ?? 1 / rate)
        }
        return IconReel(frames: frames, times: times)
    }

    // MARK: Looking at pictures

    /// A picture whose shorter side is no longer than a frame's, so a long film never fills the memory.
    private static func shrunk(_ image: CGImage) -> CGImage? {
        let scale = min(1, CGFloat(side) / CGFloat(max(min(image.width, image.height), 1)), 1024 / CGFloat(max(image.width, image.height, 1)))
        let width = max(Int((CGFloat(image.width) * scale).rounded()), 1)
        let height = max(Int((CGFloat(image.height) * scale).rounded()), 1)
        guard let context = canvas(width, height) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    /// The picture on a small square of 64 by 64, four bytes to a pixel, the last of them how solid it is.
    private static func sample(_ image: CGImage) -> [UInt8] {
        let edge = 64
        var pixels = [UInt8](repeating: 0, count: edge * edge * 4)
        pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: edge * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: edge, height: edge))
        }
        return pixels
    }

    /// True when something behind the picture would show through it. Many opaque pictures still say
    /// they have transparency, so the pixels are asked and not the file.
    static func isClear(_ image: CGImage) -> Bool {
        if [CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) { return false }
        let pixels = sample(image)
        return stride(from: 3, to: pixels.count, by: 4).lazy.filter { pixels[$0] < 200 }.count >= 4
    }

    /// How far apart two pictures are: 0 for the same picture, 1 for black against white.
    static func difference(_ a: CGImage, _ b: CGImage) -> Double {
        let one = sample(a)
        let two = sample(b)
        let sum = zip(one, two).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(sum) / Double(one.count) / 255
    }

    /// The subject of a picture without what is behind it. Vision finds it, on this Mac.
    private static func withoutBackground(_ image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        guard (try? handler.perform([request])) != nil, let result = request.results?.first,
              let buffer = try? result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let cut = CIImage(cvPixelBuffer: buffer)
        return CIContext().createCGImage(cut, from: cut.extent)
    }

    /// Some frames of an icon side by side, on the grey of the dock, for whoever made it to look at.
    static func strip(_ made: MadeIcon, in folder: URL = folder) -> Data? {
        if made.moves { return load(folder.appendingPathComponent(film(of: made.name))).flatMap { strip($0.frames) } }
        return IconStudio.image(at: folder.appendingPathComponent(made.name)).flatMap { strip([$0]) }
    }

    static func strip(_ frames: [CGImage]) -> Data? {
        let edge = 128
        let count = min(frames.count, 6)
        let shown = (0..<count).map { frames[$0 * (frames.count - 1) / max(count - 1, 1)] }
        guard !shown.isEmpty, let context = canvas(edge * shown.count, edge) else { return nil }
        context.setFillColor(CGColor(gray: 0.16, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: edge * shown.count, height: edge))
        context.interpolationQuality = .high
        for (index, frame) in shown.enumerated() { context.draw(frame, in: CGRect(x: index * edge, y: 0, width: edge, height: edge)) }
        return context.makeImage().flatMap(png)
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

// MARK: Playing

/// The frames of a moving icon, unpacked.
final class IconReel: Sendable {
    let frames: [CGImage]
    /// When each frame goes, in seconds from the start.
    private let ends: [Double]
    var length: Double { ends.last ?? 0 }

    init(frames: [CGImage], times: [Double]) {
        self.frames = frames
        var sum = 0.0
        ends = times.map { time in
            sum += time
            return sum
        }
    }

    func frame(at time: Double) -> CGImage {
        frames[min(ends.firstIndex { time < $0 } ?? frames.count - 1, frames.count - 1)]
    }
}

/// The films that played last, unpacked. They go when none has played for a while: one can hold 31 MB.
@MainActor
final class IconReels {
    static let shared = IconReels()
    private var reels: [String: IconReel] = [:]
    private var recent: [String] = []
    private var sweep: DispatchWorkItem?

    private init() {}

    func reel(for url: URL) async -> IconReel? {
        let name = url.lastPathComponent
        if let known = reels[name] {
            keep(name, known)
            return known
        }
        guard let made = await Task.detached(priority: .userInitiated, operation: { IconFilm.load(url) }).value else { return nil }
        keep(name, made)
        return made
    }

    private func keep(_ name: String, _ reel: IconReel) {
        reels[name] = reel
        recent.removeAll { $0 == name }
        recent.append(name)
        while recent.count > 3 { reels[recent.removeFirst()] = nil }
        sweep?.cancel()
        let work = DispatchWorkItem {
            MainActor.assumeIsolated {
                IconReels.shared.reels.removeAll()
                IconReels.shared.recent.removeAll()
            }
        }
        sweep = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: work)
    }
}

/// The picture of an app or folder in the dock. One with a film plays it once when the pointer
/// comes to it, to the end even when the pointer has left, and rests on its first frame.
struct MovingIcon: View {
    let path: String
    let image: NSImage
    let hovering: Bool
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var studio = IconStudio.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reel: IconReel?
    @State private var started = Date.distantPast
    @State private var run: Task<Void, Never>?

    var body: some View {
        ZStack {
            if let reel {
                // Redrawn only while it plays, a few seconds at a time.
                TimelineView(.animation(minimumInterval: 1 / 60)) { moment in
                    Image(decorative: reel.frame(at: moment.date.timeIntervalSince(started)), scale: 1)
                        .resizable()
                        .interpolation(.high)
                }
                .transition(.identity)
            } else {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .transition(.identity)
            }
        }
        .onChange(of: hovering) { _, now in
            // A pointer that only passes by starts nothing. A film that plays goes on to its end.
            if now { play() } else if reel == nil { stop() }
        }
        // Another icon, or none: what was playing is not this app's picture any more.
        .onChange(of: model.film(for: path)) { _, _ in stop() }
        .onDisappear(perform: stop)
    }

    private func play() {
        guard run == nil, studio.motion, !reduceMotion, let film = model.film(for: path) else { return }
        run = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            guard let made = await IconReels.shared.reel(for: film), !Task.isCancelled else {
                if !Task.isCancelled { run = nil }
                return
            }
            started = Date()
            reel = made
            try? await Task.sleep(for: .seconds(made.length))
            guard !Task.isCancelled else { return }
            reel = nil
            run = nil
        }
    }

    private func stop() {
        run?.cancel()
        run = nil
        reel = nil
    }
}
