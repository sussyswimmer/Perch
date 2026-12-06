import AppKit
import AVFoundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Makes pictures and videos smaller. The result is a new file beside the original, which is
// never changed.

@MainActor
final class MediaTools: ObservableObject {
    static let shared = MediaTools()

    enum Quality: String, CaseIterable, Identifiable {
        case small, medium, high
        var id: String { rawValue }
        var title: String {
            switch self {
            case .small: return "Smallest"
            case .medium: return "Balanced"
            case .high: return "Best quality"
            }
        }
        var preset: String {
            switch self {
            case .small: return AVAssetExportPreset960x540
            case .medium: return AVAssetExportPreset1280x720
            case .high: return AVAssetExportPreset1920x1080
            }
        }
        var jpeg: Double {
            switch self {
            case .small: return 0.45
            case .medium: return 0.65
            case .high: return 0.82
            }
        }
        var longSide: Int {
            switch self {
            case .small: return 1600
            case .medium: return 2400
            case .high: return 4096
            }
        }
    }

    struct Result: Identifiable, Equatable {
        let id = UUID()
        let name: String
        let before: Int64
        let after: Int64
        let url: URL?
        let problem: String?

        /// How much smaller it became, in words.
        var summary: String {
            let saved: Double = 1 - Double(after) / Double(max(1, before))
            return "\(DiskSize.text(before)) → \(DiskSize.text(after)), \(Fmt.percent(saved)) smaller"
        }
    }

    @Published var quality: Quality = .medium
    @Published private(set) var results: [Result] = []
    @Published private(set) var working: String?
    private var queue: [URL] = []

    private init() {}

    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .movie]
        panel.prompt = "Compress"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        add(panel.urls)
    }

    func add(_ urls: [URL]) {
        queue.append(contentsOf: urls)
        next()
    }

    private func next() {
        guard working == nil, !queue.isEmpty else { return }
        let url = queue.removeFirst()
        working = url.lastPathComponent
        let quality = quality
        let type = UTType(filenameExtension: url.pathExtension)
        Task.detached(priority: .userInitiated) {
            let result: Result
            if type?.conforms(to: .movie) == true || type?.conforms(to: .audiovisualContent) == true {
                result = await Self.video(url, quality)
            } else {
                result = Self.image(url, quality)
            }
            await MainActor.run {
                let tools = MediaTools.shared
                tools.results.insert(result, at: 0)
                tools.results = Array(tools.results.prefix(12))
                tools.working = nil
                tools.next()
            }
        }
    }

    private nonisolated static func size(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    /// A name beside the original that no file has yet.
    private nonisolated static func target(_ url: URL, ext: String) -> URL {
        let base = url.deletingPathExtension().lastPathComponent + " small"
        let folder = url.deletingLastPathComponent()
        var candidate = folder.appendingPathComponent(base).appendingPathExtension(ext)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent(base + " " + String(number)).appendingPathExtension(ext)
            number += 1
        }
        return candidate
    }

    private nonisolated static func image(_ url: URL, _ quality: Quality) -> Result {
        let before = size(url)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: "It could not be read as a picture.")
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: quality.longSide,
        ]
        guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: "It could not be read as a picture.")
        }
        // A picture with see-through parts stays PNG; the rest becomes JPEG, which is far smaller.
        let alpha = ![CGImageAlphaInfo.none, .noneSkipFirst, .noneSkipLast].contains(picture.alphaInfo)
        let out = target(url, ext: alpha ? "png" : "jpg")
        let kind = (alpha ? UTType.png : UTType.jpeg).identifier as CFString
        guard let writer = CGImageDestinationCreateWithURL(out as CFURL, kind, 1, nil) else {
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: "The folder cannot be written to.")
        }
        CGImageDestinationAddImage(writer, picture, [kCGImageDestinationLossyCompressionQuality: quality.jpeg] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else {
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: "The smaller picture could not be written.")
        }
        let after = size(out)
        if after >= before, before > 0 {
            try? FileManager.default.removeItem(at: out)
            return Result(name: url.lastPathComponent, before: before, after: before, url: nil, problem: "It is already as small as this setting makes it.")
        }
        return Result(name: url.lastPathComponent, before: before, after: after, url: out, problem: nil)
    }

    private nonisolated static func video(_ url: URL, _ quality: Quality) async -> Result {
        let before = size(url)
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: quality.preset) else {
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: "This kind of video cannot be made smaller here.")
        }
        let out = target(url, ext: "mp4")
        export.outputURL = out
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        await export.export()
        guard export.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            return Result(name: url.lastPathComponent, before: before, after: 0, url: nil, problem: export.error?.localizedDescription ?? "The video could not be written.")
        }
        let after = size(out)
        if after >= before, before > 0 {
            try? FileManager.default.removeItem(at: out)
            return Result(name: url.lastPathComponent, before: before, after: before, url: nil, problem: "It is already as small as this setting makes it.")
        }
        return Result(name: url.lastPathComponent, before: before, after: after, url: out, problem: nil)
    }

    func showDemo() {
        results = [
            Result(name: "Screen Recording.mov", before: 184_000_000, after: 21_400_000, url: URL(fileURLWithPath: "/tmp/a.mp4"), problem: nil),
            Result(name: "Team photo.png", before: 8_200_000, after: 940_000, url: URL(fileURLWithPath: "/tmp/b.jpg"), problem: nil),
        ]
    }
}
