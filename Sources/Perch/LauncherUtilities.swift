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
        Tool(id: "ip", title: "Copy IP Address", symbol: "network", keywords: ["ip", "address", "network", "local"]),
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

    /// Runs a tool and says what happened, in a few words: a sentence for each line of the notice.
    static func run(_ id: String) -> (note: String, failed: Bool) {
        switch id {
        case "password":
            put(password(length: 20), concealed: true)
            return ("Password copied. It stays out of the clipboard history.", false)
        case "uuid":
            put(UUID().uuidString, concealed: false)
            return ("UUID copied", false)
        case "ip":
            guard let address = localAddress() else { return ("No network address. This Mac is on no network now.", true) }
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
        case "titlecase": result = TextChange.titleCase(text)
        case "trim": result = TextChange.cleanUp(text)
        case "sortlines": result = TextChange.sortLines(text)
        case "json":
            guard let pretty = TextChange.formatJSON(text) else { return ("The copied text is not JSON", true) }
            result = pretty
        case "base64":
            result = Data(text.utf8).base64EncodedString()
        case "unbase64":
            guard let decoded = TextChange.decodeBase64(text) else { return ("Nothing was decoded. The copied text is not Base64 of text.", true) }
            result = decoded
        case "urlencode":
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            result = text.addingPercentEncoding(withAllowedCharacters: allowed)
        case "urldecode":
            result = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding
        case "count":
            let words = text.split { $0.isWhitespace || $0.isNewline }.count
            let lines = TextChange.lineCount(text)
            return (String(words) + " words. " + String(text.count) + " characters, " + String(lines) + " lines", false)
        default:
            return ("Unknown tool", true)
        }
        guard let result, !result.isEmpty else { return ("That did not work. The copied text is as it was.", true) }
        if result == text { return ("Nothing to change. The copied text is like that already.", false) }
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

/// The changes to the copied text that take more than one call.
enum TextChange {
    /// The lines of a text. The \r\n that Windows writes is one break, not two.
    private static func lines(_ text: Substring) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    /// The line break the text uses.
    private static func lineBreak(of text: String) -> String {
        text.first { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }.map(String.init) ?? "\n"
    }

    /// The break at the end of a text ends its last line; it does not begin another.
    static func lineCount(_ text: String) -> Int {
        let all = lines(text[...])
        return all.last == "" ? all.count - 1 : all.count
    }

    static func cleanUp(_ text: String) -> String {
        var kept: [String] = []
        for line in lines(text[...]) {
            let clean = line.split(separator: " ").joined(separator: " ").trimmingCharacters(in: .whitespaces)
            if !(clean.isEmpty && (kept.last?.isEmpty ?? true)) { kept.append(clean) }
        }
        return kept.joined(separator: lineBreak(of: text)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The breaks at the end stay there. Sorted with the lines, they would be empty lines on top.
    static func sortLines(_ text: String) -> String {
        let end = text.lastIndex { !$0.isNewline }.map { text.index(after: $0) } ?? text.startIndex
        let sorted = lines(text[..<end]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return sorted.joined(separator: lineBreak(of: text)) + text[end...]
    }

    static func titleCase(_ text: String) -> String {
        // Text in capitals from one end to the other is brought down first.
        guard text.contains(where: \.isLowercase) else { return text.capitalized }
        var out = "", word = ""
        func endWord() {
            // A name with a capital further in, such as iPhone or McDonald, is written that way.
            if let first = word.unicodeScalars.first, !word.dropFirst().contains(where: \.isUppercase) {
                out += first.properties.titlecaseMapping
                out += String(word.unicodeScalars.dropFirst())
            } else {
                out += word
            }
            word = ""
        }
        for sign in text {
            if sign.isLetter || sign.isNumber || (!word.isEmpty && (sign == "'" || sign == "’")) {
                word.append(sign)
            } else {
                endWord()
                out.append(sign)
            }
        }
        endWord()
        return out
    }

    /// The same JSON with a line for each value, or nil for text that is not JSON. Only the space
    /// between the values changes: the numbers, the texts and the order of the keys stay as they
    /// were written. Read and printed again, 1.10 would come back as 1.1000000000000001.
    static func formatJSON(_ text: String) -> String? {
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed])) != nil else { return nil }
        let bytes = Array(text.utf8)
        var out: [UInt8] = []
        var depth = 0
        func newLine() { out += [10] + [UInt8](repeating: 32, count: depth * 2) }
        // Where the object or list ends, when that is all that follows.
        func closing(after at: Int) -> Int? {
            let next = JSONText.skip(bytes, at + 1)
            return next < bytes.count && "}]".utf8.contains(bytes[next]) ? next : nil
        }
        var at = JSONText.start(of: bytes)
        while at < bytes.count {
            let byte = bytes[at]
            switch byte {
            case JSONText.quote:
                let end = JSONText.end(of: bytes, at: at) ?? bytes.count
                out += bytes[at ..< end]
                at = end
                continue
            case JSONText.object, JSONText.list:
                out.append(byte)
                if let end = closing(after: at) {
                    out.append(bytes[end])
                    at = end
                } else {
                    depth += 1
                    newLine()
                }
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                depth = max(depth - 1, 0)
                newLine()
                out.append(byte)
            case UInt8(ascii: ","):
                out.append(byte)
                if closing(after: at) == nil { newLine() }
            case UInt8(ascii: ":"):
                out += [byte, 32]
            default:
                if !JSONText.isSpace(byte) { out.append(byte) }
            }
            at += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Links and web tokens write - and _ for + and /, and leave the = at the end away.
    static func decodeBase64(_ text: String) -> String? {
        let plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        var clean = plain.filter { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "+" || $0 == "/" || $0 == "=" }
        while clean.hasSuffix("=") { clean.removeLast() }
        guard clean.count % 4 != 1 else { return nil }
        clean += String(repeating: "=", count: (4 - clean.count % 4) % 4)
        return Data(base64Encoded: clean).flatMap { String(data: $0, encoding: .utf8) }
    }
}
