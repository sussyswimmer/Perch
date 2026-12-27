import AVFoundation
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// --icon-film-check <dir>: draws small films, makes icons of them inside <dir>, and asks the
/// assistant's server its questions. Prints PASS or FAIL for each. No setting, app or icon of Perch
/// changes.
@MainActor
enum IconFilmCheck {
    nonisolated(unsafe) private static var failed = 0

    static func run() -> Bool {
        guard let directory = CommandLine.value(after: "--icon-film-check") else { return false }
        LayoutStore.shared.persists = false
        Task.detached {
            await films(in: URL(fileURLWithPath: directory, isDirectory: true))
            await server()
            names()
            codex()
            print(failed == 0 ? "All passed" : "\(failed) failed")
            exit(failed == 0 ? 0 : 1)
        }
        return true
    }

    nonisolated private static func check(_ ok: Bool, _ what: String) {
        print((ok ? "PASS  " : "FAIL  ") + what)
        if !ok { failed += 1 }
    }

    // MARK: Films

    nonisolated private static func films(in directory: URL) async {
        let files = FileManager.default
        let sources = directory.appendingPathComponent("sources", isDirectory: true)
        let icons = directory.appendingPathComponent("icons", isDirectory: true)
        let numbered = sources.appendingPathComponent("frames", isDirectory: true)
        try? files.createDirectory(at: numbered, withIntermediateDirectories: true)
        let earlier = IconFilm.filmed(in: icons).count

        // A disc that goes around once, on a solid square and on nothing.
        let solid = (0..<30).compactMap { drawing(Double($0) / 30, clear: false) }
        let clear = (0..<30).compactMap { drawing(Double($0) / 30, clear: true) }
        for (index, frame) in clear.enumerated() { _ = savePNG(frame, to: numbered.appendingPathComponent("frame-\(index + 1).png")) }
        let gif = sources.appendingPathComponent("disc.gif")
        let png = sources.appendingPathComponent("disc-animated.png")
        let long = sources.appendingPathComponent("long.gif")
        let still = sources.appendingPathComponent("still.png")
        let mp4 = sources.appendingPathComponent("disc.mp4")
        let text = sources.appendingPathComponent("text.gif")
        check(animated(solid, 0.1, .gif, gif) && animated(clear, 1.0 / 30, .png, png) && animated(solid + solid + solid, 0.1, .gif, long) && savePNG(solid[0], to: still), "test pictures written")
        let hasty = sources.appendingPathComponent("no-times.gif")
        let sixty = sources.appendingPathComponent("sixty.mp4")
        let uneven = sources.appendingPathComponent("uneven.mp4")
        let short = sources.appendingPathComponent("short.mp4")
        let double = (0..<60).compactMap { drawing(Double($0) / 60, clear: false) }
        check(animated(solid, 0, .gif, hasty), "test GIF without times written")
        check(await film(solid, mp4), "a film of 30 frames a second written")
        check(await film(double, sixty, rate: 60), "a film of 60 frames a second written")
        // It moves for half a second and then stands still, as a screen recording does.
        check(await film(Array(solid.prefix(16)), uneven, last: 5.9, until: 6), "a film with uneven frames written")
        check(await film(Array(solid.prefix(15)), short, until: 6), "a film that says it is longer than it is written")
        try? Data("not a picture".utf8).write(to: text)

        func make(_ url: URL, fps: Double? = nil) async -> MadeIcon? {
            do { return try await IconFilm.make(from: url, fps: fps, in: icons) } catch {
                print("      " + ((error as? IconFilm.Problem)?.text ?? error.localizedDescription))
                return nil
            }
        }
        func picture(_ made: MadeIcon) -> CGImage? { IconStudio.image(at: icons.appendingPathComponent(made.name)) }
        func reel(_ made: MadeIcon) -> IconReel? { IconFilm.load(icons.appendingPathComponent(IconFilm.film(of: made.name))) }

        let cases: [(String, URL, Int, Double, Bool)] = [
            ("GIF", gif, 30, 3.0, false), ("animated PNG", png, 30, 1.0, true), ("MP4", mp4, 30, 1.0, false), ("folder of pictures", numbered, 30, 1.0, true),
        ]
        for (what, url, frames, length, isClear) in cases {
            guard let made = await make(url, fps: url == numbered ? 30 : nil), let icon = picture(made), let reel = reel(made) else {
                check(false, what + " becomes an icon")
                continue
            }
            let timed = abs(made.frames - frames) <= 1 && abs(made.length - length) < 0.08
            check(made.moves && timed && !made.trimmed, "\(what): \(made.frames) frames in \(made.length) s")
            let sized = icon.width == IconFilm.stillSide && reel.frames[0].width == IconFilm.side
            check(sized && reel.frames.count == made.frames && abs(reel.length - made.length) < 0.05, "\(what): written and read back")
            // The corner is always clear. The middle is part of the square, and of nothing without one.
            let filled = middle(icon) > 250
            check(corner(icon) == 0 && filled == !isClear, isClear ? "\(what): keeps its own outline" : "\(what): cut to a rounded square")
            check(IconFilm.difference(icon, reel.frames[0]) < 0.02, what + ": rests on its first frame")
            check(IconFilm.difference(reel.frames[0], reel.frames[made.frames / 2]) > 0.02, what + ": its frames differ")
            if let strip = IconFilm.strip(made, in: icons) { try? strip.write(to: directory.appendingPathComponent("strip-" + url.lastPathComponent + ".png")) }
        }
        if let made = await make(long) {
            check(made.trimmed && abs(made.length - IconFilm.longest) < 0.05 && made.frames == 60, "9 seconds play 6: \(made.frames) frames")
        } else { check(false, "a long GIF becomes an icon") }
        if let made = await make(still) {
            check(!made.moves && made.length == 0 && !files.fileExists(atPath: icons.appendingPathComponent(IconFilm.film(of: made.name)).path), "a still picture has no film")
            IconFilm.remove(made.name, in: icons)
            check(!files.fileExists(atPath: icons.appendingPathComponent(made.name).path), "an icon can be removed")
        } else { check(false, "a still picture becomes an icon") }
        let before = (try? files.contentsOfDirectory(atPath: icons.path))?.count
        let empty = sources.appendingPathComponent("empty", isDirectory: true)
        try? files.createDirectory(at: empty, withIntermediateDirectories: true)
        let half = sources.appendingPathComponent("half.png")
        if let whole = try? Data(contentsOf: still) { try? whole.prefix(whole.count / 2).write(to: half) }
        for (what, url) in [("text", text), ("a missing file", sources.appendingPathComponent("none.png")), ("an empty folder", empty), ("half of a PNG", half)] {
            check(await make(url) == nil, what + " is refused")
        }
        check((try? files.contentsOfDirectory(atPath: icons.path))?.count == before, "nothing is left of what was refused")
        check(IconFilm.filmed(in: icons).count == earlier + 5, "the films are found again")

        let many = IconFilm.plan(Array(repeating: 1.0 / 60, count: 360))
        let sum: Double = many.picks.reduce(0) { $0 + $1.time }
        check(many.picks.count == IconFilm.mostFrames && abs(sum - 6) < 0.001 && !many.trimmed, "360 frames become 120 over the same 6 s")
        let one = IconFilm.plan([20, 1])
        check(one.picks.count == 1 && one.trimmed, "a first frame of 20 s is all there is time for")
        check(IconFilm.plan(Array(repeating: 1.0 / 60, count: 300)).picks.first?.index == 0, "the first of 300 frames stays")
        let fast = IconFilm.plan(Array(repeating: 1.0 / 120, count: 120))
        check(fast.picks.count == 120 && !fast.trimmed, "120 frames a second last a second")
        if let made = await make(hasty) {
            check(abs(made.length - 3) < 0.05, "a GIF without times plays ten a second")
        } else { check(false, "a GIF without times becomes an icon") }
        if let made = await make(sixty) {
            check(abs(made.frames - 30) <= 1 && abs(made.length - 1) < 0.08, "60 frames a second become 30: \(made.frames) in \(made.length) s")
            // The film has other colors than the drawings, all of its frames alike.
            let near = double.prefix(4).compactMap { DockModel.iconPicture($0, side: 512, cut: true) }
            if let icon = picture(made), near.count == 4 {
                let far = near.map { IconFilm.difference(icon, $0) }
                check(far[0] < far[1] && far[1] < far[2] && far[2] < far[3], "and the icon rests on the very first")
            }
        } else { check(false, "a film of 60 frames a second becomes an icon") }
        if let made = await make(short) {
            check(made.frames >= 10 && abs(made.length - 0.5) < 0.06, "a film ends with its last picture: \(made.frames) frames in \(made.length) s")
        } else { check(false, "a film that says it is longer than it is becomes an icon") }
        if let made = await make(uneven) {
            check(made.frames >= 10 && abs(made.length - 6) < 0.1, "a film that mostly stands still keeps its motion: \(made.frames) frames in \(made.length) s")
        } else { check(false, "a film with uneven frames becomes an icon") }
        let bare = sources.appendingPathComponent("still")
        try? files.removeItem(at: bare)
        try? files.copyItem(at: still, to: bare)
        check(await make(bare)?.moves == false, "a picture without an ending is read")
    }

    nonisolated private static func drawing(_ turn: Double, clear: Bool) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        if !clear {
            context.setFillColor(CGColor(red: 0.1, green: 0.3, blue: 0.7, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
        }
        context.setFillColor(CGColor(red: 1, green: 0.8, blue: 0.2, alpha: 1))
        context.fillEllipse(in: CGRect(x: 256 + 130 * cos(turn * 2 * .pi) - 90, y: 256 + 130 * sin(turn * 2 * .pi) - 90, width: 180, height: 180))
        return context.makeImage()
    }

    nonisolated private static func animated(_ frames: [CGImage], _ time: Double, _ type: UTType, _ url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, frames.count, nil) else { return false }
        let properties = type == .gif
            ? [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: time]]
            : [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: time]]
        for frame in frames { CGImageDestinationAddImage(destination, frame, properties as CFDictionary) }
        return CGImageDestinationFinalize(destination)
    }

    nonisolated private static func film(_ frames: [CGImage], _ url: URL, rate: CMTimeScale = 30, last: Double? = nil, until end: Double? = nil) async -> Bool {
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return false }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 512, AVVideoHeightKey: 512])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 512, kCVPixelBufferHeightKey as String: 512,
        ])
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        for (index, frame) in frames.enumerated() {
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(5)) }
            var made: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made else { return false }
            CVPixelBufferLockBaseAddress(buffer, [])
            CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            )?.draw(frame, in: CGRect(x: 0, y: 0, width: 512, height: 512))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            var time = CMTime(value: CMTimeValue(index), timescale: rate)
            if let last, index == frames.count - 1 { time = CMTime(seconds: last, preferredTimescale: 600) }
            guard adaptor.append(buffer, withPresentationTime: time) else { return false }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: end.map { CMTime(seconds: $0, preferredTimescale: 600) } ?? CMTime(value: CMTimeValue(frames.count), timescale: rate))
        await writer.finishWriting()
        return writer.status == .completed
    }

    /// How solid one pixel of an icon is, 0 to 255.
    nonisolated private static func solid(_ image: CGImage, _ x: Int, _ y: Int) -> UInt8 {
        var pixel: [UInt8] = [0, 0, 0, 0]
        pixel.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.draw(image, in: CGRect(x: -x, y: -y, width: image.width, height: image.height))
        }
        return pixel[3]
    }

    nonisolated private static func corner(_ image: CGImage) -> UInt8 { solid(image, 2, 2) }
    nonisolated private static func middle(_ image: CGImage) -> UInt8 { solid(image, image.width / 2, image.height / 2) }

    // MARK: The assistant's server

    nonisolated private static func server() async {
        let server = AssistantServer(version: "1") { name, _ in
            AssistantReply(text: name, picture: name == "get_app_icon" ? Data([1, 2, 3]) : nil)
        }
        func ask(_ text: String) async -> [String: Any]? {
            guard let data = await server.answer(Data(text.utf8)), !data.contains(10) else { return nil }
            return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
        func result(_ text: String) async -> [String: Any] { await ask(text)?["result"] as? [String: Any] ?? [:] }
        func code(_ text: String) async -> Int { (await ask(text)?["error"] as? [String: Any])?["code"] as? Int ?? 0 }
        let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#

        check(await result(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)["protocolVersion"] as? String == "2025-06-18", "initialize keeps a version it knows")
        check(await result(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2099-01-01"}}"#)["protocolVersion"] as? String == AssistantServer.legacy[0], "initialize offers its newest for one it does not")
        check(await ask(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil, "a notification has no answer")
        check((await result(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#)["tools"] as? [Any])?.count == 4, "four tools")
        check(await result("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"server/discover\",\"params\":{\(meta)}}")["supportedVersions"] as? [String] == [AssistantServer.modern], "server/discover")
        check(await result("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{\(meta)}}")["resultType"] as? String == "complete", "tools/list without a handshake")
        check(await code(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2099-01-01"}}}"#) == -32022, "a version from the future is refused")
        check((await result(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_app_icon","arguments":{"app":"Safari"}}}"#)["content"] as? [Any])?.count == 2, "a tool answers with text and a picture")
        check(await code(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"other"}}"#) == -32602, "an unknown tool is refused")
        check(await code(#"{"jsonrpc":"2.0","id":1,"method":"other"}"#) == -32601, "an unknown method is refused")
        check(await code("other") == -32700, "a line that is not JSON is refused")
    }

    nonisolated private static func names() {
        let apps = [
            ("Safari", "/Applications/Safari.app"), ("Google Chrome", "/Applications/Google Chrome.app"), ("Google Drive", "/Applications/Google Drive.app"),
            ("Xcode", "/Applications/Xcode.app"), ("Visual Studio Code", "/Applications/Visual Studio Code.app"), ("Ghi chú", "/System/Applications/Notes.app"),
            ("Archive Utility", "/System/Library/CoreServices/Applications/Archive Utility.app"),
        ].map { AssistantApp(name: $0.0, path: $0.1) }
        for (asked, wanted) in [("safari", 0), ("Safari.app", 0), ("/Applications/Xcode.app/", 3), ("chrome", 1), ("code", 4), ("notes", 5), ("ghi chu", 5)] {
            check(AssistantApp.find(asked, in: apps) == .found(apps[wanted]), "\"" + asked + "\" is " + apps[wanted].name)
        }
        check(AssistantApp.find("google", in: apps) == .unclear([apps[1], apps[2]]), "\"google\" is two apps")
        check(AssistantApp.find("Arc", in: apps) == .unclear([apps[6]]), "\"Arc\" is not Archive Utility")
        check(AssistantApp.find("nothing", in: apps) == .unclear([]), "\"nothing\" is none")
        check(AssistantApp.find("~/Safari", in: apps) == .unclear([]), "a folder named like an app is not the app")
    }

    nonisolated private static func codex() {
        let path = "/Applications/Perch.app/Contents/MacOS/Perch"
        let mine = "model = \"a\"\n\n[mcp_servers.other]\ncommand = \"x\"\n"
        let both = CodexConfig.adding(path, to: mine) ?? ""
        check(both.hasPrefix(mine) && CodexConfig.command(in: both) == path && CodexConfig.command(in: mine) == nil, "Perch goes into config.toml after the rest")
        check(CodexConfig.adding(path, to: both) == both, "and not twice")
        check(CodexConfig.removing(from: both).trimmingCharacters(in: .newlines) == mine.trimmingCharacters(in: .newlines), "and comes out again")
        let middle = "[mcp_servers.perch]\ncommand = '/old'\nargs = [\n  \"--mcp\",\n]\n[mcp_servers.perch.env]\nA = \"1\"\n\n# mine\n[tui]\n"
        check(CodexConfig.command(in: middle) == "/old" && CodexConfig.removing(from: middle) == "\n# mine\n[tui]\n", "the comment of the next table stays")
        for text in ["mcp_servers = { }\n", "[mcp_servers]\nperch = { command = \"x\" }\n", "[mcp_servers]\nperch.command = \"x\"\n", "\"mcp_servers\" = { }"] {
            check(CodexConfig.adding(path, to: text) == nil, "left alone: " + text.replacingOccurrences(of: "\n", with: " "))
        }
        check(CodexConfig.adding(path, to: "[mcp_servers]\nother = { command = \"x\" }\n") != nil, "a server beside it is no hindrance")
        let told = "notes = \"\"\"\nWrite this:\n[mcp_servers.perch]\ncommand = \"/old\"\n\"\"\"\n"
        check(CodexConfig.removing(from: told) == told && CodexConfig.command(in: told) == nil && CodexConfig.adding(path, to: told)?.hasPrefix(told) == true,
              "a text that holds such a table stays whole")
        let open = "[mcp_servers.perch]\ncommand = \"/old\"\nargs = [\n  \"--mcp\",\n[tools]\nweb = true\n"
        check(CodexConfig.removing(from: open) == "[tools]\nweb = true\n", "a list of Perch's that never ends does not take the next table along")
    }
}
