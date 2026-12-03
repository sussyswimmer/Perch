import AppKit
import Combine
import CoreAudio
import CryptoKit
import SQLite3
import SwiftUI

// More for music: colors from the album art, a menu of sound outputs, a sleep timer, Spotify's
// queue, and a log of what was listened to. Also the start-up and the settings of this batch.

// MARK: 10. Colors from the album art

@MainActor
final class SongTheme {
    static let shared = SongTheme()
    private var watching: AnyCancellable?

    static var on: Bool { UserDefaults.standard.bool(forKey: "music.songTheme") }

    func start() {
        watching = MediaController.shared.$art.receive(on: DispatchQueue.main).sink { _ in SongTheme.shared.update() }
    }

    private static func light(_ color: Color) -> Double {
        func channel(_ value: CGFloat) -> Double { value <= 0.03928 ? Double(value) / 12.92 : pow((Double(value) + 0.055) / 1.055, 2.4) }
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .black
        return 0.2126 * channel(c.redComponent) + 0.7152 * channel(c.greenComponent) + 0.0722 * channel(c.blueComponent)
    }

    static func contrast(_ a: Color, _ b: Color) -> Double {
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Takes the bar, tile and accent colors from the artwork, or gives the Space its own back.
    func update() {
        let store = LayoutStore.shared
        var next: Look?
        if Self.on, let art = MediaController.shared.art, var look = Palette.matching(art) {
            look.radius = store.space.look.radius
            look.border = store.space.look.border
            look.barImage = store.space.look.barImage
            // The accent is lifted toward white until it reads on the tile at 4.5 to 1 or better.
            var accent = Color(hex: look.accentHex)
            var steps = 0
            while Self.contrast(accent, Color(hex: look.tileHex)) < 4.5, steps < 12 {
                accent = accent.blended(with: .white, by: 0.15)
                steps += 1
            }
            look.accentHex = accent.hexString
            next = look
        }
        guard next != store.songLook else { return }
        withAnimation(.easeInOut(duration: 0.6)) {
            store.songLook = next
            Prefs.shared.objectWillChange.send()
        }
    }
}

// MARK: 11. Sound outputs

enum AudioOutputs {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static var current: AudioDeviceID {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var where_ = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, &size, &device)
        return device
    }

    /// Every device that can play sound, with its name.
    static func devices() -> [(id: AudioDeviceID, name: String)] {
        var list = address(kAudioHardwarePropertyDevices)
        var size = UInt32(0)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        var out: [(id: AudioDeviceID, name: String)] = []
        for id in ids {
            var streams = address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput)
            var streamSize = UInt32(0)
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr, streamSize > 0 else { continue }
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var nameAddress = address(kAudioObjectPropertyName)
            AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &nameSize, &name)
            out.append((id, name.map { $0.takeRetainedValue() as String } ?? "Output"))
        }
        return out
    }

    static func use(_ id: AudioDeviceID) {
        var device = id
        var where_ = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &device)
    }

    @MainActor
    static func showMenu() {
        let menu = NSMenu()
        let now = current
        for device in devices() {
            menu.addItem(ActionItem(device.name, checked: device.id == now) { use(device.id) })
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: 12. Sleep timer

@MainActor
final class SleepTimer: ObservableObject {
    static let shared = SleepTimer()
    @Published private(set) var active = false
    @Published private(set) var remaining = 0.0
    private var untilTrackEnds = false
    private var track = ""
    private var endsAt = Date()
    private var timer: Timer?

    var label: String { untilTrackEnds ? "track" : Fmt.clock(remaining.rounded(.up)) }

    /// Minutes, or nil for the end of the track that is playing.
    func set(minutes: Int?) {
        cancel()
        untilTrackEnds = minutes == nil
        track = MediaController.shared.now?.trackKey ?? ""
        remaining = Double(minutes ?? 0) * 60
        endsAt = Date().addingTimeInterval(remaining)
        active = true
        MediaController.shared.hold("sleep", true)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { SleepTimer.shared.tick() }
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        active = false
        MediaController.shared.hold("sleep", false)
    }

    private func tick() {
        if untilTrackEnds {
            if (MediaController.shared.now?.trackKey ?? "") != track { finish(fade: 0) }
        } else {
            remaining = max(0, endsAt.timeIntervalSinceNow)
            if remaining <= 0 { finish(fade: 10) }
        }
    }

    /// Turns the volume down over some seconds, pauses, and puts the volume back.
    private func finish(fade seconds: Int) {
        cancel()
        let media = MediaController.shared
        guard let now = media.now, now.playing else { return }
        let volume = now.volume
        for step in 0..<seconds {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step)) {
                MainActor.assumeIsolated { media.setVolume(volume * Double(seconds - step - 1) / Double(seconds)) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(seconds) + 0.2) {
            MainActor.assumeIsolated {
                if media.now?.playing == true { media.send(.playPause) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    MainActor.assumeIsolated { media.setVolume(volume) }
                }
            }
        }
    }

    func showMenu() {
        let menu = NSMenu()
        for minutes in [15, 30, 45, 60] { menu.addItem(ActionItem(String(minutes) + " minutes") { SleepTimer.shared.set(minutes: minutes) }) }
        menu.addItem(ActionItem("End of this track") { SleepTimer.shared.set(minutes: nil) })
        if active { menu.addItem(ActionItem("Turn Off (" + label + " left)") { SleepTimer.shared.cancel() }) }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: 13. Spotify's queue

/// The next tracks in Spotify, through its Web API. The sign-in is the PKCE kind: no secret is
/// kept in the app, and the token that renews access lives in the Keychain.
@MainActor
final class SpotifyQueue: NSObject, ObservableObject {
    static let shared = SpotifyQueue()
    struct Track: Identifiable, Equatable {
        let id: String
        let name: String
        let artist: String
    }

    @Published var clientID: String { didSet { UserDefaults.standard.set(clientID, forKey: "spotify.client") } }
    @Published private(set) var connected = false
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var note: String?
    static let redirect = "perch://spotify"
    private static let service = "dev.perch.Perch.spotify"
    private var verifier = ""
    private var state = ""
    private var access = ""
    private var expires = Date.distantPast

    private override init() {
        clientID = UserDefaults.standard.string(forKey: "spotify.client") ?? ""
        super.init()
        connected = Self.keychain(read: true, value: nil) != nil
    }

    func start() {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(opened(_:reply:)), forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @discardableResult
    private static func keychain(read: Bool, value: String?) -> String? {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "refresh"]
        if read {
            query[kSecReturnData as String] = true
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        SecItemDelete(query as CFDictionary)
        if let value {
            query[kSecValueData as String] = Data(value.utf8)
            SecItemAdd(query as CFDictionary, nil)
        }
        return nil
    }

    private static func random(_ count: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<count).map { _ in letters[Int.random(in: 0..<letters.count)] })
    }

    func connect() {
        let id = clientID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty else {
            note = "Paste the Client ID of your Spotify app first."
            return
        }
        verifier = Self.random(64)
        state = Self.random(16)
        let digest = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        var parts = URLComponents(string: "https://accounts.spotify.com/authorize")
        parts?.queryItems = [
            URLQueryItem(name: "client_id", value: id), URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirect), URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: digest), URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: "user-read-playback-state user-read-currently-playing"),
        ]
        if let url = parts?.url { NSWorkspace.shared.open(url) }
    }

    func disconnect() {
        Self.keychain(read: false, value: nil)
        access = ""
        connected = false
        tracks = []
    }

    @objc private func opened(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let parts = URLComponents(string: text), text.hasPrefix(Self.redirect)
        else { return }
        let items = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).compactMap { item in item.value.map { (item.name, $0) } })
        // The answer must carry the state this sign-in started with.
        guard let code = items["code"], items["state"] == state, !state.isEmpty else {
            note = "Spotify did not sign in" + (items["error"].map { ": " + $0 } ?? ".")
            return
        }
        state = ""
        Task { await exchange(["grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirect, "code_verifier": verifier]) }
    }

    private func exchange(_ fields: [String: String]) async {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else { return }
        var all = fields
        all["client_id"] = clientID.trimmingCharacters(in: .whitespaces)
        var body = URLComponents()
        body.queryItems = all.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let token = root["access_token"] as? String
        else {
            note = "Spotify did not give access. Check the Client ID and the redirect address."
            return
        }
        access = token
        expires = Date().addingTimeInterval(((root["expires_in"] as? NSNumber)?.doubleValue ?? 3600) - 60)
        if let refresh = root["refresh_token"] as? String { Self.keychain(read: false, value: refresh) }
        connected = true
        note = nil
        await load()
    }

    private func token() async -> String? {
        if !access.isEmpty, Date() < expires { return access }
        guard let refresh = Self.keychain(read: true, value: nil) else { return nil }
        await exchange(["grant_type": "refresh_token", "refresh_token": refresh])
        return access.isEmpty ? nil : access
    }

    /// The next five tracks.
    func load() async {
        guard let token = await token(), let url = URL(string: "https://api.spotify.com/v1/me/player/queue") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let queue = root["queue"] as? [[String: Any]]
        else { return }
        tracks = queue.prefix(5).enumerated().map { index, item in
            Track(id: String(index) + (item["id"] as? String ?? ""), name: item["name"] as? String ?? "Track",
                  artist: ((item["artists"] as? [[String: Any]])?.first?["name"] as? String) ?? "")
        }
    }

    /// Skips forward until the chosen track plays, and gives up after a few tries.
    func play(_ track: Track) {
        Task {
            for _ in 0..<7 {
                if MediaController.shared.now?.title == track.name { break }
                MediaController.shared.send(.next)
                try? await Task.sleep(for: .milliseconds(900))
                MediaController.shared.poll()
                try? await Task.sleep(for: .milliseconds(300))
            }
            await load()
        }
    }
}

struct QueueList: View {
    @ObservedObject private var queue = SpotifyQueue.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("UP NEXT").font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(.secondary)
            if queue.tracks.isEmpty { Text("Nothing queued, or Spotify has not answered yet.").font(.system(size: 12)).foregroundStyle(.secondary) }
            ForEach(queue.tracks) { track in
                Button { queue.play(track) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(track.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        Text(track.artist).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Skip to this track")
            }
        }
        .task { await queue.load() }
    }
}

// MARK: 14. Listening log

/// A local record of what played for thirty seconds or more, for the weekly numbers.
@MainActor
final class ListeningLog: ObservableObject {
    static let shared = ListeningLog()
    struct Week {
        var artists: [(name: String, seconds: Double)] = []
        var tracks: [(name: String, seconds: Double)] = []
        var total = 0.0
    }

    @Published private(set) var changes = 0
    private var db: OpaquePointer?
    private var key = ""
    private var title = ""
    private var artist = ""
    private var started = Date()
    private var seconds = 0.0
    private var last = Date()
    private var timer: Timer?

    func start() {
        guard db == nil else { return }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        let file = base.appendingPathComponent("Perch/listening.db")
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(file.path, &db) == SQLITE_OK else { return }
        sqlite3_exec(db, "CREATE TABLE IF NOT EXISTS plays(title TEXT, artist TEXT, started REAL, seconds REAL)", nil, nil, nil)
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated { ListeningLog.shared.tick() }
        }
        timer?.tolerance = 1
    }

    private func tick() {
        let now = Date()
        let playing = MediaController.shared.now
        if (playing?.trackKey ?? "") != key {
            flush()
            key = playing?.trackKey ?? ""
            title = playing?.title ?? ""
            artist = playing?.artist ?? ""
            started = now
        } else if playing?.playing == true {
            seconds += min(now.timeIntervalSince(last), 10)
        }
        last = now
    }

    /// Writes the track that just ended, if it played long enough to count.
    func flush() {
        defer { seconds = 0 }
        guard seconds >= 30, !title.isEmpty, let db else { return }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT INTO plays VALUES (?, ?, ?, ?)", -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, title, -1, transient)
        sqlite3_bind_text(statement, 2, artist, -1, transient)
        sqlite3_bind_double(statement, 3, started.timeIntervalSince1970)
        sqlite3_bind_double(statement, 4, seconds)
        sqlite3_step(statement)
        changes += 1
    }

    /// The numbers of a week that starts on Monday: this one (0) or the one before (1).
    func week(back: Int) -> Week {
        var out = Week()
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        guard let db, let this = calendar.dateInterval(of: .weekOfYear, for: Date()),
              let from = calendar.date(byAdding: .day, value: -7 * back, to: this.start)
        else { return out }
        let to = from.addingTimeInterval(7 * 86_400)
        func rows(_ sql: String) -> [(String, Double)] {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_double(statement, 1, from.timeIntervalSince1970)
            sqlite3_bind_double(statement, 2, to.timeIntervalSince1970)
            var found: [(String, Double)] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                found.append((sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? "", sqlite3_column_double(statement, 1)))
            }
            return found
        }
        let range = " FROM plays WHERE started >= ? AND started < ? "
        out.artists = rows("SELECT artist, SUM(seconds) AS s" + range + "GROUP BY artist ORDER BY s DESC LIMIT 5").map { (name: $0.0, seconds: $0.1) }
        out.tracks = rows("SELECT title || ' · ' || artist, SUM(seconds) AS s" + range + "GROUP BY title, artist ORDER BY s DESC LIMIT 5").map { (name: $0.0, seconds: $0.1) }
        out.total = rows("SELECT 'all', IFNULL(SUM(seconds), 0)" + range).first?.1 ?? 0
        return out
    }
}

struct ListeningTile: View {
    let spec: TileSpec
    @ObservedObject private var log = ListeningLog.shared
    @Environment(\.tile) private var t

    var body: some View {
        let last = spec.label == "last"
        let week = log.week(back: last ? 1 : 0)
        TileShell(spec.size) {
            HStack(alignment: .top, spacing: 7 * t.u) {
                VStack(alignment: .leading, spacing: 1 * t.u) {
                    TileLabel(last ? "Last week" : "This week")
                    Text(ScreenTime.span(week.total)).font(t.mono(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    TileLabel("listened")
                }
                .frame(width: 62 * t.u, alignment: .leading)
                column(week.artists.prefix(3).map(\.name))
                if spec.size == .wide { column(week.tracks.prefix(3).map(\.name)) }
            }
            .padding(.horizontal, 8 * t.u)
            .padding(.vertical, 7 * t.u)
        }
        .contextMenu {
            Button(last ? "Show This Week" : "Show Last Week") { LayoutStore.shared.edit(spec.id) { $0.label = last ? nil : "last" } }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private func column(_ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2 * t.u) {
            if names.isEmpty { Text("Nothing yet").font(t.text(8.5)).foregroundStyle(t.dim) }
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                Text(String(index + 1) + "  " + name).font(t.text(8.5, .semibold)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The panel at the side of the full-screen player: the queue, or the week's numbers.
struct PlayerSidePanel: View {
    let panel: String
    @ObservedObject private var log = ListeningLog.shared
    @State private var last = false

    var body: some View {
        if !panel.isEmpty {
            Group {
                if panel == "queue" {
                    QueueList()
                } else {
                    let week = log.week(back: last ? 1 : 0)
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Week", selection: $last) {
                            Text("This week").tag(false)
                            Text("Last week").tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                        Text(ScreenTime.span(week.total) + " listened").font(.system(size: 22, weight: .bold, design: .rounded))
                        list("Top artists", week.artists)
                        list("Top tracks", week.tracks)
                    }
                }
            }
            .padding(18)
            .frame(width: 320, alignment: .leading)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .foregroundStyle(.white)
            .padding(.trailing, 40)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    private func list(_ title: String, _ rows: [(name: String, seconds: Double)]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(.white.opacity(0.6)).padding(.top, 4)
            if rows.isEmpty { Text("Nothing yet").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack {
                    Text(String(index + 1) + "  " + row.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(ScreenTime.span(row.seconds)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }
}

// MARK: Start-up and settings

@MainActor
enum Phase12 {
    static func start() {
        _ = LiveStatus.shared
        ClaudeSessions.shared.start()
        CaptureWatch.shared.start()
        ScreenTime.shared.start()
        ListeningLog.shared.start()
        SongTheme.shared.start()
        SpotifyQueue.shared.start()
        TextGrab.shared.registerKey()
    }

    static func stop() {
        ScreenTime.shared.save()
        ListeningLog.shared.flush()
        KeepAwake.shared.release()
    }
}

struct Phase12Settings: View {
    @ObservedObject private var claude = ClaudeSessions.shared
    @ObservedObject private var focus = FocusSession.shared
    @ObservedObject private var spotify = SpotifyQueue.shared
    @AppStorage("music.songTheme") private var songTheme = false
    @State private var sites = ""

    var body: some View {
        SettingsSection("Claude Code", note: "Each running session beside the notch: working, done, or waiting for permission.") {
            HStack(spacing: 8) {
                Button(claude.hooksInstalled ? "Remove the Hooks" : "Add the Hooks") { claude.setHooks(installed: !claude.hooksInstalled) }
                Text(claude.note ?? (claude.hooksInstalled ? "Hooks are in ~/.claude/settings.json." : "Not added.")).settingsCaption()
            }
            Text("Adds three hooks (UserPromptSubmit, Notification, Stop) to ~/.claude/settings.json. Hooks that are there stay. The file is written again in sorted form, and a copy of it as it was is kept as settings.json.before-perch.")
                .settingsCaption()
        }
        SettingsSection("Focus session", note: "Turned on from the Focus tile or the Now tab of the panel. It stays on until the time is up.") {
            VStack(alignment: .leading, spacing: 4) {
                Text("Apps kept away").font(.system(size: 13))
                ForEach(focus.blockedApps, id: \.self) { id in
                    HStack {
                        Text(id).font(.system(size: 12)).foregroundStyle(.secondary)
                        Spacer()
                        Button("Remove") { focus.blockedApps.removeAll { $0 == id } }.controlSize(.small)
                    }
                }
                Button("Add App…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.application]
                    panel.directoryURL = URL(fileURLWithPath: "/Applications")
                    if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier, !focus.blockedApps.contains(id) { focus.blockedApps.append(id) }
                }
                .controlSize(.small)
            }
            HStack(spacing: 12) {
                Text("Sites").font(.system(size: 13))
                TextField("youtube.com, x.com", text: $sites)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { focus.blockedSites = sites.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty } }
            }
            Text("Sites are checked in the front tab of Safari and Chrome, which macOS asks you to allow once. Press Return to save the list.").settingsCaption()
        }
        .onAppear { sites = focus.blockedSites.joined(separator: ", ") }
        SettingsSection("Song colors") {
            ToggleRow(
                title: "Take the colors from the album art",
                caption: "While a track plays, the dock, the panel's accent and the tiles use colors from its artwork, and fade to the next track's. Your own palette comes back when nothing plays.",
                isOn: $songTheme
            )
            .onChange(of: songTheme) { SongTheme.shared.update() }
        }
        SettingsSection("Spotify queue", note: "Up Next, in the music card and the full-screen player.") {
            HStack(spacing: 12) {
                Text("Client ID").font(.system(size: 13))
                TextField("From your app at developer.spotify.com", text: $spotify.clientID).textFieldStyle(.roundedBorder)
            }
            HStack(spacing: 8) {
                Button(spotify.connected ? "Disconnect" : "Connect to Spotify…") { spotify.connected ? spotify.disconnect() : spotify.connect() }
                Text(spotify.note ?? (spotify.connected ? "Connected." : "Not connected.")).settingsCaption()
            }
            Text("Spotify gives its queue only to an app registered with it. Make one at developer.spotify.com, set its redirect address to " + SpotifyQueue.redirect + ", and paste its Client ID here. The token is kept in your Keychain.")
                .settingsCaption()
        }
        SettingsSection("Text from the screen") {
            Text("Control-Option-Command-T, or Grab Text on the Shelf tab: drag a box over any text and it is copied. Needs Screen Recording.").settingsCaption()
        }
    }
}
