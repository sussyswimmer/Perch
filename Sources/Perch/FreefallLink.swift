import Foundation

// The line to Freefall (github.com/walidboulanouar/freefall), an app of its own that works the
// Mac by looking at the screen. Freefall keeps a socket in its folder, ~/.freefall, that only this
// user can open. One question is one connection: a line of JSON goes in, a line of JSON comes back.
//
// Nothing here touches a view or the main thread's work, and nothing goes over the network.

enum FreefallLink {
    /// The port Freefall names its socket after, and the ones it moves on to while another
    /// program has that port.
    static let ports = 8765...8775
    /// The most a request may hold, in characters. Freefall reads a line of 64 KB at most.
    static let longest = 8_000

    enum Failure: Error, Equatable {
        /// No socket answers: Freefall is closed, or has only just been opened.
        case closed
        /// Freefall's engine answers, and its app is not connected to it yet.
        case offline
        /// The line went through and no answer came. What it asked for may still have been done.
        case silent
        /// Freefall said no, in its own words.
        case refused(String)
    }

    /// Something Freefall was asked to do, as it tells it.
    struct Job: Equatable {
        enum Outcome: String {
            case completed, stopped
            /// It ended on a question for the person.
            case question = "needs_input"
        }

        let id: Int64
        /// The result, the reason it stopped or the question. Empty while Freefall has said nothing.
        let note: String
        /// Nil while it is going.
        let outcome: Outcome?

        init?(_ value: Any) {
            guard let fields = value as? [String: Any], let id = fields["task_id"] as? NSNumber else { return nil }
            self.id = id.int64Value
            note = (fields["notes"] as? [String])?.last ?? ""
            // The answer to a new request has no outcome yet, only a state.
            switch (fields["outcome"] as? String, fields["state"] as? String) {
            case (let told?, _): outcome = Outcome(rawValue: told) ?? .completed
            case (nil, "done"): outcome = .completed
            case (nil, "stopped"): outcome = .stopped
            default: outcome = nil
            }
        }
    }

    struct Answer {
        let value: Any
        /// Which socket gave it. Later questions about the same job go there.
        let port: Int
    }

    static var home: String { NSHomeDirectory() + "/.freefall" }

    /// Asks each socket in turn, or only the one named, and gives the first answer. It waits, so
    /// it is not for the main thread.
    static func ask(_ op: String, _ fields: [String: Any] = [:], port: Int? = nil, patience: Double = 5, in folder: String = home) throws -> Answer {
        guard isMine(folder, S_IFDIR) else { throw Failure.closed }
        var request = fields
        request["op"] = op
        var line = try JSONSerialization.data(withJSONObject: request)
        line.append(0x0A)
        var asleep = false
        for port in port.map({ $0...$0 }) ?? ports {
            // A socket left behind by a Freefall that crashed lets nobody in: on to the next.
            guard let socket = dial(folder + "/control-" + String(port) + ".sock", patience) else { continue }
            defer { close(socket) }
            // From here on the question may have arrived, so no other socket gets it as well.
            guard say(line, socket), let heard = hear(socket, patience) else { throw Failure.silent }
            guard let reply = (try? JSONSerialization.jsonObject(with: heard)) as? [String: Any] else { throw Failure.silent }
            if let value = reply["value"] { return Answer(value: value, port: port) }
            if let why = reply["error"] as? String { throw Failure.refused(why) }
            asleep = true
        }
        throw asleep ? Failure.offline : Failure.closed
    }

    // MARK: The socket

    /// True when the path is this user's own and, for a folder, nobody else can write in it.
    private static func isMine(_ path: String, _ kind: mode_t) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == kind, info.st_uid == getuid() else { return false }
        return kind != S_IFDIR || info.st_mode & 0o022 == 0
    }

    private static func dial(_ path: String, _ patience: Double) -> Int32? {
        guard isMine(path, S_IFSOCK) else { return nil }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let name = Array(path.utf8)
        // One byte stays zero: it ends the path.
        guard name.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: name) }
        let made = socket(AF_UNIX, SOCK_STREAM, 0)
        guard made >= 0 else { return nil }
        // Freefall may quit in the middle of a line. That must not end Perch with it.
        var on: Int32 = 1
        setsockopt(made, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        var wait = timeval()
        wait.tv_sec = Int(patience.rounded(.up))
        setsockopt(made, SOL_SOCKET, SO_SNDTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        let joined = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(made, $0, size) }
        }
        guard joined == 0 else {
            close(made)
            return nil
        }
        return made
    }

    private static func say(_ line: Data, _ socket: Int32) -> Bool {
        line.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = write(socket, bytes.baseAddress! + sent, bytes.count - sent)
                if count > 0 { sent += count } else if count < 0, errno == EINTR { continue } else { return false }
            }
            return true
        }
    }

    /// One line, or nil when it does not come in time.
    private static func hear(_ socket: Int32, _ patience: Double) -> Data? {
        let end = ProcessInfo.processInfo.systemUptime + patience
        var heard = Data()
        var piece = [UInt8](repeating: 0, count: 16_384)
        // Far more than any answer holds, so a socket that never stops talking is let go.
        while heard.count < 4_000_000 {
            let left = end - ProcessInfo.processInfo.systemUptime
            guard left > 0 else { return nil }
            var waiting = pollfd(fd: socket, events: Int16(POLLIN), revents: 0)
            let ready = poll(&waiting, 1, Int32(left * 1000) + 1)
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { return nil }
            let count = read(socket, &piece, piece.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return nil }
            if let stop = piece[..<count].firstIndex(of: 0x0A) {
                heard.append(contentsOf: piece[..<stop])
                return heard
            }
            heard.append(contentsOf: piece[..<count])
        }
        return nil
    }
}
