import AppKit
import ApplicationServices
import ScreenCaptureKit

/// Temporary, for one test on a Mac, never merged: says what Perch sees and what its pictures cost.
@MainActor
enum SmallMeasure {
    static func start() {
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("perch.measure"), object: nil, queue: .main) { note in
            let words = (note.object as? String ?? "").split(separator: " ", maxSplits: 1).map(String.init)
            MainActor.assumeIsolated { run(words.first ?? "", words.count > 1 ? words[1] : "") }
        }
        log("ready " + String(getpid()))
    }

    nonisolated static func log(_ words: String) {
        let time = String(format: "%.3f", Date().timeIntervalSince1970)
        let line = "\(time) \(words)\n"
        if let handle = FileHandle(forWritingAtPath: "/tmp/measure.txt") {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: URL(fileURLWithPath: "/tmp/measure.txt"))
        }
    }

    private static func run(_ what: String, _ rest: String) {
        switch what {
        case "start":
            DictationFocus.wake()
            log("start in \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")")
        case "say": Dictation.shared.measured(rest)
        case "focus": log("focus " + Dictation.focusSeen())
        case "front": log("front \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none") spaces=\(LayoutStore.shared.spaces.count) now=\(LayoutStore.shared.current) popover=\(DockUI.shared.popover ?? "none")")
        case "hand": Task { await hand() }
        case "memory": Task { await memory(rest) }
        case "mute":
            AppVolumes.shared.toggleMute(rest)
            log("muted " + AppVolumes.shared.muted.sorted().joined(separator: ","))
        case "sound": log("sound awake=\(Power.shared.awake) \(AppVolumes.shared.measured)")
        default: log("unknown " + what)
        }
    }

    // MARK: Space in a form

    private static func hand() async {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        let space: [SwoopStroke] = (try? SwoopStroke.read(" ")) ?? []
        let enter: [SwoopStroke] = (try? SwoopStroke.read("Return")) ?? []
        for name in ["none", "space", "return", "none", "space", "return"] {
            let keys: [SwoopStroke] = name == "none" ? [] : name == "space" ? space : enter
            let begun = Date()
            let found = await Task.detached { SwoopEyes.hand(pid: pid, pressing: keys) }.value
            let took = String(format: "%.3f", Date().timeIntervalSince(begun))
            let role = found.focus?.role ?? "none"
            let form = found.form == nil ? "no" : "yes"
            log("hand \(name) \(took) s role=\(role) form=\(form) silent=\(found.silent)")
        }
        log("hand END")
    }

    // MARK: What pictures cost

    private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let done = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return done == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    private static let count = 60

    private static func memory(_ kind: String) async {
        let display = CGMainDisplayID()
        log("memory " + kind + " before " + String(footprint()))
        let begun = Date()
        switch kind {
        case "capture":
            for step in 1...count {
                _ = await Screenshotter.grab(display: display, rect: nil, scale: 1, hiding: [], pointer: true)
                mark(kind, step)
            }
        case "jpeg":
            for step in 1...count {
                if let image = await Screenshotter.grab(display: display, rect: nil, scale: 1, hiding: [], pointer: true) { _ = await Task.detached { SwoopEyes.jpeg(image, width: 1707, height: 960) }.value }
                mark(kind, step)
            }
        case "pool":
            for step in 1...count {
                if let image = await Screenshotter.grab(display: display, rect: nil, scale: 1, hiding: [], pointer: true) { _ = await Task.detached { autoreleasepool { SwoopEyes.jpeg(image, width: 1707, height: 960) } }.value }
                mark(kind, step)
            }
        case "one":
            if let image = await Screenshotter.grab(display: display, rect: nil, scale: 1, hiding: [], pointer: true) {
                for step in 1...count {
                    _ = await Task.detached { SwoopEyes.jpeg(image, width: 1707, height: 960) }.value
                    mark(kind, step)
                }
            }
        case "windows":
            for step in 1...count {
                _ = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                mark(kind, step)
            }
        case "loop", "whole":
            SwoopAim.known[.flash] = .pixels
            let world = SwoopHands(asks: false)
            var step = 0
            let run = SwoopRun(talk: SwoopTalk(model: kind == "loop" ? .opus : .flash, asks: false, aim: .pixels), key: "none", world: world) { request in
                step += 1
                await mark(kind, step)
                return await answer(request, step)
            }
            let ending = await run.go("Go on for ever")
            log("memory \(kind) ended \(ending)")
            world.finish()
        case "real":
            reals = 0
            Swoop.shared.ask("Go on for ever")
            for _ in 0..<600 where reals < count { try? await Task.sleep(for: .seconds(0.2)) }
        default: break
        }
        let took = Int(Date().timeIntervalSince(begun))
        log("memory \(kind) PEAK \(footprint()) after \(took) s")
        for _ in 0..<4 {
            try? await Task.sleep(for: .seconds(4))
            log("memory " + kind + " rest " + String(footprint()))
        }
        log("memory " + kind + " END")
    }

    private static func mark(_ kind: String, _ step: Int) {
        if step % 10 == 0 { log("memory " + kind + " step " + String(step) + " " + String(footprint())) }
    }

    /// How many answers the made-up service gave to the real Swoop.
    static var reals = 0

    static func answer(_ request: URLRequest, _ step: Int) -> (Data, HTTPURLResponse) {
        let text = "{\"id\":\"msg_\(step)\",\"type\":\"message\",\"role\":\"assistant\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"\",\"signature\":\"sig\"},{\"type\":\"tool_use\",\"id\":\"toolu_\(step)\",\"name\":\"mouse_move\",\"toolset_name\":\"computer\",\"input\":{\"coordinate\":[\(600 + step),400]}}],\"stop_reason\":\"tool_use\",\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}"
        return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: [:])!)
    }

    /// Asks a program on this Mac in place of the service, in one of several ways.
    static func real(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        reals += 1
        mark("real", reals)
        guard let way = UserDefaults.standard.string(forKey: "measure.way"), way != "none" else { return answer(request, reals) }
        var request = request
        request.url = URL(string: "http://localhost:8099/v1/messages")
        let data: Data
        let response: URLResponse
        switch way {
        case "each":
            let session = URLSession(configuration: .ephemeral)
            defer { session.finishTasksAndInvalidate() }
            (data, response) = try await session.data(for: request)
        case "own":
            (data, response) = try await own.data(for: request)
        case "upload":
            let body = request.httpBody ?? Data()
            request.httpBody = nil
            (data, response) = try await URLSession.shared.upload(for: request, from: body)
        default:
            (data, response) = try await URLSession.shared.data(for: request)
        }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    private static let own: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        return URLSession(configuration: settings)
    }()
}
