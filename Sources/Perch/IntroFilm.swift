import AppKit
import AVFoundation
import QuartzCore

// Perch's film (Resources/Intro, drawn by Scripts/make-intro.sh from the bird in PerchMark.swift):
// light runs along the lines of the bird and comes to rest as the white mark. It plays once on a
// Mac, when an update brings it, before that update's What's New page; the launcher plays it again
// ("Play Perch Film").

/// Plays the film on a black plate in the middle of the screen, over everything, then fades out.
/// Escape or a click skips to the end. With Reduce Motion on, the last frame stands for a moment
/// instead. Switch: WhatsNew.film ("film" in FeatureCatalog).
@MainActor
final class IntroFilm {
    static let shared = IntroFilm()

    /// The size the film was drawn for, in points. The file has twice as many pixels.
    private static let size = CGSize(width: 840, height: 800)
    private static let corner: CGFloat = 26
    private static let seenKey = "intro.seen"

    private var panel: NSPanel?
    private var player: AVPlayer?
    private var filmEnd: NSObjectProtocol?
    private var skipKey: Any?
    private var then: (() -> Void)?
    /// Counts the plays, so a late end from an earlier one does nothing.
    private var run = 0

    private init() {}

    static func file(_ name: String, _ type: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: type, subdirectory: "Intro")
    }

    var available: Bool { Self.file("intro", "mp4") != nil }
    var playing: Bool { panel != nil }

    /// Plays the film if this Mac has not seen it yet, then calls then. Returns false, and plays
    /// nothing, when it has been seen or is not in the app.
    func playOnce(then: @escaping () -> Void) -> Bool {
        let defaults = UserDefaults.standard
        guard available, !defaults.bool(forKey: Self.seenKey) else { return false }
        defaults.set(true, forKey: Self.seenKey)
        play(then: then)
        return true
    }

    func play(then: (() -> Void)? = nil) {
        guard !playing, let url = Self.file("intro", "mp4"), let screen = NSScreen.main else {
            then?()
            return
        }
        self.then = then
        run += 1
        let number = run
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let frame = screen.frame
        let panel = FilmPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.alphaValue = 0
        let view = FilmView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        view.clicked = { [weak self] in self?.end(number, quick: true) }
        panel.contentView = view
        guard let root = view.layer else {
            self.then = nil
            then?()
            return
        }

        // The plate is the size the film was drawn for, made smaller on a small screen.
        let visible = screen.visibleFrame
        let fit = min(1, (visible.height - 96) / Self.size.height, (visible.width - 96) / Self.size.width)
        let box = CGRect(x: 0, y: 0, width: Self.size.width * fit, height: Self.size.height * fit)
        let center = CGPoint(x: visible.midX - frame.minX, y: visible.midY - frame.minY)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let veil = CALayer()
        veil.frame = root.bounds
        veil.backgroundColor = CGColor(gray: 0, alpha: 0.35)
        root.addSublayer(veil)

        let holder = CALayer()
        holder.bounds = box
        holder.position = center
        holder.shadowColor = CGColor(gray: 0, alpha: 1)
        holder.shadowOpacity = 0.5
        holder.shadowRadius = 30
        holder.shadowOffset = CGSize(width: 0, height: -14)
        holder.shadowPath = CGPath(roundedRect: box, cornerWidth: Self.corner, cornerHeight: Self.corner, transform: nil)
        root.addSublayer(holder)

        let plate = CALayer()
        plate.frame = box
        plate.backgroundColor = CGColor(gray: 0, alpha: 1)
        plate.cornerRadius = Self.corner
        plate.cornerCurve = .continuous
        plate.masksToBounds = true
        plate.borderWidth = 1
        plate.borderColor = CGColor(gray: 1, alpha: 0.1)
        holder.addSublayer(plate)

        let film: CALayer
        if reduce {
            let still = CALayer()
            still.contents = Self.file("intro-end", "png").flatMap { NSImage(contentsOf: $0) }
            still.contentsGravity = .resizeAspect
            film = still
        } else {
            let player = AVPlayer(url: url)
            player.isMuted = true
            player.allowsExternalPlayback = false
            player.preventsDisplaySleepDuringVideoPlayback = false
            player.actionAtItemEnd = .pause
            let layer = AVPlayerLayer(player: player)
            layer.videoGravity = .resizeAspect
            self.player = player
            film = layer
        }
        film.frame = box
        film.contentsScale = screen.backingScaleFactor
        plate.addSublayer(film)
        CATransaction.commit()

        // The plate settles in as the screen dims.
        if !reduce {
            let grow = CASpringAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.96
            grow.toValue = 1
            grow.stiffness = 260
            grow.damping = 28
            grow.duration = grow.settlingDuration
            holder.add(grow, forKey: "grow")
        }

        self.panel = panel
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panel.animator().alphaValue = 1
        }

        skipKey = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { self?.end(number, quick: true) }
            return nil
        }
        if let player {
            filmEnd = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.end(number) }
            }
            player.play()
            // A film that cannot play ends at once, and none keeps the screen waiting.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                if self?.player?.currentItem?.status == .failed { self?.end(number, quick: true) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in
                self?.end(number, quick: true)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
                self?.end(number)
            }
        }
    }

    /// Holds the mark a moment, unless skipped, then fades everything out and calls then.
    private func end(_ number: Int, quick: Bool = false) {
        guard number == run, let panel else { return }
        run += 1
        if let filmEnd { NotificationCenter.default.removeObserver(filmEnd) }
        filmEnd = nil
        if let skipKey { NSEvent.removeMonitor(skipKey) }
        skipKey = nil
        panel.ignoresMouseEvents = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (quick ? 0 : 0.35)) {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = quick ? 0.25 : 0.5
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated { self?.close(panel) }
            })
        }
    }

    private func close(_ closing: NSPanel) {
        closing.orderOut(nil)
        guard closing === panel else { return }
        player?.pause()
        player = nil
        panel = nil
        let then = self.then
        self.then = nil
        then?()
    }
}

/// Takes keys, so Escape reaches the film, without making Perch the active app.
private final class FilmPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class FilmView: NSView {
    var clicked: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clicked?() }
}
