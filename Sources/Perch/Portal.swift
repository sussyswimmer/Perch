import AppKit
import QuartzCore
import SwiftUI

// Portal: the ways a Carrier picture can arrive. Each one is a scene of Core Animation layers over
// the whole screen, like the first (the bird, in CarrierEffect.swift), and the phone page plays
// the matching one as it sends. The things in them are pictures kept in Resources/Portal (PortalArt,
// in PortalMore.swift); the light, fire, smoke and motion are made here.

enum PortalStyle: String, CaseIterable, Identifiable {
    case courier, signal, comet, teletype, tunnel, balloon, rocket
    case warp, ufo, blackhole, satellite, lightning, volcano, tornado, hologram, dragon, hat, glitch

    static let styleKey = "portal.style"
    static let shuffleKey = "portal.shuffle"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .courier: return "Courier"
        case .signal: return "Signal"
        case .comet: return "Comet"
        case .teletype: return "Teletype"
        case .tunnel: return "Tunnel"
        case .balloon: return "Balloon"
        case .rocket: return "Rocket"
        case .warp: return "Warp Jump"
        case .ufo: return "UFO"
        case .blackhole: return "Black Hole"
        case .satellite: return "Satellite"
        case .lightning: return "Lightning"
        case .volcano: return "Volcano"
        case .tornado: return "Tornado"
        case .hologram: return "Hologram"
        case .dragon: return "Dragon"
        case .hat: return "Magic Hat"
        case .glitch: return "Glitch"
        }
    }

    var line: String {
        switch self {
        case .courier: return "The bird flies it in through a gate of dots."
        case .signal: return "A wave crosses a grid of dots, and the picture flies in tile by tile and locks on."
        case .comet: return "It swoops in past streaking stars, trailing sparks, and lands with a flash."
        case .teletype: return "The notch prints it on punched paper, tears it off and lets it swing down."
        case .tunnel: return "It tumbles up through a tunnel of rings that rush past you."
        case .balloon: return "Three balloons lift it past the clouds, then pop one by one."
        case .rocket: return "A rocket brings it up on fire and smoke, lowers it in a beam of light and blasts off."
        case .warp: return "The stars stretch into lines, a ship drops out of them, lowers it from its hold and jumps away."
        case .ufo: return "A saucer wobbles in, pulls it down in a beam and zips off, leaving a ring."
        case .blackhole: return "A black hole opens, and it spirals out thin as a thread and snaps into shape."
        case .satellite: return "A satellite folds out its panels, charges, and draws it with a ray, line by line."
        case .lightning: return "Storm clouds roll in, lightning strikes three times, and it is where the last bolt hit."
        case .volcano: return "A volcano throws it up on a fountain of fire, and it cools while ash falls."
        case .tornado: return "A funnel of dots carries it across, spinning, and drops it in the middle."
        case .hologram: return "A projector builds it out of light, line by line. It flickers, then turns solid."
        case .dragon: return "A dragon flies in and forges it in a stream of fire."
        case .hat: return "A wand taps a hat twice, and it shoots out with doves and a puff of smoke."
        case .glitch: return "The screen tears into bars and static, and it snaps out of the noise."
        }
    }

    /// The moment of the arrival that shows it best as a still picture.
    var poster: Double {
        switch self {
        case .courier: return 0.8
        case .signal: return 0.95
        case .comet: return 1.02
        case .teletype: return 1.2
        case .tunnel: return 1.3
        case .balloon: return 1.25
        case .rocket: return 1.7
        case .warp: return 1.7
        case .ufo: return 1.6
        case .blackhole: return 1.45
        case .satellite: return 1.8
        case .lightning: return 1.72
        case .volcano: return 1.3
        case .tornado: return 1.3
        case .hologram: return 1.3
        case .dragon: return 1.5
        case .hat: return 1.62
        case .glitch: return 1.1
        }
    }

    /// How long the arrival is on the screen, in seconds. The bird's is the short one.
    var length: Double {
        switch self {
        case .courier: return CarrierOverlay.length
        case .rocket, .warp, .satellite: return 4.4
        case .dragon: return 4.3
        case .ufo, .lightning, .volcano, .tornado, .hat: return 4.2
        default: return 4.0
        }
    }

    /// The style the settings name.
    static var chosen: PortalStyle {
        PortalStyle(rawValue: UserDefaults.standard.string(forKey: styleKey) ?? "") ?? .courier
    }

    static var shuffled: Bool { UserDefaults.standard.bool(forKey: shuffleKey) }

    /// What the server is told to play: the name of a style, or "shuffle".
    static var look: String { shuffled ? "shuffle" : chosen.rawValue }

    /// The style for an arrival that came without one.
    static var next: PortalStyle { shuffled ? allCases.randomElement() ?? .courier : chosen }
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

/// What sparks, light and paper are made of. The things in the arrivals are pictures: see PortalArt.
enum PortalSprite {
    /// What sparks are made of: a white square and a soft white disc, 32 pixels across. A spark's colour tints them.
    static let square: CGImage? = PortalSprite.image(["w"], inks: ["w": 0xFFFFFF], cell: 32)
    /// A point of light with a hot middle and a soft edge: what fire and sparks are made of. It is
    /// 64 pixels across, so a spark of it is drawn twice as wide as a square one, most of it faint.
    static let spark: CGImage? = PortalSprite.glow(width: 64, height: 64)
    /// The same drawn out long and thin, for rain.
    static let streak: CGImage? = PortalSprite.glow(width: 8, height: 64)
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

    static func image(_ rows: [String], inks: [Character: UInt32], cell: Int = 4) -> CGImage? {
        let width = (rows.first?.count ?? 0) * cell, height = rows.count * cell
        guard width > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for (r, line) in rows.enumerated() {
            for (c, character) in line.enumerated() {
                guard let hex = inks[character] else { continue }
                context.setFillColor(CarrierBird.color(hex))
                context.fill(CGRect(x: c * cell, y: (rows.count - 1 - r) * cell, width: cell, height: cell))
            }
        }
        return context.makeImage()
    }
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
        case .teletype: teletype(s)
        case .tunnel: tunnel(s)
        case .balloon: balloon(s)
        case .rocket: rocket(s)
        case .warp: warp(s)
        case .ufo: saucer(s)
        case .blackhole: hole(s)
        case .satellite: satellite(s)
        case .lightning: lightning(s)
        case .volcano: volcano(s)
        case .tornado: tornado(s)
        case .hologram: hologram(s)
        case .dragon: dragon(s)
        case .hat: hat(s)
        case .glitch: glitch(s)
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

    /// Like key, but played several times over.
    func loop(_ layer: CALayer, _ path: String, _ values: [Any], times: [Double]? = nil, at delay: Double, for duration: Double, count: Float) {
        let animation = CAKeyframeAnimation(keyPath: path)
        animation.values = values
        animation.keyTimes = times?.map { NSNumber(value: $0) }
        animation.beginTime = start + delay
        animation.duration = duration
        animation.repeatCount = count
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: path + "@loop" + String(delay))
    }

    /// Dots placed evenly round a circle. The one dot they are all copies of comes back too.
    func circle(of count: Int, radius: CGFloat, dot: CGFloat, hex: UInt32, round: Bool = true) -> (ring: CAReplicatorLayer, bead: CALayer) {
        let ring = CAReplicatorLayer()
        ring.bounds = CGRect(x: 0, y: 0, width: (radius + dot) * 2, height: (radius + dot) * 2)
        ring.instanceCount = count
        ring.instanceTransform = CATransform3DMakeRotation(2 * CGFloat.pi / CGFloat(count), 0, 0, 1)
        let bead = CALayer()
        bead.bounds = CGRect(x: 0, y: 0, width: dot, height: dot)
        bead.cornerRadius = round ? dot / 2 : 0
        bead.position = CGPoint(x: ring.bounds.midX + radius, y: ring.bounds.midY)
        bead.backgroundColor = CarrierBird.color(hex)
        ring.addSublayer(bead)
        return (ring, bead)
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

    // MARK: Teletype

    /// A bar under the notch prints the picture downward a line at a time, on paper with punched
    /// edges: a head runs to and fro and throws sparks. The edges tear off and fall, the sheet
    /// swings down to the middle, and at the end the bar takes it back up.
    private func teletype(_ s: PortalStage) {
        let u = s.u, tall = s.cardSize.height, broad = s.cardSize.width
        // The lower edge of the notch. Nothing of the card shows above it.
        let slot = s.height - s.notchDrop * 2
        let feed = CALayer()
        feed.frame = CGRect(x: 0, y: 0, width: s.width, height: slot)
        feed.masksToBounds = true
        feed.opacity = 0
        var eye = CATransform3DIdentity
        eye.m34 = -1 / (PortalStage.depth * u)
        feed.sublayerTransform = eye
        s.root.addSublayer(feed)
        key(feed, "opacity", [0, 1], at: 0.2, for: 0.06)

        // The card hangs by the middle of its top, as it is made.
        s.card.position = CGPoint(x: s.width / 2, y: slot + tall)
        feed.addSublayer(s.card)
        let lines = 20
        var values: [Any] = [slot + tall]
        var times: [Double] = [0]
        for line in 1...lines {
            // Each line moves fast, then waits.
            let y = slot + tall * (1 - CGFloat(line) / CGFloat(lines))
            values.append(y)
            times.append((Double(line) - 0.45) / Double(lines))
            values.append(y)
            times.append(Double(line) / Double(lines))
        }
        let printing = 0.25, printed = 1.55
        key(s.card, "position.y", values, times: times, at: printing, for: printed - printing, timing: .linear)

        // The punched edges of the paper. They tear off when the printing is done.
        let torn = printed + 0.05
        let strip = 22 * u, hole = 8 * u, step = 24 * u
        for left in [true, false] {
            let edge = CALayer()
            edge.frame = CGRect(x: left ? -strip + 1 : broad - 1, y: 0, width: strip, height: tall)
            edge.backgroundColor = CarrierBird.color(0xDDE2EA)
            edge.cornerRadius = 4 * u
            let holes = CAReplicatorLayer()
            holes.frame = edge.bounds
            holes.instanceCount = max(Int(tall / step), 1)
            holes.instanceTransform = CATransform3DMakeTranslation(0, step, 0)
            let punched = CALayer()
            punched.bounds = CGRect(x: 0, y: 0, width: hole, height: hole)
            punched.cornerRadius = hole / 2
            punched.position = CGPoint(x: strip / 2, y: step / 2)
            punched.backgroundColor = CarrierBird.color(0x3A4660)
            holes.addSublayer(punched)
            edge.addSublayer(holes)
            s.card.addSublayer(edge)
            let turn: CGFloat = left ? 1 : -1
            key(edge, "transform.translation.x", [0, -70 * u * turn], at: torn, for: 0.6, timing: .easeIn)
            key(edge, "transform.translation.y", [0, 20 * u, -260 * u], times: [0, 0.2, 1], at: torn, for: 0.6, timing: .easeIn)
            key(edge, "transform.rotation.z", [0, 0.9 * turn], at: torn, for: 0.6, timing: .easeIn)
            key(edge, "opacity", [1, 1, 0], times: [0, 0.6, 1], at: torn, for: 0.6)
        }

        // The tear: a jolt, a glint on the bar, and paper dust.
        shake(s, at: torn, strength: 7, lasting: 0.3)
        flare(s, at: CGPoint(x: s.width / 2, y: slot - 7 * u), hex: 0xFFB13B, begins: torn, size: 0.55, lasting: 0.4)
        let scraps = emitter(s, at: CGPoint(x: s.width / 2, y: slot - 10 * u), cells: [
            bit(PortalSprite.square, hex: 0xF4F7FA, rate: 420, life: 1.0, speed: 220, side: 6, gravity: 520, spin: 6, toward: -CGFloat.pi / 2, spread: 2.2, u: u),
            bit(PortalSprite.square, hex: 0xDDE2EA, rate: 260, life: 0.9, speed: 160, side: 9, gravity: 480, spin: 6, toward: -CGFloat.pi / 2, spread: 2.2, u: u),
        ])
        scraps.emitterShape = .line
        scraps.emitterSize = CGSize(width: broad, height: 1)
        puff(scraps, at: torn, lasting: 0.08)

        // Torn off: it swings down to the middle like a sheet of paper.
        let top = s.rest.y + tall / 2
        let fallen = printed + 0.14
        key(s.card, "position.y", [slot, top - 12 * u, top + 5 * u, top], times: [0, 0.6, 0.85, 1], at: fallen, for: 0.45, fill: .forwards)
        key(s.card, "transform.rotation.x", [0, 0.6, -0.34, 0.17, -0.06, 0], times: [0, 0.3, 0.55, 0.75, 0.9, 1], at: fallen, for: 0.8)
        key(s.card, "transform.rotation.z", [0, -0.04, 0.025, 0], times: [0, 0.5, 0.8, 1], at: fallen, for: 0.6)

        // The bar the paper comes out of, with a row of lights that run while it prints.
        let across = broad + strip * 2 + 44 * u
        let mouth = CALayer()
        mouth.bounds = CGRect(x: 0, y: 0, width: across, height: 14 * u)
        mouth.position = CGPoint(x: s.width / 2, y: slot - 7 * u)
        mouth.backgroundColor = CarrierBird.color(0x0B0D13)
        mouth.cornerRadius = 7 * u
        mouth.opacity = 0
        // Light on the paper where it comes out.
        let shine = CAGradientLayer()
        shine.frame = CGRect(x: s.width / 2 - broad / 2, y: slot - 14 * u - 46 * u, width: broad, height: 46 * u)
        shine.colors = [CarrierBird.color(0xFFB13B, 0), CarrierBird.color(0xFFB13B, 0.55)]
        shine.opacity = 0
        s.root.addSublayer(shine)
        key(shine, "opacity", [0, 1, 0.5, 1, 0.6, 1, 0.5, 1, 0], times: [0, 0.06, 0.2, 0.35, 0.5, 0.65, 0.8, 0.94, 1], at: printing, for: printed - printing + 0.1)
        s.root.addSublayer(mouth)
        let count = 13
        let lights = CAReplicatorLayer()
        lights.frame = mouth.bounds
        lights.instanceCount = count
        lights.instanceTransform = CATransform3DMakeTranslation((across - 44 * u) / CGFloat(count - 1), 0, 0)
        lights.instanceDelay = 0.05
        let lamp = CALayer()
        lamp.bounds = CGRect(x: 0, y: 0, width: 6 * u, height: 6 * u)
        lamp.position = CGPoint(x: 22 * u, y: 7 * u)
        lamp.backgroundColor = CarrierBird.color(0xFFB13B)
        let blink = CABasicAnimation(keyPath: "opacity")
        blink.fromValue = 1
        blink.toValue = 0.15
        blink.duration = 0.28
        blink.autoreverses = true
        blink.repeatCount = 14
        lamp.add(blink, forKey: "blink")
        lights.addSublayer(lamp)
        mouth.addSublayer(lights)
        key(mouth, "opacity", [0, 1], at: 0.02, for: 0.18)
        key(mouth, "transform.scale.x", [0.3, 1], at: 0.02, for: 0.3)
        key(mouth, "opacity", [1, 0], at: s.leave + 0.5, for: 0.3, fill: .forwards)

        // The head: it crosses the paper once for each line, and sparks fall from it.
        let near = s.width / 2 - broad / 2 + 14 * u, far = s.width / 2 + broad / 2 - 14 * u
        let level = slot - 21 * u
        var crossing: [Any] = [], spots: [Any] = []
        for line in 0...lines {
            let x = line % 2 == 0 ? near : far
            crossing.append(x)
            spots.append(pt(CGPoint(x: x, y: level - 6 * u)))
        }
        let head = CALayer()
        head.bounds = CGRect(x: 0, y: 0, width: 30 * u, height: 14 * u)
        head.cornerRadius = 3 * u
        head.position = CGPoint(x: near, y: level)
        head.backgroundColor = CarrierBird.color(0xFFB13B)
        head.opacity = 0
        s.root.addSublayer(head)
        key(head, "position.x", crossing, at: printing, for: printed - printing, timing: .linear)
        key(head, "opacity", [0, 1, 1, 0], times: [0, 0.04, 0.95, 1], at: printing - 0.05, for: printed - printing + 0.15)
        let ink = emitter(s, at: CGPoint(x: near, y: level - 6 * u), cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 90, life: 0.5, speed: 60, side: 7, gravity: 520, spin: 3, toward: -CGFloat.pi / 2, spread: 0.9, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 50, life: 0.4, speed: 45, side: 5, gravity: 480, spin: 3, toward: -CGFloat.pi / 2, spread: 0.9, u: u),
        ])
        key(ink, "emitterPosition", spots, at: printing, for: printed - printing, timing: .linear)
        key(ink, "birthRate", [0, 1, 1, 0], times: [0, 0.03, 0.97, 1], at: printing, for: printed - printing, timing: .linear)

        // Done: a ring at each end of the bar, and the lights settle.
        ripple(s, at: CGPoint(x: s.width / 2 + across / 2, y: slot - 7 * u), radius: 90 * u, hex: 0xFFB13B, begins: printed, to: 1.5)
        ripple(s, at: CGPoint(x: s.width / 2 - across / 2, y: slot - 7 * u), radius: 90 * u, hex: 0xFFB13B, begins: printed + 0.06, to: 1.5)
        key(lights, "opacity", [1, 0.3], at: fallen, for: 0.2)
        key(lights, "opacity", [0.3, 1], at: s.leave, for: 0.1, fill: .forwards)

        let held = fallen + 0.8
        say(s, under: top - tall, from: held - 0.3)
        key(s.card, "transform.translation.y", [0, 6 * u, 0, -4 * u, 0], at: held, for: s.leave - held, timing: .easeInEaseOut)
        // Back up into the bar.
        key(s.card, "position.y", [top, top - 20 * u, slot + tall + 60 * u], times: [0, 0.25, 1], at: s.leave, for: 0.55, timing: .easeIn, fill: .forwards)
        key(feed, "opacity", [1, 0], at: s.leave + 0.52, for: 0.08, fill: .forwards)
    }

    // MARK: Tunnel

    /// A tunnel in depth: rings of dots come up from far away and pass the viewer, lines of light
    /// streak outward, and the picture tumbles up through the middle with frames of light behind it.
    private func tunnel(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let deep = PortalStage.depth * u
        let glow = light(s, at: rest, side: 1200 * u, inner: 0x56C2FF, outer: 0x2F8FCC)
        key(glow, "opacity", [0, 1], at: 0, for: 0.3)
        key(glow, "transform.scale", [0.3, 1], at: 0, for: 0.7)
        key(glow, "opacity", [1, 0], at: 1.6, for: 0.5, fill: .forwards)

        // Lines of light that streak outward, over and over, each fan out of step with the next.
        let fans: [(count: Int, wait: Double, turn: CGFloat, hex: UInt32)] = [(18, 0.05, 0, 0xF4F7FA), (13, 0.2, 0.13, 0x56C2FF), (9, 0.33, 0.31, 0xFFB13B)]
        for fan in fans {
            let reach = 1150 * u
            let spokes = CAReplicatorLayer()
            spokes.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            spokes.position = rest
            spokes.instanceCount = fan.count
            spokes.instanceTransform = CATransform3DMakeRotation(2 * CGFloat.pi / CGFloat(fan.count), 0, 0, 1)
            spokes.instanceDelay = 0.043
            spokes.transform = CATransform3DMakeRotation(fan.turn, 0, 0, 1)
            let line = CALayer()
            line.bounds = CGRect(x: 0, y: 0, width: 170 * u, height: max(3 * u, 0.5))
            line.anchorPoint = CGPoint(x: 0, y: 0.5)
            line.cornerRadius = line.bounds.height / 2
            line.position = CGPoint(x: reach + 70 * u, y: reach)
            line.backgroundColor = CarrierBird.color(fan.hex, 0.75)
            line.opacity = 0
            spokes.addSublayer(line)
            s.root.addSublayer(spokes)
            loop(line, "position.x", [reach + 70 * u, reach + 1000 * u], at: fan.wait, for: 0.5, count: 3)
            loop(line, "opacity", [0, 1, 0], times: [0, 0.3, 1], at: fan.wait, for: 0.5, count: 3)
            loop(line, "transform.scale.x", [0.2, 1.6], at: fan.wait, for: 0.5, count: 3)
        }

        // The rings, far to near. The eye is what makes them grow faster as they come.
        let far = space(s, around: rest)
        let hexes: [UInt32] = [0xFFB13B, 0xF4F7FA, 0x56C2FF, 0x2F8FCC]
        for index in 0..<15 {
            let made = circle(of: 40, radius: 300 * u, dot: 16 * u, hex: hexes[index % 4])
            made.ring.position = rest
            made.ring.opacity = 0
            far.addSublayer(made.ring)
            let begins = 0.02 + 0.075 * Double(index)
            let turned = 0.3 * Double(index)
            key(made.ring, "transform.translation.z", [-7 * deep, 0.58 * deep], at: begins, for: 1.0, timing: .linear)
            key(made.ring, "opacity", [0, 1, 1, 0], times: [0, 0.12, 0.9, 1], at: begins, for: 1.0)
            key(made.ring, "transform.rotation.z", [turned, turned + (index % 2 == 0 ? 1.3 : -1.3)], at: begins, for: 1.0, timing: .linear)
        }

        // Frames of light come up behind the picture and open out when it arrives.
        let flying = 0.8, takeoff = 0.72
        let landed = takeoff + flying
        for index in 0..<3 {
            let outline = CAShapeLayer()
            outline.bounds = CGRect(origin: .zero, size: s.cardSize)
            outline.position = rest
            outline.path = CGPath(rect: outline.bounds, transform: nil)
            outline.fillColor = nil
            outline.strokeColor = CarrierBird.color(portalInks[index])
            outline.lineWidth = 4 * u
            outline.opacity = 0
            far.addSublayer(outline)
            let wait = takeoff + 0.07 * Double(index + 1)
            key(outline, "transform.translation.z", [-7 * deep, 0], at: wait, for: flying)
            key(outline, "transform.rotation.z", [-1.2 - 0.3 * Double(index), 0], at: wait, for: flying)
            key(outline, "opacity", [0, 0.9, 0.9, 0], times: [0, 0.2, 0.75, 1], at: wait, for: flying + 0.4)
            key(outline, "transform.scale", [1, 1.3 + 0.12 * Double(index)], at: wait + flying, for: 0.4, fill: .forwards)
        }

        flash(s, at: landed - 0.06, strength: 0.2)
        shock(s, at: rest, hex: 0x56C2FF, begins: landed - 0.05, to: 540 * u)
        flare(s, at: rest, hex: 0x56C2FF, begins: landed - 0.05, size: 1.1)
        shake(s, at: landed - 0.03, strength: 12, lasting: 0.45)
        embers(s, at: rest, hex: 0x56C2FF, begins: landed, lasting: 0.4)
        rays(s, at: rest, count: 14, from: 180 * u, length: 460 * u, hex: 0x56C2FF, begins: landed - 0.05, lasting: 0.7)
        ripple(s, at: rest, radius: 300 * u, hex: 0xF4F7FA, begins: landed - 0.05, to: 1.6)
        ripple(s, at: rest, radius: 300 * u, hex: 0x56C2FF, begins: landed + 0.08, to: 2.1)
        burst(s, at: rest, count: 14, from: 160 * u, to: 430 * u, dot: 11 * u, hex: 0xF4F7FA, begins: landed - 0.03, lasting: 0.55)
        let dust = emitter(s, at: rest, cells: [
            bit(PortalSprite.spark, hex: 0x56C2FF, rate: 420, life: 1.0, speed: 460, side: 9, spin: 5, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 300, life: 0.8, speed: 340, side: 7, spin: 5, u: u),
        ], glow: true)
        puff(dust, at: landed - 0.03, lasting: 0.09)

        // The picture: from far away, tumbling, a little past its place and back.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        space(s, around: rest).addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: takeoff, for: 0.15)
        // One animation of the whole transform: three turns animated apart do not add up to a tumble.
        let tumble: [NSValue] = (0...48).map { step in
            let p = 1 - pow(1 - CGFloat(step) / 48, 2.2)
            let near = min(p / 0.84, 1), back = max((p - 0.84) / 0.16, 0)
            let turns = max(1 - p / 0.84, 0)
            var made = CATransform3DMakeTranslation(0, 0, (-7 + 7.13 * near - 0.13 * back) * deep)
            made = CATransform3DRotate(made, -1.2 + 1.24 * near - 0.04 * back, 0, 0, 1)
            made = CATransform3DRotate(made, CGFloat.pi * 2 * turns, 1, 0, 0)
            made = CATransform3DRotate(made, -CGFloat.pi * turns, 0, 1, 0)
            return NSValue(caTransform3D: made)
        }
        key(s.card, "transform", tumble, at: takeoff, for: flying, timing: .linear)

        settle(s, landed: landed + 0.08)
    }

    // MARK: Balloon

    /// Three balloons bring the picture up past clouds from the foot of the screen. They pop one
    /// after another in showers of paper, and the picture goes up into the notch.
    private func balloon(_ s: PortalStage) {
        let u = s.u
        let cell = 12 * u
        // The shape of the picture of a balloon.
        let size = CGSize(width: cell * 11, height: cell * 14)
        let cord = 62 * u
        let together = size.height * 1.4 + cord + s.cardSize.height
        // The middle of the bunch while it is held, and where it starts, under the screen.
        let hold = CGPoint(x: s.width / 2, y: s.height / 2 + together / 2 - size.height * 0.9)
        let from = CGPoint(x: s.width / 2, y: -size.height * 1.5)
        let hang = CGPoint(x: 0, y: -(size.height / 2 + cord))
        let takeoff = 0.12, rising = 1.4
        let landed = takeoff + rising
        let steps = 48
        // Up fast, then slower, swaying less the higher it is.
        let flight: [CGPoint] = (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps)
            let e = 1 - pow(1 - t, 2.2)
            return CGPoint(x: hold.x + sin(e * CGFloat.pi * 2.5) * 52 * u * (1 - e), y: from.y + (hold.y - from.y) * e)
        }

        stars(s, from: 0, until: landed + 0.4, falling: 260)

        // Clouds go down past it, the near ones faster, so it reads as going up.
        for index in 0..<7 {
            let drift = PortalArt.layer("cloud2", width: (190 + CGFloat(index % 3) * 130) * u)
            let x = s.width * (0.08 + 0.84 * CGFloat((index * 5) % 7) / 6)
            drift.position = CGPoint(x: x, y: s.height + drift.bounds.height)
            drift.opacity = 0
            s.root.addSublayer(drift)
            let begins = 0.02 + 0.13 * Double(index), lasts = 1.7 - 0.2 * Double(index % 3)
            key(drift, "position.y", [s.height + drift.bounds.height, -drift.bounds.height], at: begins, for: lasts, timing: .linear)
            key(drift, "opacity", [0, 0.45 + 0.15 * Double(index % 3), 0.45 + 0.15 * Double(index % 3), 0], times: [0, 0.1, 0.8, 1], at: begins, for: lasts)
        }

        s.card.position = CGPoint(x: from.x + hang.x, y: from.y + hang.y)
        s.root.addSublayer(s.card)
        key(s.card, "position", flight.map { pt(CGPoint(x: $0.x + hang.x, y: $0.y + hang.y)) }, at: takeoff, for: rising, timing: .linear)
        key(s.card, "transform.rotation.z", [0.14, -0.12, 0.08, -0.03, 0], at: takeoff, for: rising + 0.35, timing: .linear)
        key(s.card, "transform.translation.y", [0, 8 * u, 0, -6 * u, 0], at: landed, for: s.leave - landed, timing: .easeInEaseOut)

        // The bunch: two at the sides, one higher in the middle, each on a string to the picture.
        let bunch: [(dx: CGFloat, dy: CGFloat, body: UInt32, shine: UInt32, pops: Double)] = [
            (-0.66, 0.0, 0x56C2FF, 0xBFE6FF, s.leave - 0.52),
            (0.66, 0.08, 0xE86A5C, 0xF6B1A8, s.leave - 0.32),
            (0.0, 0.5, 0xFFB13B, 0xFFE3AE, s.leave - 0.1),
        ]
        for (index, one) in bunch.enumerated() {
            let off = CGPoint(x: one.dx * size.width, y: one.dy * size.height)
            let float = CALayer()
            float.bounds = CGRect(origin: .zero, size: size)
            float.position = CGPoint(x: from.x + off.x, y: from.y + off.y)
            float.minificationFilter = .trilinear
            float.contents = PortalArt.image(["balloon3", "balloon", "balloon2"][index % 3])
            let line = CAShapeLayer()
            let drawn = CGMutablePath()
            drawn.move(to: CGPoint(x: size.width / 2, y: cell * 0.5))
            drawn.addLine(to: CGPoint(x: size.width / 2 - off.x, y: -off.y - cord - 26 * u))
            line.path = drawn
            line.fillColor = nil
            line.strokeColor = CarrierBird.color(0xF4F7FA, 0.85)
            line.lineWidth = max(2 * u, 0.75)
            float.addSublayer(line)
            // Under the card, so the end of the string is hidden behind it however the balloon leans.
            s.root.insertSublayer(float, below: s.card)
            key(float, "position", flight.map { pt(CGPoint(x: $0.x + off.x, y: $0.y + off.y)) }, at: takeoff, for: rising, timing: .linear)
            let lean = 0.07 + 0.02 * Double(index)
            key(float, "transform.rotation.z", [-lean, lean, -lean * 0.6, lean * 0.3, 0], at: takeoff + 0.05 * Double(index), for: rising + 0.3, timing: .linear)
            key(float, "transform.translation.y", [0, 8 * u, 0, -6 * u, 0], at: landed, for: s.leave - landed, timing: .easeInEaseOut)

            // Its pop, and the paper that flies out of it.
            let spot = CGPoint(x: hold.x + off.x, y: hold.y + off.y)
            key(float, "transform.scale", [1, 1.3], at: one.pops, for: 0.07, fill: .forwards)
            key(float, "opacity", [1, 0], at: one.pops + 0.05, for: 0.04, fill: .forwards)
            burst(s, at: spot, count: 12, from: 30 * u, to: 190 * u, dot: 11 * u, hex: one.body, begins: one.pops + 0.03, lasting: 0.4)
            ripple(s, at: spot, radius: 120 * u, hex: 0xF4F7FA, begins: one.pops + 0.02, to: 1.5)
            let paper = emitter(s, at: spot, cells: [
                bit(PortalSprite.square, hex: one.body, rate: 420, life: 1.1, speed: 330, side: 11, gravity: 640, spin: 8, u: u),
                bit(PortalSprite.square, hex: one.shine, rate: 260, life: 1.0, speed: 260, side: 8, gravity: 600, spin: 8, u: u),
                bit(PortalSprite.square, hex: 0xF4F7FA, rate: 200, life: 0.9, speed: 380, side: 7, gravity: 680, spin: 8, u: u),
            ])
            puff(paper, at: one.pops + 0.02)
            shake(s, at: one.pops + 0.02, strength: 5, lasting: 0.22)
            flare(s, at: spot, hex: one.body, begins: one.pops + 0.01, size: 0.45, lasting: 0.3)
            // The picture jerks as each one goes.
            let tug = index == 1 ? -0.07 : 0.07
            key(s.card, "transform.rotation.z", [0, tug, -tug * 0.5, 0], at: one.pops + 0.02, for: 0.18, fill: .forwards)
        }

        say(s, under: hold.y + hang.y - s.cardSize.height, from: landed)
        swallow(s, from: CGPoint(x: hold.x + hang.x, y: hold.y + hang.y))
    }

    // MARK: Rocket

    /// A rocket comes up from under the screen on fire and smoke, and everything shakes. It stops
    /// over the middle, lets the picture down in a beam of light, lights its engine again and is
    /// gone into the notch. Stars and lines of light go past while it flies.
    private func rocket(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let cell = 12 * u
        // The shape of the picture of the rocket.
        let size = CGSize(width: cell * 9.8, height: cell * 21)
        let hover = CGPoint(x: rest.x, y: rest.y + s.cardSize.height / 2 + 46 * u + size.height / 2)
        let from = CGPoint(x: rest.x, y: -size.height * 1.2)
        let liftoff = 0.2, climbing = 1.05
        let arrived = liftoff + climbing
        let beamOn = arrived + 0.08, lowered = beamOn + 0.6
        let ignition = lowered + 0.2, gone = ignition + 0.5
        let span = gone - liftoff

        stars(s, from: 0, until: s.leave, falling: 150)

        // Lines of light go down past it while it flies, which is what makes it fast.
        func streaks(_ count: Int, from begins: Double, spaced gap: Double) {
            for index in 0..<count {
                let length = (70 + CGFloat((index * 47) % 7) * 50) * u
                let line = CALayer()
                line.bounds = CGRect(x: 0, y: 0, width: max((1.5 + CGFloat(index % 3)) * u, 0.5), height: length)
                line.cornerRadius = line.bounds.width / 2
                line.backgroundColor = CarrierBird.color(index % 4 == 0 ? 0x56C2FF : 0xF4F7FA, 0.5)
                line.position = CGPoint(x: s.width * (0.03 + 0.94 * CGFloat((index * 61) % 29) / 29), y: s.height + length)
                line.opacity = 0
                s.root.addSublayer(line)
                let starts = begins + gap * Double(index), lasts = 0.34 + 0.06 * Double(index % 5)
                key(line, "position.y", [s.height + length, -length], at: starts, for: lasts, timing: .linear)
                key(line, "opacity", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: starts, for: lasts)
            }
        }
        streaks(30, from: 0.12, spaced: 0.036)
        streaks(14, from: ignition - 0.02, spaced: 0.028)

        // The launch, under the screen: light, and smoke that rolls up over the lower edge.
        let blaze = light(s, at: CGPoint(x: rest.x, y: 0), side: 1300 * u, inner: 0xFFB13B, outer: 0xE86A5C)
        key(blaze, "opacity", [0, 1, 0], times: [0, 0.2, 1], at: liftoff - 0.12, for: 1.3)
        let pad = emitter(s, at: CGPoint(x: rest.x, y: -30 * u), cells: [
            smoke(hex: 0xDDE2EA, alpha: 0.3, rate: 70, life: 1.5, speed: 190, side: 150, toward: CGFloat.pi / 2, spread: 1.5, u: u),
            smoke(hex: 0x8C96AA, alpha: 0.26, rate: 50, life: 1.3, speed: 130, side: 190, toward: CGFloat.pi / 2, spread: 1.8, u: u),
        ])
        pad.emitterShape = .line
        pad.emitterSize = CGSize(width: 560 * u, height: 1)
        key(pad, "birthRate", [0, 1, 1, 0], times: [0, 0.05, 0.8, 1], at: liftoff - 0.12, for: 0.8, timing: .linear)
        shake(s, at: liftoff - 0.08, strength: 16, lasting: 1.0)

        // Where the rocket is: up fast and slower, a wait over the middle, then down a little and away.
        func place(_ time: Double) -> CGPoint {
            if time <= arrived {
                let e = 1 - pow(1 - CGFloat(max(time - liftoff, 0) / climbing), 2.6)
                return CGPoint(x: from.x + sin(e * CGFloat.pi * 2) * 10 * u * (1 - e), y: from.y + (hover.y - from.y) * e)
            }
            if time <= ignition {
                let t = CGFloat((time - arrived) / (ignition - arrived))
                return CGPoint(x: hover.x, y: hover.y + sin(t * CGFloat.pi * 2) * 5 * u)
            }
            let t = CGFloat(min((time - ignition) / (gone - ignition), 1))
            return CGPoint(x: hover.x, y: hover.y - sin(min(t * 4, 1) * CGFloat.pi) * 14 * u + (s.height + size.height * 2.4 - hover.y) * t * t * t)
        }
        let steps = 110
        let path: [CGPoint] = (0...steps).map { place(liftoff + span * Double($0) / Double(steps)) }
        let nozzle = path.map { pt(CGPoint(x: $0.x, y: $0.y - size.height / 2 + cell)) }

        // The smoke it leaves.
        let trail = emitter(s, at: from, cells: [
            smoke(hex: 0xC9D0DC, alpha: 0.28, rate: 46, life: 1.2, speed: 90, side: 80, toward: -CGFloat.pi / 2, spread: 0.7, u: u),
            smoke(hex: 0x8C96AA, alpha: 0.22, rate: 30, life: 1.5, speed: 60, side: 110, toward: -CGFloat.pi / 2, spread: 0.9, u: u),
        ])

        // The beam it lets the picture down in: narrow at the rocket, as wide as the picture below.
        let belly = CGPoint(x: hover.x, y: hover.y - size.height / 2 + cell)
        let foot = rest.y - s.cardSize.height / 2 - 24 * u
        let wide = s.cardSize.width * 0.66
        let box = CGRect(x: rest.x - wide, y: foot, width: wide * 2, height: belly.y - foot)
        let beam = CAGradientLayer()
        beam.frame = box
        beam.colors = [CarrierBird.color(0x56C2FF, 0.06), CarrierBird.color(0x56C2FF, 0.5)]
        let cone = CAShapeLayer()
        let drawn = CGMutablePath()
        drawn.move(to: CGPoint(x: wide - cell * 1.5, y: box.height))
        drawn.addLine(to: CGPoint(x: wide + cell * 1.5, y: box.height))
        drawn.addLine(to: CGPoint(x: wide * 2, y: 0))
        drawn.addLine(to: CGPoint(x: 0, y: 0))
        drawn.closeSubpath()
        cone.path = drawn
        beam.mask = cone
        beam.opacity = 0
        s.root.addSublayer(beam)
        key(beam, "opacity", [0, 1, 0.6, 1, 0.75, 1], times: [0, 0.25, 0.4, 0.6, 0.8, 1], at: beamOn, for: 0.5)
        key(beam, "transform.scale.x", [0.05, 1], at: beamOn, for: 0.22)
        key(beam, "opacity", [1, 0], at: ignition - 0.14, for: 0.12, fill: .forwards)
        let motes = emitter(s, at: CGPoint(x: rest.x, y: foot), cells: [
            // Drawn up by a pull, not thrown: along a line an emitter does not throw the way a point does.
            bit(PortalSprite.spark, hex: 0xBFE6FF, rate: 60, life: 0.8, speed: 14, side: 9, gravity: -900, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 36, life: 0.7, speed: 14, side: 6, gravity: -1300, u: u),
        ])
        motes.emitterShape = .line
        motes.emitterSize = CGSize(width: wide * 1.5, height: 1)
        // In front of the picture, which would hide them.
        motes.zPosition = 1
        key(motes, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.85, 1], at: beamOn, for: ignition - 0.1 - beamOn, timing: .linear)

        // The fire: all the way up, low while it waits, more than ever when it goes.
        let fire = emitter(s, at: from, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 300, life: 0.42, speed: 620, side: 13, spin: 5, toward: -CGFloat.pi / 2, spread: 0.34, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 180, life: 0.26, speed: 520, side: 9, toward: -CGFloat.pi / 2, spread: 0.22, u: u),
            bit(PortalSprite.spark, hex: 0xE86A5C, rate: 150, life: 0.55, speed: 480, side: 11, spin: 5, toward: -CGFloat.pi / 2, spread: 0.5, u: u),
            bit(PortalSprite.disc, hex: 0xFFB13B, alpha: 0.3, rate: 50, life: 0.3, speed: 200, side: 130, toward: -CGFloat.pi / 2, spread: 0.2, u: u),
        ], glow: true)
        let burning = gone + 0.1 - (liftoff - 0.05)
        func part(_ time: Double) -> Double { (time - (liftoff - 0.05)) / burning }
        for source in [trail, fire] {
            key(source, "emitterPosition", nozzle, at: liftoff, for: span, timing: .linear)
            key(source, "birthRate", [0, 1, 1, 0.22, 0.22, 1.5, 1.5, 0],
                times: [0, 0.02, part(arrived - 0.12), part(arrived + 0.05), part(ignition - 0.02), part(ignition + 0.05), part(gone), 1],
                at: liftoff - 0.05, for: burning, timing: .linear)
        }

        // The picture: small at the rocket, full size where it is held. It is over the fire, so no spark crosses it.
        let lowering = lowered - beamOn - 0.04
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = belly
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: beamOn + 0.04, for: 0.1)
        key(s.card, "position", [pt(belly), pt(CGPoint(x: rest.x, y: rest.y - 10 * u)), pt(rest)], times: [0, 0.8, 1], at: beamOn + 0.04, for: lowering)
        key(s.card, "transform.scale", [0.06, 1.04, 1], times: [0, 0.8, 1], at: beamOn + 0.04, for: lowering)
        key(s.card, "transform.rotation.z", [-0.1, 0.05, 0], at: beamOn + 0.04, for: lowering + 0.14)
        scan(s, at: lowered - 0.2)
        ripple(s, at: rest, radius: 300 * u, hex: 0x56C2FF, begins: lowered - 0.08, to: 1.4)

        let ship = CALayer()
        ship.bounds = CGRect(origin: .zero, size: size)
        ship.position = from
        ship.contents = PortalArt.image("rocket")
        ship.minificationFilter = .trilinear
        // The flame itself, under the nozzle. It is there in a still picture too, which sparks may not be.
        let plume = CAGradientLayer()
        plume.bounds = CGRect(x: 0, y: 0, width: cell * 3, height: size.height * 0.95)
        plume.anchorPoint = CGPoint(x: 0.5, y: 1)
        plume.position = CGPoint(x: size.width / 2, y: cell * 1.2)
        plume.cornerRadius = cell * 1.5
        plume.colors = [CarrierBird.color(0xE86A5C, 0), CarrierBird.color(0xFFB13B, 0.9), CarrierBird.color(0xF4F7FA)]
        plume.locations = [0, 0.6, 1]
        plume.opacity = 0
        ship.addSublayer(plume)
        loop(plume, "transform.scale.y", [1, 0.72, 1.08, 0.8, 1], at: 0, for: 0.13, count: 40)
        key(plume, "opacity", [0, 1], at: liftoff - 0.05, for: 0.08)
        key(plume, "opacity", [1, 0.55], at: arrived - 0.1, for: 0.15, fill: .forwards)
        key(plume, "opacity", [0.55, 1], at: ignition, for: 0.05, fill: .forwards)
        key(plume, "transform.scale.x", [1, 0.45], at: arrived - 0.1, for: 0.15)
        key(plume, "transform.scale.x", [0.45, 1.5], at: ignition, for: 0.08, fill: .forwards)
        key(plume, "opacity", [1, 0], at: gone - 0.05, for: 0.1, fill: .forwards)
        s.root.addSublayer(ship)
        key(ship, "position", path.map(pt), at: liftoff, for: span, timing: .linear)
        key(ship, "transform.rotation.z", [0.05, -0.04, 0.025, -0.01, 0], at: liftoff, for: climbing + 0.2, timing: .linear)
        // It squats before it goes.
        key(ship, "transform.scale.y", [1, 0.9, 1.12, 1], times: [0, 0.3, 0.6, 1], at: ignition - 0.08, for: 0.3)

        // It brakes: a puff at each side.
        for side: CGFloat in [-1, 1] {
            let jet = CGPoint(x: hover.x + side * size.width * 0.55, y: hover.y + size.height * 0.15)
            burst(s, at: jet, count: 6, from: 4 * u, to: 80 * u, dot: 7 * u, hex: 0xF4F7FA, begins: arrived - 0.06, lasting: 0.3)
        }

        // It goes: light, a ring, a jolt, smoke, and sparks that sink after it.
        flash(s, at: ignition, strength: 0.22)
        flare(s, at: belly, hex: 0xFFB13B, begins: ignition - 0.01, size: 1.15, lasting: 0.6)
        shock(s, at: belly, hex: 0xFFB13B, begins: ignition, to: 520 * u)
        shake(s, at: ignition, strength: 15, lasting: 0.6)
        embers(s, at: belly, hex: 0xFFB13B, begins: ignition + 0.02, lasting: 0.4, under: s.card)
        let blast = emitter(s, at: belly, cells: [
            smoke(hex: 0xDDE2EA, alpha: 0.3, rate: 260, life: 0.9, speed: 330, side: 120, toward: -CGFloat.pi / 2, spread: 2.6, u: u),
        ])
        puff(blast, at: ignition, lasting: 0.1)
        // Into the notch.
        ripple(s, at: s.notch, radius: 90 * u, hex: 0xFFB13B, begins: gone - 0.14, to: 1.6)
        burst(s, at: s.notch, count: 10, from: 14 * u, to: 110 * u, dot: 7 * u, hex: 0xFFB13B, begins: gone - 0.12, lasting: 0.4)

        settle(s, landed: lowered + 0.08)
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

    private var style: PortalStyle { PortalStyle(rawValue: chosen) ?? .courier }

    private var rows: [[PortalStyle]] {
        let all = PortalStyle.allCases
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
