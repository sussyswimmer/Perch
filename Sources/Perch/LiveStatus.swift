import AppKit
import Combine
import CoreAudio
import CoreMediaIO
import ScreenCaptureKit
import SwiftUI

// Live things beside the notch: Claude Code sessions, a screen recording, a focus session and a
// sleep timer. The "Now" tab of the open panel shows them in full, with the camera and microphone.

/// Everything live, in one object the pill can watch.
@MainActor
final class LiveStatus: ObservableObject {
    static let shared = LiveStatus()
    private var watching = Set<AnyCancellable>()

    private init() {
        let parts: [ObservableObjectPublisher] = [
            ClaudeSessions.shared.objectWillChange, ScreenRecorder.shared.objectWillChange,
            FocusSession.shared.objectWillChange, SleepTimer.shared.objectWillChange,
        ]
        for part in parts {
            part.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &watching)
        }
    }

    var leftWidth: CGFloat {
        ClaudeSessions.shared.shown.isEmpty ? 0 : 24
    }

    var rightWidth: CGFloat {
        (ScreenRecorder.shared.recording ? 84 : 0) + (FocusSession.shared.active ? 70 : 0) + (SleepTimer.shared.active ? 58 : 0) + DaylightChip.width
    }
}

// MARK: 1. Claude Code

struct ClaudeSession: Identifiable, Equatable {
    enum State: String { case working, done, permission }
    let id: String
    let state: State
    let cwd: String
    let time: Date
    let terminal: String
    var folder: String { cwd.isEmpty ? "Claude Code" : (cwd as NSString).lastPathComponent }
}

/// The state of each running Claude Code session. Hooks that Perch can add to Claude Code's
/// settings write one small file per session; Perch watches the folder they are in.
@MainActor
final class ClaudeSessions: ObservableObject {
    static let shared = ClaudeSessions()
    @Published private(set) var sessions: [ClaudeSession] = []
    @Published private(set) var note: String?
    private var stream: FSEventStreamRef?
    private var sweep: Timer?
    /// True while the hooks are being added.
    private var busy = false

    static var directory: URL { LayoutStore.directory.appendingPathComponent("Claude", isDirectory: true) }
    static var script: URL { LayoutStore.directory.appendingPathComponent("claude-hook.sh") }
    private static var settings: URL { URL(fileURLWithPath: NSHomeDirectory() + "/.claude/settings.json") }
    private static let mark = "Perch/claude-hook.sh"

    private init() {}

    /// Sessions worth showing: those at work or waiting, and those done in the last ten minutes.
    /// None while the sessions are switched off in Settings.
    var shown: [ClaudeSession] {
        guard NotchPrefs.shared.showClaude else { return [] }
        return sessions.filter { $0.state != .done || Date().timeIntervalSince($0.time) < 600 }
    }

    /// The most pressing state among them.
    var headline: ClaudeSession.State? {
        let all = shown
        if all.contains(where: { $0.state == .permission }) { return .permission }
        if all.contains(where: { $0.state == .working }) { return .working }
        return all.isEmpty ? nil : .done
    }

    func start() {
        guard stream == nil else { return }
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        let made = FSEventStreamCreate(
            nil, { _, _, _, _, _, _ in
                MainActor.assumeIsolated { ClaudeSessions.shared.reload() }
            }, nil, [Self.directory.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        )
        if let made {
            FSEventStreamSetDispatchQueue(made, DispatchQueue.main)
            FSEventStreamStart(made)
            stream = made
        }
        // "Done" fades after a while, with no new file to say so.
        sweep = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { if !ClaudeSessions.shared.sessions.isEmpty { ClaudeSessions.shared.reload() } }
        }
        reload()
    }

    func reload() {
        var out: [ClaudeSession] = []
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), data.count < 20_000,
                  let fields = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let state = (fields["state"] as? String).flatMap(ClaudeSession.State.init(rawValue:))
            else { continue }
            let time = Date(timeIntervalSince1970: (fields["time"] as? NSNumber)?.doubleValue ?? 0)
            // A session that has said nothing for half a day is over.
            if Date().timeIntervalSince(time) > 43_200 {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            out.append(ClaudeSession(
                id: file.deletingPathExtension().lastPathComponent, state: state, cwd: fields["cwd"] as? String ?? "",
                time: time, terminal: fields["terminal"] as? String ?? ""
            ))
        }
        out.sort { $0.time > $1.time }
        if out != sessions { sessions = out } else { objectWillChange.send() }
    }

    /// Brings the terminal a session runs in to the front.
    func focus(_ session: ClaudeSession) {
        let known = [
            "Apple_Terminal": "com.apple.Terminal", "iTerm.app": "com.googlecode.iterm2", "vscode": "com.microsoft.VSCode",
            "ghostty": "com.mitchellh.ghostty", "WarpTerminal": "dev.warp.Warp-Stable", "WezTerm": "com.github.wez.wezterm",
            "kitty": "net.kovidgoyal.kitty", "zed": "dev.zed.Zed",
        ]
        let wanted = known[session.terminal] ?? "com.apple.Terminal"
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: wanted)
        (apps.first ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").first)?.activate(options: [.activateAllWindows])
        NotchController.shared.collapseAll()
    }

    // MARK: Hooks

    /// What Perch is told of: a prompt that was sent, a tool that ran (the permission it may have
    /// waited for was given), a word from Claude Code, the ways a turn ends, and the end of a session.
    nonisolated private static let events = [
        (event: "UserPromptSubmit", state: "working"), (event: "PostToolUse", state: "resume"),
        (event: "Notification", state: "notify"), (event: "Stop", state: "done"), (event: "SessionEnd", state: "end"),
    ]
    /// A tool that failed, a turn that an error or a person ended, each with a Claude Code that knows it.
    /// An older one warns of a hook it does not know at every start. One before 2.1.101 does worse: it
    /// then leaves out all of the settings, so these are added only for a version that was found.
    nonisolated private static let laterEvents = [
        (event: "PostToolUseFailure", state: "resume", since: [2, 1, 42]), (event: "StopFailure", state: "done", since: [2, 1, 78]),
        (event: "Interrupt", state: "done", since: [2, 1, 335]),
    ]

    private static func command(_ state: String) -> String { "\"" + script.path + "\" " + state }

    /// Perch's hooks in Claude Code's settings, as "event command".
    private var hooks: Set<String> {
        guard let data = try? Data(contentsOf: Self.settings), let root = HookText.object(data) else { return [] }
        return Set(HookText.ours(in: root, mark: Self.mark))
    }

    var hooksInstalled: Bool { !hooks.isEmpty }

    /// True when the hooks are those of an earlier Perch, which knew fewer.
    var hooksBehind: Bool {
        let found = hooks
        return !found.isEmpty && !Self.events.allSatisfy { found.contains($0.event + " " + Self.command($0.state)) }
    }

    /// Adds Perch's hooks to Claude Code's settings, or takes them out. The rest of the file stays
    /// as it is written; a copy of it as it was before Perch is kept beside it.
    func setHooks(installed: Bool) {
        guard !busy else { return }
        guard installed else { return change(to: []) }
        busy = true
        note = "Adding the hooks…"
        Task {
            let version = await Task.detached(priority: .userInitiated) { Self.claudeVersion() }.value
            busy = false
            change(to: Self.wanted(for: version))
        }
    }

    /// The hooks for one version of Claude Code. Without a version only those that all of them know.
    nonisolated private static func wanted(for version: [Int]?) -> [(event: String, state: String)] {
        let later = laterEvents.filter { version?.lexicographicallyPrecedes($0.since) == false }
        return events + later.map { (event: $0.event, state: $0.state) }
    }

    private func change(to wanted: [(event: String, state: String)]) {
        let installed = !wanted.isEmpty
        let files = FileManager.default
        let file = Self.target(of: Self.settings)
        do {
            let exists = files.fileExists(atPath: file.path)
            let data = exists ? try Data(contentsOf: file) : Data("{}\n".utf8)
            guard let root = HookText.object(data) else {
                note = "~/.claude/settings.json is not valid JSON. Perch left it alone."
                return
            }
            guard let changed = HookText.change(data, to: wanted.map { ($0.event, Self.command($0.state)) }, mark: Self.mark) else {
                note = "~/.claude/settings.json is written in a way Perch cannot change. Perch left it alone."
                return
            }
            if installed { try Self.writeScript(Self.hookSource) }
            if changed != data {
                // The copy is of the file without Perch in it, so a later change adds none.
                if installed, exists, HookText.ours(in: root, mark: Self.mark).isEmpty { try Self.keepCopy(of: file, data) }
                try files.createDirectory(at: Self.settings.deletingLastPathComponent(), withIntermediateDirectories: true)
                // The mode stays too: this file can hold keys.
                let mode = (try? files.attributesOfItem(atPath: file.path))?[.posixPermissions] ?? 0o600
                try changed.write(to: file, options: .atomic)
                try? files.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
            }
            if !installed { forgetSessions() }
            note = installed ? "Hooks added. New sessions only." : "Hooks removed"
        } catch {
            note = "Perch could not write the settings: " + error.localizedDescription
        }
    }

    /// The file itself when the settings are a link to it, also when nothing is there yet.
    private static func target(of link: URL) -> URL {
        var file = link
        for _ in 0 ..< 16 {
            // The folder first: a path that starts with ".." counts from where the folder really is.
            let folder = file.deletingLastPathComponent().resolvingSymlinksInPath()
            file = folder.appendingPathComponent(file.lastPathComponent)
            guard let next = try? FileManager.default.destinationOfSymbolicLink(atPath: file.path) else { break }
            file = next.hasPrefix("/") ? URL(fileURLWithPath: next) : URL(fileURLWithPath: folder.path + "/" + next).standardizedFileURL
        }
        return file
    }

    /// Keeps the settings as they were before Perch. A copy that is there already is never written over.
    private static func keepCopy(of file: URL, _ data: Data) throws {
        let files = FileManager.default
        for number in 1... {
            let copy = settings.deletingLastPathComponent()
                .appendingPathComponent("settings.json.before-perch" + (number == 1 ? "" : "-" + String(number)))
            guard let found = try? files.attributesOfItem(atPath: copy.path) else {
                try files.copyItem(at: file, to: copy)
                return
            }
            // An earlier Perch could leave a link here, which is no copy.
            if found[.type] as? FileAttributeType == .typeRegular, (try? Data(contentsOf: copy)) == data { return }
        }
    }

    /// Without hooks nothing would ever change the marks again, so they go.
    private func forgetSessions() {
        // A session that is still open may call the script until it ends. It then finds one that does nothing.
        if FileManager.default.fileExists(atPath: Self.script.path) { try? Self.writeScript("#!/bin/sh\n# Written by Perch. Its hooks were removed.\ncat > /dev/null\n") }
        for file in (try? FileManager.default.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: file)
        }
        reload()
    }

    private static func writeScript(_ source: String) throws {
        try source.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    }

    /// The version of the Claude Code on this Mac, or nil. Asked of the command itself, found the way
    /// Settings > Icons finds it: Perch is not started from a terminal.
    nonisolated private static func claudeVersion() -> [Int]? {
        let find = "path=(~/.local/bin ~/.claude/local $path /opt/homebrew/bin /usr/local/bin ~/.npm-global/bin ~/.bun/bin ~/.nvm/versions/node/*/bin(N)); "
        // A file and not a pipe: a login file of the person can start something that keeps a pipe open.
        let told = FileManager.default.temporaryDirectory.appendingPathComponent("perch-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: told) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", find + "claude --version > \"$0\"", told.path]
        process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let late = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: late)
        process.waitUntilExit()
        late.cancel()
        return version(in: (try? String(contentsOf: told, encoding: .utf8)) ?? "")
    }

    /// The numbers of "2.1.335 (Claude Code)".
    nonisolated static func version(in text: String) -> [Int]? {
        let numbers = text.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isNumber || $0 == "." }.split(separator: ".").compactMap { Int($0) }
        return numbers.count == 3 ? numbers : nil
    }

    /// The hook: reads what Claude Code hands it and writes the state of that session.
    nonisolated private static let hookSource = #"""
    #!/bin/sh
    # Written by Perch. Records the state of a Claude Code session for Perch's notch panel.
    state="$1"
    dir="$HOME/Library/Application Support/Perch/Claude"
    input=$(cat)
    # A tool ran. That is news only while a session waits for a permission, so mostly this ends here.
    if [ "$state" = "resume" ]; then
      grep -qs '"state":"permission"' "$dir"/*.json || exit 0
    fi
    id=$(printf '%s' "$input" | /usr/bin/plutil -extract session_id raw -o - - 2>/dev/null) || exit 0
    case "$id" in ""|*[!A-Za-z0-9_-]*) exit 0 ;; esac
    if [ "$state" = "resume" ]; then
      grep -qs '"state":"permission"' "$dir/$id.json" || exit 0
      state=working
    fi
    if [ "$state" = "end" ]; then
      rm -f "${dir:?}/${id:?}.json"
      exit 0
    fi
    cwd=$(printf '%s' "$input" | /usr/bin/plutil -extract cwd raw -o - - 2>/dev/null)
    if [ "$state" = "notify" ]; then
      message=$(printf '%s' "$input" | /usr/bin/plutil -extract message raw -o - - 2>/dev/null)
      case "$message" in *ermission*) state=permission ;; *) state=done ;; esac
    fi
    mkdir -p "$dir"
    safe=$(printf '%s' "$cwd" | tr -d '\n\r' | sed 's/\\/\\\\/g; s/"/\\"/g')
    term=$(printf '%s' "$TERM_PROGRAM" | tr -cd 'A-Za-z0-9._-')
    # Tools can run side by side, so each call writes a file of its own first.
    printf '{"state":"%s","cwd":"%s","time":%s,"terminal":"%s"}\n' "$state" "$safe" "$(date +%s)" "$term" > "$dir/$id.$$.tmp" && mv "$dir/$id.$$.tmp" "$dir/$id.json"
    exit 0

    """#
}

/// Adds and removes Perch's hooks in the text of Claude Code's settings. Only the pieces concerned
/// change, so the rest stays as its owner wrote it: the order, the spacing and the numbers.
struct HookText {
    private var bytes: [UInt8]

    /// One member of an object or one entry of a list, and where in the text it is.
    private struct Part {
        var key = ""
        var start: Int
        var value: Range<Int>
    }

    static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// The settings with these hooks of Perch in them and no others of its own. nil when they are
    /// written in a way this cannot change.
    static func change(_ data: Data, to wanted: [(event: String, command: String)], mark: String) -> Data? {
        guard let before = object(data) else { return nil }
        var text = HookText(bytes: Array(data))
        while let cut = text.unwanted(wanted, mark: mark) { text.bytes.removeSubrange(cut) }
        let there = object(Data(text.bytes)).map { ours(in: $0, mark: mark) } ?? []
        for hook in wanted where !there.contains(hook.event + " " + hook.command) {
            guard text.add(hook.event, hook.command) else { return nil }
        }
        // Read back before any of it may reach the file: the hooks asked for, and all else the same.
        let changed = Data(text.bytes)
        guard let after = object(changed), ours(in: after, mark: mark).sorted() == wanted.map({ $0.event + " " + $0.command }).sorted(),
              others(in: after, mark: mark) as NSDictionary == others(in: before, mark: mark) as NSDictionary else { return nil }
        return changed
    }

    // MARK: What the settings hold

    private static func entries(_ root: [String: Any]) -> [String: [Any]] {
        ((root["hooks"] as? [String: Any]) ?? [:]).compactMapValues { $0 as? [Any] }
    }

    /// Perch's hooks as "event command".
    static func ours(in root: [String: Any], mark: String) -> [String] {
        entries(root).flatMap { event, list in
            list.flatMap { (($0 as? [String: Any])?["hooks"] as? [Any]) ?? [] }
                .compactMap { ($0 as? [String: Any])?["command"] as? String }
                .filter { $0.contains(mark) }.map { event + " " + $0 }
        }
    }

    /// The settings without Perch's hooks, and without what is empty then.
    private static func others(in root: [String: Any], mark: String) -> [String: Any] {
        var out = root
        guard var hooks = root["hooks"] as? [String: Any] else { return out }
        for (event, list) in entries(root) {
            let left = list.compactMap { entry -> Any? in
                guard var fields = entry as? [String: Any], let all = fields["hooks"] as? [Any] else { return entry }
                let rest = all.filter { (($0 as? [String: Any])?["command"] as? String)?.contains(mark) != true }
                fields["hooks"] = rest
                return rest.isEmpty && !all.isEmpty ? nil : fields
            }
            hooks[event] = left.isEmpty ? nil : left
        }
        out["hooks"] = hooks.isEmpty ? nil : hooks
        return out
    }

    // MARK: Where it is

    private var root: Range<Int>? {
        let start = JSONText.start(of: bytes)
        return JSONText.end(of: bytes, at: start).map { start ..< $0 }
    }

    /// What is in an object or a list, or nil when it is not one.
    private func parts(_ range: Range<Int>, of kind: UInt8) -> [Part]? {
        guard bytes[range.lowerBound] == kind else { return nil }
        var out: [Part] = []
        var at = JSONText.skip(bytes, range.lowerBound + 1)
        while at < range.upperBound - 1 {
            var part = Part(start: at, value: at ..< at)
            if kind == JSONText.object {
                guard let name = JSONText.key(of: bytes, at: at) else { return nil }
                part.key = name.key
                at = name.value
            }
            guard let after = JSONText.end(of: bytes, at: at), after > at else { return nil }
            part.value = at ..< after
            out.append(part)
            at = JSONText.skip(bytes, after)
            guard at < range.upperBound - 1 else { break }
            // A comma with nothing behind it is not JSON, though some readers let it pass.
            guard bytes[at] == UInt8(ascii: ",") else { return nil }
            at = JSONText.skip(bytes, at + 1)
            guard at < range.upperBound - 1 else { return nil }
        }
        return out
    }

    // MARK: Taking out

    /// A piece of the text to take out: a hook of Perch that is not wanted, with all that held only it.
    private func unwanted(_ wanted: [(event: String, command: String)], mark: String) -> Range<Int>? {
        guard let root, let members = parts(root, of: JSONText.object), let at = members.firstIndex(where: { $0.key == "hooks" }),
              let events = parts(members[at].value, of: JSONText.object) else { return nil }
        for (number, event) in events.enumerated() {
            var seen = false
            let entries = parts(event.value, of: JSONText.list) ?? []
            for (row, entry) in entries.enumerated() {
                guard let inside = parts(entry.value, of: JSONText.object)?.first(where: { $0.key == "hooks" })?.value else { continue }
                let hooks = parts(inside, of: JSONText.list) ?? []
                for (place, hook) in hooks.enumerated() {
                    guard let line = parts(hook.value, of: JSONText.object)?.first(where: { $0.key == "command" })?.value,
                          let command = JSONText.string(bytes[line]), command.contains(mark) else { continue }
                    if !seen, wanted.contains(where: { $0.event == event.key && $0.command == command }) {
                        seen = true
                        continue
                    }
                    if hooks.count > 1 { return cut(hooks, place, in: inside) }
                    if entries.count > 1 { return cut(entries, row, in: event.value) }
                    if events.count > 1 { return cut(events, number, in: members[at].value) }
                    return cut(members, at, in: root)
                }
            }
        }
        return nil
    }

    /// One part and the comma that goes with it.
    private func cut(_ parts: [Part], _ index: Int, in range: Range<Int>) -> Range<Int> {
        if index + 1 < parts.count { return parts[index].start ..< parts[index + 1].start }
        if index > 0 { return parts[index - 1].value.upperBound ..< parts[index].value.upperBound }
        return range.lowerBound + 1 ..< range.upperBound - 1
    }

    // MARK: Putting in

    private typealias Line = (depth: Int, text: String)

    private mutating func add(_ event: String, _ command: String) -> Bool {
        guard let root, let members = parts(root, of: JSONText.object),
              let line = try? JSONSerialization.data(withJSONObject: [command], options: .withoutEscapingSlashes) else { return false }
        let entry: [Line] = [
            (0, "{"), (1, "\"hooks\": ["), (2, "{"), (3, "\"type\": \"command\","),
            (3, "\"command\": " + String(decoding: line.dropFirst().dropLast(), as: UTF8.self)), (2, "}"), (1, "]"), (0, "}"),
        ]
        let whole = Self.wrap("\"" + event + "\": [", entry, "]")
        guard let hooks = members.first(where: { $0.key == "hooks" })?.value else {
            insert(Self.wrap("\"hooks\": {", whole, "}"), into: root, holding: members)
            return true
        }
        guard let events = parts(hooks, of: JSONText.object) else { return false }
        guard let list = events.first(where: { $0.key == event })?.value else {
            insert(whole, into: hooks, holding: events)
            return true
        }
        guard let entries = parts(list, of: JSONText.list) else { return false }
        insert(entry, into: list, holding: entries)
        return true
    }

    private static func wrap(_ first: String, _ lines: [Line], _ last: String) -> [Line] {
        [(0, first)] + lines.map { ($0.depth + 1, $0.text) } + [(0, last)]
    }

    /// Puts lines behind the last part, spaced the way the parts before them are.
    private mutating func insert(_ lines: [Line], into range: Range<Int>, holding parts: [Part]) {
        let newline = bytes.contains(13) ? "\r\n" : "\n"
        guard let last = parts.last else {
            // An empty one says nothing about spacing. The line it is on tells how far it is in.
            let inLines = bytes.contains(10) || range == root
            let base = inLines ? indent(of: range.lowerBound) : ""
            let text = inLines ? newline + base + unit + written(lines, base + unit, newline) + newline + base : written(lines, nil, newline)
            bytes.replaceSubrange(range.lowerBound + 1 ..< range.upperBound - 1, with: Array(text.utf8))
            return
        }
        let lead = space(before: last.start)
        let base = lead.lastIndex(of: 10).map { String(decoding: lead[($0 + 1)...], as: UTF8.self) }
        let between = base != nil || parts.count > 1 ? String(decoding: lead, as: UTF8.self) : " "
        let text = "," + between + written(lines, base, newline)
        bytes.insert(contentsOf: Array(text.utf8), at: last.value.upperBound)
    }

    /// The lines one below the other, or in one line when there is no indent.
    private func written(_ lines: [Line], _ base: String?, _ newline: String) -> String {
        guard let base else { return lines.map { $0.text.hasSuffix(",") ? $0.text + " " : $0.text }.joined() }
        return lines.map { String(repeating: unit, count: $0.depth) + $0.text }.joined(separator: newline + base)
    }

    private func space(before place: Int) -> [UInt8] {
        var at = place
        while at > 0, JSONText.isSpace(bytes[at - 1]) { at -= 1 }
        return Array(bytes[at ..< place])
    }

    private func indent(of place: Int) -> String {
        let start = bytes[..<place].lastIndex(of: 10).map { $0 + 1 } ?? 0
        return String(decoding: bytes[start...].prefix { $0 == 32 || $0 == 9 }, as: UTF8.self)
    }

    /// How far one level goes in: as far as the first member of the file.
    private var unit: String {
        guard let root, let first = parts(root, of: JSONText.object)?.first else { return "  " }
        let lead = space(before: first.start)
        guard let line = lead.lastIndex(of: 10) else { return "  " }
        return String(decoding: lead[(line + 1)...], as: UTF8.self)
    }
}

/// Finds its way in the bytes of a JSON text, also of one that is cut short.
enum JSONText {
    static let object = UInt8(ascii: "{"), list = UInt8(ascii: "["), quote = UInt8(ascii: "\"")

    static func isSpace(_ byte: UInt8) -> Bool { byte == 32 || byte == 9 || byte == 10 || byte == 13 }

    static func skip(_ bytes: [UInt8], _ start: Int) -> Int {
        var at = start
        while at < bytes.count, isSpace(bytes[at]) { at += 1 }
        return at
    }

    /// Where the text begins. Some editors put a mark of three bytes in front.
    static func start(of bytes: [UInt8]) -> Int { skip(bytes, bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0) }

    /// The place behind the value that starts here. nil when the text ends before it does.
    static func end(of bytes: [UInt8], at start: Int) -> Int? {
        guard start < bytes.count else { return nil }
        var at = start, depth = 0
        repeat {
            switch bytes[at] {
            case quote:
                at += 1
                while at < bytes.count, bytes[at] != quote { at += bytes[at] == UInt8(ascii: "\\") ? 2 : 1 }
            case object, list: depth += 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"): depth -= 1
            default:
                // A number, true, false or null, or what stands between the values.
                if depth == 0 {
                    while at < bytes.count, !isSpace(bytes[at]), !",]}".utf8.contains(bytes[at]) { at += 1 }
                    return at
                }
            }
            at += 1
        } while depth > 0 && at < bytes.count
        return depth == 0 && at <= bytes.count ? at : nil
    }

    static func string(_ bytes: ArraySlice<UInt8>) -> String? {
        (try? JSONSerialization.jsonObject(with: Data([list] + bytes + [UInt8(ascii: "]")])) as? [Any])?.first as? String
    }

    /// The name of a member and where its value starts.
    static func key(of bytes: [UInt8], at start: Int) -> (key: String, value: Int)? {
        guard start < bytes.count, bytes[start] == quote, let after = end(of: bytes, at: start), let key = string(bytes[start ..< after]) else { return nil }
        let colon = skip(bytes, after)
        guard colon < bytes.count, bytes[colon] == UInt8(ascii: ":") else { return nil }
        return (key, skip(bytes, colon + 1))
    }

    /// The members of the object the text is, as far as it goes.
    static func members(of bytes: [UInt8], _ tell: (String, Int) -> Void) {
        var at = start(of: bytes)
        guard at < bytes.count, bytes[at] == object else { return }
        at = skip(bytes, at + 1)
        while let member = key(of: bytes, at: at) {
            tell(member.key, member.value)
            guard let after = end(of: bytes, at: member.value) else { return }
            at = skip(bytes, after)
            guard at < bytes.count, bytes[at] == UInt8(ascii: ",") else { return }
            at = skip(bytes, at + 1)
        }
    }

    /// The whole entries of the list that starts here.
    static func entries(of bytes: [UInt8], at start: Int) -> [Range<Int>] {
        guard start < bytes.count, bytes[start] == list else { return [] }
        var out: [Range<Int>] = []
        var at = skip(bytes, start + 1)
        while at < bytes.count, bytes[at] != UInt8(ascii: "]"), let after = end(of: bytes, at: at), after > at {
            out.append(at ..< after)
            at = skip(bytes, after)
            guard at < bytes.count, bytes[at] == UInt8(ascii: ",") else { break }
            at = skip(bytes, at + 1)
        }
        return out
    }
}

// MARK: 2. Camera and microphone

/// Whether the camera or the microphone is in use, by any app. Asked every two seconds.
@MainActor
final class CaptureWatch: ObservableObject {
    static let shared = CaptureWatch()
    @Published private(set) var camera = false
    @Published private(set) var mic = false
    /// The apps using the microphone, where macOS says (14.2 and later).
    @Published private(set) var micApps: [String] = []
    @Published private(set) var muted = false
    private var timer: Timer?

    private init() {}

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { CaptureWatch.shared.check() }
        }
        timer?.tolerance = 0.5
        check()
    }

    private static func read<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ start: Value) -> Value? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = start
        let ok = withUnsafeMutableBytes(of: &value) { bytes -> Bool in
            guard let base = bytes.baseAddress else { return false }
            var size = UInt32(bytes.count)
            return AudioObjectGetPropertyData(object, &address, 0, nil, &size, base) == noErr
        }
        return ok ? value : nil
    }

    private static var input: AudioDeviceID {
        read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, AudioDeviceID(0)) ?? 0
    }

    private func check() {
        guard Power.shared.awake, NotchPrefs.shared.enabled else { return }
        let device = Self.input
        let running = device != 0 && (Self.read(device, kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0) != 0
        if running != mic { mic = running }
        let quiet = device != 0 && (Self.read(device, kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, UInt32(0)) ?? 0) != 0
        if quiet != muted { muted = quiet }
        let apps = running ? Self.appsUsingInput() : []
        if apps != micApps { micApps = apps }
        let seen = Self.cameraRunning()
        if seen != camera { camera = seen }
    }

    /// The names of the apps recording sound, from the list of audio processes ('prs#', 'piri', 'ppid').
    private static func appsUsingInput() -> [String] {
        var address = AudioObjectPropertyAddress(mSelector: 0x7072_7323, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(0)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }
        var names: [String] = []
        for object in objects {
            guard (read(object, 0x7069_7269, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0) != 0,
                  let pid = read(object, 0x7070_6964, kAudioObjectPropertyScopeGlobal, pid_t(0)), pid != ProcessInfo.processInfo.processIdentifier,
                  let name = NSRunningApplication(processIdentifier: pid)?.localizedName, !names.contains(name)
            else { continue }
            names.append(name)
        }
        return names
    }

    private static func cameraRunning() -> Bool {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var size = UInt32(0)
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == 0, size > 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used = UInt32(0)
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == 0 else { return false }
        for device in devices {
            var running = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var value = UInt32(0)
            var got = UInt32(0)
            if CMIOObjectGetPropertyData(device, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &value) == 0, value != 0 { return true }
        }
        return false
    }

    /// Mutes or unmutes the microphone for every app.
    func setMuted(_ on: Bool) {
        let device = Self.input
        guard device != 0 else { return }
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var value = UInt32(on ? 1 : 0)
        if AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr { muted = on }
    }
}

// MARK: 3. Screen recording

@available(macOS 15.0, *)
private final class RecordingEvents: NSObject, SCRecordingOutputDelegate {}

/// Records the main display to a movie in the Movies folder. Stop only ever ends a recording
/// that Perch started; other apps' recordings are not Perch's to touch.
@MainActor
final class ScreenRecorder: ObservableObject {
    static let shared = ScreenRecorder()
    @Published private(set) var recording = false
    @Published private(set) var startedAt = Date()
    @Published private(set) var note: String?
    private var stream: SCStream?
    private var events: AnyObject?
    private var file: URL?

    private init() {}

    func start() {
        guard !recording else { return }
        guard #available(macOS 15.0, *) else {
            note = "Recording needs macOS 15 or later."
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            note = "Allow Screen Recording for Perch, then restart Perch."
            return
        }
        note = nil
        Task {
            do {
                let content = try await SCShareableContent.current
                guard let display = content.displays.first else { return }
                let setup = SCStreamConfiguration()
                let scale = Int(NSScreen.main?.backingScaleFactor ?? 2)
                setup.width = display.width * scale
                setup.height = display.height * scale
                setup.capturesAudio = true
                setup.showsCursor = true
                let made = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: setup, delegate: nil)
                let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: ".")
                let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Movies")
                let target = movies.appendingPathComponent("Perch Recording " + stamp + ".mov")
                let plan = SCRecordingOutputConfiguration()
                plan.outputURL = target
                let delegate = RecordingEvents()
                try made.addRecordingOutput(SCRecordingOutput(configuration: plan, delegate: delegate))
                try await ScreenDoor.look { try await made.startCapture() }
                self.stream = made
                self.events = delegate
                self.file = target
                self.startedAt = Date()
                self.recording = true
            } catch {
                self.note = "The recording did not start: " + error.localizedDescription
            }
        }
    }

    func stop() {
        guard recording, let stream else { return }
        recording = false
        self.stream = nil
        let saved = file
        Task {
            try? await stream.stopCapture()
            if let saved {
                NoticeCenter.shared.post(.info(symbol: "record.circle", title: "Recording saved", detail: saved.lastPathComponent), hold: 4)
                NSWorkspace.shared.activateFileViewerSelecting([saved])
            }
        }
    }
}

// MARK: The pill

/// The Claude Code mark to the left of the notch.
struct LiveChipsLeft: View {
    let side: CGFloat
    @ObservedObject private var claude = ClaudeSessions.shared

    var body: some View {
        // White marks only: the glyph tells the state, and a finished session is the quieter white.
        if let state = claude.headline {
            Image(systemName: state == .done ? "checkmark.circle.fill" : state == .permission ? "exclamationmark.circle.fill" : "asterisk.circle.fill")
                .font(.system(size: side * 0.78, weight: .semibold))
                .foregroundStyle(state == .done ? Film.secondary : Film.ink)
                .accessibilityLabel("Claude Code: " + state.rawValue)
        }
    }
}

/// Timers and the recording to the right of the notch.
struct LiveChipsRight: View {
    let side: CGFloat
    @ObservedObject private var recorder = ScreenRecorder.shared
    @ObservedObject private var focus = FocusSession.shared
    @ObservedObject private var sleep = SleepTimer.shared

    var body: some View {
        if recorder.recording {
            Circle().fill(Film.ink).frame(width: 8, height: 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Fmt.clock(context.date.timeIntervalSince(recorder.startedAt)))
                    .font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Film.ink).fixedSize()
            }
            Button { recorder.stop() } label: {
                Image(systemName: "stop.fill").font(.system(size: 7, weight: .heavy)).foregroundStyle(Film.onInk)
                    .frame(width: 16, height: 16).background(Film.ink, in: Circle())
            }
            .buttonStyle(.plain)
            .help("Stop the recording")
            .accessibilityLabel("Stop the recording")
        }
        if focus.active {
            RingGauge(value: focus.progress, color: Film.ink, width: 2.5, animated: false).frame(width: side, height: side)
            Text(Fmt.clock(focus.remaining.rounded(.up))).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                .foregroundStyle(Film.ink).fixedSize()
        }
        if sleep.active {
            Image(systemName: "moon.fill").font(.system(size: 9)).foregroundStyle(Film.secondary)
            Text(sleep.label).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Film.secondary).fixedSize()
        }
        DaylightChip(side: side)
    }
}

// MARK: The Now tab

struct LiveTab: View {
    @ObservedObject private var claude = ClaudeSessions.shared
    @ObservedObject private var capture = CaptureWatch.shared
    @ObservedObject private var recorder = ScreenRecorder.shared
    @Environment(\.tile) private var t

    var body: some View {
        HStack(spacing: 10) {
            FocusCard().frame(width: 270)
            card { sessions }
            card { captureCard }.frame(width: 226)
        }
        .foregroundStyle(Film.ink)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .filmPane(radius: t.radius)
    }

    private func heading(_ text: String) -> some View {
        FilmLabel(text)
    }

    private var sessions: some View {
        VStack(alignment: .leading, spacing: 5) {
            heading("Claude Code")
            if claude.shown.isEmpty {
                Text(!NotchPrefs.shared.showClaude ? "Off" : claude.hooksInstalled ? "No sessions" : "Hooks not added")
                    .font(.system(size: 11.5)).foregroundStyle(Film.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 3) {
                        ForEach(claude.shown) { session in
                            Button { claude.focus(session) } label: {
                                HStack(spacing: 7) {
                                    Circle().fill(color(session.state)).frame(width: 8, height: 8)
                                    Text(session.folder).font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Text(session.state == .working ? "Working" : session.state == .done ? "Done" : "Needs permission")
                                        .font(.system(size: 11, weight: .medium)).foregroundStyle(color(session.state))
                                        // The name gives way, not what the session needs.
                                        .lineLimit(1).fixedSize()
                                }
                                .padding(.horizontal, 8).frame(height: 26)
                                .filmPane(Film.lifted, radius: Film.Radius.m)
                                .contentShape(Film.shape(Film.Radius.m))
                            }
                            .buttonStyle(.plain)
                            .help("Bring its terminal to the front")
                        }
                    }
                }
            }
        }
    }

    /// A session that needs you is full white; a finished one is the quieter white.
    private func color(_ state: ClaudeSession.State) -> Color {
        state == .done ? Film.secondary : Film.ink
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The card has no room for both.
            if let note = recorder.note {
                Text(note).font(.system(size: 10)).foregroundStyle(Film.secondary).lineLimit(1).minimumScaleFactor(0.7).help(note)
            } else {
                heading("Camera and microphone")
            }
            HStack(spacing: 6) {
                Circle().fill(capture.camera ? Film.ink : Film.strong).frame(width: 8, height: 8)
                Text(capture.camera ? "Camera in use" : "Camera off").font(.system(size: 12, weight: .medium))
            }
            HStack(spacing: 6) {
                Circle().fill(capture.mic ? Film.ink : Film.strong).frame(width: 8, height: 8)
                Text(capture.mic ? (capture.micApps.isEmpty ? "Microphone in use" : "Mic: " + capture.micApps.joined(separator: ", ")) : "Microphone off")
                    .font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                pill(capture.muted ? "Unmute Mic" : "Mute Mic", capture.muted ? "mic.slash.fill" : "mic.fill", on: capture.muted) { capture.setMuted(!capture.muted) }
                if recorder.recording {
                    pill("Stop", "stop.fill", on: true) { recorder.stop() }
                } else {
                    pill("Record", "record.circle", on: false) {
                        NotchController.shared.collapseAll()
                        recorder.start()
                    }
                }
            }
        }
    }

    private func pill(_ title: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // On is the film's white block; off is a hairline box.
            Label(title, systemImage: symbol).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(on ? Film.onInk : Film.ink)
                .padding(.horizontal, 10).frame(height: 26)
                .filmPane(on ? Film.ink : Film.control, edge: on ? Film.ink : Film.hairline, radius: Film.Radius.m)
                .contentShape(Film.shape(Film.Radius.m))
        }
        .buttonStyle(PressableStyle())
    }
}
