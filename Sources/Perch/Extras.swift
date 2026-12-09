import AppKit
import AVFoundation
import SwiftUI

// The Background Sound tile: rain, waves, fire, wind or a café, made by a small synthesizer as it plays.

// MARK: Background sounds

/// One sample at a time of a steady background sound, made from noise. No audio files.
struct NoiseSynth {
    enum Kind: String, CaseIterable, Identifiable {
        case rain, waves, fire, wind, cafe
        var id: String { rawValue }
        var title: String { self == .cafe ? "Café" : rawValue.capitalized }
    }

    var kind = Kind.rain
    private var seed: UInt64 = 0x2545_F491_4F6C_DD1D
    private var low: Float = 0
    private var brown: Float = 0
    private var last: Float = 0
    private var crackle: Float = 0
    private var time: Float = 0
    // The voices of the café: how loud each is and is heading, when it next changes, and the
    // state of the resonance that shapes it.
    private var voiceLevel = [Float](repeating: 0, count: 7)
    private var voiceGoal = [Float](repeating: 0, count: 7)
    private var voiceClock = [Float](repeating: 0, count: 7)
    private var voiceTurn = [Float](repeating: 0.99, count: 7)
    private var voiceA = [Float](repeating: 0, count: 7)
    private var voiceB = [Float](repeating: 0, count: 7)
    private let rate: Float

    init(rate: Double) { self.rate = Float(rate) }

    private mutating func white() -> Float {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        return Float(seed % 2_000_001) / 1_000_000 - 1
    }

    mutating func next() -> Float {
        time += 1 / rate
        let noise = white()
        // Brown noise: a leaky running sum of white noise.
        brown = (brown + noise * 0.02) * 0.998
        switch kind {
        case .rain:
            // Hiss with the lowest rumble taken out, plus a softer layer underneath.
            low += 0.18 * (noise - low)
            let hiss = noise - last * 0.85
            last = noise
            return hiss * 0.29 + low * 0.54
        case .waves:
            // Brown noise that swells and falls back about every nine seconds.
            let swell = 0.5 + 0.5 * sin(2 * Float.pi * 0.11 * time)
            low += 0.05 * (noise - low)
            return brown * 1.6 * (0.2 + 0.8 * swell * swell) + low * 0.075 * swell
        case .fire:
            // A low roar with short random pops.
            if white() > 0.9993 { crackle = 1 }
            crackle *= 0.9965
            return brown * 1.35 + noise * crackle * crackle * 0.3
        case .wind:
            // Brown noise through a filter that opens and closes slowly.
            let gust = 0.5 + 0.5 * sin(2 * Float.pi * 0.07 * time + sin(2 * Float.pi * 0.023 * time) * 2)
            low += (0.01 + 0.05 * gust) * (noise - low)
            return (brown * 1.2 + low * 0.68) * (0.35 + 0.65 * gust)
        case .cafe:
            // A room of people talking. Each voice is noise through a resonance that wanders the
            // way a mouth does, loud and quiet in the rhythm of syllables, with pauses. Under it
            // the hum of the room; now and then a cup is set down.
            var murmur: Float = 0
            let ring: Float = 0.992
            for voice in 0..<7 {
                voiceClock[voice] -= 1 / rate
                if voiceClock[voice] <= 0 {
                    voiceGoal[voice] = abs(white()) > 0.3 ? 0.35 + abs(white()) * 0.65 : 0
                    voiceClock[voice] = 0.07 + abs(white()) * 0.2
                    let pitch = 250 + abs(white()) * 620 + Float(voice) * 45
                    voiceTurn[voice] = cos(2 * Float.pi * pitch / rate)
                }
                voiceLevel[voice] += (voiceGoal[voice] - voiceLevel[voice]) * 0.0015
                let out = white() * (1 - ring) * 5 + 2 * ring * voiceTurn[voice] * voiceA[voice] - ring * ring * voiceB[voice]
                voiceB[voice] = voiceA[voice]
                voiceA[voice] = out
                murmur += out * voiceLevel[voice]
            }
            if white() > 0.99998 { crackle = 1 }
            crackle *= 0.999
            // Brought to the level of the other sounds, with the loudest moments rounded off.
            let mix = murmur * 0.5 + brown * 0.5 + sin(2 * Float.pi * 2350 * time) * crackle * crackle * 0.05
            return tanhf(mix * 0.24) * 0.95
        }
    }
}

/// Plays a background sound. Shared, so a later module can show the same control.
@MainActor
final class Ambience: ObservableObject {
    static let shared = Ambience()

    @Published private(set) var playing = false
    @Published var kind: NoiseSynth.Kind {
        didSet {
            UserDefaults.standard.set(kind.rawValue, forKey: "ambience.kind")
            box.kind = kind
        }
    }
    @Published var volume: Double {
        didSet {
            UserDefaults.standard.set(volume, forKey: "ambience.volume")
            box.volume = Float(volume)
        }
    }
    @Published private(set) var problem: String?

    /// What the audio thread reads. Plain values, written from the main thread.
    private final class Box: @unchecked Sendable {
        var kind = NoiseSynth.Kind.rain
        var volume: Float = 0.5
    }

    private let box = Box()
    private var engine: AVAudioEngine?

    private init() {
        kind = NoiseSynth.Kind(rawValue: UserDefaults.standard.string(forKey: "ambience.kind") ?? "") ?? .rain
        volume = UserDefaults.standard.object(forKey: "ambience.volume") as? Double ?? 0.5
        box.kind = kind
        box.volume = Float(volume)
    }

    func toggle() {
        playing ? stop() : start()
    }

    private func start() {
        let engine = AVAudioEngine()
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
            problem = "No audio output"
            return
        }
        let box = box
        var synth = NoiseSynth(rate: rate)
        var level: Float = 0
        let node = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            synth.kind = box.kind
            let target = box.volume
            for frame in 0..<Int(frameCount) {
                // The level glides, so starting and turning the volume never clicks.
                level += (target - level) * 0.0005
                let sample = max(-1, min(1, synth.next() * level))
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            self.engine = engine
            playing = true
            problem = nil
        } catch {
            problem = "Sound could not start"
        }
    }

    func stop() {
        engine?.stop()
        engine = nil
        playing = false
    }

    /// Loudness of two seconds of each sound, for the --sound-test development aid.
    nonisolated static func describe() -> String {
        NoiseSynth.Kind.allCases.map { kind in
            var synth = NoiseSynth(rate: 44_100)
            synth.kind = kind
            var peak: Float = 0
            var sum: Float = 0
            let count = 88_200
            for _ in 0..<count {
                let sample = synth.next()
                peak = max(peak, abs(sample))
                sum += sample * sample
            }
            return String(format: "%@ peak %.2f rms %.3f", kind.rawValue, peak, (sum / Float(count)).squareRoot())
        }.joined(separator: "\n")
    }
}

struct SoundsTile: View {
    let spec: TileSpec
    @ObservedObject private var ambience = Ambience.shared
    @ObservedObject private var ui = DockUI.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 7 * t.u) {
                Button { ambience.toggle() } label: {
                    Image(systemName: ambience.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 11 * t.u, weight: .bold))
                        .frame(width: 28 * t.u, height: 28 * t.u)
                        .background(t.faint, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(ambience.playing ? "Pause " + ambience.kind.title : "Play " + ambience.kind.title)
                VStack(alignment: .leading, spacing: 3 * t.u) {
                    Text(ambience.problem ?? ambience.kind.title).font(t.text(11, .bold)).lineLimit(1)
                    bars.frame(height: 12 * t.u)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { ui.toggle(spec.id) } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 8 * t.u, weight: .heavy))
                        .frame(width: 18 * t.u, height: 28 * t.u)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Choose a sound and its volume")
            }
            .padding(.horizontal, 8 * t.u)
        }
        .tilePopover(spec.id) {
            VStack(alignment: .leading, spacing: 10) {
                FilmLabel("Background Sound")
                FilmSegments("Sound", selection: $ambience.kind, options: Array(NoiseSynth.Kind.allCases)) { $0.title }
                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill").foregroundStyle(Film.secondary)
                    Slider(value: $ambience.volume, in: 0...1) { Text("Volume") }.labelsHidden()
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(Film.secondary)
                }
            }
            .padding(14)
            .frame(width: 280)
        }
        .help("Background sound: " + ambience.kind.title)
    }

    /// A row of level bars that moves while the sound plays.
    private var bars: some View {
        let moving = ambience.playing && !reduceMotion && !ui.hidden
        return TimelineView(.periodic(from: .now, by: moving ? 0.3 : 3600)) { context in
            Canvas { canvas, size in
                let count = 14
                let gap: CGFloat = 2
                let width = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
                let phase = moving ? context.date.timeIntervalSinceReferenceDate * 2.2 : 0
                for index in 0..<count {
                    let wave = 0.5 + 0.5 * sin(phase + Double(index) * 0.9) * cos(phase * 0.37 + Double(index) * 0.4)
                    let level = ambience.playing ? 0.25 + 0.75 * wave : 0.18
                    let height = max(2, size.height * CGFloat(level))
                    canvas.fill(
                        Path(roundedRect: CGRect(x: CGFloat(index) * (width + gap), y: (size.height - height) / 2, width: width, height: height), cornerRadius: width / 2),
                        with: .color(ambience.playing ? (t.look.mono ? t.accent : t.signal(.down)) : t.faint)
                    )
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: ambience.playing)
        .accessibilityHidden(true)
    }
}
