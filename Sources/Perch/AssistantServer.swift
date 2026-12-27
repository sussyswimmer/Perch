import Foundation

// What an assistant sees of Perch: an MCP server with four tools for the icons in the dock.
//
// Claude Code, Codex or the ChatGPT app starts `Perch --mcp` as a child of its own and talks to it
// over standard input and output, one line of JSON at a time (modelcontextprotocol.io). This file
// is the talk alone: what is asked, what is answered, and the text the assistant reads. It needs
// nothing but Foundation. AssistantDoor.swift does the work behind the tools.

/// What one use of a tool gives back.
struct AssistantReply {
    var text: String
    /// A PNG for the assistant to look at.
    var picture: Data?
    var failed = false

    static func failure(_ text: String) -> AssistantReply { AssistantReply(text: text, failed: true) }
}

struct AssistantServer {
    /// Since this revision each request says which version it speaks and there is no handshake.
    static let modern = "2026-07-28"
    /// The revisions that open with `initialize`, newest first. Many clients still speak them.
    static let legacy = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    let version: String
    /// Runs a tool of the list below with the arguments it was given.
    let use: (String, [String: Any]) async -> AssistantReply

    /// The answer to one line of input, without its line end, or nil when it wants no answer.
    func answer(_ line: Data) async -> Data? {
        guard let message = try? JSONSerialization.jsonObject(with: line) else {
            return Self.write(Self.error(NSNull(), -32700, "That line is not JSON."))
        }
        guard let batch = message as? [Any] else { return await respond(to: message).flatMap(Self.write) }
        // Only revision 2025-03-26 sends several messages in one line.
        guard !batch.isEmpty else { return Self.write(Self.error(NSNull(), -32600, "The batch is empty.")) }
        var replies: [[String: Any]] = []
        for one in batch {
            if let reply = await respond(to: one) { replies.append(reply) }
        }
        return replies.isEmpty ? nil : Self.write(replies)
    }

    private func respond(to message: Any) async -> [String: Any]? {
        guard let message = message as? [String: Any], let method = message["method"] as? String else {
            return Self.error(NSNull(), -32600, "That is not a request.")
        }
        // Without an id it is a notification, and nothing answers those.
        guard let id = message["id"] else { return nil }
        guard id is String || id is NSNumber else { return Self.error(NSNull(), -32600, "The id of a request is a string or a number.") }
        let params = message["params"] as? [String: Any] ?? [:]
        let meta = params["_meta"] as? [String: Any] ?? [:]

        if let asked = meta["io.modelcontextprotocol/protocolVersion"] {
            guard let asked = asked as? String, asked == Self.modern else {
                return Self.error(id, -32022, "Unsupported protocol version", data: ["supported": [Self.modern] + Self.legacy, "requested": asked])
            }
            guard meta["io.modelcontextprotocol/clientCapabilities"] is [String: Any] else {
                return Self.error(id, -32602, "The request does not say what the client can do (io.modelcontextprotocol/clientCapabilities).")
            }
            switch method {
            case "server/discover":
                return Self.result(id, [
                    "resultType": "complete", "supportedVersions": [Self.modern], "capabilities": ["tools": [String: Any]()],
                    "_meta": ["io.modelcontextprotocol/serverInfo": serverInfo],
                    "instructions": Self.instructions, "ttlMs": 3_600_000, "cacheScope": "public",
                ])
            case "tools/list":
                return Self.result(id, ["resultType": "complete", "tools": Self.tools, "ttlMs": 3_600_000, "cacheScope": "public"])
            case "tools/call":
                return await call(id, params, more: ["resultType": "complete"])
            default:
                return Self.error(id, -32601, "Perch has no method " + method + ".")
            }
        }

        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String ?? ""
            return Self.result(id, [
                "protocolVersion": Self.legacy.contains(asked) ? asked : Self.legacy[0],
                "capabilities": ["tools": [String: Any]()], "serverInfo": serverInfo, "instructions": Self.instructions,
            ])
        case "ping":
            return Self.result(id, [:])
        case "tools/list":
            return Self.result(id, ["tools": Self.tools])
        case "tools/call":
            return await call(id, params)
        case "server/discover":
            return Self.error(id, -32602, "The request does not say which version it speaks (io.modelcontextprotocol/protocolVersion).")
        default:
            return Self.error(id, -32601, "Perch has no method " + method + ".")
        }
    }

    private var serverInfo: [String: Any] { ["name": "perch", "title": "Perch", "version": version] }

    private func call(_ id: Any, _ params: [String: Any], more: [String: Any] = [:]) async -> [String: Any] {
        guard let name = params["name"] as? String, Self.tools.contains(where: { $0["name"] as? String == name }) else {
            return Self.error(id, -32602, "Perch has no tool " + (params["name"] as? String ?? "without a name") + ".")
        }
        let reply = await use(name, params["arguments"] as? [String: Any] ?? [:])
        var content: [[String: Any]] = [["type": "text", "text": reply.text]]
        if let picture = reply.picture {
            content.append(["type": "image", "data": picture.base64EncodedString(), "mimeType": "image/png"])
        }
        return Self.result(id, more.merging(["content": content, "isError": reply.failed]) { $1 })
    }

    private static func result(_ id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func error(_ id: Any, _ code: Int, _ text: String, data: [String: Any]? = nil) -> [String: Any] {
        var error: [String: Any] = ["code": code, "message": text]
        error["data"] = data
        return ["jsonrpc": "2.0", "id": id, "error": error]
    }

    private static func write(_ message: Any) -> Data? {
        try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    // MARK: What the assistant reads

    static let instructions = """
    Perch is a dock for the Mac. These tools change the icon an app or a folder shows in Perch's dock. An icon can move: it rests \
    on its first frame, plays once when the pointer comes to it, and rests again. Nothing outside Perch changes, and \
    reset_app_icon puts the original back.

    To make an icon: look at the current one with get_app_icon unless the person wants something unrelated to it, draw the new \
    one with code, look at your frames, then call set_app_icon. It answers with a strip of the frames as Perch shows them, so \
    look at that too and correct what is off.

    How to draw it:
    - A square of 512 by 512 pixels, filled to its edges. Perch cuts the rounded corners and adds the margin of a Mac icon, so \
    draw neither. For a shape without a tile behind it, use a transparent background (PNG frames), and it is shown as it is.
    - It is seen at about 48 points. One clear subject, large shapes, strong contrast, no text.
    - About 3 seconds at 30 frames a second. 6 seconds and 120 frames are the most it plays.
    - The first frame is what the dock shows nearly all the time, so it must be a finished icon by itself. The last frame must \
    lead back to it, or the icon jumps when it comes to rest.

    The simplest file to hand over is a folder that holds nothing but the numbered PNG frames (frame-001.png and so on), with \
    fps. Every picture in the folder is played, so keep previews somewhere else. A GIF, an animated \
    PNG or WebP, an MP4, MOV or M4V, or one still picture works too. To change many apps, take their names from list_apps and \
    call set_app_icon once for each. Change only the apps the person asked for.
    """

    private static let appArgument: [String: Any] = [
        "type": "string",
        "description": "The name of the app, such as Safari, or the full path of an app or a folder.",
    ]

    static let tools: [[String: Any]] = [
        [
            "name": "list_apps", "title": "List the apps",
            "description": "The apps and folders in Perch's dock, with the icon each of them shows now (its own, a new still one or an animated one), and the names of the other apps on this Mac, marked when their icon was changed.",
            "inputSchema": ["type": "object", "properties": [String: Any](), "additionalProperties": false] as [String: Any],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "get_app_icon", "title": "Look at an icon",
            "description": "The icon an app or a folder shows in Perch now, as a picture. For an animated icon: some of its frames side by side.",
            "inputSchema": ["type": "object", "properties": ["app": appArgument], "required": ["app"], "additionalProperties": false] as [String: Any],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "set_app_icon", "title": "Change an icon",
            "description": "Gives one app or folder a new icon in Perch's dock, from a file on this Mac. A film, a GIF or a folder of numbered pictures becomes an icon that plays once when the pointer comes to it. Answers with the frames as Perch shows them. An icon the person chose in Perch before is replaced and not kept.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "app": appArgument,
                    "file": [
                        "type": "string",
                        "description": "The full path of a PNG, JPEG, GIF, animated PNG or WebP, MP4, MOV or M4V, or of a folder with nothing in it but numbered pictures. Perch keeps its own copy.",
                    ],
                    "fps": ["type": "number", "minimum": 1, "maximum": 120, "description": "How many pictures of a folder play in a second. 30 when left out. Not for films and GIFs, which carry their own times."],
                    "remove_background": ["type": "boolean", "description": "Cuts the subject out of a still picture. Not for icons that move: draw those on a transparent background."],
                ],
                "required": ["app", "file"], "additionalProperties": false,
            ] as [String: Any],
            "annotations": ["readOnlyHint": false, "destructiveHint": true, "idempotentHint": true, "openWorldHint": false],
        ],
        [
            "name": "reset_app_icon", "title": "Put an icon back",
            "description": "Gives an app or a folder its own icon back in Perch's dock. The new icon is deleted from Perch.",
            "inputSchema": ["type": "object", "properties": ["app": appArgument], "required": ["app"], "additionalProperties": false] as [String: Any],
            "annotations": ["readOnlyHint": false, "destructiveHint": true, "idempotentHint": true, "openWorldHint": false],
        ],
    ]
}

// MARK: Which app is meant

/// An app or folder an assistant can name.
struct AssistantApp: Equatable {
    let name: String
    let path: String

    enum Match: Equatable {
        case found(AssistantApp)
        /// None or several fit. The ones that come close, for the assistant to choose from.
        case unclear([AssistantApp])
    }

    /// The app a person means by a name, "Chrome" for Google Chrome say. The first of two with the
    /// same name wins, so the apps of the dock go first in the list.
    static func find(_ asked: String, in apps: [AssistantApp]) -> Match {
        var wanted = asked.trimmingCharacters(in: .whitespacesAndNewlines)
        while wanted.count > 1, wanted.hasSuffix("/") { wanted.removeLast() }
        guard !wanted.isEmpty else { return .unclear([]) }
        if wanted.hasPrefix("~/") { wanted = (wanted as NSString).expandingTildeInPath }
        if let app = apps.first(where: { $0.path == wanted }) { return .found(app) }
        // ~/Music is a folder, not the app of that name.
        if wanted.hasPrefix("/") { return .unclear([]) }
        if wanted.lowercased().hasSuffix(".app") { wanted = String(wanted.dropLast(4)) }
        func same(_ a: String, _ b: String) -> Bool { a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        if let app = apps.first(where: { same($0.name, wanted) || same($0.fileName, wanted) }) { return .found(app) }
        // Every word asked for is a word of the name. One that is only the start of a word is a guess,
        // and Arc is not Archive Utility, so the assistant has to say which one it means.
        let words = parts(wanted)
        guard !words.isEmpty else { return .unclear([]) }
        var close: [AssistantApp] = []
        for app in apps where !close.contains(where: { $0.name == app.name }) {
            let own = parts(app.name) + parts(app.fileName)
            if words.allSatisfy({ word in own.contains { $0.hasPrefix(word) } }) { close.append(app) }
        }
        if close.count == 1, words.allSatisfy((parts(close[0].name) + parts(close[0].fileName)).contains) { return .found(close[0]) }
        return .unclear(Array(close.prefix(12)))
    }

    /// The name on disk, which stays English when the Mac speaks another language.
    private var fileName: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

    private static func parts(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

// MARK: The settings of ChatGPT and Codex

/// Perch's own table in ~/.codex/config.toml, the file the ChatGPT app and Codex share for MCP
/// servers. Everything else in the file stays as it is, to the letter.
enum CodexConfig {
    /// The program the file starts for Perch, or nil when Perch is not in it.
    static func command(in text: String) -> String? {
        let lines = text.components(separatedBy: "\n")
        guard let table = tables(in: lines).first else { return nil }
        let own = ownLines(of: lines).own
        for index in table where own[index] {
            let halves = lines[index].split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard halves.count == 2, halves[0] == "command" else { continue }
            return string(halves[1])
        }
        return nil
    }

    /// The file with Perch in it, started from `path`. Nil when the file lists its servers, or
    /// Perch, in a way a table cannot be added to; then the person has to do it.
    static func adding(_ path: String, to text: String) -> String? {
        var rest = removing(from: text)
        var table = ""
        let lines = rest.components(separatedBy: "\n")
        let read = ownLines(of: lines)
        guard read.whole else { return nil }
        let taken = zip(lines, read.own).contains { line, own in
            guard own else { return false }
            if let name = header(line) {
                table = name + "."
                return false
            }
            let key = table + line.prefix { $0 != "=" }.filter { !" \t\"'".contains($0) }
            return key == "mcp_servers" || (key + ".").hasPrefix("mcp_servers.perch.")
        }
        guard !taken else { return nil }
        while let last = rest.last, last.isWhitespace { rest.removeLast() }
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        if !rest.isEmpty { rest += "\n\n" }
        return rest + "[mcp_servers.perch]\ncommand = \"\(escaped)\"\nargs = [\"--mcp\"]\n"
    }

    static func removing(from text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        for table in tables(in: lines).reversed() { lines.removeSubrange(table) }
        return lines.joined(separator: "\n")
    }

    /// The lines of Perch's table and of the tables inside it, each with the line that opens it.
    private static func tables(in lines: [String]) -> [Range<Int>] {
        var found: [Range<Int>] = []
        var start: Int?
        // A comment above the next table belongs to that one.
        func close(_ first: Int, _ next: Int) {
            var end = next
            while end > first + 1, lines[end - 1].allSatisfy(\.isWhitespace) || lines[end - 1].drop(while: \.isWhitespace).hasPrefix("#") { end -= 1 }
            found.append(first..<end)
        }
        let read = ownLines(of: lines)
        for (index, line) in lines.enumerated() {
            // Where a text or list never ends, Perch's table still stops at the next line that looks
            // like a table: that one is the person's.
            guard read.own[index] || (start != nil && !read.whole), let name = header(line) else { continue }
            if let open = start { close(open, index) }
            start = read.own[index] && (name == "mcp_servers.perch" || name.hasPrefix("mcp_servers.perch.")) ? index : nil
        }
        if let open = start { close(open, lines.count) }
        return found
    }

    /// Which lines stand on their own. The others are inside a text in triple quotes or a list that
    /// runs over several lines, and a line in there that looks like a table is none. Not whole when
    /// such a text or list never ends: whatever is added after it would be a part of it.
    private static func ownLines(of lines: [String]) -> (own: [Bool], whole: Bool) {
        var own: [Bool] = []
        var quote: Character?
        var depth = 0
        for line in lines {
            own.append(quote == nil && depth == 0)
            // The brackets of a table's name open no list.
            if own.last == true, header(line) != nil { continue }
            var rest = line[...]
            while let character = rest.first {
                let three = rest.prefix(3)
                if let open = quote {
                    if character == "\\", open == "\"" {
                        rest = rest.dropFirst(2)
                    } else if three.count == 3, three.allSatisfy({ $0 == open }) {
                        // One or two quotes more belong to the text: it can end in quotes of its own.
                        rest = rest.dropFirst(3 + rest.dropFirst(3).prefix(2).prefix { $0 == open }.count)
                        quote = nil
                    } else {
                        rest = rest.dropFirst()
                    }
                } else if character == "#" {
                    break
                } else if character == "\"" || character == "'" {
                    if three.count == 3, three.allSatisfy({ $0 == character }) {
                        quote = character
                        rest = rest.dropFirst(3)
                    } else {
                        rest = afterString(rest)
                    }
                } else {
                    if character == "[" || character == "{" { depth += 1 }
                    if character == "]" || character == "}" { depth = max(depth - 1, 0) }
                    rest = rest.dropFirst()
                }
            }
        }
        return (own, quote == nil && depth == 0)
    }

    /// What follows a string that begins and ends on one line.
    private static func afterString(_ line: Substring) -> Substring {
        guard let quote = line.first else { return line }
        var rest = line.dropFirst()
        while let character = rest.first, character != quote {
            rest = rest.dropFirst(character == "\\" && quote == "\"" ? 2 : 1)
        }
        return rest.dropFirst()
    }

    /// The name in a line such as [mcp_servers.perch], without quotes and spaces.
    private static func header(_ line: String) -> String? {
        let text = line.trimmingCharacters(in: .whitespaces)
        guard text.hasPrefix("["), let end = text.firstIndex(of: "]") else { return nil }
        return text[..<end].filter { !"[\"' ".contains($0) }
    }

    /// The text of a TOML string.
    private static func string(_ value: String) -> String? {
        guard let quote = value.first, quote == "\"" || quote == "'" else { return nil }
        var out = ""
        var escaped = false
        for character in value.dropFirst() {
            if escaped {
                out.append(character)
                escaped = false
            } else if character == "\\", quote == "\"" {
                escaped = true
            } else if character == quote {
                return out
            } else {
                out.append(character)
            }
        }
        return nil
    }
}
