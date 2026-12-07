import AppKit
import QuartzCore
import SwiftUI

// Perch's mark (PerchMark.swift) in the app, and the short animation that plays when Perch opens:
// the icon grows in the middle of the screen, the bird settles on its branch, then the icon opens
// out into the Settings window and the bird comes to rest on the icon at the top of General.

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

/// The animation when Perch opens. The icon's plate springs in where the Settings window will be,
/// the branch draws across it and the bird drops onto it. Then the plate opens out to the size and
/// corners of the window and darkens to its glass, the window fades in underneath, and the bird
/// flies to the icon at the top of General and sets down on it. At login there is no window to
/// open into: the card fades where it stands, with the name under it. All in Core Animation,
/// click-through. With Reduce Motion on, the window only fades in, and the card only fades.
/// Switch: Prefs.openingAnimation ("opening" in FeatureCatalog).
@MainActor
final class OpeningAnimation {
    static let shared = OpeningAnimation()
    /// Seconds from the first frame until the card alone (at login) is gone.
    nonisolated static let length = 2.2
    /// Seconds from the first frame until the plate starts to open out.
    nonisolated static let expandAt = 0.95
    /// Seconds the plate takes to become the window.
    nonisolated static let expandFor = 0.62
    /// The corner of a window of this kind on screen.
    static let windowCorner: CGFloat = 12
    /// The dark of the window's glass, top to bottom, that the plate turns into.
    private static let dusk: [UInt32] = [0x2C2D31, 0x242528, 0x1E1F22]

    private(set) var window: NSPanel?

    private init() {}

    /// The card alone, as at login.
    func play() { start(into: nil) }

    /// The plate opens out into `target`, which is put on screen at once, clear, and fades
    /// in as the plate becomes it.
    func play(into target: NSWindow) { start(into: target) }

    private struct Scene {
        let side: CGFloat
        let veil: CALayer
        let plateShadow: CALayer
        let plate: CAGradientLayer
        let mark: CALayer
    }

    private func start(into target: NSWindow?) {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if let target, reduce || window != nil {
            Self.reveal(target, duration: reduce ? 0.25 : 0)
            return
        }
        guard window == nil, let screen = target?.screen ?? NSScreen.main else { return }
        if let target {
            target.alphaValue = 0
            target.makeKeyAndOrderFront(nil)
        }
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
        guard let root = view.layer else { return }
        // The plate grows where the window's middle will be.
        let center = target.map { CGPoint(x: $0.frame.midX - screen.frame.minX, y: $0.frame.midY - screen.frame.minY) }
            ?? CGPoint(x: screen.frame.width / 2, y: screen.frame.height / 2 + 28)
        let scene = build(in: root, size: screen.frame.size, center: center, scale: screen.backingScaleFactor, reduce: reduce, named: target == nil)
        panel.orderFrontRegardless()
        window = panel
        if let target {
            // By then the window has laid itself out, so the icon's place in it is known.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05 + Self.expandAt) { [weak self] in
                self?.expand(scene, into: target, screen: screen)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.length) { [weak self] in self?.finish() }
        }
    }

    private func finish() {
        window?.orderOut(nil)
        window = nil
    }

    /// Fades a window in from clear, putting it on screen first if it is not.
    static func reveal(_ target: NSWindow, duration: Double) {
        if !target.isVisible { target.alphaValue = duration > 0 ? 0 : 1 }
        target.makeKeyAndOrderFront(nil)
        guard duration > 0 else {
            target.alphaValue = 1
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            target.animator().alphaValue = 1
        }
    }

    // MARK: The icon

    private func build(in root: CALayer, size: CGSize, center: CGPoint, scale: CGFloat, reduce: Bool, named: Bool) -> Scene {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let start = CACurrentMediaTime() + 0.05
        let side: CGFloat = 128
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        let corner = side * 0.2257

        // A veil over the screen, so the card reads on any wallpaper.
        let veil = CALayer()
        veil.frame = CGRect(origin: .zero, size: size)
        veil.backgroundColor = PerchMark.color(0x05070C, 0.3)
        root.addSublayer(veil)

        // Everything of the card, so that at login it leaves as one.
        let stage = CALayer()
        stage.frame = CGRect(origin: .zero, size: size)
        root.addSublayer(stage)

        let plateShadow = CALayer()
        plateShadow.bounds = box
        plateShadow.position = center
        plateShadow.cornerRadius = corner
        plateShadow.cornerCurve = .continuous
        plateShadow.backgroundColor = PerchMark.color(0x101522)
        plateShadow.shadowColor = PerchMark.color(0x000000)
        plateShadow.shadowOpacity = 0.5
        plateShadow.shadowRadius = 24
        plateShadow.shadowOffset = CGSize(width: 0, height: -12)
        stage.addSublayer(plateShadow)

        // The plate, with the shape and colors of the app icon. One layer, so that its size,
        // corners and colors can all move to the window's.
        let plate = CAGradientLayer()
        plate.bounds = box
        plate.position = center
        plate.colors = PerchMark.sky.map { PerchMark.color($0) }
        plate.locations = PerchMark.skyStops.map { NSNumber(value: Double($0)) }
        plate.startPoint = CGPoint(x: 0.5, y: 1)
        plate.endPoint = CGPoint(x: 0.5, y: 0)
        plate.cornerRadius = corner
        plate.cornerCurve = .continuous
        plate.masksToBounds = true
        plate.borderWidth = 1
        plate.borderColor = PerchMark.color(0xFFFFFF, 0.16)
        stage.addSublayer(plate)

        // The mark, laid out on a square the size of the plate, where the icon has it.
        let mark = CALayer()
        mark.bounds = box
        mark.position = center
        let area = CGRect(x: side / 2 - side * 0.334, y: side * 0.183, width: side * 0.668, height: side * 0.668)
        let branch = painted(PerchMark.fitted(PerchMark.branch, into: area), colors: PerchMark.wood, scale: scale)
        mark.addSublayer(branch)
        // The bird and its legs fly in together.
        let flier = CALayer()
        flier.frame = box
        flier.addSublayer(painted(PerchMark.fitted(PerchMark.legs, into: area), colors: PerchMark.wood, scale: scale))
        flier.addSublayer(painted(PerchMark.fitted(PerchMark.bird, into: area), colors: PerchMark.feather, scale: scale))
        flier.shadowColor = PerchMark.color(0x000000)
        flier.shadowOpacity = 0.35
        flier.shadowRadius = 4
        flier.shadowOffset = CGSize(width: 0, height: -2)
        mark.addSublayer(flier)
        stage.addSublayer(mark)

        var name: CATextLayer?
        if named {
            let label = CATextLayer()
            label.string = "Perch"
            label.font = NSFont.systemFont(ofSize: 30, weight: .semibold)
            label.fontSize = 30
            label.alignmentMode = .center
            label.foregroundColor = PerchMark.color(0xFFFFFF)
            label.contentsScale = scale
            label.bounds = CGRect(x: 0, y: 0, width: 240, height: 40)
            label.position = CGPoint(x: center.x, y: center.y - side / 2 - 40)
            label.shadowColor = PerchMark.color(0x000000)
            label.shadowOpacity = 0.4
            label.shadowRadius = 8
            label.shadowOffset = .zero
            stage.addSublayer(label)
            name = label
        }
        let scene = Scene(side: side, veil: veil, plateShadow: plateShadow, plate: plate, mark: mark)

        // MARK: Timing (seconds from the start)

        fade(veil, from: 0, to: 1, at: start, duration: 0.35)
        if named {
            fade(veil, from: 1, to: 0, at: start + 1.65, duration: 0.5, hold: true)
            fade(stage, from: 1, to: 0, at: start + 1.6, duration: 0.45, hold: true)
        }

        if reduce {
            for layer in [plateShadow, plate, mark] { fade(layer, from: 0, to: 1, at: start, duration: 0.3) }
            if let name { fade(name, from: 0, to: 1, at: start + 0.2, duration: 0.3) }
            return scene
        }

        // The plate grows in on a spring.
        for layer in [plateShadow, plate, mark] {
            fade(layer, from: 0, to: 1, at: start, duration: 0.22)
            let grow = CASpringAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.7
            grow.toValue = 1
            grow.mass = 1
            grow.stiffness = 240
            grow.damping = 19
            grow.duration = grow.settlingDuration
            grow.beginTime = start
            grow.fillMode = .backwards
            layer.add(grow, forKey: "grow")
        }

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

        if let name {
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
        return scene
    }

    // MARK: Into the window

    private func expand(_ scene: Scene, into target: NSWindow, screen: NSScreen) {
        guard window != nil else {
            Self.reveal(target, duration: 0)
            return
        }
        let origin = screen.frame.origin
        let frame = target.frame.offsetBy(dx: -origin.x, dy: -origin.y)
        let landing = SettingsLanding.shared.iconOnScreen(in: target)?.offsetBy(dx: -origin.x, dy: -origin.y)
        let now = CACurrentMediaTime()
        let curve = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // The plate becomes the window: its size, its corners, the dark of its glass.
        let plate = scene.plate
        let windowBox = CGRect(origin: .zero, size: frame.size)
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        move(plate, "bounds", from: NSValue(rect: plate.bounds), to: NSValue(rect: windowBox), at: now, curve: curve) { plate.bounds = windowBox }
        move(plate, "position", from: NSValue(point: plate.position), to: NSValue(point: middle), at: now, curve: curve) { plate.position = middle }
        move(plate, "cornerRadius", from: plate.cornerRadius, to: Self.windowCorner, at: now, curve: curve) { plate.cornerRadius = Self.windowCorner }
        let glass = Self.dusk.map { PerchMark.color($0, 0.97) }
        move(plate, "colors", from: plate.colors ?? [], to: glass, at: now, curve: curve) { plate.colors = glass }
        let edge = PerchMark.color(0xFFFFFF, 0.1)
        move(plate, "borderColor", from: plate.borderColor ?? edge, to: edge, at: now, curve: curve) { plate.borderColor = edge }
        // Its shadow would have to be drawn again at every size: the window brings its own.
        fade(scene.plateShadow, from: 1, to: 0, at: now, duration: 0.18, hold: true)

        // The bird flies to the icon at the top of General and sets down on it, at its size.
        let mark = scene.mark
        let place = landing.map { CGPoint(x: $0.midX, y: $0.midY) } ?? middle
        let size = landing.map { $0.width * 824 / 1024 / scene.side } ?? 0.6
        move(mark, "position", from: NSValue(point: mark.position), to: NSValue(point: place), at: now, curve: curve) { mark.position = place }
        let shrink = CATransform3DMakeScale(size, size, 1)
        move(mark, "transform", from: NSValue(caTransform3D: mark.transform), to: NSValue(caTransform3D: shrink), at: now, curve: curve) { mark.transform = shrink }

        // The screen clears, the window comes up under the plate, the plate goes, then the bird.
        fade(scene.veil, from: 1, to: 0, at: now + 0.1, duration: 0.4, hold: true)
        fade(plate, from: 1, to: 0, at: now + 0.44, duration: 0.2, hold: true)
        fade(mark, from: 1, to: 0, at: now + (landing == nil ? 0.3 : 0.62), duration: 0.16, hold: true)
        CATransaction.commit()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) { Self.reveal(target, duration: 0.2) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.86) { [weak self] in
            target.alphaValue = 1
            self?.finish()
        }
    }

    /// One property from its value now to `to`, on the opening's curve; `commit` sets the
    /// layer's own value to where the animation ends.
    private func move(_ layer: CALayer, _ key: String, from: Any, to: Any, at time: CFTimeInterval, curve: CAMediaTimingFunction, commit: () -> Void) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = Self.expandFor
        animation.beginTime = time
        animation.timingFunction = curve
        animation.fillMode = .backwards
        commit()
        layer.add(animation, forKey: "expand-" + key)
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
            // The leaving fades end the scene: keep their last frame until the window goes.
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        } else {
            animation.fillMode = .backwards
            layer.opacity = to
        }
        layer.add(animation, forKey: "fade-\(to > from ? "in" : "out")")
    }
}

/// Development aid: `--opening-test <dir>` plays the opening animation and saves pictures of it along
/// the way (opening-0.10.png and so on), then quits. With `--settings` it opens into the Settings
/// window, as when someone opens Perch, and the pictures are of the whole screen.
@MainActor
enum OpeningCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--opening-test") else { return false }
        let directory = args.indices.contains(index + 1) ? args[index + 1] : nil
        if args.contains("--settings") {
            AppDelegate.shared?.showSettings(opening: true)
            if let directory {
                for time in [0.15, 0.5, 0.85, 1.05, 1.2, 1.35, 1.5, 1.65, 1.9, 2.3] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + time) {
                        AppDelegate.captureOwnWindows(to: directory + String(format: "/opening-%.2f.png", time))
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { exit(0) }
            return true
        }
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
