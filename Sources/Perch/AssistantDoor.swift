import AppKit
import SwiftUI

// Assistants: Claude Code, Codex and the ChatGPT app can draw an icon and put it in the dock.
//
// Two processes take part. The assistant starts its own `Perch --mcp`, which draws nothing and only
// answers (AssistantDesk, and AssistantServer.swift for what is said). It turns the assistant's file
// into an icon by itself, so a broken file can never take the dock down. Then it knocks at the Perch
// that runs the dock (AssistantDoor), which looks up the app and shows the icon. The door is a
// message port on this Mac: no network, nothing another Mac or another person's account can reach.
// It is there only while "Let assistants change icons" is on, and that is off until it is switched on.

// MARK: The door

@MainActor
final class AssistantDoor: ObservableObject {
    static let shared = AssistantDoor()
    nonisolated static let name = "dev.perch.Perch.assistant"

    /// Assistants may see the apps on this Mac and change their icons in Perch.
    @Published var isOpen: Bool {
        didSet {
            UserDefaults.standard.set(isOpen, forKey: "icons.assistants")
            apply()
        }
    }

    private var port: CFMessagePort?

    private init() {
        isOpen = UserDefaults.standard.bool(forKey: "icons.assistants")
    }

    /// Opens or shuts the door, as the switches say.
    func apply() {
        if isOpen, IconStudio.shared.enabled {
            guard port == nil else { return }
            InstalledApps.shared.load()
            // macOS calls it on the main run loop, one knock at a time.
            let heard: CFMessagePortCallBack = { _, _, data, _ in
                let asked = data.map { $0 as Data } ?? Data()
                let reply = MainActor.assumeIsolated { AssistantDoor.shared.answer(asked) }
                return Unmanaged.passRetained(reply as CFData)
            }
            guard let made = CFMessagePortCreateLocal(nil, Self.name as CFString, heard, nil, nil) else { return }
            CFRunLoopAddSource(CFRunLoopGetMain(), CFMessagePortCreateRunLoopSource(nil, made, 0), .commonModes)
            port = made
        } else if let port {
            CFMessagePortInvalidate(port)
            self.port = nil
        }
    }

    private func answer(_ data: Data) -> Data {
        let asked = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let reply = answer(asked["do"] as? String ?? "", asked)
        return (try? JSONSerialization.data(withJSONObject: reply)) ?? Data()
    }

    private func answer(_ what: String, _ asked: [String: Any]) -> [String: Any] {
        let installed = InstalledApps.shared
        installed.load()
        // Reading the apps takes a moment, and an old list lacks the newest. The other side knocks again.
        if installed.apps.isEmpty || installed.loading { return ["wait": true] }
        let dock = inDock
        if what == "apps" {
            let known = Set(dock.map { Self.real($0.path) })
            let others = installed.apps.filter { !known.contains(Self.real($0.path)) }
            // Changed icons that are not in sight count too: "put them all back" means these as well.
            let listed = known.union(others.map { Self.real($0.path) })
            let rest = DockModel.shared.customIcons.keys.filter { !listed.contains(Self.real($0)) && FileManager.default.fileExists(atPath: $0) }.sorted()
            let inSight: [[String: String]] = dock.map { ["name": $0.name, "path": $0.path, "icon": state(of: $0.path)] }
            let names: [String] = others.map { IconStudio.shared.isCustom($0.path) ? "\($0.name) (icon: \(state(of: $0.path)))" : $0.name }
            let hidden: [String] = rest.map { "\($0) (icon: \(state(of: $0)))" }
            return ["dock": inSight, "others": names + hidden]
        }

        let name = asked["app"] as? String ?? ""
        let target: IconTarget
        let folders = ["Desktop", "Documents", "Downloads"].map { AssistantApp(name: $0, path: NSHomeDirectory() + "/" + $0) }
        switch AssistantApp.find(name, in: dock + installed.apps.map { AssistantApp(name: $0.name, path: $0.path) } + folders) {
        case .found(let app):
            // An app can be in the dock under another path than in Applications, Safari for one.
            target = IconTarget(path: (dock.first { $0.path == app.path } ?? dock.first { Self.real($0.path) == Self.real(app.path) } ?? app).path)
        case .unclear(let close):
            // An app that is somewhere else, or a folder, by its full path.
            var isFolder: ObjCBool = false
            let path = URL(fileURLWithPath: (name as NSString).expandingTildeInPath).standardizedFileURL.path
            guard name.hasPrefix("/") || name.hasPrefix("~/"), FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else {
                let hint = close.isEmpty ? "list_apps has the names." : "Close to it: " + close.map(\.name).joined(separator: ", ") + ". Nothing was changed."
                return ["error": "Perch found no app called \"" + name + "\". " + hint]
            }
            target = IconTarget(path: path)
        }

        let studio = IconStudio.shared
        var reply: [String: Any] = ["name": target.name, "path": target.path, "icon": state(of: target.path)]
        switch what {
        case "find":
            break
        case "icon":
            if let film = DockModel.shared.film(for: target.path) {
                reply["film"] = film.path
            } else {
                var box = CGRect(x: 0, y: 0, width: 256, height: 256)
                guard let image = PerchIcon.image(for: target.path).cgImage(forProposedRect: &box, context: nil, hints: nil), let png = IconFilm.png(image) else {
                    return ["error": "The icon of " + target.name + " cannot be read."]
                }
                reply["png"] = png.base64EncodedString()
            }
        case "set":
            // Only an icon Perch's own server has just written, and that no app has yet.
            let file = asked["made"] as? String ?? ""
            guard file.hasSuffix(".png"), UUID(uuidString: String(file.dropLast(4))) != nil, !DockModel.shared.customIcons.values.contains(file),
                  NSImage(contentsOf: IconFilm.folder.appendingPathComponent(file)) != nil
            else { return ["error": "Perch cannot find the icon that was made."] }
            let film = IconFilm.folder.appendingPathComponent(IconFilm.film(of: file)).path
            let made = MadeIcon(
                name: file, frames: FileManager.default.fileExists(atPath: film) ? max(asked["frames"] as? Int ?? 2, 2) : 1,
                length: asked["length"] as? Double ?? 0, trimmed: asked["trimmed"] as? Bool ?? false, closes: true
            )
            studio.adopt(made, for: target, source: "assistant")
            reply["inDock"] = dock.contains { $0.path == target.path }
            reply["inGroup"] = isInGroup(target.path)
            reply["still"] = !studio.motion ? "\"Play animated icons under the pointer\" is off in Perch, Settings, Icons"
                : NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? "Reduce Motion is on in System Settings, Accessibility" : nil
        case "reset":
            reply["changed"] = studio.isCustom(target.path)
            studio.reset(target)
            reply["stays"] = studio.isCustom(target.path)
        default:
            return ["error": "Perch does not know how to do that."]
        }
        return reply
    }

    /// The place a path leads to, past any link.
    private static func real(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().path }

    /// The apps and folders with a picture in a dock on any display, in its order: their own tiles,
    /// app groups, folders, and the open apps that have no tile where those are shown.
    private var inDock: [AssistantApp] {
        var seen = Set<String>()
        let shown = LayoutStore.shared.shown.flatMap(\.tiles)
        let open = Prefs.shared.showRunning || shown.contains { $0.kind == .activeApps } ? DockModel.shared.unpinnedRunning.map(\.path) : []
        let tiles = shown.flatMap { tile -> [String] in
            switch tile.kind {
            case .app: return tile.path.map { [$0] } ?? []
            case .appGroup: return tile.paths ?? []
            case .apps: return DockModel.shared.pinned.filter { $0.hasSuffix(".app") }
            case .folder: return tile.path.map { [$0] } ?? []
            case .downloads: return [NSHomeDirectory() + "/Downloads"]
            default: return []
            }
        }
        return (tiles + open).filter { seen.insert($0).inserted }
            .map { AssistantApp(name: IconTarget(path: $0).name, path: $0) }
    }

    /// True for an app that shows only as a small picture on the tile of a group or of the open
    /// apps. Icons rest there and play once the tile is open.
    private func isInGroup(_ path: String) -> Bool {
        let tiles = LayoutStore.shared.shown.flatMap(\.tiles)
        let model = DockModel.shared
        let row = tiles.contains { $0.kind == .apps } && model.items.contains { $0.path == path }
        if row || tiles.contains(where: { $0.kind == .app && $0.path == path }) { return false }
        let open = tiles.contains { $0.kind == .activeApps } && model.unpinnedRunning.contains { $0.path == path }
        return open || tiles.contains { $0.kind == .appGroup && ($0.paths ?? []).contains(path) }
    }

    private func state(of path: String) -> String {
        guard IconStudio.shared.isCustom(path) else { return "its own" }
        return DockModel.shared.film(for: path) == nil ? "new, still" : "new, animated"
    }
}

// MARK: The assistant's side

/// `Perch --mcp`: reads what the assistant writes, line by line, and answers until it hangs up.
enum AssistantDesk {
    static func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        // Standard output belongs to the answers. Whatever a system framework prints goes to the log.
        let out = FileHandle(fileDescriptor: dup(STDOUT_FILENO))
        dup2(STDERR_FILENO, STDOUT_FILENO)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let server = AssistantServer(version: version) { await use($0, $1) }
        let reader = Thread {
            while let line = readLine() {
                guard line.contains(where: { !$0.isWhitespace }) else { continue }
                let done = DispatchSemaphore(value: 0)
                Task.detached {
                    if let reply = await server.answer(Data(line.utf8)) {
                        // The assistant is gone when nobody reads the answer.
                        do { try out.write(contentsOf: reply + Data("\n".utf8)) } catch { exit(0) }
                    }
                    done.signal()
                }
                done.wait()
            }
            exit(0)
        }
        reader.stackSize = 4 << 20
        reader.start()
        dispatchMain()
    }

    static func use(_ tool: String, _ arguments: [String: Any]) async -> AssistantReply {
        do {
            switch tool {
            case "list_apps": return try await list()
            case "get_app_icon": return try await look(arguments)
            case "set_app_icon": return try await change(arguments)
            case "reset_app_icon":
                let reply = try await knock(["do": "reset", "app": named(arguments)])
                let name = reply["name"] as? String ?? ""
                if reply["stays"] as? Bool == true {
                    return .failure(name + " still has the icon an earlier Perch gave it in Finder. macOS did not let Perch take it off.")
                }
                return AssistantReply(text: reply["changed"] as? Bool == true ? name + " has its own icon back." : name + " had its own icon already.")
            default: return .failure("Perch has no such tool.")
            }
        } catch {
            return .failure((error as? IconFilm.Problem)?.text ?? error.localizedDescription)
        }
    }

    private static func named(_ arguments: [String: Any]) throws -> String {
        guard let app = arguments["app"] as? String, !app.isEmpty else { throw IconFilm.Problem(text: "Say which app: app is missing.") }
        return app
    }

    private static func list() async throws -> AssistantReply {
        let reply = try await knock(["do": "apps"])
        let tiles = reply["dock"] as? [[String: String]] ?? []
        let dock: [String] = tiles.map { tile in "- \(tile["name"] ?? "") (icon: \(tile["icon"] ?? "")), \(tile["path"] ?? "")" }
        let others = reply["others"] as? [String] ?? []
        let first = dock.isEmpty ? "nothing" : dock.joined(separator: "\n")
        return AssistantReply(text: "In the dock:\n\(first)\n\nOther apps on this Mac:\n\(others.joined(separator: ", "))")
    }

    private static func look(_ arguments: [String: Any]) async throws -> AssistantReply {
        let reply = try await knock(["do": "icon", "app": named(arguments)])
        let name = reply["name"] as? String ?? ""
        if let film = reply["film"] as? String {
            guard let reel = IconFilm.load(URL(fileURLWithPath: film)) else { throw IconFilm.Problem(text: "The icon of " + name + " cannot be read.") }
            return AssistantReply(text: "\(name) has an animated icon: \(spoken(reel.frames.count, reel.length)). Some of its frames, first to last:", picture: IconFilm.strip(reel.frames))
        }
        let state = reply["icon"] as? String ?? "its own"
        let picture = (reply["png"] as? String).flatMap { Data(base64Encoded: $0) }
        return AssistantReply(text: "\(name) shows this icon (\(state)).", picture: picture)
    }

    private static func change(_ arguments: [String: Any]) async throws -> AssistantReply {
        let app = try named(arguments)
        guard let file = arguments["file"] as? String, !file.isEmpty else { throw IconFilm.Problem(text: "Say which file: file is missing.") }
        let path = ((file.hasPrefix("file://") ? URL(string: file)?.path ?? file : file) as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { throw IconFilm.Problem(text: "Give the full path of the file, from / on.") }
        // The app first: a wrong name is told at once, not after the film is read.
        let found = try await knock(["do": "find", "app": app])
        let made = try await IconFilm.make(
            from: URL(fileURLWithPath: path), fps: (arguments["fps"] as? NSNumber)?.doubleValue, cutOut: arguments["remove_background"] as? Bool ?? false
        )
        let reply: [String: Any]
        do {
            reply = try await knock([
                "do": "set", "app": found["path"] ?? app, "made": made.name, "frames": made.frames, "length": made.length, "trimmed": made.trimmed,
            ])
        } catch {
            IconFilm.remove(made.name)
            throw error
        }

        var text = (reply["name"] as? String ?? app) + " has the new icon in Perch"
        if reply["inDock"] as? Bool != true { text += ". It is not in the dock now, so the icon shows once it is" }
        text += "."
        if made.moves {
            text += " It plays " + spoken(made.frames, made.length) + " when the pointer comes to it"
            text += reply["inGroup"] as? Bool == true ? " in the opened group. On the group's tile it rests." : "."
            if made.trimmed { text += " The file is longer than an icon plays, so its end was left out." }
            if !made.closes { text += " Its last frame does not look like its first, so it jumps when it comes to rest. Lead the end back to the first frame if that is not meant." }
            if let still = reply["still"] as? String { text += " For now it stays on its first frame: " + still + "." }
            text += " Its frames, first to last:"
        }
        return AssistantReply(text: text, picture: IconFilm.strip(made))
    }

    private static func spoken(_ frames: Int, _ length: Double) -> String {
        String(frames) + " frames in " + String(format: "%.1f", length) + " seconds"
    }

    /// Asks the Perch that runs the dock, and waits for its answer.
    private static func knock(_ request: [String: Any]) async throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: request)
        for _ in 0..<40 {
            guard let port = CFMessagePortCreateRemote(nil, AssistantDoor.name as CFString) else {
                throw IconFilm.Problem(text: "Perch does not answer. Either it is not open, or assistants are not let in: ask the person to open Perch, then Settings, Icons, and to switch on \"Custom icons\" and \"Let assistants change icons\".")
            }
            var answer: Unmanaged<CFData>?
            guard CFMessagePortSendRequest(port, 0, data as CFData, 5, 20, CFRunLoopMode.defaultMode.rawValue, &answer) == Int32(kCFMessagePortSuccess),
                  let reply = answer?.takeRetainedValue(), let object = try JSONSerialization.jsonObject(with: reply as Data) as? [String: Any]
            else { throw IconFilm.Problem(text: "Perch is open but did not answer. Try again in a moment.") }
            if let error = object["error"] as? String { throw IconFilm.Problem(text: error) }
            if object["wait"] == nil { return object }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw IconFilm.Problem(text: "Perch is still reading the Applications folder. Try again in a moment.")
    }
}

// MARK: Connecting an assistant

/// Tells an assistant on this Mac where to find Perch's tools.
@MainActor
final class AssistantLinks: ObservableObject {
    static let shared = AssistantLinks()

    enum Client: String, CaseIterable, Identifiable {
        case chatGPT, claude
        var id: String { rawValue }
        var title: String { self == .chatGPT ? "ChatGPT and Codex" : "Claude Code" }
        /// What connects it from Terminal, for when Perch cannot.
        @MainActor var command: String {
            (self == .chatGPT ? "codex mcp add perch -- " : "claude mcp add --scope user perch -- ") + AssistantLinks.command
        }
    }

    @Published private(set) var connected: Set<Client> = []
    @Published private(set) var busy: Set<Client> = []
    @Published private(set) var notes: [Client: String] = [:]
    /// The assistants Perch could not connect by itself. Their command is offered then.
    @Published private(set) var stuck: Set<Client> = []

    private init() {}

    /// The program inside this copy of Perch, which the assistant starts with --mcp.
    nonisolated static var program: String { Bundle.main.executablePath ?? "/Applications/Perch.app/Contents/MacOS/Perch" }
    static var command: String { "\"" + program + "\" --mcp" }
    /// macOS runs an app it has not cleared from a place that is gone after a restart.
    nonisolated static var isAway: Bool { program.contains("/AppTranslocation/") }
    static let moveFirst = "Move Perch to the Applications folder first"
    nonisolated private static let inTerminal = "Copy the command and run it in Terminal."

    /// Claude Code keeps its servers in the home folder, or in the folder CLAUDE_CONFIG_DIR names. The
    /// app does not see that variable, so runClaude notes the place.
    nonisolated private static var claudeSettings: URL {
        URL(fileURLWithPath: UserDefaults.standard.string(forKey: "icons.claudeSettings") ?? NSHomeDirectory() + "/.claude.json")
    }
    /// The file itself when ~/.codex/config.toml is a link to it.
    nonisolated private static var codexSettings: URL { URL(fileURLWithPath: NSHomeDirectory() + "/.codex/config.toml").resolvingSymlinksInPath() }

    /// The settings came up: what an earlier click said may no longer be so.
    func opened() {
        notes = [:]
        stuck = []
        refresh()
    }

    /// Reads from the assistants' settings whether they know this copy of Perch.
    private func refresh() {
        Task {
            connected = await Task.detached(priority: .userInitiated) { () -> Set<Client> in
                Set(Client.allCases.filter { Self.known(to: $0) == Self.program })
            }.value
        }
    }

    /// The program an assistant would start for Perch now.
    nonisolated private static func known(to client: Client) -> String? {
        switch client {
        case .chatGPT:
            return (try? String(contentsOf: codexSettings, encoding: .utf8)).flatMap(CodexConfig.command)
        case .claude:
            let root = (try? Data(contentsOf: claudeSettings)).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            return ((root?["mcpServers"] as? [String: Any])?["perch"] as? [String: Any])?["command"] as? String
        }
    }

    func set(_ client: Client, connected on: Bool) {
        guard !busy.contains(client) else { return }
        guard !on || !Self.isAway else {
            notes[client] = Self.moveFirst
            return
        }
        busy.insert(client)
        notes[client] = nil
        Task {
            let note = await Task.detached(priority: .userInitiated) { client == .chatGPT ? Self.writeCodex(on) : Self.runClaude(on) }.value
            busy.remove(client)
            notes[client] = note
            let isIn = Self.known(to: client) == Self.program
            if on, !isIn { stuck.insert(client) } else { stuck.remove(client) }
            // Connecting an assistant is meant to let it in.
            if on, isIn { AssistantDoor.shared.isOpen = true }
            refresh()
        }
    }

    /// Adds Perch to the settings ChatGPT and Codex share, or takes it out. The rest of the file
    /// stays; a copy of it as it was is kept beside it.
    nonisolated private static func writeCodex(_ on: Bool) -> String {
        let file = codexSettings
        let folder = file.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: folder.path) else { return "Open ChatGPT or Codex once, then connect it" }
        do {
            var text = ""
            if FileManager.default.fileExists(atPath: file.path) {
                text = try String(contentsOf: file, encoding: .utf8)
                // The copy is of the file without Perch in it, so a later change does not replace it.
                // With Perch in the file from the start, the first change makes one all the same.
                let backup = folder.appendingPathComponent("config.toml.before-perch")
                if CodexConfig.removing(from: text) == text || !FileManager.default.fileExists(atPath: backup.path) {
                    try? FileManager.default.removeItem(at: backup)
                    try FileManager.default.copyItem(at: file, to: backup)
                }
            }
            guard let changed = on ? CodexConfig.adding(program, to: text) : CodexConfig.removing(from: text) else {
                return "Your ~/.codex/config.toml lists its servers in a way Perch cannot change. " + inTerminal
            }
            // The mode stays too: this file can hold keys.
            let mode = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] ?? 0o600
            try Data(changed.utf8).write(to: file, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
            return on ? "Connected. Open ChatGPT or Codex again to use it." : "Disconnected"
        } catch {
            return "Perch could not change ~/.codex/config.toml: " + error.localizedDescription
        }
    }

    /// Claude Code writes its own settings all the time, so its own command changes them.
    nonisolated private static func runClaude(_ on: Bool) -> String {
        // Perch is not started from a terminal, so the usual places of `claude` are added to the path.
        let find = "path=(~/.local/bin ~/.claude/local $path /opt/homebrew/bin /usr/local/bin ~/.npm-global/bin ~/.bun/bin ~/.nvm/versions/node/*/bin(N)); whence -p claude >/dev/null || exit 127; "
        let remove = "claude mcp remove --scope user perch"
        let add = "claude mcp add --scope user --transport stdio perch -- \"$0\" --mcp"
        let place = "print -r -- \"${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json\" > \"$1\""
        let steps: [String] = on ? [remove, add, place] : [remove, place]
        let script = find + steps.joined(separator: " >/dev/null 2>&1; ")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // A file and not a pipe: a login file of the person can start something that keeps a pipe open.
        let told = FileManager.default.temporaryDirectory.appendingPathComponent("perch-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: told) }
        process.arguments = ["-lc", script, program, told.path]
        process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "Perch could not run claude: " + error.localizedDescription }
        let late = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: late)
        process.waitUntilExit()
        late.cancel()
        if let settings = (try? String(contentsOf: told, encoding: .utf8))?.trimmingCharacters(in: .newlines), settings.hasPrefix("/") {
            UserDefaults.standard.set(settings, forKey: "icons.claudeSettings")
        }
        if process.terminationStatus == 127 { return "Perch did not find the claude command. " + inTerminal }
        guard (known(to: .claude) == program) == on else { return on ? "Claude Code did not take the change. " + inTerminal : "Claude Code did not take the change" }
        return on ? "Connected. New sessions only." : "Disconnected"
    }
}

/// Settings > Icons: who may change icons, and how they find Perch.
struct AssistantSettings: View {
    @ObservedObject private var studio = IconStudio.shared
    @ObservedObject private var links = AssistantLinks.shared
    @State private var copied: String?

    private static let request = "Make an animated icon for Finder and put it in my Perch dock."

    var body: some View {
        SettingsSection("Assistants", note: "A connected assistant draws an icon, still or animated, and hands it to Perch. Through Perch it sees the names, places and icons of the apps on this Mac, of the folders in your dock and of any other folder whose icon you changed or that it names, and changes icons, nothing else. Ask it, for example: " + Self.request) {
            FeatureToggle("icons.assistants")
            Group {
                ForEach(AssistantLinks.Client.allCases) { client in
                    let on = links.connected.contains(client)
                    SettingsRow(client.title, caption: links.notes[client] ?? (on ? "Connected" : nil)) {
                        if links.busy.contains(client) { ProgressView().controlSize(.small) }
                        if links.stuck.contains(client), !on { copy(client.command) }
                        Button(on ? "Disconnect" : "Connect") { links.set(client, connected: !on) }
                            .disabled(links.busy.contains(client))
                            .accessibilityLabel((on ? "Disconnect " : "Connect ") + client.title)
                    }
                }
                SettingsRow("Another assistant", caption: AssistantLinks.isAway ? AssistantLinks.moveFirst : "Anything that can start a local MCP server") {
                    copy(AssistantLinks.command).disabled(AssistantLinks.isAway)
                }
            }
            .disabled(!studio.enabled)
        }
        .onAppear { links.opened() }
    }

    private func copy(_ command: String) -> some View {
        Button(copied == command ? "Copied" : "Copy Command") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            copied = command
            after(1.6) { if copied == command { copied = nil } }
        }
    }
}
