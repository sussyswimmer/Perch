import AppKit
import ScreenCaptureKit
// Temporary: an app that takes pictures of the screen, to see what macOS does when it wants to ask first.
// Args: --log FILE, then in this order: content, picture:N (N at the same time), row:N (N one after the other), win:APP, wait:SECONDS
var steps = Array(CommandLine.arguments.dropFirst()), log = "/dev/null"
if steps.first == "--log" { log = steps[1]; steps.removeFirst(2) }
if !FileManager.default.fileExists(atPath: log) { FileManager.default.createFile(atPath: log, contents: nil) }
let out = FileHandle(forWritingAtPath: log); out?.seekToEndOfFile()
let clock = DateFormatter(); clock.dateFormat = "HH:mm:ss.SSS"; let lock = NSLock()
func say(_ s: String) { lock.lock(); out?.write((clock.string(from: Date()) + " " + s + "\n").data(using: .utf8)!); lock.unlock() }
func words(_ e: Error) -> String { let n = e as NSError; return "\(n.domain) \(n.code) \(n.localizedDescription.prefix(120))" }
func timed<T>(_ name: String, _ work: @escaping () async throws -> T) async -> T? {
    let t = Date(); say("BEGIN \(name)")
    do { let r = try await work(); say("END \(name) worked after \(Int(Date().timeIntervalSince(t) * 1000)) ms"); return r } catch { say("END \(name) refused after \(Int(Date().timeIntervalSince(t) * 1000)) ms: \(words(error))"); return nil }
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
Task {
    say("allowed \(CGPreflightScreenCaptureAccess()), steps \(steps.joined(separator: " "))")
    var held: SCShareableContent?, count = 0
    for s in steps {
        let p = s.split(separator: ":").map(String.init)
        switch p[0] {
        case "content": count += 1; let n = count; Task { _ = await timed("content \(n)") { try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false).windows.count } }
        case "picture":
            for _ in 0..<Int(p[1])! {
                count += 1; let n = count
                Task {
                    guard let c = await timed("content for \(n)", { try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) }), let d = c.displays.first else { return }
                    let set = SCStreamConfiguration(); set.width = 320; set.height = 180
                    _ = await timed("picture \(n)") { try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingWindows: []), configuration: set) }
                }
            }
        case "win": // win:APP : each window of that app by itself, wherever it is
            guard let c = await timed("content for \(p[1])", { try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) }) else { break }
            for w in c.windows where w.owningApplication?.applicationName == p[1] && w.windowLayer == 0 && w.frame.width >= 120 && w.frame.height >= 80 && !(w.title ?? "").isEmpty {
                Task { let set = SCStreamConfiguration(); set.width = 320; set.height = 180; _ = await timed("window \(w.title ?? "") on screen \(w.isOnScreen)") { try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: set) } }
            }
        case "row":
            guard let c = await timed("content for the row", { try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) }), let d = c.displays.first else { break }
            let set = SCStreamConfiguration(); set.width = 320; set.height = 180; var good = 0
            for n in 1...Int(p[1])! { if (try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: d, excludingWindows: []), configuration: set)) != nil { good += 1 }; if n % 10 == 0 { say("\(n) in a row, \(good) came") } }
        case "wait": try? await Task.sleep(nanoseconds: UInt64(Double(p[1])! * 1e9))
        default: say("? \(s)")
        }
    }
    say("all steps begun"); _ = held; held = nil
}
app.run()
