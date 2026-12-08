import AppKit
import SwiftUI

// The Pomodoro timer. Its state lives here, outside any view, so a later notch panel can show
// the same timer.

@MainActor
final class Pomodoro: ObservableObject {
    static let shared = Pomodoro()

    enum Phase: String {
        case focus, shortBreak, longBreak

        var title: String {
            switch self {
            case .focus: return "Focus"
            case .shortBreak: return "Break"
            case .longBreak: return "Long break"
            }
        }
    }

    struct Settings: Codable, Equatable {
        var focus = 25
        var shortBreak = 5
        var longBreak = 15
        var cycle = 4
        var autoBreak = true
        var autoFocus = false
        var sound = "Chime"
        var volume = 0.7
    }

    struct Today: Codable, Equatable {
        var day = ""
        var sessions = 0
        var focusSeconds = 0.0
    }

    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            Self.save(settings, key: "pomodoro.settings")
            // A timer that has not started yet takes the new length; a started one keeps its own.
            if !started { length = minutes(phase) * 60; remaining = length }
        }
    }
    @Published private(set) var phase = Phase.focus
    @Published private(set) var running = false
    @Published private(set) var remaining: Double
    /// Seconds the phase in progress lasts. Fixed when the phase starts.
    @Published private(set) var length: Double
    /// Focus sessions finished since the last long break.
    @Published private(set) var done = 0
    @Published private(set) var today: Today

    private var started = false
    private var endsAt: Date?
    private var lastTick = Date()
    private var timer: Timer?

    private init() {
        let loaded: Settings = Self.load("pomodoro.settings") ?? Settings()
        settings = loaded
        today = Self.load("pomodoro.today") ?? Today()
        length = Double(loaded.focus) * 60
        remaining = Double(loaded.focus) * 60
        rollDay()
    }

    private static func load<Value: Decodable>(_ key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func save<Value: Encodable>(_ value: Value, key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func minutes(_ phase: Phase) -> Double {
        switch phase {
        case .focus: return Double(settings.focus)
        case .shortBreak: return Double(settings.shortBreak)
        case .longBreak: return Double(settings.longBreak)
        }
    }

    /// Share of the phase that has passed, 0 to 1.
    var progress: Double { length > 0 ? 1 - remaining / length : 0 }
    var isIdle: Bool { !started }

    private static func dayKey() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Starts today's count from zero after midnight.
    private func rollDay() {
        let key = Self.dayKey()
        if today.day != key { today = Today(day: key) }
    }

    // MARK: Control

    func toggle() {
        // One timer at a time: a focus session holds the Pomodoro.
        if !running, FocusSession.shared.active { return }
        running ? pause() : resume()
    }

    private func resume() {
        started = true
        running = true
        endsAt = Date().addingTimeInterval(remaining)
        lastTick = Date()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func pause() {
        running = false
        timer?.invalidate()
        timer = nil
        if let endsAt { remaining = max(0, endsAt.timeIntervalSinceNow) }
        endsAt = nil
        Self.save(today, key: "pomodoro.today")
    }

    private func tick() {
        guard running, let endsAt else { return }
        let now = Date()
        rollDay()
        if phase == .focus {
            // A long gap is the Mac asleep, not focus time.
            today.focusSeconds += min(now.timeIntervalSince(lastTick), 5)
        }
        lastTick = now
        remaining = max(0, endsAt.timeIntervalSince(now))
        if remaining <= 0 { finish(playSound: true) }
    }

    private func finish(playSound: Bool) {
        if playSound { Chimes.play(settings.sound, volume: settings.volume) }
        var next = Phase.focus
        if phase == .focus {
            today.sessions += 1
            done += 1
            next = done % max(settings.cycle, 1) == 0 ? .longBreak : .shortBreak
        }
        Self.save(today, key: "pomodoro.today")
        begin(next, start: next == .focus ? settings.autoFocus : settings.autoBreak)
    }

    private func begin(_ next: Phase, start: Bool) {
        timer?.invalidate()
        timer = nil
        running = false
        endsAt = nil
        phase = next
        length = minutes(next) * 60
        remaining = length
        started = false
        if start { resume() }
    }

    /// Ends the phase in progress now and moves to the next one, without counting it.
    func skip() {
        let next: Phase = phase == .focus ? .shortBreak : .focus
        begin(next, start: false)
    }

    func reset() {
        done = 0
        begin(.focus, start: false)
    }
}

/// The completion sounds. Each is a few sine tones with a decay, made in memory, so the app
/// ships no audio files.
enum Chimes {
    struct Sound: Identifiable {
        let name: String
        /// Pitch in hertz, start in seconds, and how fast the note dies away.
        let notes: [(frequency: Double, start: Double, decay: Double)]
        let duration: Double
        var id: String { name }
        var label: String { name + " · " + Fmt.clock(duration.rounded(.up)) }
    }

    static let all: [Sound] = [
        Sound(name: "Chime", notes: [(880, 0, 0.5), (1318.5, 0.18, 0.7)], duration: 2),
        Sound(name: "Glissade", notes: [(523.3, 0, 0.5), (659.3, 0.14, 0.5), (784, 0.28, 0.5), (1046.5, 0.42, 0.5), (1318.5, 0.56, 0.9)], duration: 3),
        Sound(name: "Pulse", notes: [(660, 0, 0.12), (660, 0.3, 0.12), (990, 0.6, 0.25)], duration: 2),
        Sound(name: "Bowl", notes: [(196, 0, 1.6), (294.5, 0.02, 1.3), (392.4, 0.04, 1.0)], duration: 5),
    ]

    private static var cache: [String: Data] = [:]
    private static var playing: NSSound?

    @MainActor
    static func play(_ name: String, volume: Double) {
        guard let sound = all.first(where: { $0.name == name }) ?? all.first else { return }
        let data = cache[sound.name] ?? wave(sound)
        cache[sound.name] = data
        playing?.stop()
        let player = NSSound(data: data)
        player?.volume = Float(min(max(volume, 0), 1))
        player?.play()
        playing = player
    }

    /// Renders a sound as a 16-bit mono WAV file in memory.
    private static func wave(_ sound: Sound) -> Data {
        let rate = 44_100.0
        let count = Int(sound.duration * rate)
        var samples = [Double](repeating: 0, count: count)
        for note in sound.notes {
            let first = Int(note.start * rate)
            for index in first..<count {
                let time = Double(index - first) / rate
                let envelope = min(time / 0.004, 1) * exp(-time / note.decay)
                if envelope < 0.0005, time > 0.1 { break }
                let phase = 2 * Double.pi * note.frequency * time
                samples[index] += envelope * (sin(phase) + 0.28 * sin(2 * phase) + 0.09 * sin(3 * phase))
            }
        }
        let peak = max(samples.map { abs($0) }.max() ?? 1, 0.001)
        var pcm = Data(capacity: count * 2)
        for sample in samples {
            let value = Int16((sample / peak * 0.8 * Double(Int16.max)).rounded())
            withUnsafeBytes(of: value.littleEndian) { pcm.append(contentsOf: $0) }
        }
        var file = Data()
        func append<Value: FixedWidthInteger>(_ value: Value) {
            withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
        }
        file.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + pcm.count))
        file.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append(UInt16(2))
        append(UInt16(16))
        file.append(contentsOf: Array("data".utf8))
        append(UInt32(pcm.count))
        file.append(pcm)
        return file
    }
}

struct PomodoroTile: View {
    let spec: TileSpec
    @ObservedObject private var timer = Pomodoro.shared
    @ObservedObject private var ui = DockUI.shared
    @Environment(\.tile) private var t

    /// The tile's own ink for focus, the quieter ink for a break: the label names the phase.
    private var color: Color {
        timer.phase == .focus ? t.fg : t.dim
    }

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 8 * t.u) {
                VStack(alignment: .leading, spacing: 1 * t.u) {
                    TileLabel(timer.isIdle && timer.phase == .focus ? "Ready" : timer.phase.title)
                    Text(Fmt.clock(timer.remaining.rounded(.up)))
                        .font(t.mono(19, .bold))
                        .foregroundStyle(timer.running ? color : t.fg)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // One dot for each session of the cycle.
                    HStack(spacing: 3 * t.u) {
                        ForEach(0..<max(timer.settings.cycle, 1), id: \.self) { index in
                            Circle()
                                .fill(index < timer.done % max(timer.settings.cycle, 1) ? color : t.fg.opacity(0.3))
                                .frame(width: 3.5 * t.u, height: 3.5 * t.u)
                        }
                    }
                }
                if spec.size == .wide {
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 2 * t.u) {
                        TileLabel("Today")
                        Text("Sessions " + String(timer.today.sessions)).font(t.mono(9, .semibold))
                        Text("Focus " + focusTime).font(t.mono(9, .semibold))
                    }
                }
                Spacer(minLength: 0)
                VStack(spacing: 3 * t.u) {
                    button("ellipsis", "Pomodoro settings") { ui.toggle(spec.id) }
                    button(timer.running ? "pause.fill" : "play.fill", timer.running ? "Pause the timer" : "Start the timer") { timer.toggle() }
                }
            }
            .padding(.horizontal, 9 * t.u)
        }
        .overlay {
            // The edge of the tile lights up as the session runs.
            if !timer.isIdle {
                Film.shape(t.radius).inset(by: 0.5).trim(from: 0, to: timer.progress).stroke(color, style: StrokeStyle(lineWidth: 1))
                    .allowsHitTesting(false)
            }
        }
        .tilePopover(spec.id) { PomodoroSettings() }
        .contextMenu {
            Button(timer.running ? "Pause" : "Start") { timer.toggle() }
            Button("Skip to " + (timer.phase == .focus ? "Break" : "Focus")) { timer.skip() }
            Button("Reset Timer") { timer.reset() }
            Divider()
            TileMenu(spec: spec)
        }
    }

    private var focusTime: String {
        let minutes = Int(timer.today.focusSeconds / 60)
        return String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9 * t.u, weight: .bold))
                .frame(width: 21 * t.u, height: 19 * t.u)
                .overlay(Film.shape(Film.Radius.s * t.u).strokeBorder(t.fg.opacity(0.14), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}

struct PomodoroSettings: View {
    @ObservedObject private var timer = Pomodoro.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pomodoro").font(Film.heading(15))
            Stepper("Focus: \(timer.settings.focus) min", value: $timer.settings.focus, in: 1...120)
            Stepper("Short break: \(timer.settings.shortBreak) min", value: $timer.settings.shortBreak, in: 1...60)
            Stepper("Long break: \(timer.settings.longBreak) min", value: $timer.settings.longBreak, in: 1...90)
            Stepper("Sessions before a long break: \(timer.settings.cycle)", value: $timer.settings.cycle, in: 1...8)
            Divider()
            Toggle("Start breaks automatically", isOn: $timer.settings.autoBreak)
                .toggleStyle(PerchSwitchStyle())
            Toggle("Start focus automatically", isOn: $timer.settings.autoFocus)
                .toggleStyle(PerchSwitchStyle())
            HStack(spacing: 8) {
                Picker("Sound", selection: $timer.settings.sound) {
                    ForEach(Chimes.all) { sound in
                        Text(sound.label).tag(sound.name)
                    }
                }
                .labelsHidden()
                .filmMenu()
                Button("Play") { Chimes.play(timer.settings.sound, volume: timer.settings.volume) }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                    .accessibilityLabel("Play the sound")
            }
            HStack(spacing: 8) {
                Text("Volume")
                Slider(value: $timer.settings.volume, in: 0...1) { Text("Volume") }.labelsHidden()
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    FilmLabel("Today")
                    Text("Sessions: \(timer.today.sessions)   Focus: \(Int(timer.today.focusSeconds / 60)) min")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Film.secondary)
                }
                Spacer()
                Button("Reset Timer") { timer.reset() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Film.ink)
        // White controls on the dark ground: no blue accent in the steppers, slider and menus.
        .tint(Film.ink)
        .padding(16)
        .frame(width: 320)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }
}
