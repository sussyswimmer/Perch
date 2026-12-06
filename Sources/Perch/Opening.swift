import AppKit
import QuartzCore
import SwiftUI

// Perch's mark (PerchMark.swift) in the app, and the short title card that plays when Perch opens.

/// The mark as a SwiftUI shape, for the menu bar panel and Settings.
struct PerchMarkShape: Shape {
    /// The fold of the wing. Leave it out below about 24 points, where it only blurs.
    var wing = true

    func path(in rect: CGRect) -> Path {
        Path(PerchMark.fitted(wing ? PerchMark.whole : PerchMark.plainWhole, into: rect, flipped: true))
    }
}

extension PerchMark {
    /// The mark for the menu bar: a template image, so macOS colors it like the icons beside it.
    @MainActor static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(fitted(plainWhole, into: rect))
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Perch"
        return image
    }
}

/// A short title card when Perch opens: the icon's plate grows in the middle of the screen, the
/// branch draws across it, the bird drops onto the branch, the name comes up underneath, and the
/// card fades away. About two seconds, click-through, all in Core Animation. With Reduce Motion
/// on, nothing moves: the card only fades in and out. Switch: Prefs.openingAnimation ("opening"
/// in FeatureCatalog).
@MainActor
final class OpeningAnimation {
    static let shared = OpeningAnimation()
    /// Seconds from the first frame until the window is gone.
    nonisolated static let length = 2.2

    private(set) var window: NSPanel?

    private init() {}

    func play() {
        guard window == nil, let screen = NSScreen.main else { return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let panel = NSPanel(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        panel.contentView = view
        if let root = view.layer {
            build(in: root, size: screen.frame.size, scale: screen.backingScaleFactor, reduce: reduce)
        }
        panel.orderFrontRegardless()
        window = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.length) { [weak self] in
            self?.window?.orderOut(nil)
            self?.window = nil
        }
    }

    // MARK: The scene

    private func build(in root: CALayer, size: CGSize, scale: CGFloat, reduce: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let start = CACurrentMediaTime() + 0.05
        let side: CGFloat = 128
        let center = CGPoint(x: size.width / 2, y: size.height / 2 + 28)

        // A light veil over the screen, so the card reads on any wallpaper.
        let veil = CALayer()
        veil.frame = CGRect(origin: .zero, size: size)
        veil.backgroundColor = PerchMark.color(0x05070C, 0.3)
        root.addSublayer(veil)

        // Card and name, so they leave as one.
        let stage = CALayer()
        stage.frame = CGRect(origin: .zero, size: size)
        root.addSublayer(stage)

        let card = CALayer()
        card.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        card.position = center
        stage.addSublayer(card)

        // The plate, with the shape and colors of the app icon.
        let corner = side * 0.2257
        let platePath = CGPath(roundedRect: card.bounds, cornerWidth: corner, cornerHeight: corner, transform: nil)
        let shadow = CALayer()
        shadow.frame = card.bounds
        shadow.shadowPath = platePath
        shadow.shadowColor = PerchMark.color(0x000000)
        shadow.shadowOpacity = 0.5
        shadow.shadowRadius = 24
        shadow.shadowOffset = CGSize(width: 0, height: -12)
        card.addSublayer(shadow)

        let plate = CAGradientLayer()
        plate.frame = card.bounds
        plate.colors = PerchMark.sky.map { PerchMark.color($0) }
        plate.locations = PerchMark.skyStops.map { NSNumber(value: Double($0)) }
        plate.startPoint = CGPoint(x: 0.5, y: 1)
        plate.endPoint = CGPoint(x: 0.5, y: 0)
        let plateMask = CAShapeLayer()
        plateMask.path = platePath
        plate.mask = plateMask
        card.addSublayer(plate)

        let edge = CAShapeLayer()
        edge.path = CGPath(roundedRect: card.bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: corner - 0.5, cornerHeight: corner - 0.5, transform: nil)
        edge.fillColor = nil
        edge.strokeColor = PerchMark.color(0xFFFFFF, 0.16)
        edge.lineWidth = 1
        card.addSublayer(edge)

        // The mark, where the icon has it.
        let area = CGRect(x: side / 2 - side * 0.334, y: side * 0.183, width: side * 0.668, height: side * 0.668)
        let branch = painted(PerchMark.fitted(PerchMark.branch, into: area), colors: PerchMark.wood, scale: scale)
        card.addSublayer(branch)
        // The bird and its legs fly in together.
        let flier = CALayer()
        flier.frame = card.bounds
        flier.addSublayer(painted(PerchMark.fitted(PerchMark.legs, into: area), colors: PerchMark.wood, scale: scale))
        flier.addSublayer(painted(PerchMark.fitted(PerchMark.bird, into: area), colors: PerchMark.feather, scale: scale))
        flier.shadowColor = PerchMark.color(0x000000)
        flier.shadowOpacity = 0.35
        flier.shadowRadius = 4
        flier.shadowOffset = CGSize(width: 0, height: -2)
        card.addSublayer(flier)

        let name = CATextLayer()
        name.string = "Perch"
        name.font = NSFont.systemFont(ofSize: 30, weight: .semibold)
        name.fontSize = 30
        name.alignmentMode = .center
        name.foregroundColor = PerchMark.color(0xFFFFFF)
        name.contentsScale = scale
        name.bounds = CGRect(x: 0, y: 0, width: 240, height: 40)
        name.position = CGPoint(x: center.x, y: center.y - side / 2 - 40)
        name.shadowColor = PerchMark.color(0x000000)
        name.shadowOpacity = 0.4
        name.shadowRadius = 8
        name.shadowOffset = .zero
        stage.addSublayer(name)

        // MARK: Timing (seconds from the start)

        fade(veil, from: 0, to: 1, at: start, duration: 0.35)
        fade(veil, from: 1, to: 0, at: start + 1.65, duration: 0.5, hold: true)
        fade(stage, from: 1, to: 0, at: start + 1.6, duration: 0.45, hold: true)

        if reduce {
            fade(card, from: 0, to: 1, at: start, duration: 0.3)
            fade(name, from: 0, to: 1, at: start + 0.2, duration: 0.3)
            return
        }

        // The plate grows in on a spring.
        fade(card, from: 0, to: 1, at: start, duration: 0.22)
        let grow = CASpringAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.7
        grow.toValue = 1
        grow.mass = 1
        grow.stiffness = 240
        grow.damping = 19
        grow.duration = grow.settlingDuration
        grow.beginTime = start
        grow.fillMode = .backwards
        card.add(grow, forKey: "grow")

        // The branch draws out from its middle.
        let draw = CABasicAnimation(keyPath: "transform.scale.x")
        draw.fromValue = 0.0
        draw.toValue = 1.0
        draw.duration = 0.42
        draw.beginTime = start + 0.2
        draw.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        draw.fillMode = .backwards
        branch.add(draw, forKey: "draw")

        // The bird drops onto it and settles.
        fade(flier, from: 0, to: 1, at: start + 0.42, duration: 0.14)
        let drop = CASpringAnimation(keyPath: "transform.translation.y")
        drop.fromValue = side * 0.5
        drop.toValue = 0
        drop.mass = 1
        drop.stiffness = 300
        drop.damping = 16
        drop.duration = drop.settlingDuration
        drop.beginTime = start + 0.42
        drop.fillMode = .backwards
        flier.add(drop, forKey: "drop")

        // The name comes up under the card.
        fade(name, from: 0, to: 1, at: start + 0.72, duration: 0.4)
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = -10
        rise.toValue = 0
        rise.duration = 0.5
        rise.beginTime = start + 0.72
        rise.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.3, 1)
        rise.fillMode = .backwards
        name.add(rise, forKey: "rise")

        // The card lifts a little as it leaves.
        let leave = CABasicAnimation(keyPath: "transform.scale")
        leave.fromValue = 1
        leave.toValue = 1.05
        leave.duration = 0.45
        leave.beginTime = start + 1.6
        leave.timingFunction = CAMediaTimingFunction(name: .easeIn)
        leave.fillMode = .forwards
        leave.isRemovedOnCompletion = false
        stage.anchorPoint = CGPoint(x: center.x / size.width, y: center.y / size.height)
        stage.position = center
        stage.add(leave, forKey: "leave")
    }

    /// A shape filled with a top-to-bottom gradient: a gradient layer the size of the shape,
    /// masked by it.
    private func painted(_ path: CGPath, colors: [UInt32], scale: CGFloat) -> CALayer {
        let box = path.boundingBoxOfPath.insetBy(dx: -1, dy: -1)
        let layer = CAGradientLayer()
        layer.frame = box
        layer.colors = colors.map { PerchMark.color($0) }
        layer.startPoint = CGPoint(x: 0.5, y: 1)
        layer.endPoint = CGPoint(x: 0.5, y: 0)
        layer.contentsScale = scale
        var shift = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        let mask = CAShapeLayer()
        mask.path = path.copy(using: &shift)
        mask.contentsScale = scale
        layer.mask = mask
        return layer
    }

    /// Opacity from one value to another. The layer keeps `to`; before the start it shows `from`.
    private func fade(_ layer: CALayer, from: Float, to: Float, at time: CFTimeInterval, duration: CFTimeInterval, hold: Bool = false) {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.beginTime = time
        animation.timingFunction = CAMediaTimingFunction(name: to > from ? .easeOut : .easeIn)
        if hold {
            // The leaving fades end the card: keep their last frame until the window goes.
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        } else {
            animation.fillMode = .backwards
            layer.opacity = to
        }
        layer.add(animation, forKey: "fade-\(to > from ? "in" : "out")")
    }
}

/// Development aid: `--opening-test <dir>` plays the opening animation and saves pictures of the
/// window at points along it (opening-0.10.png and so on), then quits.
@MainActor
enum OpeningCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--opening-test") else { return false }
        let directory = args.indices.contains(index + 1) ? args[index + 1] : nil
        OpeningAnimation.shared.play()
        if let directory, let window = OpeningAnimation.shared.window {
            for time in [0.1, 0.3, 0.5, 0.75, 1.2, 1.85] {
                DispatchQueue.main.asyncAfter(deadline: .now() + time) {
                    AppDelegate.captureWindow(window, to: directory + String(format: "/opening-%.2f.png", time))
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + OpeningAnimation.length + 0.4) { exit(0) }
        return true
    }
}
