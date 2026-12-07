import AppKit
import Combine
import CoreAudio
import CoreMediaIO
import ScreenCaptureKit
import SwiftUI

// Live things beside the notch: Claude Code sessions, the camera and microphone, a screen
// recording, a focus session and a sleep timer. The "Now" tab of the open panel shows them in full.

/// Everything live, in one object the pill can watch.
@MainActor
final class LiveStatus: ObservableObject {
    static let shared = LiveStatus()
    private var watching = Set<AnyCancellable>()

    private init() {
        let parts: [ObservableObjectPublisher] = [
            ClaudeSessions.shared.objectWillChange, CaptureWatch.shared.objectWillChange, ScreenRecorder.shared.objectWillChange,
            FocusSession.shared.objectWillChange, SleepTimer.shared.objectWillChange,
        ]
        for part in parts {
            part.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &watching)
        }
    }

    var leftWidth: CGFloat {
        let dots = NotchPrefs.shared.showCapture
        return (ClaudeSessions.shared.shown.isEmpty ? 0 : 24) + (dots && CaptureWatch.shared.camera ? 13 : 0) + (dots && CaptureWatch.shared.mic ? 13 : 0)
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

    private static func isOurs(_ entry: [String: Any]) -> Bool {
        (entry["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String)?.contains(mark) == true }
    }

    private enum Settings {
        case missing, unreadable
        case found([String: Any])
    }

    private func readSettings() -> Settings {
        guard FileManager.default.fileExists(atPath: Self.settings.path) else { return .missing }
        guard let data = try? Data(contentsOf: Self.settings), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .unreadable }
        return .found(root)
    }

    var hooksInstalled: Bool {
        guard case .found(let root) = readSettings(), let hooks = root["hooks"] as? [String: Any] else { return false }
        return hooks.values.contains { ($0 as? [[String: Any]] ?? []).contains(where: Self.isOurs) }
    }

    /// Adds Perch's three hooks to Claude Code's settings, or takes them out. Hooks that are
    /// already there stay; a copy of the file as it was is kept beside it.
    func setHooks(installed: Bool) {
        var root: [String: Any] = [:]
        switch readSettings() {
        case .unreadable:
            note = "~/.claude/settings.json is not valid JSON. Perch left it alone."
            return
        case .found(let found):
            root = found
            let backup = Self.settings.deletingLastPathComponent().appendingPathComponent("settings.json.before-perch")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: Self.settings, to: backup)
        case .missing:
            break
        }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let command = "\"" + Self.script.path + "\" "
        for (event, state) in [("UserPromptSubmit", "working"), ("Notification", "notify"), ("Stop", "done")] {
            var list = (hooks[event] as? [[String: Any]] ?? []).filter { !Self.isOurs($0) }
            if installed { list.append(["hooks": [["type": "command", "command": command + state]]]) }
            hooks[event] = list.isEmpty ? nil : list
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        do {
            if installed {
                try Self.hookSource.write(to: Self.script, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Self.script.path)
            }
            try FileManager.default.createDirectory(at: Self.settings.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try data.write(to: Self.settings, options: .atomic)
            note = installed ? "Hooks added. New sessions only." : "Hooks removed"
        } catch {
            note = "Perch could not write the settings: " + error.localizedDescription
        }
    }

    /// The hook: reads what Claude Code hands it and writes the state of that session.
    private static let hookSource = #"""
    #!/bin/sh
    # Written by Perch. Records the state of a Claude Code session for Perch's notch panel.
    state="$1"
    input=$(cat)
    id=$(printf '%s' "$input" | /usr/bin/plutil -extract session_id raw -o - - 2>/dev/null) || exit 0
    case "$id" in ""|*[!A-Za-z0-9_-]*) exit 0 ;; esac
    cwd=$(printf '%s' "$input" | /usr/bin/plutil -extract cwd raw -o - - 2>/dev/null)
    if [ "$state" = "notify" ]; then
      message=$(printf '%s' "$input" | /usr/bin/plutil -extract message raw -o - - 2>/dev/null)
      case "$message" in *ermission*) state=permission ;; *) state=done ;; esac
    fi
    dir="$HOME/Library/Application Support/Perch/Claude"
    mkdir -p "$dir"
    safe=$(printf '%s' "$cwd" | tr -d '\n\r' | sed 's/\\/\\\\/g; s/"/\\"/g')
    term=$(printf '%s' "$TERM_PROGRAM" | tr -cd 'A-Za-z0-9._-')
    printf '{"state":"%s","cwd":"%s","time":%s,"terminal":"%s"}\n' "$state" "$safe" "$(date +%s)" "$term" > "$dir/$id.json.tmp" && mv "$dir/$id.json.tmp" "$dir/$id.json"
    exit 0

    """#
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
        var size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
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
                try await made.startCapture()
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

/// Dots and marks to the left of the notch.
struct LiveChipsLeft: View {
    let side: CGFloat
    @ObservedObject private var claude = ClaudeSessions.shared
    @ObservedObject private var capture = CaptureWatch.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let state = claude.headline {
            Image(systemName: state == .done ? "checkmark.circle.fill" : state == .permission ? "exclamationmark.circle.fill" : "asterisk.circle.fill")
                .font(.system(size: side * 0.78, weight: .semibold))
                .foregroundStyle(state == .done ? Color(hex: "#34D15A") : state == .permission ? Color(hex: "#FF9F2E") : Color.white)
                .opacity(state == .permission && pulse ? 0.35 : 1)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true }
                }
                .accessibilityLabel("Claude Code: " + state.rawValue)
        }
        if prefs.showCapture, capture.camera { Circle().fill(Color(hex: "#34D15A")).frame(width: 7, height: 7).accessibilityLabel("Camera in use") }
        if prefs.showCapture, capture.mic { Circle().fill(Color(hex: "#FF9F2E")).frame(width: 7, height: 7).accessibilityLabel("Microphone in use") }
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
            Circle().fill(Color(hex: "#FF453A")).frame(width: 8, height: 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Fmt.clock(context.date.timeIntervalSince(recorder.startedAt)))
                    .font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white).fixedSize()
            }
            Button { recorder.stop() } label: {
                Image(systemName: "stop.fill").font(.system(size: 7, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 16, height: 16).background(Color(hex: "#FF453A"), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Stop the recording")
            .accessibilityLabel("Stop the recording")
        }
        if focus.active {
            RingGauge(value: focus.progress, color: Color(hex: "#7CF29A"), width: 2.5, animated: false).frame(width: side, height: side)
            Text(Fmt.clock(focus.remaining.rounded(.up))).font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(Color(hex: "#7CF29A")).fixedSize()
        }
        if sleep.active {
            Image(systemName: "moon.fill").font(.system(size: 9)).foregroundStyle(Color(hex: "#C58CFF"))
            Text(sleep.label).font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Color(hex: "#C58CFF")).fixedSize()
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
        .foregroundStyle(t.fg)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(t.fill, in: RoundedRectangle(cornerRadius: t.radius, style: .continuous))
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(t.dim)
    }

    private var sessions: some View {
        VStack(alignment: .leading, spacing: 5) {
            heading("Claude Code")
            if claude.shown.isEmpty {
                Text(!NotchPrefs.shared.showClaude ? "Off" : claude.hooksInstalled ? "No sessions" : "Hooks not added")
                    .font(.system(size: 11.5)).foregroundStyle(t.dim).fixedSize(horizontal: false, vertical: true)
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
                                }
                                .padding(.horizontal, 8).frame(height: 26)
                                .background(t.faint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Bring its terminal to the front")
                        }
                    }
                }
            }
        }
    }

    private func color(_ state: ClaudeSession.State) -> Color {
        state == .done ? Color(hex: "#34D15A") : state == .permission ? Color(hex: "#FF9F2E") : t.fg
    }

    private var captureCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading("Camera and microphone")
            HStack(spacing: 6) {
                Circle().fill(capture.camera ? Color(hex: "#34D15A") : t.faint).frame(width: 8, height: 8)
                Text(capture.camera ? "Camera in use" : "Camera off").font(.system(size: 12, weight: .medium))
            }
            HStack(spacing: 6) {
                Circle().fill(capture.mic ? Color(hex: "#FF9F2E") : t.faint).frame(width: 8, height: 8)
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
            if let note = recorder.note { Text(note).font(.system(size: 10)).foregroundStyle(t.dim).lineLimit(2) }
        }
    }

    private func pill(_ title: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(on ? Color.black : t.fg)
                .padding(.horizontal, 10).frame(height: 26)
                .background(on ? Color.white : t.faint, in: Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}
