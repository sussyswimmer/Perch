import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
import Glibc
private let stream = Int32(SOCK_STREAM.rawValue)
#else
import Darwin
private let stream = SOCK_STREAM
#endif
// Temporary: what Perch asks an AI service goes to the made-up one on this Mac (port 8099) instead.
final class TalkCarrier: URLProtocol, @unchecked Sendable {
    static let hosts: Set<String> = ["api.anthropic.com", "api.openai.com", "api.deepseek.com"]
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
@_cdecl("talk_begin") public func talkBegin() { _ = URLProtocol.registerClass(TalkCarrier.self) }
