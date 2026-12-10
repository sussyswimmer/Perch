import AppKit
import Metal
import QuartzCore
import SwiftUI

// Portal: the ways a Carrier picture can arrive. Each one is a scene over the whole screen, and the
// phone page plays the matching one as it sends. The bird (CarrierEffect.swift), Signal and Comet
// are Core Animation layers; Clay is drawn in 3D by SceneKit (PortalClay.swift) and Glass by a
// Metal shader (PortalGlass.swift).

enum PortalStyle: String, CaseIterable, Identifiable {
    case courier, signal, comet, clay, glass

    static let styleKey = "portal.style"
    static let shuffleKey = "portal.shuffle"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .courier: return "Courier"
        case .signal: return "Signal"
        case .comet: return "Comet"
        case .clay: return "Clay"
        case .glass: return "Glass"
        }
    }

    var line: String {
        switch self {
        case .courier: return "The bird flies it in through a gate of dots."
        case .signal: return "A wave crosses a grid of dots, and the picture flies in tile by tile and locks on."
        case .comet: return "It swoops in past streaking stars, trailing sparks, and lands with a flash."
        case .clay: return "A clay envelope drops out of the notch, pops its seal and hands the picture up."
        case .glass: return "A drop of glass drips from the notch with the picture in it and spreads into a pane."
        }
    }

    /// The moment of the arrival that shows it best as a still picture.
    var poster: Double {
        switch self {
        case .courier: return 0.8
        case .signal: return 0.95
        case .comet: return 1.02
        case .clay: return 1.62
        case .glass: return 1.3
        }
    }

    /// How long the arrival is on the screen, in seconds. The bird's is the short one.
    var length: Double {
        switch self {
        case .courier: return CarrierOverlay.length
        case .clay: return ClayArrival.length
        case .glass: return GlassArrival.length
        default: return 4.0
        }
    }

    /// Gets the graphics card ready for this style, away from the main thread, before it plays.
    nonisolated static func warm(_ style: PortalStyle) {
        switch style {
        case .clay: ClayArrival.warm()
        case .glass: GlassArrival.warm()
        default: break
        }
    }

    /// Clay and Glass are drawn on the graphics card; a Mac without Metal does not offer them.
    private static let drawn = MTLCreateSystemDefaultDevice() != nil

    /// The styles this Mac can play, in the order the settings show them.
    static var offered: [PortalStyle] {
        allCases.filter { drawn || ($0 != .clay && $0 != .glass) }
    }

    /// The style the settings name.
    static var chosen: PortalStyle {
        // A style that was taken out (Rocket, Balloon and the rest, before 0.15) plays as the bird.
        let named = PortalStyle(rawValue: UserDefaults.standard.string(forKey: styleKey) ?? "") ?? .courier
        return offered.contains(named) ? named : .courier
    }

    static var shuffled: Bool { UserDefaults.standard.bool(forKey: shuffleKey) }

    /// What the server is told to play: the name of a style, or "shuffle".
    static var look: String { shuffled ? "shuffle" : chosen.rawValue }

    /// The style for an arrival that came without one.
    static var next: PortalStyle { shuffled ? offered.randomElement() ?? .courier : chosen }
}

/// An arrival that something other than Core Animation draws (SceneKit, Metal). It plays by its own
/// clock, so it is told when the scene is stopped at one moment, and when the scene goes away.
protocol PortalPlayer: AnyObject {
    func hold(at moment: Double)
    func stop()
}

extension PortalLayout {
    init(_ s: PortalStage) {
        self.init(width: s.width, height: s.height, u: s.u, notch: s.notch, rest: s.rest, cardSize: s.cardSize,
                  edge: s.edge, picture: s.picture, leave: s.leave)
    }
}

/// What every arrival starts from: the card with the picture on it, the words, and where things are.
struct PortalStage {
    let root: CALayer
    let width: CGFloat
    let height: CGFloat
    /// One nine-hundredth of the shorter side of the screen. Every size is a multiple of it.
    let u: CGFloat
    let card: CALayer
    let cardSize: CGSize
    let edge: CGFloat
    let caption: CATextLayer
    let notch: CGPoint
    let notchDrop: CGFloat
    let leave: Double
    let picture: CGImage

    /// How far off the eye is that sees depth, in the units above.
    static let depth: CGFloat = 900

    /// The same stage, built in another layer.
    func on(_ layer: CALayer) -> PortalStage {
        PortalStage(
            root: layer, width: width, height: height, u: u, card: card, cardSize: cardSize, edge: edge,
            caption: caption, notch: notch, notchDrop: notchDrop, leave: leave, picture: picture
        )
    }

    /// The middle of the card while it is held up.
    var rest: CGPoint { CGPoint(x: width / 2, y: height / 2 + 14 * u) }
}

private func pt(_ point: CGPoint) -> NSValue { NSValue(point: point) }
private let portalInks: [UInt32] = [0xFFB13B, 0xF4F7FA, 0x56C2FF]

/// What sparks and light are made of.
enum PortalSprite {
    /// A point of light with a hot middle and a soft edge: what fire and sparks are made of. It is
    /// 64 pixels across, most of it faint.
    static let spark: CGImage? = PortalSprite.glow(width: 64, height: 64)
    private static func glow(width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let fade = CGGradient(
            colorsSpace: nil,
            colors: [CarrierBird.color(0xFFFFFF), CarrierBird.color(0xFFFFFF, 0.5), CarrierBird.color(0xFFFFFF, 0.12), CarrierBird.color(0xFFFFFF, 0)] as CFArray,
            locations: [0, 0.28, 0.6, 1]
        ) else { return nil }
        // Drawn round, then squeezed to the shape asked for.
        context.scaleBy(x: CGFloat(width) / 64, y: CGFloat(height) / 64)
        context.drawRadialGradient(fade, startCenter: CGPoint(x: 32, y: 32), startRadius: 0, endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        return context.makeImage()
    }
    static let disc: CGImage? = {
        guard let context = CGContext(
            data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let fade = CGGradient(
            colorsSpace: nil, colors: [CarrierBird.color(0xFFFFFF), CarrierBird.color(0xFFFFFF, 0)] as CFArray, locations: [0, 1]
        ) else { return nil }
        context.drawRadialGradient(fade, startCenter: CGPoint(x: 16, y: 16), startRadius: 0, endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        return context.makeImage()
    }()

}

// MARK: Scenes

extension CarrierScene {
    /// Builds every arrival but the bird's, which CarrierScene builds itself.
    func arrive(_ style: PortalStyle, _ stage: PortalStage) {
        // Everything is built in one layer over the screen, so that a hard landing can shake all of it at once.
        let world = CALayer()
        world.frame = CGRect(x: 0, y: 0, width: stage.width, height: stage.height)
        stage.root.addSublayer(world)
        let s = stage.on(world)
        switch style {
        case .courier: break
        case .signal: signal(s)
        case .comet: comet(s)
        case .clay: clay(s)
        case .glass: glass(s)
        }
    }

    // MARK: Parts they share

    /// A layer of its own for what moves or turns in depth, drawn as an eye some way off sees it.
    /// Among flat layers such a thing is cut in two along the plane they lie in, and the half that
    /// is behind the plane is hidden; in here it is whole. The eye looks at the given point.
    func space(_ s: PortalStage, around point: CGPoint? = nil) -> CALayer {
        let middle = point ?? CGPoint(x: s.width / 2, y: s.height / 2)
        let made = CALayer()
        made.bounds = CGRect(x: 0, y: 0, width: s.width, height: s.height)
        made.anchorPoint = CGPoint(x: middle.x / max(s.width, 1), y: middle.y / max(s.height, 1))
        made.position = middle
        var eye = CATransform3DIdentity
        eye.m34 = -1 / (PortalStage.depth * s.u)
        made.sublayerTransform = eye
        s.root.addSublayer(made)
        return made
    }



    /// Sparks thrown out from a point, as far as asked in the time given.
    func burst(_ s: PortalStage, at point: CGPoint, count: Int, from near: CGFloat, to far: CGFloat, dot: CGFloat, hex: UInt32, begins: Double, lasting: Double = 0.5, under cover: CALayer? = nil) {
        let u = max(s.u, 0.0001)
        let speed = (far - near) / CGFloat(max(lasting, 0.1)) / u
        let source = emitter(s, at: point, cells: [
            bit(PortalSprite.spark, hex: hex, rate: Float(count) * 50, life: Float(lasting) * 1.3, speed: speed, side: dot / u * 1.4, gravity: 260, u: s.u),
            bit(PortalSprite.spark, hex: 0xFFFFFF, rate: Float(count) * 20, life: Float(lasting), speed: speed * 0.7, side: dot / u, gravity: 180, u: s.u),
        ], glow: true)
        // Behind the picture, where it is given, so that none of them lies on it.
        if let cover, cover.superlayer === s.root { s.root.insertSublayer(source, below: cover) }
        puff(source, at: begins, lasting: 0.06)
    }

    /// A thin ring that runs out from a point.
    func ripple(_ s: PortalStage, at point: CGPoint, radius: CGFloat, hex: UInt32, begins: Double, to scale: CGFloat) {
        let wave = CAShapeLayer()
        wave.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        wave.position = point
        wave.path = CGPath(ellipseIn: wave.bounds.insetBy(dx: 4 * s.u, dy: 4 * s.u), transform: nil)
        wave.fillColor = nil
        wave.strokeColor = CarrierBird.color(hex)
        wave.lineWidth = 3 * s.u
        wave.opacity = 0
        s.root.addSublayer(wave)
        key(wave, "opacity", [0, 0.9, 0], times: [0, 0.15, 1], at: begins, for: 0.65)
        key(wave, "transform.scale", [0.25, scale], at: begins, for: 0.65)
    }

    /// Beams of light that fan out from a point and turn a little.
    func rays(_ s: PortalStage, at point: CGPoint, count: Int, from near: CGFloat, length: CGFloat, hex: UInt32, begins: Double, lasting: Double) {
        let fan = CAReplicatorLayer()
        fan.bounds = CGRect(x: 0, y: 0, width: (near + length) * 2, height: (near + length) * 2)
        fan.position = point
        fan.instanceCount = count
        fan.instanceTransform = CATransform3DMakeRotation(2 * CGFloat.pi / CGFloat(count), 0, 0, 1)
        fan.opacity = 0
        let beam = CAGradientLayer()
        beam.bounds = CGRect(x: 0, y: 0, width: length, height: 6 * s.u)
        beam.anchorPoint = CGPoint(x: 0, y: 0.5)
        beam.position = CGPoint(x: fan.bounds.midX + near, y: fan.bounds.midY)
        beam.startPoint = CGPoint(x: 0, y: 0.5)
        beam.endPoint = CGPoint(x: 1, y: 0.5)
        beam.colors = [CarrierBird.color(hex, 0.9), CarrierBird.color(hex, 0)]
        fan.addSublayer(beam)
        s.root.addSublayer(fan)
        key(fan, "opacity", [0, 1, 0], times: [0, 0.15, 1], at: begins, for: lasting)
        key(fan, "transform.rotation.z", [0, 0.5], at: begins, for: lasting, timing: .linear)
        key(beam, "transform.scale.x", [0.2, 1], at: begins, for: lasting * 0.5)
    }

    /// The whole screen lights up for a moment. Once in an arrival at most, and never fully white.
    func flash(_ s: PortalStage, at begins: Double, strength: Double) {
        let white = CALayer()
        white.frame = CGRect(x: 0, y: 0, width: s.width, height: s.height)
        white.backgroundColor = CarrierBird.color(0xF4F7FA)
        white.opacity = 0
        s.root.addSublayer(white)
        key(white, "opacity", [0, strength, 0], times: [0, 0.2, 1], at: begins, for: 0.32)
    }

    /// A soft light, brightest in its middle.
    func light(_ s: PortalStage, at point: CGPoint, side: CGFloat, inner: UInt32, outer: UInt32) -> CAGradientLayer {
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        glow.position = point
        glow.colors = [CarrierBird.color(inner, 0.7), CarrierBird.color(outer, 0.28), CarrierBird.color(outer, 0)]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.opacity = 0
        s.root.addSublayer(glow)
        return glow
    }

    /// A source of sparks. It makes none until its birth rate is raised.
    func emitter(_ s: PortalStage, at point: CGPoint, cells: [CAEmitterCell], glow: Bool = false) -> CAEmitterLayer {
        let made = CAEmitterLayer()
        made.frame = CGRect(x: 0, y: 0, width: s.width, height: s.height)
        made.emitterPosition = point
        made.emitterShape = .point
        made.emitterCells = cells
        made.birthRate = 0
        made.seed = 11
        // With glow, sparks that overlap add their light together.
        made.renderMode = glow ? .additive : .unordered
        s.root.addSublayer(made)
        return made
    }

    /// One kind of spark. Sizes and speeds are in the units of the stage.
    func bit(_ image: CGImage?, hex: UInt32, alpha: CGFloat = 1, rate: Float, life: Float, speed: CGFloat, side: CGFloat,
                     gravity: CGFloat = 0, spin: CGFloat = 0, toward: CGFloat = 0, spread: CGFloat = CGFloat.pi * 2, u: CGFloat) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = image
        cell.color = CarrierBird.color(hex, alpha)
        cell.birthRate = rate
        cell.lifetime = life
        cell.lifetimeRange = life * 0.35
        cell.velocity = speed * u
        cell.velocityRange = speed * u * 0.55
        cell.emissionLongitude = toward
        cell.emissionRange = spread
        cell.scale = side * u / 32
        cell.scaleRange = cell.scale * 0.45
        cell.scaleSpeed = -cell.scale / CGFloat(life) * 0.6
        cell.alphaSpeed = -Float(alpha) / life
        cell.yAcceleration = -gravity * u
        cell.spin = spin
        cell.spinRange = spin
        return cell
    }

    /// The emitter throws its sparks for a moment.
    func puff(_ source: CAEmitterLayer, at begins: Double, lasting: Double = 0.08) {
        key(source, "birthRate", [0, 1, 1, 0], times: [0, 0.02, 0.98, 1], at: begins, for: lasting, timing: .linear)
    }

    /// A puff of smoke: soft, slow, and larger as it thins.
    func smoke(hex: UInt32, alpha: CGFloat, rate: Float, life: Float, speed: CGFloat, side: CGFloat, toward: CGFloat, spread: CGFloat, u: CGFloat) -> CAEmitterCell {
        let cell = bit(PortalSprite.disc, hex: hex, alpha: alpha, rate: rate, life: life, speed: speed, side: side, toward: toward, spread: spread, u: u)
        cell.scale *= 0.5
        cell.scaleRange = cell.scale * 0.3
        cell.scaleSpeed = cell.scale / CGFloat(life) * 2.2
        return cell
    }

    /// Sparks that hang in the air and sink slowly after something hits.
    func embers(_ s: PortalStage, at point: CGPoint, hex: UInt32, begins: Double, lasting: Double = 0.4, under cover: CALayer? = nil) {
        let source = emitter(s, at: point, cells: [
            bit(PortalSprite.spark, hex: hex, rate: 70, life: 1.7, speed: 150, side: 6, gravity: 110, spin: 2, u: s.u),
            bit(PortalSprite.disc, hex: hex, alpha: 0.5, rate: 30, life: 1.4, speed: 110, side: 16, gravity: 80, u: s.u),
        ], glow: true)
        // Behind the picture, where it is given, so that none of them lies on it.
        if let cover, cover.superlayer === s.root { s.root.insertSublayer(source, below: cover) }
        puff(source, at: begins, lasting: lasting)
    }

    /// Small stars over the whole screen that drift down, from one moment to another.
    func stars(_ s: PortalStage, from begins: Double, until ends: Double, falling: CGFloat, rate: Float = 60) {
        let sky = emitter(s, at: CGPoint(x: s.width / 2, y: s.height / 2), cells: [
            // They fall by a pull, not by a throw: over an area an emitter does not throw the way a point does.
            bit(PortalSprite.spark, hex: 0xF4F7FA, alpha: 0.8, rate: rate, life: 1.3, speed: 0, side: 5, gravity: falling * 1.5, u: s.u),
            bit(PortalSprite.spark, hex: 0x56C2FF, alpha: 0.8, rate: rate * 0.4, life: 1.6, speed: 0, side: 7, gravity: falling * 0.8, u: s.u),
        ])
        sky.emitterShape = .rectangle
        sky.emitterSize = CGSize(width: s.width, height: s.height)
        key(sky, "birthRate", [0, 1, 1, 0], times: [0, 0.05, 0.95, 1], at: begins, for: ends - begins, timing: .linear)
    }

    /// The whole scene jolts, less and less. It adds to whatever else moves and leaves nothing behind.
    func shake(_ s: PortalStage, at begins: Double, strength: CGFloat, lasting: Double = 0.45) {
        let steps = max(8, Int(lasting * 28))
        for (path, share) in [("transform.translation.x", 1.0), ("transform.translation.y", 0.6)] {
            let animation = CAKeyframeAnimation(keyPath: path)
            let offset = path.hasSuffix("y") ? 1 : 0
            animation.values = (0...steps).map { step -> CGFloat in
                guard step > 0, step < steps else { return 0 }
                let fade = 1 - CGFloat(step) / CGFloat(steps)
                let side: CGFloat = (step + offset) % 2 == 0 ? 1 : -1
                return side * strength * s.u * fade * fade * CGFloat(share) * (0.7 + 0.1 * CGFloat((step * 7) % 4))
            }
            animation.beginTime = start + begins
            animation.duration = lasting
            animation.isAdditive = true
            s.root.add(animation, forKey: path + "@shake" + String(begins))
        }
    }

    /// What a lens makes of a bright light: a core, a long streak across and a short one up.
    func flare(_ s: PortalStage, at point: CGPoint, hex: UInt32, begins: Double, size: CGFloat = 1, lasting: Double = 0.55) {
        let u = s.u
        let parts: [(extent: CGSize, strength: CGFloat)] = [
            (CGSize(width: 1500 * u * size, height: 12 * u * size), 0.9),
            (CGSize(width: 12 * u * size, height: 420 * u * size), 0.7),
        ]
        for part in parts {
            let streak = CAGradientLayer()
            streak.type = .radial
            streak.bounds = CGRect(origin: .zero, size: part.extent)
            streak.position = point
            streak.colors = [CarrierBird.color(0xFFFFFF, part.strength), CarrierBird.color(hex, part.strength * 0.6), CarrierBird.color(hex, 0)]
            streak.locations = [0, 0.25, 1]
            streak.startPoint = CGPoint(x: 0.5, y: 0.5)
            streak.endPoint = CGPoint(x: 1, y: 1)
            streak.opacity = 0
            s.root.addSublayer(streak)
            key(streak, "opacity", [0, 1, 0], times: [0, 0.12, 1], at: begins, for: lasting)
            key(streak, "transform.scale", [0.15, 1, 0.6], times: [0, 0.2, 1], at: begins, for: lasting)
        }
        let core = light(s, at: point, side: 260 * u * size, inner: 0xFFFFFF, outer: hex)
        key(core, "opacity", [0, 1, 0], times: [0, 0.12, 1], at: begins, for: lasting)
        key(core, "transform.scale", [0.3, 1.2, 0.8], times: [0, 0.2, 1], at: begins, for: lasting)
    }

    /// A thick ring of light that thins as it runs out.
    func shock(_ s: PortalStage, at point: CGPoint, hex: UInt32, begins: Double, to radius: CGFloat, lasting: Double = 0.6) {
        let wave = CAShapeLayer()
        wave.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        wave.position = point
        wave.path = CGPath(ellipseIn: wave.bounds.insetBy(dx: radius * 0.1, dy: radius * 0.1), transform: nil)
        wave.fillColor = nil
        wave.strokeColor = CarrierBird.color(hex, 0.5)
        wave.lineWidth = radius * 0.16
        wave.opacity = 0
        s.root.addSublayer(wave)
        key(wave, "opacity", [0, 1, 0], times: [0, 0.1, 1], at: begins, for: lasting)
        key(wave, "transform.scale", [0.08, 1], at: begins, for: lasting)
        key(wave, "lineWidth", [radius * 0.16, radius * 0.01], at: begins, for: lasting)
    }

    /// A line of light reads the picture on the card from top to bottom.
    func scan(_ s: PortalStage, at begins: Double) {
        let inner = CGRect(origin: .zero, size: s.cardSize).insetBy(dx: s.edge, dy: s.edge)
        let pane = CALayer()
        pane.frame = inner
        pane.masksToBounds = true
        s.card.addSublayer(pane)
        let sweep = CAGradientLayer()
        sweep.bounds = CGRect(x: 0, y: 0, width: inner.width, height: 70 * s.u)
        sweep.colors = [CarrierBird.color(0xF4F7FA, 0), CarrierBird.color(0xF4F7FA, 0.6), CarrierBird.color(0xF4F7FA, 0)]
        sweep.position = CGPoint(x: inner.width / 2, y: inner.height + 40 * s.u)
        pane.addSublayer(sweep)
        key(sweep, "position.y", [inner.height + 40 * s.u, -40 * s.u], at: begins, for: 0.5, timing: .easeInEaseOut)
    }

    /// The words under the card while it is held up.
    func say(_ s: PortalStage, under y: CGFloat, from landed: Double) {
        s.caption.position = CGPoint(x: s.width / 2, y: y - 36 * s.u)
        s.root.addSublayer(s.caption)
        key(s.caption, "opacity", [0, 1], at: landed + 0.05, for: 0.25)
        key(s.caption, "transform.translation.y", [-8 * s.u, 0], at: landed + 0.05, for: 0.3)
        key(s.caption, "opacity", [1, 0], at: s.leave - 0.05, for: 0.2, fill: .forwards)
    }

    /// The card goes up into the notch from where it was held, and the notch shows it has it.
    func swallow(_ s: PortalStage, from held: CGPoint) {
        key(s.card, "position", [pt(held), pt(CGPoint(x: held.x, y: held.y - 26 * s.u)), pt(s.notch)],
            times: [0, 0.28, 1], at: s.leave, for: 0.6, timing: .easeIn, fill: .forwards)
        key(s.card, "transform.scale", [1, 1.03, 0.04], times: [0, 0.28, 1], at: s.leave, for: 0.6, timing: .easeIn, fill: .forwards)
        key(s.card, "opacity", [1, 1, 0], times: [0, 0.8, 1], at: s.leave, for: 0.6, fill: .forwards)
        ripple(s, at: s.notch, radius: 70 * s.u, hex: 0xFFB13B, begins: s.leave + 0.52, to: 1.5)
        burst(s, at: s.notch, count: 9, from: 14 * s.u, to: 90 * s.u, dot: 7 * s.u, hex: 0xF4F7FA, begins: s.leave + 0.54, lasting: 0.35)
    }

    /// For a card that turns about its middle: held up at rest with the words under it, then into the notch.
    func settle(_ s: PortalStage, landed: Double) {
        let rest = s.rest
        say(s, under: rest.y - s.cardSize.height / 2, from: landed)
        key(s.card, "transform.translation.y", [0, 6 * s.u, 0, -4 * s.u, 0], at: landed, for: s.leave - landed, timing: .easeInEaseOut)
        swallow(s, from: rest)
    }

    // MARK: Signal

    /// A wave runs over a grid of dots that covers the screen, arcs pulse out of the right edge, and
    /// the picture comes over in tiles that turn as they fly, down lanes of light. A meter fills
    /// while they land; then the card is marked at its corners and a line of light reads it.
    private func signal(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let source = CGPoint(x: s.width, y: s.height * 0.5)
        let whole = CGRect(x: 0, y: 0, width: s.width, height: s.height)

        // The grid: rows copied up and down from the middle, dots copied leftward from the edge,
        // each copy a little later than the one before, which is what makes the wave.
        let pitch = 46 * u
        let across = Int(s.width / pitch) + 2, upward = Int(s.height / 2 / pitch) + 2
        let field = CALayer()
        field.frame = whole
        s.root.addSublayer(field)
        for up in [true, false] {
            let stack = CAReplicatorLayer()
            stack.frame = whole
            stack.instanceCount = upward
            stack.instanceTransform = CATransform3DMakeTranslation(0, up ? pitch : -pitch, 0)
            stack.instanceDelay = 0.026
            let row = CAReplicatorLayer()
            row.frame = whole
            row.instanceCount = across
            row.instanceTransform = CATransform3DMakeTranslation(-pitch, 0, 0)
            row.instanceDelay = 0.015
            let side = 5 * u
            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            dot.cornerRadius = side / 2
            dot.position = CGPoint(x: s.width - pitch * 0.3, y: source.y + (up ? pitch / 2 : -pitch / 2))
            dot.backgroundColor = CarrierBird.color(0xF4F7FA)
            dot.opacity = 0
            key(dot, "opacity", [0, 0.95, 0.16], times: [0, 0.25, 1], at: 0.02, for: 0.55)
            key(dot, "transform.scale", [0.4, 2.2, 1], times: [0, 0.25, 1], at: 0.02, for: 0.55)
            key(dot, "opacity", [0.16, 0.85, 0.16], times: [0, 0.3, 1], at: 1.5, for: 0.5, fill: .forwards)
            row.addSublayer(dot)
            stack.addSublayer(row)
            field.addSublayer(stack)
        }
        key(field, "opacity", [1, 0], at: s.leave, for: 0.4, fill: .forwards)

        for index in 0..<6 {
            let radius = (170 + 105 * CGFloat(index)) * u
            let dot = (13 - 1.1 * CGFloat(index)) * u
            let arc = CAShapeLayer()
            let drawn = CGMutablePath()
            drawn.addArc(center: .zero, radius: radius, startAngle: .pi * 0.68, endAngle: .pi * 1.32, clockwise: false)
            arc.path = drawn
            arc.position = source
            arc.fillColor = nil
            arc.strokeColor = CarrierBird.color(portalInks[index % 3])
            arc.lineWidth = dot
            arc.lineCap = .round
            arc.lineDashPattern = [0.01, NSNumber(value: Double(dot * 2.6))]
            arc.opacity = 0
            s.root.addSublayer(arc)
            let wait = 0.05 + 0.08 * Double(index)
            key(arc, "opacity", [0, 1, 0.3, 1, 0.3, 1, 0], times: [0, 0.1, 0.3, 0.42, 0.62, 0.74, 1], at: wait, for: 1.6)
            key(arc, "transform.scale", [0.7, 1], at: wait, for: 0.5)
        }

        // The part of the picture the card shows: it fills its frame, so a side may be cut off.
        let inner = CGRect(origin: .zero, size: s.cardSize).insetBy(dx: s.edge, dy: s.edge)
        let wide = CGFloat(s.picture.width) / CGFloat(max(s.picture.height, 1)), frame = inner.width / inner.height
        let shown = wide > frame
            ? CGRect(x: (1 - frame / wide) / 2, y: 0, width: frame / wide, height: 1)
            : CGRect(x: 0, y: (1 - wide / frame) / 2, width: 1, height: wide / frame)
        let columns = 10, rows = 7
        let tile = CGSize(width: inner.width / CGFloat(columns), height: inner.height / CGFloat(rows))
        let corner = CGPoint(x: rest.x - s.cardSize.width / 2, y: rest.y - s.cardSize.height / 2)
        func leaves(_ row: Int) -> CGFloat { source.y + (CGFloat(row) - CGFloat(rows - 1) / 2) * tile.height * 0.4 }

        // A lane of light for each row of tiles, from the edge of the screen to the card.
        for row in 0..<rows {
            let lane = CAShapeLayer()
            let drawn = CGMutablePath()
            drawn.move(to: CGPoint(x: source.x, y: leaves(row)))
            drawn.addLine(to: CGPoint(x: corner.x + inner.maxX, y: corner.y + inner.minY + (CGFloat(row) + 0.5) * tile.height))
            lane.path = drawn
            lane.fillColor = nil
            lane.strokeColor = CarrierBird.color(0x56C2FF, 0.55)
            lane.lineWidth = max(1.5 * u, 0.5)
            lane.lineDashPattern = [NSNumber(value: Double(5 * u)), NSNumber(value: Double(9 * u))]
            lane.strokeEnd = 0
            s.root.addSublayer(lane)
            key(lane, "strokeEnd", [0, 1], at: 0.16 + 0.025 * Double(row), for: 0.28)
            key(lane, "opacity", [1, 0], at: 1.2, for: 0.3, fill: .forwards)
        }

        let mosaic = CALayer()
        mosaic.bounds = CGRect(origin: .zero, size: s.cardSize)
        mosaic.position = rest
        s.root.addSublayer(mosaic)
        var last = 0.0
        for row in 0..<rows {
            for column in 0..<columns {
                let piece = CALayer()
                // A hair wider than its place, so no line shows between two tiles.
                piece.bounds = CGRect(x: 0, y: 0, width: tile.width + 0.5, height: tile.height + 0.5)
                let home = CGPoint(x: inner.minX + (CGFloat(column) + 0.5) * tile.width, y: inner.minY + (CGFloat(row) + 0.5) * tile.height)
                piece.position = home
                piece.contents = s.picture
                piece.contentsGravity = .resize
                piece.contentsRect = CGRect(
                    x: shown.minX + shown.width * CGFloat(column) / CGFloat(columns),
                    y: shown.minY + shown.height * CGFloat(row) / CGFloat(rows),
                    width: shown.width / CGFloat(columns), height: shown.height / CGFloat(rows)
                )
                piece.opacity = 0
                mosaic.addSublayer(piece)
                let from = CGPoint(x: source.x - corner.x + 60 * u, y: leaves(row) - corner.y)
                let begins = 0.3 + 0.05 * Double(column) + 0.02 * Double((row * 5 + column * 3) % 6)
                key(piece, "position", [pt(from), pt(home)], at: begins, for: 0.55)
                key(piece, "transform.scale", [0.25, 1.2, 1], times: [0, 0.75, 1], at: begins, for: 0.55)
                key(piece, "transform.rotation.y", [-CGFloat.pi * 1.5, 0], at: begins, for: 0.55)
                key(piece, "opacity", [0, 1], at: begins, for: 0.08)
                last = max(last, begins + 0.55)
            }
        }
        let landed = last + 0.03

        // How much has landed, in segments, where the words will be.
        let segments = 16
        let segment = CGSize(width: 15 * u, height: 8 * u), gap = 4 * u
        let meter = CALayer()
        meter.bounds = CGRect(x: 0, y: 0, width: CGFloat(segments) * segment.width + CGFloat(segments - 1) * gap, height: segment.height)
        meter.position = CGPoint(x: s.width / 2, y: rest.y - s.cardSize.height / 2 - 36 * u)
        meter.opacity = 0
        s.root.addSublayer(meter)
        for index in 0..<segments {
            let place = CGRect(x: CGFloat(index) * (segment.width + gap), y: 0, width: segment.width, height: segment.height)
            let off = CALayer()
            off.frame = place
            off.cornerRadius = 2 * u
            off.backgroundColor = CarrierBird.color(0xF4F7FA, 0.18)
            meter.addSublayer(off)
            let on = CALayer()
            on.frame = place
            on.cornerRadius = 2 * u
            on.backgroundColor = CarrierBird.color(0xFFB13B)
            on.opacity = 0
            meter.addSublayer(on)
            key(on, "opacity", [0, 1], at: 0.34 + (landed - 0.44) * Double(index) / Double(segments), for: 0.03)
        }
        key(meter, "opacity", [0, 1], at: 0.2, for: 0.15)
        key(meter, "opacity", [1, 0], at: landed + 0.02, for: 0.12, fill: .forwards)

        // The tiles are whole: the card itself takes their place.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: landed - 0.12, for: 0.14)
        key(s.card, "transform.scale", [0.96, 1.03, 1], times: [0, 0.6, 1], at: landed - 0.12, for: 0.36)
        key(mosaic, "opacity", [1, 0], at: landed, for: 0.1)

        scan(s, at: landed + 0.02)

        // Marks at the four corners close in on it, blink, and let go when it leaves.
        let reach = 16 * u, arm = 28 * u
        let aim = CAShapeLayer()
        aim.bounds = CGRect(x: 0, y: 0, width: s.cardSize.width + reach * 2, height: s.cardSize.height + reach * 2)
        aim.position = rest
        let marks = CGMutablePath()
        let box = aim.bounds
        let corners: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (box.minX, box.minY, 1, 1), (box.maxX, box.minY, -1, 1), (box.minX, box.maxY, 1, -1), (box.maxX, box.maxY, -1, -1),
        ]
        for (x, y, dx, dy) in corners {
            marks.move(to: CGPoint(x: x + dx * arm, y: y))
            marks.addLine(to: CGPoint(x: x, y: y))
            marks.addLine(to: CGPoint(x: x, y: y + dy * arm))
        }
        aim.path = marks
        aim.fillColor = nil
        aim.strokeColor = CarrierBird.color(0xFFB13B)
        aim.lineWidth = 4 * u
        aim.opacity = 0
        s.root.addSublayer(aim)
        key(aim, "opacity", [0, 1, 0.35, 1, 0.35, 1], times: [0, 0.3, 0.5, 0.65, 0.8, 1], at: landed - 0.1, for: 0.6)
        key(aim, "transform.scale", [1.5, 1], at: landed - 0.1, for: 0.25)
        key(aim, "transform.scale", [1, 1.35], at: s.leave - 0.05, for: 0.25, fill: .forwards)
        key(aim, "opacity", [1, 0], at: s.leave - 0.05, for: 0.25, fill: .forwards)

        // Squares of light stream down the lanes while it comes over.
        let stream = emitter(s, at: source, cells: [
            bit(PortalSprite.spark, hex: 0x56C2FF, rate: 120, life: 0.42, speed: 1500, side: 7, toward: CGFloat.pi, spread: 0.1, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 70, life: 0.38, speed: 1700, side: 5, toward: CGFloat.pi, spread: 0.08, u: u),
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 40, life: 0.46, speed: 1300, side: 8, toward: CGFloat.pi, spread: 0.12, u: u),
        ], glow: true)
        key(stream, "birthRate", [0, 1, 1, 0], times: [0, 0.05, 0.9, 1], at: 0.25, for: landed - 0.3, timing: .linear)

        // Locked on: a glint, a jolt, and sparks off the four corners.
        flare(s, at: rest, hex: 0x56C2FF, begins: landed - 0.06, size: 0.9)
        shake(s, at: landed - 0.04, strength: 7, lasting: 0.3)
        for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
            let corner = CGPoint(x: rest.x + CGFloat(dx) * s.cardSize.width / 2, y: rest.y + CGFloat(dy) * s.cardSize.height / 2)
            burst(s, at: corner, count: 7, from: 10 * u, to: 120 * u, dot: 7 * u, hex: 0xFFB13B, begins: landed - 0.02, lasting: 0.4)
        }
        embers(s, at: rest, hex: 0x56C2FF, begins: landed, lasting: 0.25, under: s.card)

        ripple(s, at: rest, radius: 320 * u, hex: 0x56C2FF, begins: landed - 0.04, to: 1.5)
        settle(s, landed: landed + 0.1)
    }

    // MARK: Comet

    /// Stars streak past, the picture swoops in tilted with echoes of itself and a tail of sparks
    /// that fall, and where it lands there is a flash, rings, beams and flying pieces.
    private func comet(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let from = CGPoint(x: s.width + 240 * u, y: s.height * 0.16)
        let bend = CGPoint(x: s.width * 0.56, y: s.height * 0.1)
        func along(_ t: CGFloat) -> CGPoint {
            let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
            return CGPoint(x: a * from.x + b * bend.x + c * rest.x, y: a * from.y + b * bend.y + c * rest.y)
        }
        let takeoff = 0.25, flying = 0.9
        let landed = takeoff + flying
        let steps = 40
        let flight: [CGPoint] = (0...steps).map { step in
            along(1 - pow(1 - CGFloat(step) / CGFloat(steps), 2.6))
        }

        stars(s, from: 0, until: s.leave, falling: 70)

        // The sky runs the other way, fast: lines of different lengths at different speeds.
        for index in 0..<30 {
            let length = (60 + CGFloat((index * 47) % 7) * 46) * u
            let star = CALayer()
            star.bounds = CGRect(x: 0, y: 0, width: length, height: max((1.5 + CGFloat(index % 3)) * u, 0.5))
            star.cornerRadius = star.bounds.height / 2
            star.backgroundColor = CarrierBird.color(index % 4 == 0 ? 0x56C2FF : 0xF4F7FA, 0.5)
            star.position = CGPoint(x: -length, y: s.height * (0.05 + 0.9 * CGFloat((index * 61) % 29) / 29))
            star.opacity = 0
            s.root.addSublayer(star)
            let begins = 0.02 + 0.034 * Double(index), lasts = 0.42 + 0.07 * Double(index % 5)
            key(star, "position.x", [-length, s.width + length], at: begins, for: lasts, timing: .linear)
            key(star, "opacity", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: begins, for: lasts)
        }

        // Sparks placed along the way, the same every time.
        for index in 0..<30 {
            let t = CGFloat(index + 1) / 31
            let point = along(t)
            let side = (9 + CGFloat(index % 4) * 5) * u
            let spark = CALayer()
            spark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let scatter = CGFloat((index * 37) % 23) - 11
            spark.position = CGPoint(x: point.x + scatter * 1.6 * u, y: point.y + scatter * 2.2 * u)
            spark.backgroundColor = CarrierBird.color(portalInks[index % 3])
            spark.opacity = 0
            s.root.addSublayer(spark)
            let passed = takeoff + flying * Double(1 - pow(1 - t, 1 / 2.6))
            key(spark, "opacity", [0, 1, 0], times: [0, 0.1, 1], at: passed + 0.03, for: 0.7)
            key(spark, "transform.scale", [1.6, 0.2], at: passed + 0.03, for: 0.7)
        }

        // And sparks that are thrown off and fall.
        let tail = emitter(s, at: from, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 150, life: 0.9, speed: 80, side: 11, gravity: 300, spin: 4, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 90, life: 0.7, speed: 60, side: 8, gravity: 240, spin: 4, u: u),
            bit(PortalSprite.spark, hex: 0x56C2FF, rate: 70, life: 1.0, speed: 100, side: 9, gravity: 260, spin: 4, u: u),
            bit(PortalSprite.disc, hex: 0xFFB13B, alpha: 0.22, rate: 36, life: 0.4, speed: 12, side: 150, u: u),
        ], glow: true)
        // And smoke that stays where it flew.
        let haze = emitter(s, at: from, cells: [
            smoke(hex: 0xC9D0DC, alpha: 0.2, rate: 44, life: 1.1, speed: 30, side: 80, toward: 0, spread: CGFloat.pi * 2, u: u),
        ])
        for source in [tail, haze] {
            key(source, "emitterPosition", flight.map(pt), at: takeoff, for: flying, timing: .linear)
            key(source, "birthRate", [0, 1, 1, 0], times: [0, 0.03, 0.96, 1], at: takeoff, for: flying, timing: .linear)
        }

        let glow = light(s, at: from, side: 620 * u, inner: 0xFFB13B, outer: 0x56C2FF)
        key(glow, "position", flight.map(pt), at: takeoff, for: flying, timing: .linear)
        key(glow, "opacity", [0, 1, 1, 0], times: [0, 0.1, 0.75, 1], at: takeoff, for: flying + 0.3)

        // Where it lands.
        flash(s, at: landed - 0.03, strength: 0.3)
        shock(s, at: rest, hex: 0xFFB13B, begins: landed - 0.04, to: 560 * u)
        flare(s, at: rest, hex: 0xFFB13B, begins: landed - 0.04, size: 1.2)
        shake(s, at: landed - 0.02, strength: 16, lasting: 0.5)
        embers(s, at: rest, hex: 0xFFB13B, begins: landed, lasting: 0.45)
        rays(s, at: rest, count: 18, from: 170 * u, length: 520 * u, hex: 0xFFB13B, begins: landed - 0.03, lasting: 0.8)
        ripple(s, at: rest, radius: 300 * u, hex: 0xFFB13B, begins: landed - 0.06, to: 1.5)
        ripple(s, at: rest, radius: 300 * u, hex: 0xF4F7FA, begins: landed + 0.04, to: 1.9)
        ripple(s, at: rest, radius: 300 * u, hex: 0x56C2FF, begins: landed + 0.16, to: 2.4)
        burst(s, at: rest, count: 16, from: 150 * u, to: 470 * u, dot: 13 * u, hex: 0xFFB13B, begins: landed - 0.04, lasting: 0.6)
        burst(s, at: rest, count: 9, from: 120 * u, to: 330 * u, dot: 9 * u, hex: 0x56C2FF, begins: landed + 0.02)
        let pieces = emitter(s, at: rest, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 520, life: 1.1, speed: 520, side: 12, gravity: 620, spin: 7, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 380, life: 0.9, speed: 400, side: 9, gravity: 560, spin: 7, u: u),
            bit(PortalSprite.spark, hex: 0x56C2FF, rate: 300, life: 1.2, speed: 600, side: 8, gravity: 660, spin: 7, u: u),
        ])
        puff(pieces, at: landed - 0.02, lasting: 0.09)

        // Echoes of the picture, each a moment behind it.
        let size = CGSize(width: s.cardSize.width - s.edge * 2, height: s.cardSize.height - s.edge * 2)
        var movers: [(layer: CALayer, wait: Double)] = []
        for index in (1...4).reversed() {
            let echo = CALayer()
            echo.bounds = CGRect(origin: .zero, size: size)
            echo.position = from
            echo.contents = s.picture
            echo.contentsGravity = .resizeAspectFill
            echo.masksToBounds = true
            echo.opacity = 0
            space(s).addSublayer(echo)
            let wait = 0.04 * Double(index), strength = 0.42 - 0.08 * Double(index)
            key(echo, "opacity", [0, strength, strength, 0], times: [0, 0.1, 0.8, 1], at: takeoff + wait, for: flying)
            movers.append((echo, wait))
        }
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = from
        space(s).addSublayer(s.card)
        movers.append((s.card, 0))
        for mover in movers {
            key(mover.layer, "position", flight.map(pt), at: takeoff + mover.wait, for: flying, timing: .linear)
            key(mover.layer, "transform.scale", [0.2, 0.55, 1.12, 1], times: [0, 0.55, 0.9, 1], at: takeoff + mover.wait, for: flying + 0.12)
            key(mover.layer, "transform.rotation.z", [-0.55, -0.2, 0.06, 0], times: [0, 0.6, 0.9, 1], at: takeoff + mover.wait, for: flying + 0.15)
            // Turned a little toward the middle of the screen while it flies, then it rocks flat.
            key(mover.layer, "transform.rotation.y", [-0.25, 0.3, -0.14, 0.05, 0], times: [0, 0.4, 0.65, 0.85, 1], at: landed - 0.12 + mover.wait, for: 0.7)
        }
        key(s.card, "transform.translation.x", [0, 14 * u, -11 * u, 7 * u, -4 * u, 0], at: landed, for: 0.3, timing: .linear)

        settle(s, landed: landed + 0.32)
    }

    // MARK: Clay

    /// A puffy clay envelope is tossed out of the notch onto the screen, pops its seal, opens and
    /// gives up the picture as a thick tile (PortalClay.swift). SceneKit draws it over the layers.
    private func clay(_ s: PortalStage) {
        let arrival = ClayArrival(layout: PortalLayout(s))
        let view = arrival.makeView(frame: bounds)
        // Once warm() has run this is quick, and everything is made before the first frame rather
        // than in the middle of the arrival. Before that it would hold the main thread, so a still
        // picture in the settings lets SceneKit make things on its own thread instead.
        if ClayArrival.warmed { view.prepare(arrival.scene, shouldAbortBlock: nil) }
        addSubview(view)
        arrival.run(from: start, in: view)
        players.append(arrival)
        say(s, under: s.rest.y - s.cardSize.height / 2 - 10 * s.u, from: ClayArrival.held)
    }

    // MARK: Glass

    /// A drop of liquid glass drips out of the notch with the picture in it, falls, and spreads
    /// into a pane around it (PortalGlass.swift). Metal draws it over the layers.
    private func glass(_ s: PortalStage) {
        guard let arrival = GlassArrival(layout: PortalLayout(s)) else {
            comet(s)
            return
        }
        let view = arrival.makeView(frame: bounds, scale: window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        addSubview(view)
        arrival.run(from: start, on: view)
        players.append(arrival)
        say(s, under: s.rest.y - s.cardSize.height / 2, from: GlassArrival.held)
    }
}

// MARK: A small screen for the settings

/// One arrival on a small copy of the screen: stopped at one moment, or played through once.
final class PortalScreen: NSView {
    var style = PortalStyle.courier {
        didSet { if style != oldValue { rebuild(playing: false) } }
    }

    private static let picture = CarrierOverlay.samplePicture()
    private var scene: CarrierScene?
    private let notch = CALayer()
    private var built = CGSize.zero
    private var turn = 0

    /// The corner of the small screen, to fit the frame it is shown in.
    var corner: CGFloat = Film.Radius.xs {
        didSet { layer?.cornerRadius = corner }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = corner
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = CarrierBird.color(CarrierBird.standIn)
        notch.backgroundColor = NSColor.black.cgColor
        notch.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        notch.zPosition = 10
        layer?.addSublayer(notch)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { rebuild(playing: false) }
    }

    override func layout() {
        super.layout()
        // While the window is dragged to a new size the old scene stretches; it is built again once.
        if bounds.size != built, !inLiveResize { rebuild(playing: false) }
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        if bounds.size != built { rebuild(playing: false) }
    }

    /// Plays the arrival through, then goes back to the still picture.
    func play() { rebuild(playing: true) }

    private func rebuild(playing: Bool) {
        guard window != nil, bounds.width > 8, bounds.height > 8, let picture = Self.picture else { return }
        built = bounds.size
        turn += 1
        let mine = turn
        scene?.removeFromSuperview()

        let high = bounds.height * 0.055
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        notch.frame = CGRect(x: bounds.midX - bounds.width * 0.08, y: bounds.height - high, width: bounds.width * 0.16, height: high)
        notch.cornerRadius = high * 0.45
        CATransaction.commit()

        let scene = CarrierScene(frame: bounds)
        scene.autoresizingMask = [.width, .height]
        addSubview(scene)
        // With Reduce Motion on, playing shows what the whole screen would show: the picture fades in and out.
        let still = playing && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        scene.build(
            picture: picture, count: 1, notchDrop: high / 2, reduced: still, backdrop: true,
            scale: window?.backingScaleFactor ?? 2, style: style
        )
        if !playing { scene.hold(at: style.poster) }
        self.scene = scene
        guard playing else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (still ? CarrierOverlay.length : style.length) + 0.1) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.turn == mine else { return }
                self.rebuild(playing: false)
            }
        }
    }
}

struct PortalScreenView: NSViewRepresentable {
    let style: PortalStyle
    /// Goes up by one each time the arrival is to be played through.
    var plays = 0
    var corner: CGFloat = Film.Radius.xs

    final class Coordinator {
        var plays = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PortalScreen {
        let view = PortalScreen()
        view.style = style
        view.corner = corner
        context.coordinator.plays = plays
        return view
    }

    func updateNSView(_ view: PortalScreen, context: Context) {
        view.style = style
        view.corner = corner
        if context.coordinator.plays != plays {
            context.coordinator.plays = plays
            view.play()
        }
    }
}

// MARK: Settings

struct PortalPane: View {
    @ObservedObject private var carrier = Carrier.shared
    @AppStorage(PortalStyle.styleKey) private var chosen = PortalStyle.courier.rawValue
    @AppStorage(PortalStyle.shuffleKey) private var shuffle = false
    @State private var plays = 0

    private var style: PortalStyle {
        let named = PortalStyle(rawValue: chosen) ?? .courier
        return PortalStyle.offered.contains(named) ? named : .courier
    }

    private var rows: [[PortalStyle]] {
        let all = PortalStyle.offered
        return stride(from: 0, to: all.count, by: 3).map { Array(all[$0..<min($0 + 3, all.count)]) }
    }

    var body: some View {
        SettingsForm {
            SettingsSection {
                VStack(spacing: 16) {
                    stage
                    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                        ForEach(rows, id: \.self) { row in
                            GridRow {
                                ForEach(row) { one in
                                    PortalCard(style: one, selected: one == style && !shuffle) {
                                        // Picking one by hand ends "a different one each time".
                                        chosen = one.rawValue
                                        shuffle = false
                                        plays += 1
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
            }
            .onAppear {
                // Clay and Glass get the graphics card ready while the pane is looked at, so the
                // first one played here runs smoothly.
                DispatchQueue.global(qos: .utility).async {
                    PortalStyle.warm(.glass)
                    PortalStyle.warm(.clay)
                }
            }
            SettingsSection {
                ToggleRow(
                    title: "A different one each time",                    isOn: $shuffle
                )
                ToggleRow(
                    title: "Show each arrival on the whole screen",
                    isOn: $carrier.effect
                )
                SettingsRow("Try it on this screen") {
                    Button("Play on Screen") { CarrierOverlay.shared.play(file: nil, count: 1, style: style) }
                        .buttonStyle(FilmButtonStyle(kind: .secondary))
                }
            }
        }
        .onChange(of: chosen) { carrier.apply() }
        .onChange(of: shuffle) { carrier.apply() }
    }

    private var stage: some View {
        VStack(spacing: 8) {
            Button {
                plays += 1
            } label: {
                PortalScreenView(style: style, plays: plays, corner: Film.Radius.m)
                    .allowsHitTesting(false)
                    .frame(width: 352, height: 220)
                    .overlay(Film.shape(Film.Radius.m).strokeBorder(Film.hairline, lineWidth: 1))
                    .contentShape(Film.shape(Film.Radius.m))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play " + style.title + " in the preview")
            VStack(spacing: 2) {
                Text(style.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Film.ink)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// One arrival to choose: a still picture of it with its name under. The chosen one has a white
/// edge, the others a hairline.
private struct PortalCard: View {
    let style: PortalStyle
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                PortalScreenView(style: style)
                    .allowsHitTesting(false)
                    .aspectRatio(1.6, contentMode: .fit)
                    .padding(4)
                    // The edge sits 4 pt outside the small screen, so its corner is 4 more.
                    .overlay {
                        Film.shape(Film.Radius.xs + 4)
                            .strokeBorder(selected ? Film.ink : hovering ? Film.strong : Film.hairline, lineWidth: selected ? 2 : 1)
                    }
                Text(style.title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Film.ink : Film.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Film.ease, value: hovering)
        .help(style.line)
        .accessibilityLabel(style.title)
        .accessibilityValue(style.line)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
