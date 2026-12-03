import AppKit
import QuartzCore
import SwiftUI

// Motion that never stops while it is on the screen (bars that move with the music, a turning
// record) is drawn with Core Animation layers. The window server then moves them by itself, and
// Perch uses no processor time for them. A SwiftUI view that redraws many times a second costs
// a few percent of a core each.

/// A layer-backed view that lets clicks through and tells when it reaches a window.
class MotionView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Animations are dropped when a view leaves its window, so they are added again here.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { restart() }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arrange()
        CATransaction.commit()
    }

    func arrange() {}
    func restart() {}

    /// Stops a layer where it is, or lets it go on from there.
    static func setRunning(_ running: Bool, _ layer: CALayer) {
        if running, layer.speed == 0 {
            let paused = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - paused
        } else if !running, layer.speed != 0 {
            let now = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = now
        }
    }
}

// MARK: Bars

/// Bars that move while music plays. A stand-in for the sound: Perch does not listen to it.
struct WaveBars: NSViewRepresentable {
    let playing: Bool
    var color: Color = .white
    var bars = 5

    func makeNSView(context: Context) -> WaveBarsView { WaveBarsView(frame: .zero) }

    func updateNSView(_ view: WaveBarsView, context: Context) {
        view.update(count: bars, color: NSColor(color), moving: playing && !context.environment.accessibilityReduceMotion)
    }
}

final class WaveBarsView: MotionView {
    private var bars: [CALayer] = []
    private var moving = false
    private var color = NSColor.white

    func update(count: Int, color: NSColor, moving: Bool) {
        self.color = color
        if bars.count != count {
            bars.forEach { $0.removeFromSuperlayer() }
            bars = (0..<count).map { _ in CALayer() }
            bars.forEach { layer?.addSublayer($0) }
            needsLayout = true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bars.forEach { $0.backgroundColor = color.cgColor }
        CATransaction.commit()
        if moving != self.moving || bars.first?.animation(forKey: "wave") == nil && moving {
            self.moving = moving
            restart()
        }
    }

    override func arrange() {
        guard !bars.isEmpty else { return }
        let gap: CGFloat = 2
        let width = max((bounds.width - gap * CGFloat(bars.count - 1)) / CGFloat(bars.count), 1)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
            bar.position = CGPoint(x: CGFloat(index) * (width + gap) + width / 2, y: bounds.midY)
            bar.cornerRadius = width / 2
        }
    }

    override func restart() {
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "wave")
            guard moving else {
                bar.transform = CATransform3DMakeScale(1, 0.28, 1)
                continue
            }
            bar.transform = CATransform3DIdentity
            let wave = CAKeyframeAnimation(keyPath: "transform.scale.y")
            // Each bar has its own pattern and pace, so together they never look like a loop.
            let patterns: [[Double]] = [[0.3, 1, 0.5, 0.8, 0.3], [0.7, 0.35, 1, 0.45, 0.7], [0.45, 0.9, 0.3, 1, 0.45]]
            wave.values = patterns[index % patterns.count]
            wave.duration = 0.82 + 0.19 * Double(index % 4)
            wave.repeatCount = .infinity
            wave.calculationMode = .cubic
            wave.timeOffset = Double(index) * 0.23
            bar.add(wave, forKey: "wave")
        }
    }
}

// MARK: Record label

/// A round picture that turns: the label of a record.
struct SpinningDisc: NSViewRepresentable {
    let image: NSImage?
    let turning: Bool

    func makeNSView(context: Context) -> SpinningDiscView { SpinningDiscView(frame: .zero) }

    func updateNSView(_ view: SpinningDiscView, context: Context) {
        view.update(image: image, turning: turning && !context.environment.accessibilityReduceMotion)
    }
}

final class SpinningDiscView: MotionView {
    private let disc = CALayer()
    private var turning = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        disc.masksToBounds = true
        disc.contentsGravity = .resizeAspectFill
        disc.backgroundColor = NSColor(white: 1, alpha: 0.16).cgColor
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(image: NSImage?, turning: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.contents = image
        CATransaction.commit()
        self.turning = turning
        if disc.animation(forKey: "turn") == nil { restart() }
        Self.setRunning(turning, disc)
    }

    override func arrange() {
        let side = min(bounds.width, bounds.height)
        disc.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        disc.cornerRadius = side / 2
    }

    override func restart() {
        disc.removeAnimation(forKey: "turn")
        disc.speed = 1
        disc.timeOffset = 0
        disc.beginTime = 0
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = -2 * Double.pi
        turn.duration = 1.8
        turn.repeatCount = .infinity
        disc.add(turn, forKey: "turn")
        Self.setRunning(turning, disc)
    }
}

// MARK: Full-screen backdrops

/// A picture that fills its frame and drifts slowly, in place of moving artwork.
struct DriftingPicture: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> DriftingPictureView { DriftingPictureView(frame: .zero) }

    func updateNSView(_ view: DriftingPictureView, context: Context) {
        view.update(image: image, moving: !context.environment.accessibilityReduceMotion)
    }
}

final class DriftingPictureView: MotionView {
    private let picture = CALayer()
    private var moving = true
    private var drawnSize = CGSize.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer?.masksToBounds = true
        picture.contentsGravity = .resizeAspectFill
        picture.masksToBounds = true
        layer?.addSublayer(picture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(image: NSImage, moving: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = image
        CATransaction.commit()
        if moving != self.moving || picture.animation(forKey: "drift") == nil {
            self.moving = moving
            restart()
        }
    }

    override func arrange() {
        picture.frame = bounds
        // The drift is measured in the size of the view, so it starts again only when that changes.
        guard bounds.size != drawnSize else { return }
        drawnSize = bounds.size
        restart()
    }

    override func restart() {
        picture.removeAnimation(forKey: "drift")
        guard moving, bounds.width > 0 else { return }
        let drift = CABasicAnimation(keyPath: "transform")
        let near = CATransform3DTranslate(CATransform3DMakeScale(1.03, 1.03, 1), -bounds.width * 0.012, 0, 0)
        let far = CATransform3DTranslate(CATransform3DMakeScale(1.15, 1.15, 1), bounds.width * 0.02, bounds.height * 0.01, 0)
        drift.fromValue = NSValue(caTransform3D: near)
        drift.toValue = NSValue(caTransform3D: far)
        drift.duration = 26
        drift.autoreverses = true
        drift.repeatCount = .infinity
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        picture.add(drift, forKey: "drift")
    }
}

/// A soft light that swells on a steady beat while music plays. The picture fades out to its edge.
struct PulsingGlow: NSViewRepresentable {
    let image: NSImage
    let playing: Bool

    func makeNSView(context: Context) -> PulsingGlowView { PulsingGlowView(frame: .zero) }

    func updateNSView(_ view: PulsingGlowView, context: Context) {
        view.update(image: image, beating: playing && !context.environment.accessibilityReduceMotion)
    }
}

final class PulsingGlowView: MotionView {
    private let glow = CALayer()
    private let fade = CAGradientLayer()
    private var beating = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        glow.contentsGravity = .resizeAspectFill
        fade.type = .radial
        fade.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        fade.locations = [0, 0.42, 1]
        fade.startPoint = CGPoint(x: 0.5, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 1)
        glow.mask = fade
        layer?.addSublayer(glow)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(image: NSImage, beating: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.contents = image
        CATransaction.commit()
        if beating != self.beating || beating && glow.animation(forKey: "beat") == nil {
            self.beating = beating
            restart()
        }
    }

    override func arrange() {
        glow.frame = bounds
        fade.frame = glow.bounds
    }

    override func restart() {
        glow.removeAnimation(forKey: "beat")
        guard beating else { return }
        let beat = CABasicAnimation(keyPath: "transform.scale")
        beat.fromValue = 1
        beat.toValue = 1.08
        beat.duration = 0.5
        beat.autoreverses = true
        beat.repeatCount = .infinity
        beat.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glow.add(beat, forKey: "beat")
    }
}
