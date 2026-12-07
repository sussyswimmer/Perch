import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// The playful tiles: Perch's bird, any GIF, and background sounds made by a small synthesizer.

// MARK: Bird

/// The bird of Perch's mark, on its bar: mostly still, it blinks, hops and now and then pecks.
/// The same drawing as the app icon, so the app has one bird.
struct PetTile: View {
    let spec: TileSpec
    @ObservedObject private var ui = DockUI.shared
    @Environment(\.tile) private var t
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let open = PerchMark.bird
    private static let shut = PerchMark.bird(PerchMark.Drawing(
        barFrom: 6, barTo: 94, barBottom: 32, barHeight: 12, gap: 2.4, birdScale: 1.36, birdInset: 22, eye: false
    ))

    var body: some View {
        TileShell(spec.size) {
            TimelineView(.periodic(from: .now, by: reduceMotion || ui.hidden ? 3600 : 0.5)) { context in
                let beat = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * 2) % 24
                Canvas { canvas, size in
                    let side = min(size.width, size.height) - 12 * t.u
                    let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
                    let blinking = beat == 4 || beat == 15
                    let hopping = beat == 9
                    let pecking = beat == 19 || beat == 21
                    canvas.fill(Path(PerchMark.fitted(PerchMark.branch, into: rect, flipped: true)), with: .color(t.dim))
                    var bird = Path(PerchMark.fitted(blinking ? Self.shut : Self.open, into: rect, flipped: true))
                    let feet = CGPoint(x: bird.boundingRect.midX, y: bird.boundingRect.maxY)
                    if pecking {
                        // Tips forward about its feet.
                        bird = bird.applying(CGAffineTransform(translationX: feet.x, y: feet.y)
                            .rotated(by: 0.3)
                            .translatedBy(x: -feet.x, y: -feet.y))
                    }
                    if hopping { bird = bird.offsetBy(dx: 0, dy: -side * 0.08) }
                    canvas.fill(bird, with: .color(t.fg))
                }
            }
        }
        .accessibilityLabel("Bird")
        .help("Bird")
    }
}

// MARK: GIF

/// Plays the frames of one GIF file. Stops while nobody can see the dock.
@MainActor
final class GifPlayer: ObservableObject {
    @Published private(set) var frame: CGImage?
    @Published private(set) var failed = false
    private var frames: [(image: CGImage, delay: Double)] = []
    private var index = 0
    private var timer: Timer?
    private var loaded = ""
    nonisolated private static let maxFrames = 90

    func load(_ path: String) {
        guard path != loaded else { return }
        loaded = path
        timer?.invalidate()
        frames = []
        frame = nil
        failed = false
        let url = URL(fileURLWithPath: path)
        Task.detached(priority: .utility) {
            let decoded = Self.decode(url)
            await MainActor.run {
                guard self.loaded == path else { return }
                self.frames = decoded
                self.frame = decoded.first?.image
                self.failed = decoded.isEmpty
                self.index = 0
                self.schedule()
            }
        }
    }

    nonisolated private static func decode(_ url: URL) -> [(image: CGImage, delay: Double)] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        let count = min(CGImageSourceGetCount(source), maxFrames)
        // Frames are kept small: a tile is never taller than about a hundred points.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 320,
        ]
        var out: [(image: CGImage, delay: Double)] = []
        for index in 0..<count {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            out.append((image, delay < 0.02 ? 0.1 : delay))
        }
        return out
    }

    private func schedule() {
        timer?.invalidate()
        guard frames.count > 1 else { return }
        timer = Timer.scheduledTimer(withTimeInterval: frames[index].delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    private func advance() {
        guard frames.count > 1 else { return }
        // Hidden dock or sleeping screen: keep the frame and look again in a while.
        if DockUI.shared.hidden || !Power.shared.awake {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.advance() }
            }
            return
        }
        index = (index + 1) % frames.count
        frame = frames[index].image
        schedule()
    }

    deinit { timer?.invalidate() }
}

struct GifTile: View {
    let spec: TileSpec
    @StateObject private var player = GifPlayer()
    @ObservedObject private var store = LayoutStore.shared
    @Environment(\.tile) private var t
    @State private var targeted = false

    var body: some View {
        let sticker = Stickers.isSticker(spec.path)
        TileShell(spec.size, bare: sticker && player.frame != nil) {
            if let frame = player.frame {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .interpolation(sticker ? .high : .none)
                    .aspectRatio(contentMode: sticker ? .fit : .fill)
                    .padding(sticker ? t.h * 0.04 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                VStack(spacing: 2 * t.u) {
                    Image(systemName: player.failed ? "exclamationmark.triangle" : "photo.on.rectangle.angled")
                        .font(.system(size: 13 * t.u))
                    Text(player.failed ? "Not a GIF" : "Drop a GIF").font(t.text(8, .semibold))
                }
                .foregroundStyle(t.dim)
            }
        }
        .overlay {
            if targeted { RoundedRectangle(cornerRadius: t.radius, style: .continuous).strokeBorder(t.accent, lineWidth: 2) }
        }
        .onAppear { if let path = spec.path { player.load(Stickers.resolve(path)) } }
        .onChange(of: spec.path) { _, path in if let path { player.load(Stickers.resolve(path)) } }
        .onTapGesture { if spec.path == nil || player.failed { choose() } }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { url in store.edit(spec.id) { $0.path = url.path } }
            return true
        }
        .contextMenu {
            Button("Choose GIF…") { choose() }
            Menu("Stickers") {
                ForEach(Stickers.all, id: \.id) { sticker in
                    Button(sticker.title) { store.edit(spec.id) { $0.path = Stickers.path(sticker.id) } }
                }
            }
            Divider()
            TileMenu(spec: spec)
        }
        .accessibilityLabel("Animation")
        .help(spec.path.map { Stickers.title($0) ?? URL(fileURLWithPath: $0).lastPathComponent } ?? "Drop a GIF here, or click to choose one")
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.gif]
        panel.prompt = "Use GIF"
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { store.edit(spec.id) { $0.path = url.path } }
    }
}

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
                Text("Background Sound").font(.headline)
                Picker("Sound", selection: $ambience.kind) {
                    ForEach(NoiseSynth.Kind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                    Slider(value: $ambience.volume, in: 0...1) { Text("Volume") }.labelsHidden()
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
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
