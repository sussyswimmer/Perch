import AppKit
import Combine
import CoreImage
import SwiftUI

// Now playing: the shared player state for Music and Spotify, and the music tile.

/// Where the current track is. Separate from MediaController, so a moving position redraws the
/// music tile only, not the whole dock.
@MainActor
final class Playhead: ObservableObject {
    @Published fileprivate(set) var position = 0.0
    /// When position was read from the player.
    fileprivate(set) var stamp = Date()

    func current(playing: Bool, duration: Double, at date: Date = Date()) -> Double {
        let value = position + (playing ? date.timeIntervalSince(stamp) : 0)
        return duration > 0 ? min(max(value, 0), duration) : max(value, 0)
    }
}

/// Now-playing state for Music and Spotify, read through their public AppleScript interfaces.
/// The one player state in the app: a later notch panel or full-screen player reads it too.
@MainActor
final class MediaController: ObservableObject {
    static let shared = MediaController()

    struct Now: Equatable, Sendable {
        var title: String
        var artist: String
        var playing: Bool
        var player: String
        var artwork: URL?
        var shuffle = false
        /// Seconds. Zero when the player does not say.
        var duration = 0.0
        var album = ""
        /// The player's own volume, 0 to 100.
        var volume = 50.0
        /// Whether the track is a favorite. Nil where the player does not say (Spotify).
        var liked: Bool?

        var trackKey: String { player + "\t" + title + "\t" + artist }
    }

    enum Command: String {
        case playPause = "playpause"
        case next = "next track"
        case previous = "previous track"
    }

    /// Whether macOS lets Perch send commands to a player.
    enum Automation: Sendable {
        case allowed, denied, notAsked, notRunning
    }

    static let players = ["com.spotify.client", "com.apple.Music"]

    nonisolated static func name(of player: String) -> String {
        player == "com.spotify.client" ? "Spotify" : "Music"
    }

    @Published private(set) var now: Now?
    @Published private(set) var art: NSImage?
    /// The average color of the artwork, for the tinted tile background.
    @Published private(set) var tint: Color?
    /// The most vivid color of the artwork, for glows and the tinted record.
    @Published private(set) var vivid: Color?
    /// The artwork small, blurred and saturated: the light behind the glowing cards. Made once per
    /// track, so no view has to blur a picture while it draws.
    @Published private(set) var glow: NSImage?
    let playhead = Playhead()
    /// Where the player said it was at the last reading, and when. The playhead above moves only
    /// when the player is not where the clock says; the lyrics on the desktop need every reading.
    private(set) var sample: (position: Double, at: Date)?
    /// Fires after every reading of the player.
    let sampled = PassthroughSubject<Void, Never>()
    /// Views outside the dock that need the player state: the notch panel, the full-screen player.
    private var holders = Set<String>()

    private var timer: Timer?
    private var busy = false
    private var ticks = 0
    private var artKey = ""
    private var demo = false
    /// One serial queue for every AppleScript call in the app, so scripts never overlap.
    nonisolated static let scriptQueue = DispatchQueue(label: "perch.applescript", qos: .utility)

    private init() {}

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.2
        poll()
    }

    /// About once a second while something plays, every third second otherwise.
    private func tick() {
        ticks += 1
        // While the Mac is locked only the card on the lock screen needs the player.
        guard Power.shared.awake || LockScreenMusic.shared.wantsReadings else { return }
        if now?.playing == true || ticks % 3 == 0 { poll() }
    }

    /// Keeps the player state fresh for a view that is not a dock tile, or lets it rest again.
    func hold(_ key: String, _ on: Bool) {
        if on {
            if holders.insert(key).inserted { poll() }
        } else {
            holders.remove(key)
        }
    }

    func poll() {
        guard !demo else { return }
        guard LayoutStore.shared.uses([.music]) || !holders.isEmpty else {
            if now != nil { now = nil }
            return
        }
        guard !busy else { return }
        // Only talk to players that are already running, so polling never launches them.
        let running = Self.players.filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
        guard !running.isEmpty else {
            if now != nil { now = nil }
            return
        }
        busy = true
        Self.scriptQueue.async {
            var best: (now: Now, position: Double)?
            for id in running {
                guard let state = Self.query(id) else { continue }
                if state.now.playing {
                    best = state
                    break
                }
                if best == nil { best = state }
            }
            let result = best
            let read = Date()
            Task { @MainActor in
                self.busy = false
                self.apply(result?.now, position: result?.position ?? 0, read: read)
            }
        }
    }

    private func apply(_ new: Now?, position: Double, read: Date = Date()) {
        sample = new == nil ? nil : (position, read)
        defer { sampled.send() }
        let changedTrack = new?.trackKey != now?.trackKey
        let changedState = new?.playing != now?.playing
        if now != new { now = new }
        guard let new else {
            if art != nil { art = nil }
            if tint != nil { tint = nil }
            if vivid != nil { vivid = nil }
            if glow != nil { glow = nil }
            artKey = ""
            return
        }
        // Move the playhead only when the player is not where the clock says it should be.
        let expected = playhead.current(playing: new.playing, duration: new.duration)
        if changedTrack || changedState || abs(expected - position) > 1.5 {
            playhead.stamp = Date()
            playhead.position = position
        }
        if changedTrack || artKey != new.trackKey { loadArt(for: new) }
    }

    private func loadArt(for track: Now) {
        let key = track.trackKey
        artKey = key
        if let url = track.artwork {
            Task {
                let data = try? await URLSession.shared.data(from: url).0
                self.setArt(data, key: key)
            }
        } else if track.player == "com.apple.Music" {
            Self.scriptQueue.async {
                let data = Self.runScriptData(
                    "tell application id \"com.apple.Music\" to get raw data of artwork 1 of current track"
                )
                Task { @MainActor in self.setArt(data, key: key) }
            }
        } else {
            setArt(nil, key: key)
        }
    }

    private func setArt(_ data: Data?, key: String) {
        guard key == artKey else { return }
        let image = data.flatMap { NSImage(data: $0) }
        art = image
        tint = image.flatMap(Self.averageColor)
        vivid = image.flatMap { Palette.matching($0) }.map { Color(hex: $0.accentHex) }
        glow = image.flatMap(Self.glowImage)
    }

    private static func glowImage(of image: NSImage) -> NSImage? {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let input = CIImage(cgImage: source)
        let scale = 160 / max(input.extent.width, 1)
        let small = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let soft = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 16])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.7])
            .cropped(to: small.extent)
        guard let out = CIContext().createCGImage(soft, from: small.extent) else { return nil }
        return NSImage(cgImage: out, size: .zero)
    }

    private static func averageColor(of image: NSImage) -> Color? {
        guard
            let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return Color(.sRGB, red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255, opacity: 1)
    }

    // MARK: Commands

    private func tell(_ statement: String) {
        guard let id = now?.player,
              !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
        else { return }
        Self.scriptQueue.async {
            // The running check inside the script keeps a stale click from launching the player.
            _ = Self.runScript(
                "if application id \"\(id)\" is running then tell application id \"\(id)\" to \(statement)"
            )
            Task { @MainActor in self.poll() }
        }
    }

    func send(_ command: Command) {
        if demo, command == .playPause { now?.playing.toggle() }
        tell(command.rawValue)
    }

    func toggleShuffle() {
        guard let now else { return }
        let property = now.player == "com.spotify.client" ? "shuffling" : "shuffle enabled"
        self.now?.shuffle.toggle()
        tell("set \(property) to not \(property)")
    }

    /// Marks the track as a favorite in Music, or takes the mark away.
    func toggleLike() {
        guard let liked = now?.liked else { return }
        now?.liked = !liked
        tell("set favorited of current track to \(!liked)")
    }

    /// Sets the player's own volume, 0 to 100.
    func setVolume(_ value: Double) {
        let level = Int(min(max(value, 0), 100).rounded())
        now?.volume = Double(level)
        tell("set sound volume to \(level)")
    }

    func seek(to seconds: Double) {
        guard let now, now.duration > 0 else { return }
        let target = min(max(seconds, 0), now.duration)
        playhead.stamp = Date()
        playhead.position = target
        tell("set player position to \(Int(target))")
    }

    /// The player a click on the music tile opens: the one that is playing, else the first installed.
    var playerToOpen: String? {
        if let player = now?.player { return player }
        return Self.players.first { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
    }

    func openPlayer() {
        guard let id = playerToOpen,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    /// Fills the music tile with a fixed track, for the --snapshot development aid.
    func showDemoTrack() {
        demo = true
        now = Now(title: "Weightless", artist: "Marconi Union", playing: true, player: "com.spotify.client",
                  artwork: nil, shuffle: true, duration: 485, album: "Ambient Transmissions")
        playhead.stamp = Date()
        playhead.position = 131
        art = DemoArt.image
        tint = Self.averageColor(of: DemoArt.image) ?? Color(hex: "#3A5BA8")
        vivid = Palette.matching(DemoArt.image).map { Color(hex: $0.accentHex) }
        glow = Self.glowImage(of: DemoArt.image)
    }

    /// Reads the Automation permission for one player. With ask set, macOS shows its consent
    /// prompt if the user has not decided yet, so call that form off the main thread.
    nonisolated static func automation(for player: String, ask: Bool = false) -> Automation {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: player).isEmpty else { return .notRunning }
        let target = NSAppleEventDescriptor(bundleIdentifier: player)
        guard let descriptor = target.aeDesc else { return .notRunning }
        let anyEvent = OSType(0x2A2A_2A2A) // '****', every event class and ID
        let status = withExtendedLifetime(target) {
            AEDeterminePermissionToAutomateTarget(descriptor, anyEvent, anyEvent, ask)
        }
        switch status {
        case 0: return .allowed
        case -1743: return .denied // errAEEventNotPermitted
        case -1744: return .notAsked // errAEEventWouldRequireUserConsent
        default: return .notRunning
        }
    }

    nonisolated static func runScript(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? (result?.stringValue ?? "") : nil
    }

    nonisolated static func runScriptData(_ source: String) -> Data? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard error == nil, let data = result?.data, !data.isEmpty else { return nil }
        return data
    }

    nonisolated private static func query(_ id: String) -> (now: Now, position: Double)? {
        let spotify = id == "com.spotify.client"
        let source = """
        if application id "\(id)" is not running then return ""
        tell application id "\(id)"
            try
                set t to name of current track
                set a to artist of current track
                set s to (player state as text)
                \(spotify ? "set u to artwork url of current track" : "set u to \"\"")
                set p to (player position as text)
                set d to (duration of current track as text)
                set h to (\(spotify ? "shuffling" : "shuffle enabled") as text)
                -- A stream or an advertisement can lack these; the track still counts.
                set al to ""
                try
                    set al to (album of current track as text)
                end try
                set v to "50"
                try
                    set v to (sound volume as text)
                end try
                set f to ""
                \(spotify ? "" : "try\nset f to (favorited of current track as text)\nend try")
                -- The unit separator cannot be typed into a title, so a title cannot pass for another field.
                set x to (ASCII character 31)
                return t & x & a & x & s & x & u & x & p & x & d & x & h & x & al & x & v & x & f
            on error
                return ""
            end try
        end tell
        """
        // Compiled once per player: the poll runs this every second while music plays.
        let script: NSAppleScript
        if let ready = ScriptCache.shared.scripts[id] {
            script = ready
        } else {
            guard let made = NSAppleScript(source: source) else { return nil }
            ScriptCache.shared.scripts[id] = made
            script = made
        }
        var failure: NSDictionary?
        let answer = script.executeAndReturnError(&failure).stringValue
        guard failure == nil, let out = answer, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\u{1F}")
        guard parts.count >= 3 else { return nil }
        // AppleScript writes numbers the way the system language does, so a comma may be the decimal mark.
        // What a player reports is not trusted to be a sane number.
        func number(_ index: Int) -> Double {
            let value = parts.count > index ? Double(parts[index].replacingOccurrences(of: ",", with: ".")) ?? 0 : 0
            return value.isFinite ? min(max(value, 0), 86_400_000) : 0
        }
        // Spotify gives the length in milliseconds, Music in seconds.
        let duration = min(spotify ? number(5) / 1000 : number(5), 86_400)
        let now = Now(
            title: parts[0],
            artist: parts[1],
            playing: parts[2] == "playing",
            player: id,
            artwork: parts.count > 3 && parts[3].hasPrefix("https://") ? URL(string: parts[3]) : nil,
            shuffle: parts.count > 6 && parts[6] == "true",
            duration: duration,
            album: parts.count > 7 ? parts[7] : "",
            volume: parts.count > 8 ? min(number(8), 100) : 50,
            liked: parts.count > 9 && !parts[9].isEmpty ? parts[9] == "true" : nil
        )
        return (now, min(number(4), 86_400))
    }
}

/// The compiled poll scripts. Read and written on the script queue only.
private final class ScriptCache: @unchecked Sendable {
    static let shared = ScriptCache()
    var scripts: [String: NSAppleScript] = [:]
}

struct MusicTile: View {
    let spec: TileSpec
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.tile) private var t
    @State private var hovering = false

    /// Text color over the tile's own background: white on the dark well or on the artwork's grey, else
    /// the palette's ink.
    private var ink: Color {
        guard media.now != nil else { return t.fg }
        switch prefs.musicStyle {
        case "dark": return Film.ink
        case "tint": return media.tint == nil ? t.fg : Film.ink
        default: return t.fg
        }
    }

    /// The "tint" style in the film's look: a dark grey as light as the artwork, never its hue.
    private func artGrey(_ tint: Color) -> Color {
        Color(white: 0.06 + 0.24 * min(max(tint.luminance, 0), 1))
    }

    var body: some View {
        // At the height of the notch panel the tile is one of the large music cards.
        if t.h >= 100 {
            MusicCardTile(spec: spec)
        } else {
            dockTile
        }
    }

    private var dockTile: some View {
        TileShell(spec.size) {
            Group {
                if let now = media.now {
                    switch spec.size {
                    case .compact: compact(now)
                    case .medium: medium(now)
                    case .wide: wide(now)
                    }
                } else {
                    idle
                }
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if media.now != nil {
                    if prefs.musicStyle == "tint", let tint = media.tint {
                        artGrey(tint)
                    } else if prefs.musicStyle == "dark" {
                        Film.well
                    }
                }
            }
            .contextMenu {
                Button("Full-Screen Player") { PlayerWindow.shared.open() }
                Button("Float on the Desktop") { FloatingPlayer.shared.show() }
                Divider()
                TileMenu(spec: spec)
            }
        }
        .onHoverAlways { hovering = $0 }
        // Drag the tile up and out of the dock to put the floating player where you let go.
        .modifier(FloatOnDrag(upward: true))
    }

    // MARK: Sizes

    private func compact(_ now: MediaController.Now) -> some View {
        Button { media.send(.playPause) } label: {
            ZStack {
                artwork(side: t.h)
                if hovering || !now.playing {
                    Color.black.opacity(0.45)
                    Image(systemName: now.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 17 * t.u))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(now.playing ? "Pause " + now.title : "Play " + now.title)
        .help(now.title + " by " + now.artist)
    }

    /// Artwork that plays and pauses, then the title. There is no room for a row of buttons.
    private func medium(_ now: MediaController.Now) -> some View {
        HStack(spacing: 7 * t.u) {
            Button { media.send(.playPause) } label: {
                ZStack {
                    artwork(side: t.h - 14 * t.u)
                    if hovering || !now.playing {
                        Film.shape(inner).fill(Color.black.opacity(0.45))
                        Image(systemName: now.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 13 * t.u))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: t.h - 14 * t.u, height: t.h - 14 * t.u)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(now.playing ? "Pause" : "Play")
            Button(action: media.openPlayer) {
                labels(now).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7 * t.u)
    }

    private func wide(_ now: MediaController.Now) -> some View {
        HStack(spacing: 8 * t.u) {
            artButton
            VStack(alignment: .leading, spacing: 3 * t.u) {
                labels(now)
                ProgressLine(now: now, ink: ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 3 * t.u) {
                HStack(spacing: 3 * t.u) {
                    control("shuffle", now.shuffle ? "Turn Shuffle Off" : "Turn Shuffle On", active: now.shuffle) { media.toggleShuffle() }
                    control(now.playing ? "pause.fill" : "play.fill", now.playing ? "Pause" : "Play") { media.send(.playPause) }
                }
                HStack(spacing: 3 * t.u) {
                    control("backward.fill", "Previous Track") { media.send(.previous) }
                    control("forward.fill", "Next Track") { media.send(.next) }
                }
            }
        }
        .padding(.horizontal, 7 * t.u)
    }

    private var idle: some View {
        Button(action: media.openPlayer) {
            if spec.size == .compact {
                Image(systemName: "music.note").font(.system(size: 18 * t.u)).foregroundStyle(t.dim)
            } else {
                HStack(spacing: 8 * t.u) {
                    Image(systemName: "music.note")
                        .font(.system(size: 15 * t.u))
                        .frame(width: 40 * t.u, height: 40 * t.u)
                        .overlay(Film.shape(inner).strokeBorder(t.faint, lineWidth: 1))
                    VStack(alignment: .leading, spacing: 2 * t.u) {
                        Text("Not playing").font(t.text(11, .semibold))
                        TileLabel("Spotify · Music")
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8 * t.u)
            }
        }
        .buttonStyle(.plain)
        .help(media.playerToOpen.map { "Open " + MediaController.name(of: $0) } ?? "Nothing is playing in Music or Spotify")
    }

    // MARK: Parts

    private var artButton: some View {
        Button { PlayerWindow.shared.open() } label: { artwork(side: t.h - 14 * t.u) }
            .buttonStyle(.plain)
            .help("Open the full-screen player")
            .accessibilityLabel("Open the full-screen player")
    }

    /// The corner of a picture inside the tile: the tile's corner less the space around the picture.
    private var inner: CGFloat { max(4, t.radius - 7 * t.u) }

    @ViewBuilder
    private func artwork(side: CGFloat) -> some View {
        // Artwork that fills the tile is cut by the tile itself.
        let shape = Film.shape(side == t.h ? 0 : inner)
        if let art = media.art {
            Image(nsImage: art)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: side, height: side)
                .clipShape(shape)
        } else {
            // No artwork: a record drawn in dots.
            ZStack {
                shape.fill(ink.opacity(0.14))
                DotGlyph(rows: DotGlyph.record, color: ink.opacity(0.8)).padding(side * 0.18)
            }
            .frame(width: side, height: side)
        }
    }

    private func labels(_ now: MediaController.Now) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // A long title scrolls while the pointer is on the tile.
            MarqueeText(text: now.title, font: t.text(11, .bold), active: hovering)
            Text(now.artist).font(t.text(9.5)).opacity(0.72).lineLimit(1)
        }
        .help(now.title + " by " + now.artist)
    }

    private func control(_ symbol: String, _ label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        let shape = Film.shape(Film.Radius.s * t.u)
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9 * t.u, weight: .bold))
                .foregroundStyle(ink.opacity(active ? 1 : 0.8))
                .frame(width: 21 * t.u, height: 19 * t.u)
                .background(ink.opacity(active ? 0.2 : 0), in: shape)
                .overlay(shape.strokeBorder(ink.opacity(active ? 0.5 : 0.18), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Elapsed time, a bar that can be dragged to another place in the track, and the total time.
private struct ProgressLine: View {
    let now: MediaController.Now
    let ink: Color
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var playhead = MediaController.shared.playhead
    @Environment(\.tile) private var t
    @State private var scrub: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: now.playing ? 1 : 3600)) { context in
            let position = playhead.current(playing: now.playing, duration: now.duration, at: context.date)
            let fraction = scrub ?? (now.duration > 0 ? position / now.duration : 0)
            HStack(spacing: 5 * t.u) {
                Text(Fmt.clock(scrub.map { $0 * now.duration } ?? position))
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.opacity(0.22))
                        Capsule().fill(ink).frame(width: max(3 * t.u, geometry.size.width * fraction))
                    }
                    .frame(height: 3 * t.u)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { scrub = min(max($0.location.x / max(geometry.size.width, 1), 0), 1) }
                            .onEnded { value in
                                let end = min(max(value.location.x / max(geometry.size.width, 1), 0), 1)
                                media.seek(to: end * now.duration)
                                scrub = nil
                            }
                    )
                }
                .frame(height: 11 * t.u)
                .accessibilityLabel("Position in the track")
                .accessibilityValue(Fmt.clock(position) + " of " + Fmt.clock(now.duration))
                Text(Fmt.clock(now.duration))
            }
            .font(t.mono(8, .semibold))
            .monospacedDigit()
        }
    }
}

extension DotGlyph {
    static let record = ["0011100", "0111110", "1111111", "1110111", "1111111", "0111110", "0011100"]
}
