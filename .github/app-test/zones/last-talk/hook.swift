import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
import Glibc
private let stream = Int32(SOCK_STREAM.rawValue)
#else
import AppKit
import Darwin
private let stream = SOCK_STREAM
#endif
// Temporary: what Perch asks an AI service goes to the made-up one on this Mac (port 8099) instead.
final class TalkCarrier: URLProtocol, @unchecked Sendable {
    static let hosts: Set<String> = ["api.anthropic.com", "api.openai.com", "api.deepseek.com", "art.example"]
    private let lock = NSLock()
    private var fd: Int32 = -1
    private var over = false

    override class func canInit(with request: URLRequest) -> Bool { hosts.contains(request.url?.host ?? "") }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if body.isEmpty, let source = request.httpBodyStream {
            source.open()
            var part = [UInt8](repeating: 0, count: 65536)
            while true {
                let n = source.read(&part, maxLength: part.count)
                if n <= 0 { break }
                body.append(part, count: n)
            }
            source.close()
        }
        let url = request.url!
        var path = url.path.isEmpty ? "/" : url.path
        if let query = url.query { path += "?" + query }
        var head = (request.httpMethod ?? "GET") + " " + path + " HTTP/1.1\r\nHost: localhost\r\nX-Meant-For: " + url.host! + "\r\nConnection: close\r\nContent-Length: " + String(body.count) + "\r\n"
        for (name, value) in request.allHTTPHeaderFields ?? [:] where !["content-length", "host", "connection"].contains(name.lowercased()) { head += name + ": " + value + "\r\n" }
        let all = Data((head + "\r\n").utf8) + body
        #if os(Linux)
        let tell: (@escaping @Sendable () -> Void) -> Void = { $0() }
        #else
        let loop = CFRunLoopGetCurrent()!
        let mode = (RunLoop.current.currentMode ?? .default).rawValue as CFString
        let tell: (@escaping @Sendable () -> Void) -> Void = { work in
            CFRunLoopPerformBlock(loop, mode, work)
            CFRunLoopWakeUp(loop)
        }
        #endif
        Thread.detachNewThread { self.carry(all, url, tell) }
    }

    override func stopLoading() {
        lock.lock(); over = true
        if fd >= 0 { _ = shutdown(fd, Int32(SHUT_RDWR)) }
        lock.unlock()
    }

    private func carry(_ all: Data, _ url: URL, _ tell: (@escaping @Sendable () -> Void) -> Void) {
        let made = socket(AF_INET, stream, 0)
        #if !os(Linux)
        var quiet: Int32 = 1 // a connection given up in the middle must not end Perch
        setsockopt(made, SOL_SOCKET, SO_NOSIGPIPE, &quiet, socklen_t(MemoryLayout<Int32>.size))
        #endif
        var place = sockaddr_in()
        place.sin_family = sa_family_t(AF_INET)
        place.sin_port = UInt16(8099).bigEndian
        place.sin_addr.s_addr = inet_addr("127.0.0.1")
        let joined = withUnsafePointer(to: &place) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(made, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        lock.lock(); fd = made; let gone = over; lock.unlock()
        func fail(_ why: URLError.Code) { tell { self.client?.urlProtocol(self, didFailWithError: URLError(why)) } }
        guard joined == 0, !gone else { close(made); if !gone { fail(.cannotConnectToHost) }; return }
        var sent = 0
        all.withUnsafeBytes { raw in
            while sent < all.count {
                let n = send(made, raw.baseAddress! + sent, all.count - sent, 0)
                if n <= 0 { break }
                sent += n
            }
        }
        var got = Data(), begun = false
        var part = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = recv(made, &part, part.count, 0)
            if n <= 0 { break }
            got.append(part, count: n)
            if !begun {
                guard let end = got.range(of: Data("\r\n\r\n".utf8)) else { continue }
                let lines = String(decoding: got[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                var fields: [String: String] = [:]
                for line in lines.dropFirst() { if let colon = line.firstIndex(of: ":") { fields[String(line[..<colon])] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces) } }
                let code = Int(lines[0].split(separator: " ").dropFirst().first ?? "0") ?? 0
                let answer = HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1", headerFields: fields)!
                tell { self.client?.urlProtocol(self, didReceive: answer, cacheStoragePolicy: .notAllowed) }
                begun = true
                got = Data(got[end.upperBound...])
            }
            if !got.isEmpty {
                let piece = got
                got = Data()
                tell { self.client?.urlProtocol(self, didLoad: piece) }
            }
        }
        lock.lock(); let ended = over; fd = -1; lock.unlock()
        close(made)
        guard !ended else { return }
        if begun { tell { self.client?.urlProtocolDidFinishLoading(self) } } else { fail(.networkConnectionLost) }
    }
}
#if os(Linux)
@_cdecl("talk_begin") public func talkBegin() { _ = URLProtocol.registerClass(TalkCarrier.self) }
#else
@_cdecl("talk_begin") public func talkBegin() { _ = URLProtocol.registerClass(TalkCarrier.self); TalkTrace.begin() }
/// What happens to the windows of Perch, how long its main thread stands still, where a field has its letters.
enum TalkTrace {
    nonisolated(unsafe) static let lines = fopen("/tmp/trace.txt", "a")
    nonisolated(unsafe) static let stalls = fopen("/tmp/stalls.txt", "a")
    static let lock = NSLock()
    static func now() -> Double { Date().timeIntervalSince1970 }
    static func write(_ file: UnsafeMutablePointer<FILE>?, _ text: String) {
        lock.lock(); defer { lock.unlock() }
        guard let file else { return }
        fputs(text + "\n", file); fflush(file)
    }
    static func say(_ text: String) { write(lines, String(format: "%.3f ", now()) + text) }
    @MainActor static func isLauncher(_ window: NSWindow) -> Bool { Int(window.frame.width) == 870 && Int(window.frame.height) == 610 }
    @MainActor static func name(_ object: Any?) -> String {
        guard let window = object as? NSWindow else { return "no window" }
        return isLauncher(window) ? "THE LAUNCHER" : "“\(window.title)” \(Int(window.frame.width))x\(Int(window.frame.height))"
    }
    static func stack() -> String {
        Thread.callStackSymbols.dropFirst(2).compactMap { line -> String? in
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            return parts.count > 3 && parts[1] == "Perch" ? String(parts[3]) : nil
        }.prefix(5).joined(separator: " < ")
    }
    static func swap(_ old: Selector, _ mine: Selector) {
        guard let a = class_getInstanceMethod(NSWindow.self, old), let b = class_getInstanceMethod(NSWindow.self, mine) else { say("no \(old)"); return }
        method_exchangeImplementations(a, b)
    }
    static func begin() {
        swap(#selector(NSWindow.orderOut(_:)), #selector(NSWindow.talk_orderOut(_:)))
        swap(#selector(NSWindow.makeKeyAndOrderFront(_:)), #selector(NSWindow.talk_front(_:)))
        let center = NotificationCenter.default
        func hear(_ name: Notification.Name, _ words: String) { center.addObserver(forName: name, object: nil, queue: nil) { note in MainActor.assumeIsolated { say(words + " " + (note.object is NSWindow ? TalkTrace.name(note.object) : "")) } } }
        hear(NSWindow.didBecomeKeyNotification, "the keyboard goes to"); hear(NSWindow.didResignKeyNotification, "the keyboard leaves")
        hear(NSApplication.didBecomeActiveNotification, "Perch becomes the active app"); hear(NSApplication.didResignActiveNotification, "Perch is no longer the active app")
        DispatchQueue.main.async {
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil) { note in
                say("in front: " + ((note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.localizedName ?? "?"))
            }
            Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in
                // /tmp/nap makes the main thread stand still once, to see that this is noticed.
                if access("/tmp/nap", F_OK) == 0 { unlink("/tmp/nap"); usleep(600_000) }
                MainActor.assumeIsolated { fields() }
                // /tmp/asksong: what Perch itself hears from the player.
                if access("/tmp/asksong", F_OK) == 0 {
                    unlink("/tmp/asksong"); var wrong: NSDictionary?
                    let said = NSAppleScript(source: "tell application id \"com.spotify.client\" to return (name of current track) & \", \" & (player state as text)")?.executeAndReturnError(&wrong).stringValue
                    try? (said ?? "nothing: \(wrong ?? [:])").write(toFile: "/tmp/heard.txt", atomically: true, encoding: .utf8)
                }
            }
        }
        Thread.detachNewThread { watch() }
    }
    /// While /tmp/stall is there: how late the main thread answers. /tmp/busy is there while it does not.
    static func watch() {
        while true {
            guard access("/tmp/stall", F_OK) == 0 else { usleep(100_000); continue }
            let begun = now(), answered = DispatchSemaphore(value: 0)
            DispatchQueue.main.async { answered.signal() }
            if answered.wait(timeout: .now() + 0.3) == .timedOut { close(open("/tmp/busy", O_CREAT | O_WRONLY, 0o644)); answered.wait(); unlink("/tmp/busy") }
            let took = now() - begun
            if took > 0.03 { write(stalls, String(format: "%.3f %.3f", begun, took)) }
            usleep(8_000)
        }
    }
    /// While /tmp/fields is there: the field for the words in the screenshot editor, and where its letters begin.
    @MainActor static func fields() {
        guard access("/tmp/fields", F_OK) == 0 else { return }
        for window in NSApp.windows where window.title == "Annotate Screenshot" {
            guard let editor = window.firstResponder as? NSTextView, let field = editor.delegate as? NSTextField else { continue }
            func at(_ view: NSView, _ r: CGRect) -> String { let f = view.convert(r, to: nil); return String(format: "%.2f,%.2f %.2fx%.2f", f.minX, window.frame.height - f.maxY, f.width, f.height) }
            var text = "FIELD “\(field.stringValue)” field \(at(field, field.bounds)), editor \(at(editor, editor.bounds)), inset \(editor.textContainerInset), origin \(editor.textContainerOrigin), padding \(editor.textContainer?.lineFragmentPadding ?? -1), baseline from top \(field.firstBaselineOffsetFromTop)"
            if let layout = editor.textLayoutManager {
                layout.enumerateTextLayoutFragments(from: layout.documentRange.location, options: []) { part in
                    text += ", TextKit 2 part \(part.layoutFragmentFrame), line \(part.textLineFragments.first?.typographicBounds ?? .zero), first letter \(part.textLineFragments.first?.glyphOrigin ?? .zero)"; return false
                }
            } else if let layout = editor.layoutManager, layout.numberOfGlyphs > 0 { text += ", TextKit 1 line \(layout.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil)), first letter \(layout.location(forGlyphAt: 0))" }
            say(text)
        }
    }
}
extension NSWindow {
    @objc dynamic func talk_orderOut(_ sender: Any?) {
        if TalkTrace.isLauncher(self), isVisible { TalkTrace.say("THE LAUNCHER GOES AWAY, by " + TalkTrace.stack()) }
        talk_orderOut(sender)
    }
    @objc dynamic func talk_front(_ sender: Any?) {
        if TalkTrace.isLauncher(self) { TalkTrace.say("the launcher takes the keyboard, by " + TalkTrace.stack()) }
        talk_front(sender)
    }
}
#endif
