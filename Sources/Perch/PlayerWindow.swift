import AppKit
import CoreImage
import SwiftUI

// The full-screen player and the small floating player. Both are views of the one MediaController.

final class PlayerScreenWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: MainActor.assumeIsolated { PlayerWindow.shared.close() }
        case 49: MainActor.assumeIsolated { MediaController.shared.send(.playPause) }
        case 123: MainActor.assumeIsolated { MediaController.shared.send(.previous) }
        case 124: MainActor.assumeIsolated { MediaController.shared.send(.next) }
        default: super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        MainActor.assumeIsolated { PlayerWindow.shared.close() }
    }
}

@MainActor
final class PlayerWindow {
    static let shared = PlayerWindow()
    private var window: PlayerScreenWindow?

    private init() {}

    var isOpen: Bool { window != nil }

    func open() {
        guard window == nil else { return }
        NotchController.shared.collapseAll()
        FolderOverlay.shared.close()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let window = PlayerScreenWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: PlayerView())
        window.setFrame(screen.frame, display: true)
        window.alphaValue = 0
        self.window = window
        MediaController.shared.hold("player", true)
        NotchController.shared.suspended = true
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            window.animator().alphaValue = 1
        }
    }

    func close() {
        guard let closing = window else { return }
        window = nil
        MediaController.shared.hold("player", false)
        NotchController.shared.suspended = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            closing.animator().alphaValue = 0
        }, completionHandler: {
            closing.orderOut(nil)
        })
    }

    /// The artwork, blurred, as a picture the size of a display.
    nonisolated static func backdrop(from art: CGImage, size: CGSize) -> CGImage? {
        let source = CIImage(cgImage: art)
        let scale = max(size.width / source.extent.width, size.height / source.extent.height)
        let scaled = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = scaled.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: size.width * 0.045])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.25, kCIInputBrightnessKey: -0.04])
        let crop = CGRect(
            x: scaled.extent.midX - size.width / 2, y: scaled.extent.midY - size.height / 2, width: size.width, height: size.height
        )
        return CIContext().createCGImage(blurred.cropped(to: crop), from: crop)
    }
}

struct PlayerView: View {
    /// A fixed style, for the snapshot development aid. Nil follows the setting.
    var fixedStyle: PlayerStyle?
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @State private var lyrics: Bool
    @State private var note: String?
    /// The panel at the side: "queue", "stats" or none.
    @State private var panel = ""

    init(fixedStyle: PlayerStyle? = nil, lyrics: Bool = false) {
        self.fixedStyle = fixedStyle
        _lyrics = State(initialValue: lyrics)
    }

    private var style: PlayerStyle { fixedStyle ?? PlayerStyle(rawValue: prefs.playerStyle) ?? .vinyl }
    private var tint: Color { media.tint ?? Color(hex: "#2B3550") }
    private var vivid: Color { media.vivid ?? tint }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                backdrop(size)
                if let now = media.now {
                    stage(now, size)
                        // The glow is larger than the window; it must not make the layout larger too.
                        .frame(width: size.width, height: size.height)
                        .offset(x: lyrics ? -size.width * 0.18 : 0)
                        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: lyrics)
                    if lyrics {
                        LyricsLines(now: now, size: min(size.height * 0.04, 34), around: 2)
                            .frame(width: size.width * 0.36, height: size.height * 0.5)
                            .offset(x: size.width * 0.24)
                            .transition(.opacity)
                    }
                } else {
                    VStack(spacing: 10) {
                        DotGlyph(rows: DotGlyph.record, color: .white.opacity(0.6)).frame(width: 90, height: 90)
                        Text("Nothing is playing").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                        Button("Open the Player") { media.openPlayer() }
                    }
                }
                VStack {
                    Spacer()
                    if let note {
                        Text(note).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).frame(height: 26).background(Color.black.opacity(0.6), in: Capsule())
                    }
                    bar.padding(.bottom, 34)
                }
            }
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .trailing) { PlayerSidePanel(panel: panel) }
            .clipped()
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onAppear(perform: listen)
        .onChange(of: prefs.playerStyle) { listen() }
        .onChange(of: prefs.realSound) { listen() }
        .onDisappear { SoundLevel.shared.stop() }
    }

    /// Listens to the Mac's sound only while the particles are on the screen and the setting is on.
    private func listen() {
        if fixedStyle == nil, style == .particles, prefs.realSound {
            SoundLevel.shared.start()
        } else {
            SoundLevel.shared.stop()
        }
    }

    // MARK: Styles

    @ViewBuilder
    private func backdrop(_ size: CGSize) -> some View {
        switch style {
        case .vinyl:
            LinearGradient(colors: [vivid.blended(with: tint, by: 0.5), tint.blended(with: .black, by: 0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .fullArt:
            Color.black
            if let art = media.art { DriftingPicture(image: art).frame(width: size.width, height: size.height) }
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        case .particles:
            RadialGradient(colors: [tint.blended(with: .black, by: 0.55), .black], center: .center, startRadius: 0, endRadius: max(size.width, size.height) * 0.6)
            ParticleField(playing: media.now?.playing == true, first: vivid, second: tint.blended(with: .white, by: 0.5))
        case .glow:
            Color.black
        }
    }

    @ViewBuilder
    private func stage(_ now: MediaController.Now, _ size: CGSize) -> some View {
        let side = min(size.height * 0.54, size.width * 0.36)
        switch style {
        case .vinyl:
            ZStack {
                RecordView(playing: now.playing, tint: vivid).frame(width: side * 0.96, height: side * 0.96).offset(x: side * 0.52)
                ArtView(side: side, radius: 6).shadow(color: .black.opacity(0.4), radius: 24, x: 8, y: 10)
            }
            .offset(x: -side * 0.22, y: -size.height * 0.03)
        case .fullArt:
            Color.clear
        case .particles:
            ArtView(side: side * 0.56, radius: side * 0.06).shadow(color: vivid.opacity(0.7), radius: 30)
                .offset(y: -size.height * 0.03)
        case .glow:
            ZStack {
                if let glow = media.glow {
                    PulsingGlow(image: glow, playing: now.playing).frame(width: side * 2.2, height: side * 2.2)
                } else {
                    Circle().fill(vivid).frame(width: side * 1.4, height: side * 1.4).blur(radius: side * 0.3)
                }
                RecordView(playing: now.playing).frame(width: side * 0.92, height: side * 0.92).offset(x: side * 0.36)
                ArtView(side: side, radius: side * 0.05)
            }
            .offset(x: -side * 0.12, y: -size.height * 0.03)
        }
    }

    // MARK: Control bar

    private var bar: some View {
        HStack(spacing: 14) {
            if let now = media.now {
                control("backward.fill", "Previous Track") { media.send(.previous) }
                control(now.playing ? "pause.fill" : "play.fill", now.playing ? "Pause" : "Play", size: 17) { media.send(.playPause) }
                control("forward.fill", "Next Track") { media.send(.next) }
                ArtView(side: 34, radius: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(now.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    Text(now.artist).font(.system(size: 11, weight: .medium)).opacity(0.7).lineLimit(1)
                }
                .frame(width: 190, alignment: .leading)
                TrackProgress(now: now, fontSize: 10, stacked: false).frame(width: 250)
                control("quote.bubble", lyrics ? "Hide Lyrics" : "Show Lyrics", on: lyrics) { withAnimation(.easeOut(duration: 0.2)) { lyrics.toggle() } }
            }
            Menu {
                Picker("Style", selection: $prefs.playerStyle) {
                    ForEach(PlayerStyle.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "circle.hexagongrid.fill").font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Style")
            .accessibilityLabel("Style")
            control("hifispeaker.fill", "Sound output") { AudioOutputs.showMenu() }
            control(SleepTimer.shared.active ? "moon.fill" : "moon", "Sleep timer", on: SleepTimer.shared.active) { SleepTimer.shared.showMenu() }
            if SpotifyQueue.shared.connected, media.now?.player == "com.spotify.client" {
                control("list.bullet", "Up Next", on: panel == "queue") { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { panel = panel == "queue" ? "" : "queue" } }
            }
            control("chart.bar.fill", "This week's listening", on: panel == "stats") { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { panel = panel == "stats" ? "" : "stats" } }
            control("photo", "Use the Artwork as the Wallpaper", action: setWallpaper)
            control("xmark", "Close (Esc)") { PlayerWindow.shared.close() }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background {
            if Glass.usable {
                Glass(radius: 27)
            } else {
                Capsule().fill(.ultraThinMaterial)
            }
        }
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func control(_ symbol: String, _ label: String, size: CGFloat = 13, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(on ? 0.22 : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(label)
        .accessibilityLabel(label)
    }

    /// Sets the blurred artwork as the desktop picture of this display. Settings can put the earlier one back.
    private func setWallpaper() {
        guard let art = media.art?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let screen = NSApp.keyWindow?.screen ?? NSScreen.main
        else {
            say("This track has no artwork")
            return
        }
        let scale = screen.backingScaleFactor
        let size = CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)
        say("Drawing the wallpaper…")
        Task.detached(priority: .userInitiated) {
            let image = PlayerWindow.backdrop(from: art, size: size)
            await MainActor.run {
                guard let image else {
                    say("Perch could not draw the wallpaper")
                    return
                }
                WallpaperStudio.shared.applyPicture(image, on: screen)
                say("Wallpaper set. Settings, Wallpaper puts the earlier one back.")
            }
        }
    }

    private func say(_ text: String) {
        note = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
            if note == text { note = nil }
        }
    }
}

/// Dots that drift outward and swell on a steady beat. Perch does not listen to the sound, so
/// the beat is a fixed tempo, running only while something plays.
private struct ParticleField: View {
    let playing: Bool
    let first: Color
    let second: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static func noise(_ value: Double) -> Double {
        let x = sin(value) * 43758.5453
        return x - floor(x)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !playing || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            Canvas { canvas, size in
                // The real loudness while Perch is listening, else a steady beat.
                let beat = SoundLevel.shared.level.map { min(1, $0 * 1.5) } ?? pow(abs(sin(time * Double.pi * 2)), 8)
                let reach = min(size.width, size.height) * 0.62
                let center = CGPoint(x: size.width / 2, y: size.height * 0.47)
                for index in 0..<170 {
                    let seed = Double(index) * 12.9898
                    let angle = Self.noise(seed) * Double.pi * 2 + time * 0.04
                    let speed = 0.035 + Self.noise(seed * 1.7) * 0.09
                    let life = (time * speed + Self.noise(seed * 2.3)).truncatingRemainder(dividingBy: 1)
                    let radius = (0.16 + life * 0.84) * reach * (1 + beat * 0.05)
                    let x = center.x + CGFloat(cos(angle)) * CGFloat(radius) * 1.45
                    let y = center.y + CGFloat(sin(angle)) * CGFloat(radius)
                    let diameter = CGFloat(1.5 + Self.noise(seed * 3.1) * 4) * CGFloat(1 + beat * 0.6)
                    let alpha = sin(life * Double.pi) * (0.35 + Self.noise(seed * 4.7) * 0.6)
                    let color = index % 3 == 0 ? first : index % 3 == 1 ? second : Color.white
                    canvas.fill(
                        Path(ellipseIn: CGRect(x: x - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter)),
                        with: .color(color.opacity(alpha))
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Floating player

/// A small player that stays on top of other windows. Drag any part of it but its buttons and
/// its progress bar to move it; the place is kept for the next time.
@MainActor
final class FloatingPlayer {
    static let shared = FloatingPlayer()
    private var panel: NSPanel?

    private init() {}

    /// The player's window, for the drag that moves it on macOS 14.
    fileprivate var window: NSPanel? { panel }

    var isOpen: Bool { panel?.isVisible == true }

    /// Shows the player with its middle at a point on the screen: where a dragged song was let go.
    func show(at point: CGPoint) {
        show()
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: min(max(point.x - size.width / 2, area.minX + 8), area.maxX - size.width - 8),
            y: min(max(point.y - size.height / 2, area.minY + 8), area.maxY - size.height - 8)
        ))
    }

    func show() {
        if panel == nil {
            let size = CGSize(width: 240, height: 368)
            let panel = NotchPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.isMovableByWindowBackground = true
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = true
            let host = NSHostingView(rootView: FloatingPlayerView().frame(width: size.width, height: size.height))
            host.sizingOptions = []
            panel.contentView = host
            if let screen = NSScreen.main {
                panel.setFrameOrigin(NSPoint(x: screen.visibleFrame.maxX - size.width - 24, y: screen.visibleFrame.maxY - size.height - 24))
            }
            panel.setFrameAutosaveName("PerchFloatingPlayer")
            // A place saved by an older build has the older height. Keep its top left corner.
            if panel.frame.size != size {
                panel.setFrame(NSRect(x: panel.frame.minX, y: panel.frame.maxY - size.height, width: size.width, height: size.height), display: false)
            }
            NotchController.keepOnScreen(panel)
            self.panel = panel
        }
        MediaController.shared.hold("float", true)
        panel?.orderFrontRegardless()
    }

    func close() {
        panel?.orderOut(nil)
        MediaController.shared.hold("float", false)
    }
}

private struct FloatingPlayerView: View {
    @ObservedObject private var media = MediaController.shared
    @ObservedObject private var prefs = NotchPrefs.shared
    @State private var hovering = false

    private var style: MusicCardStyle { MusicCardStyle(rawValue: prefs.floatStyle) ?? .vinyl }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Group {
            if let now = media.now {
                MusicCard(style: style, now: now, radius: 24)
            } else {
                VStack(spacing: 8) {
                    DotGlyph(rows: DotGlyph.record, color: .white.opacity(0.6)).frame(width: 60, height: 60)
                    Text("Not playing").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    Button("Open the Player") { media.openPlayer() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: "#121214"))
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { FloatingPlayer.shared.close() } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 20, height: 20).background(Color.black.opacity(0.6), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
                .help("Put the player away")
                .accessibilityLabel("Close the floating player")
            }
        }
        .onHover { hovering = $0 }
        .modifier(MovesFloatingPlayer())
        .contextMenu {
            Picker("Style", selection: $prefs.floatStyle) {
                ForEach(MusicCardStyle.allCases) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.inline)
            Button("Full-Screen Player") { PlayerWindow.shared.open() }
            Button("Put the Player Away") { FloatingPlayer.shared.close() }
        }
    }
}

/// Moves the floating player while it is dragged. A button or the progress bar under the pointer
/// keeps its own drag, since a gesture of a view inside comes before this one. On macOS 15 and
/// later the system moves the window, as it does a title bar; on macOS 14 the window follows the
/// pointer.
private struct MovesFloatingPlayer: ViewModifier {
    /// Where the pointer and the window were when the drag began, in screen points.
    @State private var start: (pointer: NSPoint, origin: NSPoint)?

    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content
                .gesture(WindowDragGesture())
                // The player belongs to an app that is seldom in front, so the first click on it
                // is the one that would bring it there. That click may start a drag too.
                .allowsWindowActivationEvents(true)
        } else {
            content.gesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        guard let panel = FloatingPlayer.shared.window else { return }
                        let pointer = NSEvent.mouseLocation
                        // The first reading comes after the pointer has moved a little: count from
                        // where it went down. The view's y runs down, the screen's runs up.
                        let from = start ?? (
                            NSPoint(x: pointer.x - value.translation.width, y: pointer.y + value.translation.height),
                            panel.frame.origin
                        )
                        start = from
                        panel.setFrameOrigin(NSPoint(x: from.origin.x + pointer.x - from.pointer.x, y: from.origin.y + pointer.y - from.pointer.y))
                    }
                    .onEnded { _ in
                        start = nil
                        if let panel = FloatingPlayer.shared.window { NotchController.keepOnScreen(panel) }
                    }
            )
        }
    }
}
