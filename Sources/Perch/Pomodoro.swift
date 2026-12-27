import AppKit
import SwiftUI

// The Pomodoro timer. Its state lives here, outside any view, so a later notch panel can show
// the same timer.

@MainActor
final class Pomodoro: ObservableObject {
    static let shared = Pomodoro()

    enum Phase: String, Codable {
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
        /// In whole minutes. A second that is short by a hair still counts, or 25 minutes would read 24.
        var focusMinutes: Int { Int(focusSeconds.rounded() / 60) }
        /// Only in what is saved. The timer lies in one piece with the counts, so that however Perch
        /// ends, a phase is never both counted and still to be counted. An older Perch skips it.
        var timer: Kept?
    }

    /// The timer as the next start of Perch takes it up.
    struct Kept: Codable, Equatable {
        var phase: Phase
        var done: Int
        /// False for a phase that waits for its start.
        var started: Bool
        var length: Double
        var remaining: Double
        /// When the phase ends. Nil while it waits or is paused.
        var endsAt: Date?
        /// Up to when the focus time is in the counts, and for how long the Mac had been awake then.
        var counted: Date
        var awake: Double
    }

    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            StoredJSON.save(settings, key: "pomodoro.settings")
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
    /// The day before that one, for a clock or a time zone that goes back to it.
    private var before = Today()

    private var started = false
    private var endsAt: Date?
    /// Up to when the focus time is counted, and two clocks read at that moment. The first stands still
    /// while the Mac sleeps, so sleep is no focus time. The second goes on through sleep and knows no
    /// date, so it shows when somebody set the clock.
    private var counted = Date()
    private var awake = ProcessInfo.processInfo.systemUptime
    private var steady = ContinuousClock.now
    private var ticks = 0
    private var timer: Timer?
    /// True once start() has read what the last run left. Nothing is saved over it before that.
    private var launched = false
    /// An end longer ago than this no longer rings, and starts no focus by itself.
    private static let recent: TimeInterval = 5 * 60

    private init() {
        let loaded: Settings = StoredJSON.load("pomodoro.settings") ?? Settings()
        settings = loaded
        today = StoredJSON.load("pomodoro.today") ?? Today()
        length = Double(loaded.focus) * 60
        remaining = Double(loaded.focus) * 60
        today.timer = nil
        rollDay(at: Date())
    }

    /// Called once at launch: takes up the timer the last run left, and watches for a new day.
    func start() {
        guard !launched else { return }
        launched = true
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    // The time so far goes to the day it was spent on, then the new day starts at zero.
                    Pomodoro.shared.tick()
                    Pomodoro.shared.rollDay(at: Date())
                }
            }
        }
        guard var saved: Today = StoredJSON.load("pomodoro.today"), let kept = saved.timer else { return }
        saved.timer = nil
        today = saved
        takeUp(kept)
    }

    /// Goes on with the timer of the last run. A running phase went on without Perch, and one that
    /// came to its end meanwhile counts as finished then.
    private func takeUp(_ kept: Kept) {
        let now = Date()
        phase = kept.phase
        done = kept.done
        started = kept.started
        length = started ? kept.length : minutes(phase) * 60
        remaining = started ? kept.remaining : length
        if let end = kept.endsAt {
            // The clock was set back while Perch was away: the phase keeps the time it had left.
            let back = min(0, now.timeIntervalSince(kept.counted))
            endsAt = end.addingTimeInterval(back)
            counted = kept.counted.addingTimeInterval(back)
            awake = kept.awake
            run()
            look(at: now)
        }
        // On a new day a start of Perch begins a new cycle, unless a phase is under way.
        if !started, today.day != Self.dayKey(now) { reset() }
        rollDay(at: now)
        save()
    }

    /// Called when Perch quits: the next start goes on from here.
    func keep() {
        settle(at: Date())
        save()
    }

    private func save() {
        guard launched else { return }
        var record = today
        record.timer = Kept(
            phase: phase, done: done, started: started, length: length, remaining: remaining,
            endsAt: running ? endsAt : nil, counted: counted, awake: awake
        )
        StoredJSON.save(record, key: "pomodoro.today")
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

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Starts the day's count from zero after midnight.
    private func rollDay(at date: Date) {
        let key = Self.dayKey(date)
        guard today.day != key else { return }
        let other = today
        today = before.day == key ? before : Today(day: key)
        before = other
    }

    // MARK: Control

    func toggle() {
        // One timer at a time: a focus session holds the Pomodoro.
        if !running, FocusSession.shared.active { return }
        running ? pause() : resume()
    }

    /// Runs the phase from a moment on: now, or the end of the phase before it.
    private func resume(from date: Date = Date()) {
        started = true
        let end = date.addingTimeInterval(remaining)
        endsAt = end
        let now = Date()
        mark(now)
        remaining = max(0, end.timeIntervalSince(now))
        run()
        save()
    }

    private func run() {
        running = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func stop() {
        running = false
        timer?.invalidate()
        timer = nil
        endsAt = nil
    }

    private func pause() {
        settle(at: Date())
        stop()
        save()
    }

    private func tick() {
        guard running, let end = endsAt else { return }
        let now = Date()
        let gap = now.timeIntervalSince(counted)
        let moved = gap - steady.duration(to: .now) / .seconds(1)
        if abs(moved) > 1 {
            // Somebody set the clock: the phase keeps the time it had left.
            endsAt = end.addingTimeInterval(moved)
            counted = counted.addingTimeInterval(moved)
        }
        look(at: now)
        rollDay(at: now)
        // Once a minute, so a crash or a power cut costs no more than that, and after a sleep or a new time.
        ticks += 1
        if running, ticks % 60 == 0 || abs(gap) > 5 { save() }
    }

    /// Brings the counts and the time left up to a moment, and ends the phase when its time is up.
    private func look(at now: Date) {
        guard let end = endsAt else { return }
        settle(at: now)
        if now >= end { finish(at: end, now: now) }
    }

    /// Adds the focus time since the last look to the day it was spent on: what the clock says, but
    /// no more than the Mac was awake.
    private func settle(at now: Date) {
        guard running, let end = endsAt else { return }
        let date = min(now, end)
        rollDay(at: date)
        if phase == .focus {
            let from = max(counted, Calendar.current.startOfDay(for: date))
            let passed = date.timeIntervalSince(from), up = ProcessInfo.processInfo.systemUptime - awake
            // The two clocks always differ by a hair. Only a sleep sets them apart.
            today.focusSeconds += max(0, passed - up > 1 ? up : passed)
        }
        mark(now)
        remaining = max(0, end.timeIntervalSince(now))
    }

    private func mark(_ now: Date) {
        counted = now
        awake = ProcessInfo.processInfo.systemUptime
        steady = .now
    }

    /// The phase came to its end, which can be long ago: the Mac slept, or Perch was not running.
    private func finish(at end: Date, now: Date) {
        let fresh = now.timeIntervalSince(end) < Self.recent
        if fresh { Chimes.play(settings.sound, volume: settings.volume) }
        guard phase == .focus else { return begin(.focus, from: settings.autoFocus && fresh ? now : nil) }
        today.sessions += 1
        done += 1
        // The break began when the focus ended, so it can be over by now too.
        begin(done % max(settings.cycle, 1) == 0 ? .longBreak : .shortBreak, from: settings.autoBreak ? end : nil)
        look(at: now)
    }

    /// Makes a phase the current one. It runs from a moment on, or waits to be started.
    private func begin(_ next: Phase, from date: Date? = nil) {
        stop()
        phase = next
        length = minutes(next) * 60
        remaining = length
        started = false
        if let date { resume(from: date) } else { save() }
    }

    /// Ends the phase in progress now and moves to the next one, without counting it.
    func skip() {
        settle(at: Date())
        begin(phase == .focus ? .shortBreak : .focus)
    }

    func reset() {
        settle(at: Date())
        done = 0
        begin(.focus)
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
        let minutes = timer.today.focusMinutes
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
                    Text("Sessions: \(timer.today.sessions)   Focus: \(timer.today.focusMinutes) min")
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
