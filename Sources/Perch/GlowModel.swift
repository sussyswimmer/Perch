// From Rimlight 1.0.4 (github.com/sussyswimmer/bordervisualizer, MIT): mac/Sources/RimlightKit/SettingsModel.swift.
// In Perch its types carry a Glow prefix. The docs its comments name are in that repository.
// Left out: what belonged to Rimlight as an app of its own (its shortcut, its updates, its login item, its first run).
// Perch does those itself (Glow.swift). Colours from "#RRGGBB" come from Support.swift.
import AppKit
import CRimlight
import Metal
import SwiftUI

/// One preset as the Settings window and the menu show it (doc 06 §1): its name and its two colours.
struct GlowPreset: Identifiable {
    let index: Int32
    let name: String
    let primary: Color
    let secondary: Color
    var id: Int32 { index }
}

/// The settings as the Settings window and the menu edit them (doc 06 §3): every change applies to the glow at once
/// and is saved 500 ms after the last one, through Core's store. Main thread.
@MainActor
final class GlowModel: ObservableObject {
    static let saveDelay: TimeInterval = 0.5

    @Published var settings: GlowSettings {
        didSet { if settings != oldValue && !reloading { changed() } }
    }
    /// What's playing (M4), for the Color page.
    @Published private(set) var nowPlaying: GlowNowPlaying.Track?
    /// The player shown refused the cover (Automation not allowed).
    @Published private(set) var automationDenied = false
    /// The album colours the glow has (sRGB), or nil.
    @Published private(set) var albumColors: (Color, Color)?

    let loop: GlowLoop
    let device: MTLDevice
    let presets: [GlowPreset]
    /// The Motion page's level meter, observed by the meter alone so its 30 Hz updates redraw nothing else.
    let meter: GlowMeter
    private let tap: GlowAudioTap?
    private let onChange: () -> Void
    private var reloading = false
    private var saveWork: DispatchWorkItem?
    private var audioUsers = 0
    private var previewGlow: GlowMetal?

    init(loop: GlowLoop, device: MTLDevice, tap: GlowAudioTap?, onChange: @escaping () -> Void) {
        self.loop = loop
        self.device = device
        self.tap = tap
        self.onChange = onChange
        settings = loop.settings ?? GlowSettings.fallback
        presets = Self.loadPresets(from: loop.settings)
        meter = GlowMeter(loop: loop, tap: tap)
        meter.audio = self
    }

    /// A binding to one field. `$model.settings.animation` would find SwiftUI's `Binding.animation(_:)` instead.
    func binding<Value>(_ key: WritableKeyPath<GlowSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: key] }, set: { self.settings[keyPath: key] = $0 })
    }

    /// The preview's GPU side, made once and kept, so switching pages doesn't compile the shader again.
    var previewMetal: GlowMetal? {
        if previewGlow == nil { previewGlow = try? GlowMetal(device: device) }
        return previewGlow
    }

    /// Whether the glow uses album colours, for the media service (covers are read only then).
    var usesAlbumColors: Bool {
        settings.colorMode == "AlbumArt" && !settings.overrideAlbumColor
    }

    /// A new track or cover from the media service.
    func mediaChanged(_ track: GlowNowPlaying.Track?, automationDenied denied: Bool) {
        nowPlaying = track
        automationDenied = denied
        var primary = RlRgb(), secondary = RlRgb()
        albumColors = rl_album_palette(loop.handle, &primary, &secondary) == 1
            ? (Color(linear: primary), Color(linear: secondary)) : nil
    }

    /// The window's visibility, from its occlusion state: the meter runs only while it is on screen.
    func setWindowVisible(_ visible: Bool) {
        meter.windowVisible = visible
    }

    /// Applies a preset's look (doc 06 §1: its appearance fields only).
    func apply(preset: GlowPreset) {
        guard let json = settings.encoded() else { return }
        let applied = json.withCString { source in
            GlowCore.readString { rl_preset_apply(preset.index, source, $0, $1) }
        }
        if let next = applied.flatMap(GlowSettings.decode) { settings = next }
    }

    /// Writes any pending change now (on quit).
    func saveNow() {
        guard saveWork != nil else { return }
        saveWork?.cancel()
        save()
    }

    /// The meter and the preview want the audio: the capture stays open while either shows it. Calls pair up.
    func acquireAudio() {
        audioUsers += 1
        guard audioUsers == 1 else { return }
        loop.setAudioWanted(true)
        onChange() // wakes a stopped render loop
    }

    func releaseAudio() {
        guard audioUsers > 0 else { return }
        audioUsers -= 1
        guard audioUsers == 0 else { return }
        loop.setAudioWanted(false)
        onChange()
    }

    private func changed() {
        loop.apply(settings, save: false)
        onChange()
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.save() }
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.saveDelay, execute: work)
    }

    // Core's store validates what it writes; the window then shows exactly what the file holds.
    private func save() {
        saveWork = nil
        loop.apply(settings, save: true)
        if let saved = loop.settings, saved != settings {
            reloading = true
            settings = saved
            reloading = false
            onChange() // the corrected values reach the overlays too
        }
    }

    private static func loadPresets(from base: GlowSettings?) -> [GlowPreset] {
        guard let json = (base ?? GlowSettings.fallback).encoded() else { return [] }
        return (0..<max(rl_presets_count(), 0)).compactMap { index in
            let name = GlowCore.readString { rl_preset_name(index, $0, $1) }
            let applied = json.withCString { source in GlowCore.readString { rl_preset_apply(index, source, $0, $1) } }
            guard let name, let look = applied.flatMap(GlowSettings.decode) else { return nil }
            return GlowPreset(index: index, name: name, primary: Color(hex: look.primaryHex),
                                secondary: Color(hex: look.secondaryHex))
        }
    }
}

extension Color {
    /// A colour from Core's linear RGB (CORE-API §2), encoded to sRGB for display.
    init(linear c: RlRgb) {
        func encode(_ v: Float) -> Double {
            let x = Double(min(max(v, 0), 1))
            return x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
        }
        self.init(.sRGB, red: encode(c.r), green: encode(c.g), blue: encode(c.b))
    }
}

/// The Motion page's level meter (doc 06 §3.3): the analyzer's latest loudness and beat, read 30 times a second only
/// while the page is shown and the window is on screen. SwiftUI doesn't report a window closing as the page
/// disappearing, so the window's occlusion state is the other half of the rule.
@MainActor
final class GlowMeter: ObservableObject {
    @Published private(set) var level: Double = 0
    @Published private(set) var beat: Double = 0
    @Published private(set) var cantHear = false

    weak var audio: GlowModel?
    var pageShown = false { didSet { follow() } }
    var windowVisible = false { didSet { follow() } }
    private let loop: GlowLoop
    private let tap: GlowAudioTap?
    private var timer: Timer?

    init(loop: GlowLoop, tap: GlowAudioTap?) {
        self.loop = loop
        self.tap = tap
    }

    private func follow() {
        let run = pageShown && windowVisible
        if run && timer == nil {
            audio?.acquireAudio()
            let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.read() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            read()
        } else if !run, let timer {
            timer.invalidate()
            self.timer = nil
            audio?.releaseAudio()
        }
    }

    // Publishes only what changed, so an idle meter redraws nothing.
    private func read() {
        let reading = loop.audio
        let newLevel = reading.sequence >= 0 ? (Double(reading.level) * 100).rounded() / 100 : 0
        let newBeat = reading.sequence >= 0 ? (Double(reading.beat) * 20).rounded() / 20 : 0
        let newCantHear = tap?.cantHear == true
        if newLevel != level { level = newLevel }
        if newBeat != beat { beat = newBeat }
        if newCantHear != cantHear { cantHear = newCantHear }
    }
}
