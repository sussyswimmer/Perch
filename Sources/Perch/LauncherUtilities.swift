import AppKit
import Darwin

// Small tools of the launcher: a timer, generators, the address of this Mac on its network,
// stopping what listens on a port, and changes to the copied text. Everything happens on
// this Mac; nothing is sent anywhere.

@MainActor
enum LauncherUtilities {
    /// The id of the switch for the whole group, kept in LauncherStore.
    static let switchID = "utilities"

    struct Tool {
        let id: String
        let title: String
        let symbol: String
        let keywords: [String]
    }

    static let tools: [Tool] = [
        Tool(id: "password", title: "Generate Password", symbol: "key.fill", keywords: ["password", "generate", "random", "secret", "passphrase"]),
        Tool(id: "uuid", title: "Generate UUID", symbol: "number", keywords: ["uuid", "guid", "generate", "random", "id"]),
        Tool(id: "ip", title: "Copy IP Address", symbol: "network", keywords: ["ip", "address", "network", "local", "wifi"]),
        Tool(id: "upper", title: "Make Copied Text Uppercase", symbol: "textformat.size.larger", keywords: ["uppercase", "upper", "caps", "capitals", "clipboard", "text", "case"]),
        Tool(id: "lower", title: "Make Copied Text Lowercase", symbol: "textformat.size.smaller", keywords: ["lowercase", "lower", "small", "clipboard", "text", "case"]),
        Tool(id: "titlecase", title: "Make Copied Text Title Case", symbol: "textformat", keywords: ["title", "case", "capitalize", "clipboard", "text"]),
        Tool(id: "trim", title: "Clean Up Copied Text", symbol: "scissors", keywords: ["trim", "spaces", "whitespace", "clean", "tidy", "clipboard", "text"]),
        Tool(id: "sortlines", title: "Sort Lines of Copied Text", symbol: "arrow.up.arrow.down", keywords: ["sort", "lines", "order", "alphabetical", "clipboard", "text"]),
        Tool(id: "json", title: "Format Copied JSON", symbol: "curlybraces", keywords: ["json", "format", "pretty", "prettify", "clipboard", "code"]),
        Tool(id: "base64", title: "Encode Copied Text as Base64", symbol: "lock.doc", keywords: ["base64", "encode", "clipboard", "code"]),
        Tool(id: "unbase64", title: "Decode Base64 in Copied Text", symbol: "lock.open", keywords: ["base64", "decode", "clipboard", "code"]),
        Tool(id: "urlencode", title: "URL-Encode Copied Text", symbol: "link", keywords: ["url", "encode", "percent", "escape", "clipboard"]),
        Tool(id: "urldecode", title: "URL-Decode Copied Text", symbol: "link.badge.plus", keywords: ["url", "decode", "percent", "unescape", "clipboard"]),
        Tool(id: "count", title: "Count Copied Text", symbol: "number.square", keywords: ["count", "words", "characters", "letters", "lines", "clipboard", "text"]),
    ]

    /// Runs a tool and says what happened, in a few words.
    static func run(_ id: String) -> (note: String, failed: Bool) {
        switch id {
        case "password":
            put(password(length: 20), concealed: true)
            return ("Password copied. It stays out of the clipboard history.", false)
        case "uuid":
            put(UUID().uuidString, concealed: false)
            return ("UUID copied", false)
        case "ip":
            guard let address = localAddress() else { return ("This Mac has no network address now", true) }
            put(address, concealed: false)
            return (address + " copied", false)
        default:
            return change(id)
        }
    }

    /// Changes the copied text in place. The text of a password manager is never read.
    private static func change(_ id: String) -> (note: String, failed: Bool) {
        let text = CopiedText.read()
        guard !text.isEmpty else { return ("There is no copied text", true) }
        let result: String?
        switch id {
        case "upper": result = text.uppercased()
        case "lower": result = text.lowercased()
        case "titlecase": result = text.capitalized
        case "trim":
            let lines = text.components(separatedBy: .newlines).map { line in
                line.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            }
            var kept: [String] = []
            for line in lines where !(line.isEmpty && (kept.last?.isEmpty ?? true)) { kept.append(line) }
            result = kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        case "sortlines":
            result = text.components(separatedBy: .newlines).sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: "\n")
        case "json":
            guard let data = text.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return ("The copied text is not JSON", true) }
            result = String(decoding: pretty, as: UTF8.self)
        case "base64":
            result = Data(text.utf8).base64EncodedString()
        case "unbase64":
            let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters), let decoded = String(data: data, encoding: .utf8) else {
                return ("The copied text is not Base64 of text", true)
            }
            result = decoded
        case "urlencode":
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            result = text.addingPercentEncoding(withAllowedCharacters: allowed)
        case "urldecode":
            result = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding
        case "count":
            let words = text.split { $0.isWhitespace || $0.isNewline }.count
            let lines = text.components(separatedBy: .newlines).count
            return (String(words) + " words, " + String(text.count) + " characters, " + String(lines) + " lines", false)
        default:
            return ("Unknown tool", true)
        }
        guard let result, !result.isEmpty else { return ("That did not work on the copied text", true) }
        if result == text { return ("The copied text is already like that", false) }
        put(result, concealed: false)
        return ("Copied text changed", false)
    }

    /// Puts text on the clipboard. A concealed copy carries the marker that clipboard
    /// managers, Perch's own history among them, skip.
    private static func put(_ text: String, concealed: Bool) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        if concealed { board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) }
        ClipboardService.shared.noteOwnCopy()
    }

    /// Letters and digits without the ones that are easy to mix up, and a few marks.
    static func password(length: Int) -> String {
        let pool = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789-_!@#%")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in pool[Int.random(in: 0..<pool.count, using: &generator)] })
    }

    /// The IPv4 address of this Mac on its network: Wi-Fi or the first wired port.
    static func localAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var found: [String: String] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(entry.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            if found[name] == nil { found[name] = String(cString: host) }
        }
        if let wifi = found["en0"] { return wifi }
        return found.keys.sorted().filter { $0.hasPrefix("en") }.first.flatMap { found[$0] } ?? found.values.sorted().first
    }

    // MARK: Typed requests

    private static let timerPattern = try? NSRegularExpression(pattern: "^(\\d+(?:\\.\\d+)?)\\s*(s|sec|secs|second|seconds|m|min|mins|minute|minutes|h|hr|hrs|hour|hours)?$")
    private static let portPattern = try? NSRegularExpression(pattern: "^(?:(?:kill|free|stop)\\s+)?port\\s+(\\d{1,5})$")

    /// "timer 10", "timer 90s", "5 min timer", "timer 1.5h": the length in seconds.
    static func timerLength(_ typed: String) -> Double? {
        let text = typed.lowercased().trimmingCharacters(in: .whitespaces)
        guard text.hasPrefix("timer ") || text.hasSuffix(" timer") else { return nil }
        let body = (text.hasPrefix("timer ") ? String(text.dropFirst(6)) : String(text.dropLast(6))).trimmingCharacters(in: .whitespaces)
        guard let pattern = timerPattern,
              let hit = pattern.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
              let numberRange = Range(hit.range(at: 1), in: body),
              let number = Double(body[numberRange]), number > 0
        else { return nil }
        let unit = Range(hit.range(at: 2), in: body).map { String(body[$0]) } ?? "m"
        let scale: Double = unit.hasPrefix("h") ? 3600 : unit.hasPrefix("s") ? 1 : 60
        let seconds = (number * scale).rounded()
        guard seconds >= 1, seconds <= 12 * 3600 else { return nil }
        return seconds
    }

    /// "1 Hour 30 Minute", "90 Second", "10 Minute": the length as the title of a timer.
    static func spoken(_ seconds: Double) -> String {
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        var parts: [String] = []
        if hours > 0 { parts.append(String(hours) + " Hour") }
        if minutes > 0 { parts.append(String(minutes) + " Minute") }
        if rest > 0 { parts.append(String(rest) + " Second") }
        return parts.joined(separator: " ")
    }

    /// "port 3000", "kill port 3000": the port number.
    static func port(in typed: String) -> Int? {
        let text = typed.lowercased().trimmingCharacters(in: .whitespaces)
        guard let pattern = portPattern,
              let hit = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(hit.range(at: 1), in: text),
              let port = Int(text[range]), (1...65535).contains(port)
        else { return nil }
        return port
    }
}
