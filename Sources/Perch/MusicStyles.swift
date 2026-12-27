import AppKit
import SwiftUI

// The large music views: card styles for the notch panel and the floating player, and the parts
// they share with the full-screen player (record, waveform, scrolling title, progress, lyrics).
// All of them read the one MediaController.

enum MusicCardStyle: String, CaseIterable, Identifiable {
    case fullArt, artSide, light, vinyl, sleeve
    var id: String { rawValue }

    /// Glow is gone from the list: without its glow it was Art Beside, drawn the same. A card and a
    /// setting saved with it are Art Beside.
    init?(rawValue: String) {
        let name = rawValue == "glow" ? "artSide" : rawValue
        guard let style = Self.allCases.first(where: { $0.rawValue == name }) else { return nil }
        self = style
    }

    /// The pickers compare the saved words themselves, so those become Art Beside too, at launch.
    static func renameSaved(_ defaults: UserDefaults = .standard) {
        for key in ["music.cardStyle", "music.floatStyle", "lockScreen.style"] where defaults.string(forKey: key) == "glow" {
            defaults.set(MusicCardStyle.artSide.rawValue, forKey: key)
        }
    }

    var title: String {
        switch self {
        case .fullArt: return "Full Art"
        case .artSide: return "Art Beside"
        case .light: return "Light Card"
        case .vinyl: return "Record"
        case .sleeve: return "Record and Sleeve"
        }
    }
}

enum PlayerStyle: String, CaseIterable, Identifiable {
    case vinyl, fullArt, particles, glow
    var id: String { rawValue }

    var title: String {
        switch self {
        case .vinyl: return "Record"
        case .fullArt: return "Full Screen Art"
        case .particles: return "Particles"
        case .glow: return "Record in Its Sleeve"
        }
    }
}

extension Color {
    /// This color moved toward another by a share from 0 to 1.
    func blended(with other: Color, by share: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .black
        let b = NSColor(other).usingColorSpace(.sRGB) ?? .black
        let s = CGFloat(min(max(share, 0), 1))
        return Color(
            .sRGB,
            red: Double(a.redComponent + (b.redComponent - a.redComponent) * s),
            green: Double(a.greenComponent + (b.greenComponent - a.greenComponent) * s),
            blue: Double(a.blueComponent + (b.blueComponent - a.blueComponent) * s),
            opacity: 1
        )
    }
}

/// A cover drawn by Perch itself, for tracks without artwork in the snapshot aid.
enum DemoArt {
    @MainActor
    static let image: NSImage = NSImage(size: NSSize(width: 600, height: 600), flipped: false) { rect in
        NSGradient(colors: [NSColor(srgbRed: 0.98, green: 0.42, blue: 0.24, alpha: 1), NSColor(srgbRed: 0.36, green: 0.12, blue: 0.5, alpha: 1)])?
            .draw(in: rect, angle: -60)
        for (index, radius) in [250.0, 180, 110].enumerated() {
            NSColor(srgbRed: 1, green: 0.86 - Double(index) * 0.18, blue: 0.3 + Double(index) * 0.2, alpha: 0.55).setFill()
            NSBezierPath(ovalIn: NSRect(x: 300 - radius + Double(index) * 40, y: 250 - radius, width: radius * 2, height: radius * 2)).fill()
        }
        return true
    }
}

// MARK: Parts

/// The artwork of the current track with rounded corners, or a hairline pane with a note when
/// there is none. Callers pass the corner that fits the side (ArtView.corner).
struct ArtView: View {
    let side: CGFloat
    var radius: CGFloat = 8
    @ObservedObject private var media = MediaController.shared

    /// The corner for artwork of a given side: an app icon's proportion while it is small, and
    /// never more than the largest radius of the scale, so a big cover stays a cover.
    static func corner(_ side: CGFloat) -> CGFloat {
        min(Film.corner(side), Film.Radius.xl)
    }

    var body: some View {
        Group {
            if let art = media.art {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: max(side * 0.34, 6), weight: .regular))
                    .foregroundStyle(Film.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .filmPane(Film.raised, radius: radius)
            }
        }
        .frame(width: side, height: side)
        .clipShape(Film.shape(radius))
        .accessibilityHidden(true)
    }
}

/// One line of text that scrolls sideways when it does not fit and scrolling is wanted.
struct MarqueeText: View {
    let text: String
    let font: Font
    var active = true
    @State private var textWidth: CGFloat = 0
    @State private var moved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct WidthKey: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    var body: some View {
        // An invisible line gives the height; the visible text is laid over it.
        Text(" ")
            .font(font)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    let scrolls = active && !reduceMotion && textWidth > geometry.size.width + 1
                    let gap: CGFloat = 40
                    Group {
                        if scrolls {
                            HStack(spacing: gap) {
                                Text(text).font(font).lineLimit(1).fixedSize()
                                Text(text).font(font).lineLimit(1).fixedSize()
                            }
                            .offset(x: moved ? -(textWidth + gap) : 0)
                            .onAppear {
                                moved = false
                                withAnimation(.linear(duration: Double(textWidth + gap) / 32).delay(0.9).repeatForever(autoreverses: false)) {
                                    moved = true
                                }
                            }
                            .onDisappear { moved = false }
                        } else {
                            Text(text).font(font).lineLimit(1).truncationMode(.tail)
                                .frame(width: geometry.size.width, alignment: .leading)
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                    .clipped()
                }
            }
            .background {
                Text(text).font(font).lineLimit(1).fixedSize().hidden()
                    .background(GeometryReader { measured in
                        Color.clear.preference(key: WidthKey.self, value: measured.size.width)
                    })
            }
            .onPreferenceChange(WidthKey.self) { textWidth = $0 }
            .id(text)
            .accessibilityLabel(text)
    }
}

/// Elapsed time, a bar that can be dragged, and the time that is left.
struct TrackProgress: View {
    let now: MediaController.Now
    var ink: Color = .white
    var fontSize: CGFloat = 10
    /// False puts the times beside the bar instead of under it.
    var stacked = true
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var playhead = MediaController.shared.playhead
    @State private var scrub: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: now.playing ? 1 : 3600)) { context in
            let position = scrub.map { $0 * now.duration } ?? playhead.current(playing: now.playing, duration: now.duration, at: context.date)
            let fraction = now.duration > 0 ? position / now.duration : 0
            let elapsed = Text(Fmt.clock(position))
            let left = Text(now.duration > 0 ? "-" + Fmt.clock(max(now.duration - position, 0)) : "--:--")
            Group {
                if stacked {
                    VStack(spacing: 3) {
                        bar(fraction)
                        HStack {
                            elapsed
                            Spacer(minLength: 4)
                            left
                        }
                    }
                } else {
                    HStack(spacing: 7) {
                        elapsed
                        bar(fraction)
                        left
                    }
                }
            }
            .font(.system(size: fontSize, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(ink.opacity(0.8))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Position in the track")
            .accessibilityValue(Fmt.clock(position) + " of " + Fmt.clock(now.duration))
        }
    }

    /// A thin bar: a quiet track and a solid white part, two points high.
    private func bar(_ fraction: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.22))
                Capsule().fill(ink).frame(width: max(2, geometry.size.width * CGFloat(min(max(fraction, 0), 1))))
            }
            .frame(height: 2)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { scrub = min(max(Double($0.location.x / max(geometry.size.width, 1)), 0), 1) }
                    .onEnded { value in
                        let end = min(max(Double(value.location.x / max(geometry.size.width, 1)), 0), 1)
                        media.seek(to: end * now.duration)
                        scrub = nil
                    }
            )
        }
        .frame(height: 12)
    }
}

/// A record with the artwork as its label. The label turns while the music plays. In the film's
/// look the record is flat black with hairline grooves: no shine, and no colour from the song.
struct RecordView: View {
    let playing: Bool
    /// Kept for the callers. The record stays black whatever is passed.
    var tint: Color?
    @ObservedObject private var media = MediaController.shared

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                Circle().fill(Color.black)
                ForEach(1..<7) { ring in
                    Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6).padding(side * (0.04 + 0.042 * CGFloat(ring)))
                }
                SpinningDisc(image: media.art, turning: playing).frame(width: side * 0.4, height: side * 0.4)
                Circle().fill(Color.black).frame(width: side * 0.045, height: side * 0.045)
                Circle().strokeBorder(Film.hairline, lineWidth: 1)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: Lyrics

/// Lyrics from LRCLIB, a free service that needs no account. Asked only while lyrics are shown;
/// what is sent is the title, the artist, the album and the length of the track.
@MainActor
final class Lyrics: ObservableObject {
    static let shared = Lyrics()

    struct Line: Identifiable, Equatable {
        let id: Int
        let time: Double
        let text: String
    }

    enum State: Equatable { case idle, loading, synced, plain, none }

    @Published private(set) var state = State.idle
    @Published private(set) var lines: [Line] = []
    private var key = ""
    private var cache: [String: (state: State, lines: [Line])] = [:]
    private var demo = false

    private init() {}

    func load(for now: MediaController.Now?) {
        guard !demo else { return }
        guard let now else {
            key = ""
            state = .idle
            lines = []
            return
        }
        let wanted = now.trackKey
        guard wanted != key else { return }
        key = wanted
        if let saved = cache[wanted] {
            state = saved.state
            lines = saved.lines
            return
        }
        state = .loading
        lines = []
        Task {
            guard let found = await Self.fetch(title: now.title, artist: now.artist, album: now.album, duration: now.duration) else {
                // The service could not be reached. Nothing is remembered, so showing the lyrics again asks again.
                if self.key == wanted {
                    self.key = ""
                    self.state = .none
                }
                return
            }
            self.cache[wanted] = found
            guard self.key == wanted else { return }
            self.state = found.state
            self.lines = found.lines
        }
    }

    /// The line being sung at a position, if the lyrics are timed.
    func index(at position: Double) -> Int? {
        guard state == .synced else { return nil }
        var found: Int?
        for line in lines {
            if line.time <= position + 0.15 { found = line.id } else { break }
        }
        return found
    }

    /// The decoded answer, and whether the service answered at all ("not found" is an answer).
    private static func json(_ path: String, _ items: [URLQueryItem]) async -> (value: Any?, answered: Bool) {
        guard var components = URLComponents(string: "https://lrclib.net/api/" + path) else { return (nil, false) }
        components.queryItems = items
        guard let url = components.url else { return (nil, false) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("Perch (macOS dock app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else {
            return (nil, false)
        }
        guard http.statusCode == 200 else { return (nil, http.statusCode == 404) }
        return (try? JSONSerialization.jsonObject(with: data), true)
    }

    /// Nil when the service could not be reached.
    private static func fetch(title: String, artist: String, album: String, duration: Double) async -> (state: State, lines: [Line])? {
        let items = [URLQueryItem(name: "track_name", value: title), URLQueryItem(name: "artist_name", value: artist)]
        var exact = items
        if !album.isEmpty { exact.append(URLQueryItem(name: "album_name", value: album)) }
        if duration > 0, duration < 86_400 { exact.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        let direct = await json("get", exact)
        var record = direct.value as? [String: Any]
        if record == nil {
            let search = await json("search", items)
            guard direct.answered || search.answered else { return nil }
            let list = search.value as? [[String: Any]] ?? []
            record = list.first { ($0["syncedLyrics"] as? String)?.isEmpty == false } ?? list.first
        }
        guard let record else { return (.none, []) }
        if let synced = record["syncedLyrics"] as? String {
            let parsed = parse(synced)
            if !parsed.isEmpty { return (.synced, parsed) }
        }
        if let plain = record["plainLyrics"] as? String, !plain.isEmpty {
            let rows = plain.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return (.plain, rows.enumerated().map { Line(id: $0.offset, time: 0, text: $0.element) })
        }
        return (.none, [])
    }

    /// Reads lines of the form "[01:23.45] words".
    static func parse(_ text: String) -> [Line] {
        var out: [(Double, String)] = []
        for row in text.components(separatedBy: "\n") {
            guard row.hasPrefix("["), let close = row.firstIndex(of: "]") else { continue }
            let stamp = row[row.index(after: row.startIndex)..<close].split(separator: ":")
            guard stamp.count == 2, let minutes = Double(stamp[0]), let seconds = Double(stamp[1]) else { continue }
            let words = row[row.index(after: close)...].trimmingCharacters(in: .whitespaces)
            out.append((minutes * 60 + seconds, words.isEmpty ? "♪" : words))
        }
        return out.sorted { $0.0 < $1.0 }.enumerated().map { Line(id: $0.offset, time: $0.element.0, text: $0.element.1) }
    }

    /// Fixed lines for the snapshot development aid.
    func showDemo() {
        demo = true
        state = .synced
        lines = ["A slow tide under glass", "counts the hours back to shore", "and nothing here is heavy", "nothing here at all", "let the quiet carry"]
            .enumerated().map { Line(id: $0.offset, time: 100 + Double($0.offset) * 15, text: $0.element) }
    }
}

/// A few lines of lyrics around the one being sung: that one bright, its neighbors dim and soft.
struct LyricsLines: View {
    let now: MediaController.Now
    var ink: Color = .white
    var size: CGFloat = 13
    /// Lines shown before and after the current one.
    var around = 1
    var alignment: HorizontalAlignment = .leading
    @ObservedObject private var lyrics = Lyrics.shared
    @ObservedObject private var playhead = MediaController.shared.playhead
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch lyrics.state {
            case .idle, .loading:
                note("Finding lyrics…")
            case .none:
                note("No lyrics")
            case .plain:
                ScrollView(showsIndicators: false) {
                    VStack(alignment: alignment, spacing: size * 0.35) {
                        ForEach(lyrics.lines) { line in
                            Text(line.text).font(.system(size: size, weight: .semibold)).foregroundStyle(ink.opacity(0.85))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .top))
                }
            case .synced:
                TimelineView(.periodic(from: .now, by: now.playing ? 0.3 : 3600)) { context in
                    let position = playhead.current(playing: now.playing, duration: now.duration, at: context.date)
                    let current = lyrics.index(at: position) ?? -1
                    VStack(alignment: alignment, spacing: size * 0.3) {
                        ForEach((current - around)...(current + around), id: \.self) { index in
                            let text = lyrics.lines.indices.contains(index) ? lyrics.lines[index].text : " "
                            Text(text)
                                .font(.system(size: index == current ? size * 1.12 : size, weight: .semibold))
                                .foregroundStyle(ink.opacity(index == current ? 1 : 0.42))
                                .lineLimit(2)
                                .multilineTextAlignment(alignment == .center ? .center : .leading)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
                    .animation(reduceMotion ? nil : .timingCurve(0.2, 0, 0, 1, duration: 0.3), value: current)
                }
            }
        }
        .onAppear { lyrics.load(for: now) }
        .onChange(of: now.trackKey) { lyrics.load(for: now) }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(ink.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

// MARK: Controls

/// The row of buttons under a music card.
struct MusicControls: View {
    let now: MediaController.Now
    var ink: Color = .white
    var size: CGFloat = 13
    @Binding var lyrics: Bool
    /// False leaves out volume, lyrics and full screen, for narrow cards.
    var full = true
    /// Two rows for a tall card: playback on top, the rest under it. Each row shares the width
    /// it gets, so the buttons can never be wider than the card.
    var stacked = false
    /// On the lock screen the buttons that open a menu, a popover or a window are left out:
    /// none of those can show over the lock screen.
    @Environment(\.lockScreenCard) private var onLockScreen
    @ObservedObject private var media = MediaController.shared
    /// The same controls can stand in the dock and in the panel; a popover opens at the one clicked.
    @State private var place = UUID().uuidString

    var body: some View {
        Group {
            if stacked && onLockScreen {
                HStack(spacing: 0) {
                    shuffle
                    transport
                    lyricsButton
                }
            } else if stacked {
                VStack(spacing: size * 0.3) {
                    HStack(spacing: 0) {
                        shuffle
                        transport
                        if now.liked != nil { like } else { lyricsButton }
                    }
                    HStack(spacing: 0) {
                        outputs
                        if now.liked != nil { lyricsButton }
                        fullScreen
                    }
                }
            } else {
                HStack(spacing: size * 0.95) {
                    if full && !onLockScreen { outputs }
                    shuffle
                    transport
                    // Favorites change the library, which needs the Mac unlocked.
                    if !onLockScreen { like }
                    if !onLockScreen { fullScreen }
                    if full || onLockScreen { lyricsButton }
                }
            }
        }
        .foregroundStyle(ink)
    }

    @ViewBuilder
    private var outputs: some View {
        button("speaker.wave.2.fill", "Volume", small: true) { DockUI.shared.toggle("music.volume." + place) }
            .tilePopover("music.volume." + place) { VolumePopover() }
        button("hifispeaker.fill", "Sound output", small: true) { AudioOutputs.showMenu() }
        button(SleepTimer.shared.active ? "moon.fill" : "moon", "Sleep timer", small: true, on: SleepTimer.shared.active) { SleepTimer.shared.showMenu() }
        if now.player == "com.spotify.client", SpotifyQueue.shared.connected {
            button("list.bullet", "Up Next", small: true) { DockUI.shared.toggle("music.queue." + place) }
                .tilePopover("music.queue." + place) {
                    QueueList().frame(width: 280).padding(12).background(Film.lifted).environment(\.colorScheme, .dark)
                }
        }
    }

    private var shuffle: some View {
        button("shuffle", now.shuffle ? "Turn Shuffle Off" : "Turn Shuffle On", small: true, on: now.shuffle) { media.toggleShuffle() }
    }

    @ViewBuilder
    private var transport: some View {
        button("backward.fill", "Previous Track") { media.send(.previous) }
        button(now.playing ? "pause.fill" : "play.fill", now.playing ? "Pause" : "Play", large: true) { media.send(.playPause) }
        button("forward.fill", "Next Track") { media.send(.next) }
    }

    @ViewBuilder
    private var like: some View {
        if let liked = now.liked {
            button(liked ? "heart.fill" : "heart", liked ? "Remove from Favorites" : "Add to Favorites", small: true, on: liked) { media.toggleLike() }
        }
    }

    private var fullScreen: some View {
        button("arrow.up.left.and.arrow.down.right", "Full-Screen Player", small: true) { PlayerWindow.shared.open() }
    }

    private var lyricsButton: some View {
        button("quote.bubble", lyrics ? "Hide Lyrics" : "Show Lyrics", small: true, on: lyrics) { lyrics.toggle() }
    }

    private func button(_ symbol: String, _ label: String, small: Bool = false, large: Bool = false, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: large ? size * 1.35 : small ? size * 0.8 : size, weight: .semibold))
                .opacity(small && !on ? 0.7 : 1)
                .frame(width: size * 1.7, height: size * 1.7)
                // A switched-on button has the film's selected fill, in a circle.
                .background(ink.opacity(on ? 0.12 : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
        .frame(maxWidth: stacked ? .infinity : nil)
    }
}

struct VolumePopover: View {
    @ObservedObject private var media = MediaController.shared
    @State private var level = 50.0

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill").foregroundStyle(Film.secondary)
            Slider(value: $level, in: 0...100) { Text("Volume of the player") } onEditingChanged: { editing in
                if !editing { media.setVolume(level) }
            }
            .labelsHidden()
            .tint(Film.ink)
            .frame(width: 150)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(Film.secondary)
        }
        .padding(12)
        .background(Film.lifted)
        .environment(\.colorScheme, .dark)
        .onAppear { level = media.now?.volume ?? 50 }
    }
}

// MARK: Cards

/// One music card in one style. It lays itself out for the room it gets: square, wide or tall.
struct MusicCard: View {
    let style: MusicCardStyle
    let now: MediaController.Now
    var radius: CGFloat = 20
    /// The fill of the card where no picture covers it: a window's ground, or a tile's own fill.
    var ground: Color = Film.ground
    @ObservedObject private var media = MediaController.shared
    @State private var lyrics = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The song's colours are no longer chrome: the tint is fed white, so every card is drawn in
    /// black and white and only the artwork itself carries colour.
    private var tint: Color { .white }
    private var vivid: Color { tint }

    /// Dark ink on the light card, white on the others.
    private var ink: Color {
        style == .light ? Film.onInk : .white
    }

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            ZStack {
                background(w, h)
                if w < h * 1.25 && h < w * 1.25 {
                    square(min(w, h))
                } else if h > w {
                    tall(w, h)
                } else if style == .fullArt {
                    overArt(w, h, s: h / 132)
                } else {
                    wide(w, h, s: h / 132)
                }
            }
            .frame(width: w, height: h)
            .clipShape(Film.shape(radius))
        }
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private func background(_ w: CGFloat, _ h: CGFloat) -> some View {
        switch style {
        case .fullArt:
            // The artwork is content and fills the card; a flat black veil keeps the words readable.
            ground
            if let art = media.art {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill).frame(width: w, height: h).clipped()
                Color.black.opacity(0.55)
            }
        case .light:
            // The film's light variant: dark ink on the warm white, still without colour.
            Film.ink
        case .artSide, .vinyl, .sleeve:
            // The card's own grey, like the rest of the film.
            ground
        }
    }

    /// The picture part of a card: the cover, or a record.
    @ViewBuilder
    private func visual(_ side: CGFloat) -> some View {
        switch style {
        case .vinyl:
            RecordView(playing: now.playing).frame(width: side, height: side)
        case .sleeve:
            ZStack(alignment: .leading) {
                RecordView(playing: now.playing, tint: vivid).frame(width: side * 0.94, height: side * 0.94).offset(x: side * 0.42)
                ArtView(side: side, radius: ArtView.corner(side))
            }
            .frame(width: side * 1.38, height: side, alignment: .leading)
        default:
            ArtView(side: side, radius: ArtView.corner(side))
        }
    }

    private func square(_ side: CGFloat) -> some View {
        ZStack {
            if style == .vinyl || style == .sleeve {
                RecordView(playing: now.playing, tint: style == .sleeve ? vivid : nil).padding(side * 0.07)
            } else if style != .fullArt {
                visual(side * 0.74)
            }
            if hovering || !now.playing {
                Color.black.opacity(0.4)
                Button { media.send(.playPause) } label: {
                    Image(systemName: now.playing ? "pause.fill" : "play.fill").font(.system(size: side * 0.24)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(now.playing ? "Pause " + now.title : "Play " + now.title)
            }
        }
        .help(now.title + " by " + now.artist)
    }

    /// The title. On a track change the new one pushes the old one up and out.
    private func title(_ s: CGFloat) -> some View {
        ZStack {
            MarqueeText(text: now.title, font: .system(size: 16 * s, weight: .bold), active: hovering)
                .id(now.title)
                .transition(.push(from: .bottom))
        }
        .clipped()
        .animation(reduceMotion ? nil : .spring(duration: 0.4), value: now.title)
    }

    private func chip(s: CGFloat) -> some View {
        HStack(spacing: 6 * s) {
            ArtView(side: 24 * s, radius: ArtView.corner(24 * s))
            VStack(alignment: .leading, spacing: 0) {
                Text(now.artist).font(.system(size: 10.5 * s, weight: .bold)).lineLimit(1)
                if !now.album.isEmpty { Text(now.album).font(.system(size: 9 * s, weight: .medium)).opacity(0.7).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
    }

    private func overArt(_ w: CGFloat, _ h: CGFloat, s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2 * s) {
            chip(s: s)
            Spacer(minLength: 0)
            if lyrics {
                LyricsLines(now: now, size: 11 * s).frame(height: 44 * s)
            } else {
                title(s).foregroundStyle(.white)
            }
            TrackProgress(now: now, fontSize: 8.5 * s, stacked: false)
            MusicControls(now: now, size: 11 * s, lyrics: $lyrics, full: w > h * 2.6).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12 * s)
        .padding(.vertical, 9 * s)
    }

    private func wide(_ w: CGFloat, _ h: CGFloat, s: CGFloat) -> some View {
        HStack(spacing: 12 * s) {
            visual(h - 22 * s)
            VStack(alignment: .leading, spacing: 2 * s) {
                if lyrics {
                    LyricsLines(now: now, ink: ink, size: 11 * s).frame(maxHeight: .infinity)
                } else {
                    title(s)
                    Text(now.artist).font(.system(size: 11 * s, weight: .medium)).opacity(0.7).lineLimit(1)
                    Spacer(minLength: 0)
                }
                TrackProgress(now: now, ink: ink, fontSize: 8.5 * s, stacked: false)
                MusicControls(now: now, ink: ink, size: 11 * s, lyrics: $lyrics, full: w > h * 3.4).frame(maxWidth: .infinity)
            }
            .foregroundStyle(ink)
        }
        .padding(.horizontal, 12 * s)
        .padding(.vertical, 10 * s)
    }

    private func tall(_ w: CGFloat, _ h: CGFloat) -> some View {
        let s = w / 230
        // The words, the progress bar, the two rows of buttons, the gaps and the padding take
        // this much of the height. The picture gets what is left, so nothing is pushed out.
        let room = max(h - (lyrics ? 184 : 166) * s, 40)
        return VStack(spacing: 5 * s) {
            if style == .fullArt {
                chip(s: s)
                Spacer(minLength: 0)
            } else if style == .vinyl {
                // The record shows its lower half, as if it were coming out of the top of the card.
                RecordView(playing: now.playing).frame(width: w * 0.92, height: w * 0.92).offset(y: -w * 0.34)
                    .frame(height: min(w * 0.52, room), alignment: .top)
                Spacer(minLength: 0)
            } else if style == .sleeve {
                let side = min(w * 0.62, room / 1.45)
                ZStack(alignment: .bottom) {
                    RecordView(playing: now.playing, tint: vivid).frame(width: side, height: side).offset(y: -side * 0.39)
                    ArtView(side: side, radius: ArtView.corner(side))
                }
                .frame(height: side * 1.45, alignment: .bottom)
                Spacer(minLength: 0)
            } else {
                visual(min(w - 44 * s, room))
                Spacer(minLength: 0)
            }
            if lyrics {
                LyricsLines(now: now, ink: ink, size: 12 * s, alignment: .center).frame(height: 58 * s)
            } else {
                title(s)
                Text(now.artist).font(.system(size: 12 * s, weight: .medium)).opacity(0.7).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            TrackProgress(now: now, ink: ink, fontSize: 9.5 * s)
            MusicControls(now: now, ink: ink, size: 12.5 * s, lyrics: $lyrics, stacked: true)
        }
        .foregroundStyle(ink)
        // A fixed width: a part that is wider than the card can no longer push the words,
        // the bar and the buttons out past its edges.
        .frame(width: max(w - 28 * s, 1))
        .padding(14 * s)
    }
}

/// Dragging a music view out of its bar puts the floating player where it is let go.
struct FloatOnDrag: ViewModifier {
    /// True in the dock, where "out" is up. False in the notch panel, where it is down.
    let upward: Bool
    @State private var pull = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var far: Bool { abs(pull.height) > 46 }

    func body(content: Content) -> some View {
        content
            .opacity(far ? 0.7 : 1)
            .offset(x: pull.width * 0.4, y: pull.height)
            .overlay(alignment: upward ? .top : .bottom) {
                if far {
                    Text("Let go to float")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Film.ink)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .filmPane(Film.lifted, edge: Film.strong, radius: Film.Radius.s)
                        .fixedSize()
                        .offset(x: pull.width * 0.4, y: pull.height + (upward ? -28 : 28))
                        .allowsHitTesting(false)
                }
            }
            .animation(reduceMotion ? nil : Motion.smooth, value: pull == .zero)
            .animation(Film.ease, value: far)
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .global)
                    .onChanged { value in
                        let out = upward ? min(value.translation.height, 0) : max(value.translation.height, 0)
                        // A drag that goes mostly sideways is the progress bar being moved, not this.
                        guard pull != .zero || abs(out) > abs(value.translation.width) * 1.2 else { return }
                        // The card of the tile would hide where the player is going.
                        if upward, pull == .zero { HoverCards.shared.close() }
                        pull = CGSize(width: value.translation.width, height: out)
                    }
                    .onEnded { _ in
                        let float = far
                        pull = .zero
                        if float { FloatingPlayer.shared.show(at: NSEvent.mouseLocation) }
                    }
            )
    }
}

/// The music tile at the size of the notch panel: a card in the chosen style.
struct MusicCardTile: View {
    let spec: TileSpec
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @Environment(\.tile) private var t

    private var style: MusicCardStyle {
        MusicCardStyle(rawValue: spec.label ?? "") ?? MusicCardStyle(rawValue: prefs.cardStyle) ?? .fullArt
    }

    var body: some View {
        Group {
            if let now = media.now {
                MusicCard(style: style, now: now, radius: t.radius, ground: t.fill)
            } else {
                Button(action: media.openPlayer) {
                    // The empty state: the film's lines, still, in a band at the top, and the
                    // words below them on the plain fill.
                    VStack(spacing: 0) {
                        LineField(shape: .rise, size: 0.62, x: 0.6, y: 0.8, lines: 5, light: .still)
                            .frame(height: t.h * 0.46)
                        Spacer(minLength: 0)
                        Text("Nothing playing").font(.system(size: 12, weight: .semibold)).foregroundStyle(t.fg)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(t.fill)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: (t.h * spec.size.units).rounded(), height: t.h)
        .clipShape(Film.shape(t.radius))
        .contentShape(Film.shape(t.radius))
        .modifier(FloatOnDrag(upward: false))
        .contextMenu {
            Picker("Style", selection: Binding(
                get: { style },
                set: { new in LayoutStore.shared.edit(spec.id) { $0.label = new.rawValue } }
            )) {
                ForEach(MusicCardStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            Button("Float on the Desktop") { FloatingPlayer.shared.show() }
            Button("Full-Screen Player") { PlayerWindow.shared.open() }
            Divider()
            TileMenu(spec: spec)
        }
    }
}
