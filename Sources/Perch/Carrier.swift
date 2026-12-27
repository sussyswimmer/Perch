import AppKit
import CoreImage
import ImageIO
import Network
import SwiftUI
import SystemConfiguration
import UniformTypeIdentifiers

// Carrier: pictures from a phone to this Mac over the local network. Perch serves one small page;
// the phone opens it from a code on the screen, picks pictures, and each one is saved here and
// shown arriving. It is off until it is switched on, because it opens a port on the network.

@MainActor
final class Carrier: ObservableObject {
    static let shared = Carrier()
    nonisolated static let port = 47626

    @AppStorage("carrier.enabled") var enabled = false
    @AppStorage("carrier.effect") var effect = true
    @AppStorage("carrier.shelf") var toShelf = true
    /// Empty means Pictures/Perch in the home folder, which macOS does not ask about.
    @AppStorage("carrier.folder") var folderPath = ""
    /// The code holds the number address of this Mac in place of its name.
    @AppStorage("carrier.byAddress") var byAddress = false
    @AppStorage("carrier.key") private var storedKey = ""

    @Published private(set) var listening = false
    @Published private(set) var problem: String?
    @Published private(set) var lastName: String?

    private var server: CarrierServer?
    private var generation = 0
    private var batches: [String] = []
    private var lastShown = Date.distantPast

    private init() {
        if storedKey.count < 32 { storedKey = Self.newKey() }
    }

    /// The secret in the link. Without it the server answers nothing but a refusal.
    var key: String { storedKey }

    var folder: URL {
        folderPath.isEmpty
            ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Perch", isDirectory: true)
            : URL(fileURLWithPath: folderPath, isDirectory: true)
    }

    var folderName: String {
        folderPath.isEmpty ? "Pictures, Perch" : FileManager.default.displayName(atPath: folderPath)
    }

    /// The link the phone opens, or nil when this Mac has no name or address on a network.
    var link: String? {
        let host = byAddress ? Self.address() : Self.localName().map { $0 + ".local" }
        return host.map { "http://" + $0 + ":" + String(Self.port) + "/?k=" + key }
    }

    static var pages: URL {
        Bundle.main.resourceURL?.appendingPathComponent("Carrier", isDirectory: true)
            ?? URL(fileURLWithPath: "Resources/Carrier", isDirectory: true)
    }

    static var macName: String { Host.current().localizedName ?? "this Mac" }

    /// Starts or stops the server to match the setting.
    func apply() {
        if enabled {
            if let server {
                server.update(key: key, folder: folder, look: PortalStyle.look)
            } else {
                start()
            }
        } else if server != nil {
            generation += 1
            server?.stop()
            server = nil
            listening = false
            problem = nil
        }
    }

    /// Perch quits. Nothing of a picture that is still coming stays behind.
    func quit() { server?.stop("Perch was closed on the Mac. Try again when it is open.", wait: true) }

    private func start() {
        generation += 1
        let mine = generation
        let server = CarrierServer(
            key: key, folder: folder, pages: Self.pages, macName: Self.macName, look: PortalStyle.look,
            onState: { ok, problem in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard Carrier.shared.generation == mine else { return }
                        Carrier.shared.listening = ok
                        Carrier.shared.problem = problem
                    }
                }
            },
            onArrival: { arrival in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { Carrier.shared.arrived(arrival) }
                }
            }
        )
        self.server = server
        server.start(port: Self.port)
    }

    /// A new key. The page on a phone that has the old one stops working until the code is scanned again.
    func newCode() {
        storedKey = Self.newKey()
        server?.update(key: key, folder: folder)
        objectWillChange.send()
    }

    private func arrived(_ arrival: CarrierServer.Arrival) {
        lastName = arrival.file.lastPathComponent
        if toShelf { Shelf.shared.add(arrival.file) }
        // One arrival on the screen for all the pictures the phone sent together.
        guard !batches.contains(arrival.batch) else { return }
        batches.append(arrival.batch)
        if batches.count > 24 { batches.removeFirst() }
        // The whole screen is taken at most once in three seconds, however often a sender starts over.
        guard Date().timeIntervalSince(lastShown) > 3 else { return }
        lastShown = Date()
        if effect {
            CarrierOverlay.shared.play(file: arrival.file, count: arrival.count, style: PortalStyle(rawValue: arrival.style))
        } else {
            NoticeCenter.shared.post(.info(
                symbol: "photo.on.rectangle",
                title: arrival.count == 1 ? "Picture received" : String(arrival.count) + " pictures arriving",
                detail: arrival.file.lastPathComponent
            ))
        }
    }

    // MARK: Names, addresses, the code

    nonisolated static func newKey() -> String {
        // The system generator is a cryptographic one on macOS.
        (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    /// The name other devices on the network find this Mac by, without ".local".
    nonisolated static func localName() -> String? {
        guard let name = SCDynamicStoreCopyLocalHostName(nil) as String?, !name.isEmpty else { return nil }
        return name
    }

    /// The IPv4 address of this Mac on wifi or Ethernet.
    nonisolated static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var found: String?
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            found = String(cString: host)
            if name == "en0" { break }
        }
        return found
    }

    private static var codes: [String: CGImage] = [:]
    private static let codeContext = CIContext()

    /// The link as a QR code, one pixel for each module.
    static func code(_ text: String) -> CGImage? {
        if let made = codes[text] { return made }
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage, let image = codeContext.createCGImage(output, from: output.extent) else { return nil }
        codes = [text: image]
        return image
    }
}

// MARK: Server

/// A very small HTTP server for the one page and the pictures it sends. Everything runs on one
/// queue. A picture is written to a temporary file as it comes in, never held in memory.
final class CarrierServer: @unchecked Sendable {
    struct Arrival: Sendable {
        let file: URL
        let batch: String
        let count: Int
        /// The name of the arrival to play, the same one the phone was told.
        let style: String
    }

    static let pictureLimit: Int64 = 300 * 1024 * 1024
    /// The kinds of picture a phone sends. Nothing else is kept.
    private static let kinds: [UTType] = [.jpeg, .png, .heic, .heif, .gif, .webP]
    private static let fonts = ["/bricolage-grotesque.woff2", "/jetbrains-mono.woff2"]
    /// The film's lines on the page (Resources/Carrier/line-field.js).
    private static let lines = "/line-field.js"

    private final class Exchange {
        let connection: NWConnection
        var head = Data()
        var query: [String: String] = [:]
        var remaining: Int64 = 0
        /// What the phone is told when its picture is over, if the picture is not taken.
        var refusal: (status: Int, error: String)?
        var handle: FileHandle?
        var temp: URL?
        var timer: DispatchWorkItem?
        /// Ends an upload that takes too long in all, however steadily it drips.
        var limit: DispatchWorkItem?
        var host = ""
        init(_ connection: NWConnection) { self.connection = connection }
    }

    private let queue = DispatchQueue(label: "dev.perch.carrier")
    private let pages: URL
    private let macName: String
    private let onState: @Sendable (Bool, String?) -> Void
    private let onArrival: @Sendable (Arrival) -> Void
    // Read and written on the queue only.
    private var key: String
    private var folder: URL
    /// The arrival to play: the name of a PortalStyle, or "shuffle" for one picked for each batch.
    private var look: String
    private var looks: [(batch: String, style: String)] = []
    private var listener: NWListener?
    private var open: [ObjectIdentifier: Exchange] = [:]

    init(key: String, folder: URL, pages: URL, macName: String, look: String = PortalStyle.courier.rawValue,
         onState: @escaping @Sendable (Bool, String?) -> Void,
         onArrival: @escaping @Sendable (Arrival) -> Void) {
        self.key = key
        self.folder = folder
        self.look = look
        self.pages = pages
        self.macName = macName
        self.onState = onState
        self.onArrival = onArrival
    }

    func update(key: String, folder: URL, look: String? = nil) {
        queue.async {
            self.key = key
            self.folder = folder
            if let look { self.look = look }
        }
    }

    func start(port: Int) {
        queue.async {
            Self.sweep()
            let parameters = NWParameters.tcp
            // Only devices on the same network link, never the wider internet.
            parameters.acceptLocalOnly = true
            parameters.allowLocalEndpointReuse = true
            guard let number = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else {
                self.onState(false, "Port " + String(port) + " cannot be used.")
                return
            }
            do {
                let listener = try NWListener(using: parameters, on: number)
                listener.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready: self?.onState(true, nil)
                    case .failed(let error), .waiting(let error): self?.onState(false, Self.describe(error, port: port))
                    case .cancelled: self?.onState(false, nil)
                    default: break
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
                listener.start(queue: self.queue)
                self.listener = listener
            } catch {
                self.onState(false, "Perch could not listen on port " + String(port) + ".")
            }
        }
    }

    /// Ends every request at once and deletes what came of its picture. This is done here, because the server
    /// may be gone before a connection says that it was cancelled. A phone in the middle of a picture is told
    /// why it stops. With `wait` all of it is over when this returns, or a second has passed.
    func stop(_ why: String = "Carrier was switched off on the Mac. Try again when it is on.", wait: Bool = false) {
        let ending = DispatchGroup()
        queue.async(group: ending) {
            self.listener?.cancel()
            self.listener = nil
            for exchange in self.open.values {
                let sending = exchange.handle != nil
                self.close(exchange)
                guard sending else {
                    exchange.connection.cancel()
                    continue
                }
                ending.enter()
                self.respond(exchange, 503, error: why) { ending.leave() }
            }
        }
        if wait { _ = ending.wait(timeout: .now() + 1) }
    }

    private static func describe(_ error: NWError, port: Int) -> String {
        if case .posix(let code) = error, code == .EADDRINUSE {
            return "Another app uses port " + String(port) + ". Quit it, then turn this off and on."
        }
        return "Perch cannot listen on this network (" + error.localizedDescription + ")."
    }

    // MARK: One request

    private func accept(_ connection: NWConnection) {
        // A few places for each device, so one device cannot take them all.
        var host = ""
        if case .hostPort(let from, _) = connection.endpoint { host = "\(from)" }
        guard listener != nil, open.count < 24, open.values.filter({ $0.host == host }).count < 8 else {
            connection.cancel()
            return
        }
        let exchange = Exchange(connection)
        exchange.host = host
        open[ObjectIdentifier(exchange)] = exchange
        connection.stateUpdateHandler = { [weak self, weak exchange, weak connection] state in
            switch state {
            case .failed, .cancelled:
                if let self, let exchange { self.close(exchange) }
                // A connection that broke is ended here: what it still says for the request is dropped.
                if case .failed = state { connection?.cancel() }
            default: break
            }
        }
        connection.start(queue: queue)
        // The request line and the headers get eight seconds in all.
        touch(exchange, after: 8)
        readHead(exchange)
    }

    /// Lets go of a finished or broken request. A picture that did not arrive whole is deleted.
    private func close(_ exchange: Exchange) {
        exchange.timer?.cancel()
        exchange.timer = nil
        exchange.limit?.cancel()
        exchange.limit = nil
        try? exchange.handle?.close()
        exchange.handle = nil
        if let temp = exchange.temp { try? FileManager.default.removeItem(at: temp) }
        exchange.temp = nil
        open[ObjectIdentifier(exchange)] = nil
    }

    /// False once the request was let go of. What still comes in for it is dropped.
    private func holds(_ exchange: Exchange) -> Bool { open[ObjectIdentifier(exchange)] != nil }

    /// A connection that sends nothing for half a minute is dropped.
    private func touch(_ exchange: Exchange, after seconds: Double = 30) {
        exchange.timer?.cancel()
        let item = DispatchWorkItem { [weak exchange] in exchange?.connection.cancel() }
        exchange.timer = item
        queue.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func readHead(_ exchange: Exchange) {
        exchange.connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, complete, error in
            guard let self, self.holds(exchange) else { return }
            if let data { exchange.head.append(data) }
            if let end = exchange.head.range(of: Data("\r\n\r\n".utf8)) {
                let text = String(decoding: exchange.head.subdata(in: exchange.head.startIndex..<end.lowerBound), as: UTF8.self)
                let rest = exchange.head.subdata(in: end.upperBound..<exchange.head.endIndex)
                exchange.head = Data()
                self.touch(exchange)
                self.route(exchange, head: text, rest: rest)
            } else if error != nil || complete || exchange.head.count > 32 * 1024 {
                exchange.connection.cancel()
            } else {
                self.readHead(exchange)
            }
        }
    }

    private func route(_ exchange: Exchange, head: String, rest: Data) {
        let lines = head.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        guard parts.count >= 2, let target = URLComponents(string: "http://perch" + String(parts[1])) else {
            return respond(exchange, 400, error: "Perch did not understand that request.")
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        var query: [String: String] = [:]
        for item in target.queryItems ?? [] { query[item.name] = item.value ?? "" }
        exchange.query = query
        let allowed = Self.same(query["k"] ?? "", key)
        let html = "text/html; charset=utf-8"

        switch (String(parts[0]), target.path) {
        case ("GET", "/"), ("GET", "/index.html"):
            guard allowed else { return respond(exchange, 403, type: html, body: Data(Self.refusal.utf8)) }
            guard var page = try? String(contentsOf: pages.appendingPathComponent("index.html"), encoding: .utf8) else {
                return respond(exchange, 500, error: "The Carrier page is missing from this copy of Perch.")
            }
            page = page.replacingOccurrences(of: "__KEY__", with: key)
            page = page.replacingOccurrences(of: "__MAC__", with: Self.escaped(macName))
            page = page.replacingOccurrences(of: "__LIMIT__", with: String(Self.pictureLimit))
            respond(exchange, 200, type: html, body: Data(page.utf8))
        case ("GET", "/manifest.webmanifest"):
            guard allowed else { return respond(exchange, 403, error: "This code is old.") }
            let manifest: [String: Any] = [
                "name": "Perch Carrier", "short_name": "Carrier", "start_url": "/?k=" + key, "scope": "/",
                "display": "standalone", "background_color": "#1c1c1c", "theme_color": "#1c1c1c",
                "icons": [["src": "/icon.png", "sizes": "512x512", "type": "image/png"]],
            ]
            respond(exchange, 200, type: "application/manifest+json", body: (try? JSONSerialization.data(withJSONObject: manifest)) ?? Data())
        case ("GET", "/icon.png"):
            respond(exchange, 200, type: "image/png", body: CarrierBird.icon(side: 512) ?? Data(), cache: true)
        case ("GET", let path) where Self.fonts.contains(path):
            guard let font = try? Data(contentsOf: pages.appendingPathComponent(String(path.dropFirst()))) else {
                return respond(exchange, 404, error: "Not here.")
            }
            respond(exchange, 200, type: "font/woff2", body: font, cache: true)
        case ("GET", Self.lines):
            guard let script = try? Data(contentsOf: pages.appendingPathComponent(String(Self.lines.dropFirst()))) else {
                return respond(exchange, 404, error: "Not here.")
            }
            respond(exchange, 200, type: "text/javascript; charset=utf-8", body: script, cache: true)
        case ("GET", "/hello"):
            guard allowed else { return respond(exchange, 403, error: "This code is old.") }
            respond(exchange, 200, json: ["mac": macName, "style": look])
        case ("POST", "/send"):
            let length = headers["content-length"].flatMap({ Int64($0) }) ?? 0
            guard allowed else { return refuse(exchange, 403, "This code is old.", length: length, rest) }
            guard length > 0 else { return respond(exchange, 411, error: "The picture came without a size.") }
            guard length <= Self.pictureLimit else {
                return respond(exchange, 413, error: "That picture is larger than 300 MB.")
            }
            let room = (try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage
            if let room, room < length + 1_000_000_000 {
                return refuse(exchange, 507, "This Mac is almost out of disk space.", length: length, rest)
            }
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent("perch-carrier-" + UUID().uuidString)
            guard FileManager.default.createFile(atPath: temp.path, contents: nil), let handle = try? FileHandle(forWritingTo: temp) else {
                return refuse(exchange, 500, "This Mac could not keep the picture.", length: length, rest)
            }
            exchange.temp = temp
            exchange.handle = handle
            exchange.remaining = length
            // The whole picture has to come at 50 KB a second or faster, so a slow sender cannot hold a place.
            let limit = DispatchWorkItem { [weak exchange] in exchange?.connection.cancel() }
            exchange.limit = limit
            queue.asyncAfter(deadline: .now() + 60 + Double(length) / 50_000, execute: limit)
            take(exchange, rest)
        default:
            respond(exchange, 404, error: "Not here.")
        }
    }

    /// Says no to a picture when all of it has come, and drops it on the way. A phone does not hear the answer
    /// while it still sends, and its page would wait for ever. Two minutes at most, so it holds no place for long.
    private func refuse(_ exchange: Exchange, _ status: Int, _ error: String, length: Int64, _ rest: Data) {
        guard length > 0, length <= Self.pictureLimit else { return respond(exchange, status, error: error) }
        exchange.refusal = (status, error)
        exchange.remaining = length
        let limit = DispatchWorkItem { [weak exchange] in exchange?.connection.cancel() }
        exchange.limit = limit
        queue.asyncAfter(deadline: .now() + 120, execute: limit)
        take(exchange, rest)
    }

    /// Writes one piece of the picture, then waits for the next.
    private func take(_ exchange: Exchange, _ data: Data) {
        if !data.isEmpty {
            let piece = data.prefix(Int(min(Int64(data.count), exchange.remaining)))
            do {
                try exchange.handle?.write(contentsOf: piece)
            } catch {
                // The rest is dropped, and then the phone is told.
                try? exchange.handle?.close()
                exchange.handle = nil
                exchange.refusal = (500, "This Mac could not keep the picture. Its disk may be full.")
            }
            exchange.remaining -= Int64(piece.count)
        }
        if exchange.remaining <= 0 { return finish(exchange) }
        exchange.connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, complete, error in
            guard let self, self.holds(exchange) else { return }
            self.touch(exchange)
            if let data, !data.isEmpty {
                self.take(exchange, data)
            } else if error != nil || complete {
                exchange.connection.cancel()
            } else {
                self.take(exchange, Data())
            }
        }
    }

    /// The whole file is here. It is kept only if macOS reads it as a picture, and its name ends
    /// in what the picture really is, whatever the phone called it.
    private func finish(_ exchange: Exchange) {
        try? exchange.handle?.close()
        exchange.handle = nil
        if let no = exchange.refusal { return respond(exchange, no.status, error: no.error) }
        guard let temp = exchange.temp else { return }
        guard let source = CGImageSourceCreateWithURL(temp as CFURL, nil), CGImageSourceGetCount(source) > 0,
              let identifier = CGImageSourceGetType(source) as String?, let type = UTType(identifier),
              Self.kinds.contains(where: { type.conforms(to: $0) }), let ending = type.preferredFilenameExtension else {
            return respond(exchange, 415, error: "That file is not a picture this Mac can read.")
        }
        // A small file can claim an enormous picture, and showing it would stall Perch.
        let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let wide = facts?[kCGImagePropertyPixelWidth] as? Int ?? 0, tall = facts?[kCGImagePropertyPixelHeight] as? Int ?? 0
        guard wide > 0, tall > 0, wide <= 40_000, tall <= 40_000, wide * tall <= 120_000_000 else {
            return respond(exchange, 415, error: "That picture has more pixels than this Mac will take.")
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = Self.freeName(in: folder, base: Self.baseName(exchange.query["name"] ?? ""), ending: ending)
            try FileManager.default.moveItem(at: temp, to: target)
            exchange.temp = nil
            // The phone is told which arrival this Mac plays, so both screens show the same one.
            let batch = String((exchange.query["batch"] ?? UUID().uuidString).prefix(64))
            let played = style(for: batch)
            respond(exchange, 200, json: ["ok": true, "name": target.lastPathComponent, "style": played])
            onArrival(Arrival(
                file: target, batch: batch,
                count: min(max(Int(exchange.query["n"] ?? "") ?? 1, 1), 99),
                style: played
            ))
        } catch {
            respond(exchange, 500, error: "This Mac could not save the picture to its folder.")
        }
    }

    /// The arrival for one batch: the chosen one, or with "shuffle" one picked for the batch and
    /// kept for every picture in it.
    private func style(for batch: String) -> String {
        guard look == "shuffle" else { return look }
        if let known = looks.first(where: { $0.batch == batch }) { return known.style }
        let picked = (PortalStyle.offered.randomElement() ?? .courier).rawValue
        looks.append((batch: batch, style: picked))
        if looks.count > 24 { looks.removeFirst() }
        return picked
    }

    // MARK: Answers

    private func respond(_ exchange: Exchange, _ status: Int, error: String, sent: @escaping @Sendable () -> Void = {}) {
        respond(exchange, status, json: ["error": error], sent: sent)
    }

    private func respond(_ exchange: Exchange, _ status: Int, json: [String: Any], sent: @escaping @Sendable () -> Void = {}) {
        respond(exchange, status, type: "application/json", body: (try? JSONSerialization.data(withJSONObject: json)) ?? Data(), sent: sent)
    }

    private func respond(_ exchange: Exchange, _ status: Int, type: String, body: Data, cache: Bool = false, sent: @escaping @Sendable () -> Void = {}) {
        let reasons = [
            200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 411: "Length Required",
            413: "Content Too Large", 415: "Unsupported Media Type", 500: "Internal Server Error",
            503: "Service Unavailable", 507: "Insufficient Storage",
        ]
        var head = "HTTP/1.1 " + String(status) + " " + (reasons[status] ?? "Error") + "\r\n"
        head += "Content-Type: " + type + "\r\n"
        head += "Content-Length: " + String(body.count) + "\r\n"
        head += "Connection: close\r\n"
        head += "Cache-Control: " + (cache ? "public, max-age=86400" : "no-store") + "\r\n"
        head += "X-Content-Type-Options: nosniff\r\n"
        // The key is in the address of the page, so the page never tells another site where it came from.
        head += "Referrer-Policy: no-referrer\r\n"
        head += "Content-Security-Policy: default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\r\n"
        head += "\r\n"
        var out = Data(head.utf8)
        out.append(body)
        let connection = exchange.connection
        connection.send(content: out, completion: .contentProcessed { _ in
            connection.cancel()
            sent()
        })
    }

    private static let refusal = """
    <!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">\
    <title>Carrier</title><body style="margin:0;padding:32px 24px;background:#1c1c1c;color:#F4F3EF;font:17px/1.5 -apple-system,system-ui,sans-serif">\
    <h1 style="font-size:28px;font-weight:600;letter-spacing:-.035em;margin:0 0 12px">This code is old</h1>\
    <p style="margin:0;color:rgba(255,255,255,.64)">On the Mac, open Perch Settings, then Carrier, and scan the code again.</p></body></html>
    """

    /// Deletes pieces of pictures that an earlier run left behind when it ended badly.
    private static func sweep() {
        let old = Date().addingTimeInterval(-3600)
        let found = (try? FileManager.default.contentsOfDirectory(
            at: FileManager.default.temporaryDirectory, includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        for url in found where url.lastPathComponent.hasPrefix("perch-carrier-") {
            let changed = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if changed < old { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Compares all of both strings, so the time it takes says nothing about where they differ.
    private static func same(_ given: String, _ wanted: String) -> Bool {
        let a = Array(given.utf8), b = Array(wanted.utf8)
        guard a.count == b.count, !b.isEmpty else { return false }
        var difference: UInt8 = 0
        for index in a.indices { difference |= a[index] ^ b[index] }
        return difference == 0
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// A plain name from what the phone sent: no folders, no leading dot, no ending.
    private static func baseName(_ sent: String) -> String {
        let last = ((sent as NSString).lastPathComponent as NSString).deletingPathExtension
        let kept = String(last.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || " -_()".unicodeScalars.contains($0)
        }.map(Character.init))
        let name = String(kept.trimmingCharacters(in: .whitespaces).prefix(80))
        // Phones often call every picture "image".
        guard !name.isEmpty, name.lowercased() != "image" else {
            let stamp = DateFormatter()
            stamp.locale = Locale(identifier: "en_US_POSIX")
            stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            return "Picture " + stamp.string(from: Date())
        }
        return name
    }

    private static func freeName(in folder: URL, base: String, ending: String) -> URL {
        var target = folder.appendingPathComponent(base + "." + ending)
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent(base + " " + String(number) + "." + ending)
            number += 1
        }
        return target
    }
}

// MARK: Settings

struct CarrierSettings: View {
    @ObservedObject private var carrier = Carrier.shared

    var body: some View {
        SettingsSection {
            ToggleRow(
                title: "Receive pictures from a phone",
                isOn: $carrier.enabled
            )
            if carrier.enabled { pairing }
            ToggleRow(title: "Put arrivals on the Shelf", isOn: $carrier.toShelf)
            HStack(spacing: 8) {
                Text("Save to").font(.system(size: 13))
                Spacer(minLength: 12)
                Text(carrier.folderName).settingsCaption()
                Button("Change…", action: chooseFolder)
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
            HStack(spacing: 8) {
                Button("Play the Arrival") { CarrierOverlay.shared.play(file: nil, count: 1) }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                if let last = carrier.lastName { Text("Last received: " + last).settingsCaption() }
            }
        }
        .onChange(of: carrier.enabled) { carrier.apply() }
        .onChange(of: carrier.folderPath) { carrier.apply() }
    }

    @ViewBuilder private var pairing: some View {
        if let problem = carrier.problem {
            Text(problem).settingsCaption()
        } else if let link = carrier.link {
            HStack(alignment: .top, spacing: 14) {
                if let code = Carrier.code(link) {
                    Image(code, scale: 1, label: Text("Code that opens the Carrier page on a phone"))
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 124, height: 124)
                        .padding(8)
                        .background(Color.white, in: Film.shape(Film.Radius.m))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Scan with the phone’s camera")
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Anyone with this code can send pictures here. Unencrypted: trusted wifi only.")
                        .settingsCaption()
                    ToggleRow(
                        title: "Use this Mac's address in the code",
                        isOn: $carrier.byAddress
                    )
                    HStack(spacing: 8) {
                        Button("Copy Link") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(link, forType: .string)
                        }
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                        Button("New Code") { carrier.newCode() }
                            .buttonStyle(FilmButtonStyle(kind: .secondary))
                    }
                }
            }
        } else {
            Text("No network").settingsCaption()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Here"
        if panel.runModal() == .OK, let url = panel.url { carrier.folderPath = url.path }
    }
}
