import AppKit
import QuartzCore

// More arrivals for Portal: warp jump, saucer, black hole, satellite, lightning, volcano, tornado,
// hologram, dragon, magic hat and glitch. The things in them (ship, saucer, dragon and so on) are
// pictures kept in Resources/Portal; the light, fire, smoke and motion are made here, from the
// parts in Portal.swift.

/// The pictures of things in the arrivals. They were made once and are kept as files with clear
/// backgrounds; each is read when it is first wanted.
@MainActor
enum PortalArt {
    private static var kept: [String: CGImage] = [:]
    private static var missing: Set<String> = []

    static var folder: URL {
        Bundle.main.resourceURL?.appendingPathComponent("Portal", isDirectory: true)
            ?? URL(fileURLWithPath: "Resources/Portal", isDirectory: true)
    }

    static func image(_ name: String) -> CGImage? {
        if let had = kept[name] { return had }
        // One that is not there is looked for once, and said once.
        if missing.contains(name) { return nil }
        let file = folder.appendingPathComponent(name + ".heic")
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let made = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            missing.insert(name)
            NSLog("Perch Portal: no picture %@", file.path)
            return nil
        }
        kept[name] = made
        return made
    }

    /// A layer that shows one of them, as wide as asked and as tall as its shape makes it.
    static func layer(_ name: String, width: CGFloat) -> CALayer {
        let made = CALayer()
        let picture = image(name)
        let shape = picture.map { CGFloat($0.height) / CGFloat(max($0.width, 1)) } ?? 0.5
        made.bounds = CGRect(x: 0, y: 0, width: width, height: width * shape)
        made.contents = picture
        made.contentsGravity = .resize
        made.minificationFilter = .trilinear
        return made
    }
}

private func ink(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor { CarrierBird.color(hex, alpha) }
private func pt(_ point: CGPoint) -> NSValue { NSValue(point: point) }

extension CarrierScene {
    // MARK: Parts these share

    /// Like key, but each value holds until the next: nothing in between.
    private func jump(_ layer: CALayer, _ path: String, _ values: [Any], at delay: Double, for duration: Double, fill: CAMediaTimingFillMode = .both) {
        let animation = CAKeyframeAnimation(keyPath: path)
        animation.values = values
        animation.calculationMode = .discrete
        animation.beginTime = start + delay
        animation.duration = duration
        animation.fillMode = fill
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: path + "@jump" + String(delay))
    }

    /// Lines of light that run out from a point, over and over: stars as something very fast sees them.
    private func spokes(_ s: PortalStage, at point: CGPoint, from begins: Double, lasting: Double, repeats: Float) {
        let u = s.u
        let fans: [(count: Int, wait: Double, turn: CGFloat, hex: UInt32)] = [(18, 0, 0, 0xF4F7FA), (13, 0.12, 0.13, 0x56C2FF), (9, 0.22, 0.31, 0xFFB13B)]
        for fan in fans {
            let reach = 1150 * u
            let wheel = CAReplicatorLayer()
            wheel.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            wheel.position = point
            wheel.instanceCount = fan.count
            wheel.instanceTransform = CATransform3DMakeRotation(2 * CGFloat.pi / CGFloat(fan.count), 0, 0, 1)
            wheel.instanceDelay = 0.043
            wheel.transform = CATransform3DMakeRotation(fan.turn, 0, 0, 1)
            let line = CALayer()
            line.bounds = CGRect(x: 0, y: 0, width: 170 * u, height: max(3 * u, 0.5))
            line.anchorPoint = CGPoint(x: 0, y: 0.5)
            line.cornerRadius = line.bounds.height / 2
            line.position = CGPoint(x: reach + 70 * u, y: reach)
            line.backgroundColor = ink(fan.hex, 0.75)
            line.opacity = 0
            wheel.addSublayer(line)
            s.root.addSublayer(wheel)
            loop(line, "position.x", [reach + 70 * u, reach + 1000 * u], at: begins + fan.wait, for: lasting, count: repeats)
            loop(line, "opacity", [0, 1, 0], times: [0, 0.3, 1], at: begins + fan.wait, for: lasting, count: repeats)
            loop(line, "transform.scale.x", [0.2, 1.6], at: begins + fan.wait, for: lasting, count: repeats)
        }
    }

    /// Lines of light that cross the screen one after another: what something fast leaves behind it.
    private func rush(_ s: PortalStage, count: Int, from begins: Double, spaced gap: Double, rightward: Bool) {
        let u = s.u
        for index in 0..<count {
            let length = (60 + CGFloat((index * 47) % 7) * 46) * u
            let line = CALayer()
            line.bounds = CGRect(x: 0, y: 0, width: length, height: max((1.5 + CGFloat(index % 3)) * u, 0.5))
            line.cornerRadius = line.bounds.height / 2
            line.backgroundColor = ink(index % 4 == 0 ? 0x56C2FF : 0xF4F7FA, 0.5)
            let near = -length, far = s.width + length
            line.position = CGPoint(x: rightward ? near : far, y: s.height * (0.05 + 0.9 * CGFloat((index * 61) % 29) / 29))
            line.opacity = 0
            s.root.addSublayer(line)
            let starts = begins + gap * Double(index), lasts = 0.3 + 0.05 * Double(index % 5)
            key(line, "position.x", rightward ? [near, far] : [far, near], at: starts, for: lasts, timing: .linear)
            key(line, "opacity", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: starts, for: lasts)
        }
    }

    /// A beam of light from a craft down to where the picture is held, and the picture let down in
    /// it: small at the craft, full size below. It puts the card on the stage, over the beam.
    private func lower(_ s: PortalStage, from belly: CGPoint, mouth: CGFloat, hex: UInt32, on: Double, lowered: Double, off: Double) {
        let u = s.u, rest = s.rest
        let foot = rest.y - s.cardSize.height / 2 - 24 * u
        let wide = s.cardSize.width * 0.66
        let box = CGRect(x: rest.x - wide, y: foot, width: wide * 2, height: belly.y - foot)
        let beam = CAGradientLayer()
        beam.frame = box
        beam.colors = [ink(hex, 0.06), ink(hex, 0.5)]
        let cone = CAShapeLayer()
        let drawn = CGMutablePath()
        drawn.move(to: CGPoint(x: wide - mouth, y: box.height))
        drawn.addLine(to: CGPoint(x: wide + mouth, y: box.height))
        drawn.addLine(to: CGPoint(x: wide * 2, y: 0))
        drawn.addLine(to: CGPoint(x: 0, y: 0))
        drawn.closeSubpath()
        cone.path = drawn
        beam.mask = cone
        beam.opacity = 0
        s.root.addSublayer(beam)
        key(beam, "opacity", [0, 1, 0.6, 1, 0.75, 1], times: [0, 0.25, 0.4, 0.6, 0.8, 1], at: on, for: 0.5)
        key(beam, "transform.scale.x", [0.05, 1], at: on, for: 0.22)
        key(beam, "opacity", [1, 0], at: off, for: 0.12, fill: .forwards)

        // Rings of light run down it, wider as they go.
        for index in 0..<4 {
            let ring = CAShapeLayer()
            ring.bounds = CGRect(x: 0, y: 0, width: wide * 2, height: 26 * u)
            ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
            ring.fillColor = nil
            ring.strokeColor = ink(hex, 0.7)
            ring.lineWidth = 3 * u
            ring.position = CGPoint(x: rest.x, y: belly.y)
            ring.opacity = 0
            s.root.addSublayer(ring)
            let begins = on + 0.12 + 0.16 * Double(index)
            key(ring, "position.y", [belly.y, foot], at: begins, for: 0.5, timing: .easeIn)
            key(ring, "transform.scale.x", [mouth / max(wide, 1), 1], at: begins, for: 0.5, timing: .easeIn)
            key(ring, "opacity", [0, 0.9, 0], times: [0, 0.3, 1], at: begins, for: 0.5)
        }
        let motes = emitter(s, at: CGPoint(x: rest.x, y: foot), cells: [
            // Drawn up by a pull, not thrown: along a line an emitter does not throw the way a point does.
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 60, life: 0.8, speed: 14, side: 9, gravity: -900, u: u),
            bit(PortalSprite.spark, hex: hex, rate: 36, life: 0.7, speed: 14, side: 6, gravity: -1300, u: u),
        ])
        motes.emitterShape = .line
        motes.emitterSize = CGSize(width: wide * 1.5, height: 1)
        motes.zPosition = 1
        key(motes, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.85, 1], at: on, for: off - on, timing: .linear)

        let lowering = lowered - on - 0.04
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = belly
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: on + 0.04, for: 0.1)
        key(s.card, "position", [pt(belly), pt(CGPoint(x: rest.x, y: rest.y - 10 * u)), pt(rest)], times: [0, 0.8, 1], at: on + 0.04, for: lowering)
        key(s.card, "transform.scale", [0.06, 1.04, 1], times: [0, 0.8, 1], at: on + 0.04, for: lowering)
        key(s.card, "transform.rotation.z", [-0.1, 0.05, 0], at: on + 0.04, for: lowering + 0.14)
        scan(s, at: lowered - 0.2)
        ripple(s, at: rest, radius: 300 * u, hex: hex, begins: lowered - 0.08, to: 1.4)
    }

    /// The picture glows as if hot: fire colour over it, to be faded as it cools.
    private func heat(on s: PortalStage) -> CALayer {
        let made = CAGradientLayer()
        made.frame = CGRect(origin: .zero, size: s.cardSize)
        made.cornerRadius = 16 * s.u
        made.masksToBounds = true
        made.colors = [ink(0xE86A5C, 0.95), ink(0xFFB13B, 0.9), ink(0xFFE3AE, 0.85)]
        made.opacity = 0
        s.card.addSublayer(made)
        return made
    }

    /// The part of the picture the card shows: it fills its frame, so a side may be cut off.
    private func shown(_ s: PortalStage) -> CGRect {
        let wide = CGFloat(s.picture.width) / CGFloat(max(s.picture.height, 1))
        let frame = (s.cardSize.width - s.edge * 2) / max(s.cardSize.height - s.edge * 2, 1)
        return wide > frame
            ? CGRect(x: (1 - frame / wide) / 2, y: 0, width: frame / wide, height: 1)
            : CGRect(x: 0, y: (1 - wide / frame) / 2, width: 1, height: wide / frame)
    }

    // MARK: Warp jump

    /// The stars stretch into lines, a ship drops out of them with a flash and stops over the
    /// middle, lets the picture down from its hold in a beam, gathers itself and is gone to the
    /// right in a line of light.
    func warp(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let ship = PortalArt.layer("starship", width: 560 * u)
        let size = ship.bounds.size
        let hover = CGPoint(x: rest.x, y: rest.y + s.cardSize.height / 2 + 44 * u + size.height / 2)
        let arrives = 0.9, bay = 1.2, lowered = 1.95, charge = 2.1, jumps = 2.4

        stars(s, from: 0, until: s.leave, falling: 40)
        let glow = light(s, at: hover, side: 900 * u, inner: 0x56C2FF, outer: 0x2F8FCC)
        key(glow, "opacity", [0, 1, 0], times: [0, 0.7, 1], at: 0, for: arrives + 0.4)
        key(glow, "transform.scale", [0.2, 1], at: 0, for: arrives)
        spokes(s, at: hover, from: 0.02, lasting: 0.45, repeats: 2)

        // Out of the warp: from a point to its full size, a little past it, and everything jolts.
        flash(s, at: arrives - 0.04, strength: 0.25)
        shock(s, at: hover, hex: 0x56C2FF, begins: arrives - 0.04, to: 620 * u)
        flare(s, at: hover, hex: 0x56C2FF, begins: arrives - 0.05, size: 1.3)
        shake(s, at: arrives - 0.02, strength: 14, lasting: 0.5)
        embers(s, at: hover, hex: 0x56C2FF, begins: arrives, lasting: 0.3)

        lower(s, from: CGPoint(x: hover.x, y: hover.y - size.height * 0.2), mouth: 36 * u, hex: 0xBFE6FF, on: bay, lowered: lowered, off: charge - 0.05)

        // The light of its engine, behind it: it faces right.
        let engine = CAGradientLayer()
        engine.bounds = CGRect(x: 0, y: 0, width: size.width * 0.6, height: size.height * 0.3)
        engine.anchorPoint = CGPoint(x: 1, y: 0.5)
        engine.position = CGPoint(x: size.width * 0.04, y: size.height * 0.52)
        engine.startPoint = CGPoint(x: 0, y: 0.5)
        engine.endPoint = CGPoint(x: 1, y: 0.5)
        engine.colors = [ink(0x56C2FF, 0), ink(0x56C2FF, 0.9), ink(0xF4F7FA)]
        engine.locations = [0, 0.7, 1]
        engine.cornerRadius = size.height * 0.15
        // Soft at its edges and its far end, like light and not like a bar.
        let soft = CALayer()
        soft.contents = PortalSprite.spark
        soft.frame = CGRect(x: 0, y: -engine.bounds.height * 0.25, width: engine.bounds.width * 1.7, height: engine.bounds.height * 1.5)
        engine.mask = soft
        ship.addSublayer(engine)
        loop(engine, "transform.scale.x", [1, 0.7, 1.1, 0.8, 1], at: 0, for: 0.13, count: 40)
        key(engine, "transform.scale.y", [1, 2.4], at: charge, for: jumps - charge)

        ship.position = hover
        ship.opacity = 0
        s.root.addSublayer(ship)
        key(ship, "opacity", [0, 1], at: arrives - 0.05, for: 0.06)
        key(ship, "transform.scale", [0.02, 1.15, 1], times: [0, 0.7, 1], at: arrives - 0.05, for: 0.3)
        key(ship, "transform.translation.y", [0, 5 * u, 0, -5 * u, 0], at: arrives + 0.25, for: charge - arrives - 0.25, timing: .easeInEaseOut)

        // It draws back, and is gone.
        key(ship, "transform.scale.x", [1, 0.86, 2.6], times: [0, 0.75, 1], at: charge, for: jumps - charge + 0.08, fill: .forwards)
        key(ship, "position.x", [hover.x, hover.x - 26 * u, s.width + size.width * 2], times: [0, 0.75, 1], at: charge, for: jumps - charge + 0.08, timing: .easeIn)
        key(ship, "opacity", [1, 0], at: jumps + 0.06, for: 0.04, fill: .forwards)
        let streak = CAGradientLayer()
        streak.frame = CGRect(x: hover.x, y: hover.y - 5 * u, width: s.width - hover.x + 40 * u, height: 10 * u)
        streak.startPoint = CGPoint(x: 0, y: 0.5)
        streak.endPoint = CGPoint(x: 1, y: 0.5)
        streak.colors = [ink(0x56C2FF, 0), ink(0xF4F7FA, 0.95)]
        streak.opacity = 0
        s.root.addSublayer(streak)
        key(streak, "opacity", [0, 1, 0], times: [0, 0.15, 1], at: jumps, for: 0.6)
        key(streak, "transform.scale.y", [1, 3, 0.2], times: [0, 0.15, 1], at: jumps, for: 0.6)
        flare(s, at: CGPoint(x: hover.x + size.width / 2, y: hover.y), hex: 0x56C2FF, begins: jumps - 0.02, size: 0.9)
        shake(s, at: jumps, strength: 10, lasting: 0.4)
        rush(s, count: 16, from: jumps - 0.05, spaced: 0.02, rightward: true)

        settle(s, landed: lowered + 0.08)
    }

    // MARK: Saucer

    /// A saucer wobbles in on a wavy line with its lamps running, pulls the picture down out of
    /// itself in a beam, tips, and is a point of light going away, with a ring where it was.
    func saucer(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let craft = PortalArt.layer("saucer", width: 470 * u)
        let size = craft.bounds.size
        let hover = CGPoint(x: rest.x, y: rest.y + s.cardSize.height / 2 + 48 * u + size.height / 2)
        let from = CGPoint(x: -size.width, y: s.height * 0.7)
        let enters = 0.15, flying = 1.0
        let arrived = enters + flying
        let beamOn = arrived + 0.05, lowered = beamOn + 0.7
        let off = lowered + 0.12, leaves = off + 0.12, gone = leaves + 0.4
        let mint: UInt32 = 0x8CF5B5

        stars(s, from: 0, until: s.leave, falling: 50)
        let steps = 44
        let way: [CGPoint] = (0...steps).map { step in
            let e = 1 - pow(1 - CGFloat(step) / CGFloat(steps), 2.2)
            return CGPoint(x: from.x + (hover.x - from.x) * e, y: from.y + (hover.y - from.y) * e + sin(e * CGFloat.pi * 3) * 70 * u * (1 - e))
        }
        let hum = light(s, at: from, side: 520 * u, inner: mint, outer: 0x56C2FF)
        key(hum, "position", way.map(pt), at: enters, for: flying, timing: .linear)
        key(hum, "opacity", [0, 0.8], at: enters, for: 0.3)
        key(hum, "opacity", [0.8, 0], at: leaves, for: 0.2, fill: .forwards)

        lower(s, from: CGPoint(x: hover.x, y: hover.y - size.height * 0.34), mouth: 58 * u, hex: mint, on: beamOn, lowered: lowered, off: off)


        craft.position = from
        s.root.addSublayer(craft)
        key(craft, "position", way.map(pt), at: enters, for: flying, timing: .linear)
        key(craft, "transform.rotation.z", [-0.3, 0.22, -0.14, 0.07, 0], at: enters, for: flying + 0.2, timing: .linear)
        key(craft, "transform.translation.y", [0, 6 * u, 0, -6 * u, 0], at: arrived, for: leaves - arrived, timing: .easeInEaseOut)

        let away = CGPoint(x: s.width * 0.9, y: s.height + size.height)
        key(craft, "transform.rotation.z", [0, -0.35], at: leaves - 0.1, for: 0.15, fill: .forwards)
        key(craft, "position", [pt(hover), pt(CGPoint(x: hover.x - 30 * u, y: hover.y - 12 * u)), pt(away)], times: [0, 0.3, 1], at: leaves, for: gone - leaves, timing: .easeIn, fill: .forwards)
        key(craft, "transform.scale", [1, 1, 0.1], times: [0, 0.3, 1], at: leaves, for: gone - leaves, timing: .easeIn, fill: .forwards)
        ripple(s, at: hover, radius: 220 * u, hex: mint, begins: leaves + 0.1, to: 1.8)
        shock(s, at: hover, hex: mint, begins: leaves + 0.1, to: 420 * u)
        flare(s, at: hover, hex: mint, begins: leaves + 0.08, size: 0.8)
        shake(s, at: leaves + 0.1, strength: 8, lasting: 0.35)
        embers(s, at: hover, hex: mint, begins: leaves + 0.1, lasting: 0.3, under: s.card)

        settle(s, landed: lowered + 0.08)
    }

    // MARK: Black hole

    /// A black disc opens in the middle with a belt of dots turning round it, and rings of dots
    /// fall into it. The picture comes out of it in a spiral, thin as a thread, takes its own
    /// shape with a snap, and the hole closes on itself with a ring of light.
    func hole(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let opens = 0.1, born = 1.0, formed = 1.75, closes = 1.85

        stars(s, from: 0, until: s.leave, falling: 30)
        shake(s, at: 0.3, strength: 5, lasting: 1.3)
        let halo = light(s, at: rest, side: 1100 * u, inner: 0xFFB13B, outer: 0xE86A5C)
        key(halo, "opacity", [0, 0.9], at: opens, for: 0.5)
        key(halo, "transform.scale", [0.2, 1], at: opens, for: 0.7)
        key(halo, "opacity", [0.9, 0], at: closes, for: 0.3, fill: .forwards)

        // The hole: a disc of hot gas that turns, a wider and fainter one under it that turns slower,
        // and the dark in the middle.
        let hole = CALayer()
        hole.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
        hole.position = rest
        let centre = CGPoint(x: 5, y: 5)
        let outer = PortalArt.layer("blackhole", width: 1180 * u)
        outer.position = centre
        outer.opacity = 0.4
        hole.addSublayer(outer)
        loop(outer, "transform.rotation.z", [0, -CGFloat.pi * 2], at: 0, for: 5.5, count: 2)
        let dark = CALayer()
        dark.bounds = CGRect(x: 0, y: 0, width: 230 * u, height: 230 * u)
        dark.cornerRadius = 115 * u
        dark.position = centre
        dark.backgroundColor = ink(0x000000)
        dark.shadowColor = ink(0x000000)
        dark.shadowOpacity = 1
        dark.shadowRadius = 14 * u
        dark.shadowOffset = .zero
        dark.shadowPath = CGPath(ellipseIn: dark.bounds, transform: nil)
        hole.addSublayer(dark)
        let gas = PortalArt.layer("blackhole", width: 760 * u)
        gas.position = centre
        hole.addSublayer(gas)
        loop(gas, "transform.rotation.z", [0, -CGFloat.pi * 2], at: 0, for: 2.2, count: 3)
        s.root.addSublayer(hole)
        key(hole, "transform.scale", [0.001, 1.1, 1], times: [0, 0.7, 1], at: opens, for: 0.6)
        key(hole, "transform.scale", [1, 1.05, 1, 1.05, 1], at: opens + 0.6, for: closes - opens - 0.6, fill: .forwards)
        key(hole, "transform.scale", [1, 1.2, 0.001], times: [0, 0.3, 1], at: closes, for: 0.3, timing: .easeIn, fill: .forwards)

        // What falls in: sparks from all round, drawn to the middle.
        let infall = emitter(s, at: rest, cells: [
            bit(PortalSprite.spark, hex: 0xFFE3AE, rate: 150, life: 0.75, speed: -640, side: 8, spread: 0.3, u: u),
            bit(PortalSprite.spark, hex: 0x56C2FF, rate: 70, life: 0.75, speed: -640, side: 7, spread: 0.3, u: u),
        ], glow: true)
        infall.emitterShape = .circle
        infall.emitterMode = .outline
        infall.emitterSize = CGSize(width: 520 * u, height: 520 * u)
        // Under the hole, so that the dark in the middle takes them.
        s.root.insertSublayer(infall, below: hole)
        key(infall, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.9, 1], at: opens + 0.2, for: closes - opens - 0.3, timing: .linear)

        // The picture: out on a spiral and back to the middle, a thread that fills out into itself.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        var places: [NSValue] = [], shapes: [NSValue] = []
        for step in 0...48 {
            let e = 1 - pow(1 - CGFloat(step) / 48, 1.8)
            let angle = (1 - e) * CGFloat.pi * 3.5
            let reach = sin(e * CGFloat.pi) * 190 * u
            places.append(pt(CGPoint(x: rest.x + cos(angle) * reach, y: rest.y + sin(angle) * reach)))
            var made = CATransform3DMakeRotation(angle, 0, 0, 1)
            made = CATransform3DScale(made, 0.06 + 1.5 * sin(e * CGFloat.pi) * (1 - e) + 0.94 * e * e, 0.04 + 0.96 * e * e * e, 1)
            shapes.append(NSValue(caTransform3D: made))
        }
        key(s.card, "opacity", [0, 1], at: born, for: 0.12)
        key(s.card, "position", places, at: born, for: formed - born, timing: .linear)
        key(s.card, "transform", shapes, at: born, for: formed - born, timing: .linear)
        key(s.card, "transform.scale", [1.14, 0.97, 1], times: [0, 0.6, 1], at: formed, for: 0.22, fill: .forwards)

        flash(s, at: formed - 0.02, strength: 0.22)
        flare(s, at: rest, hex: 0xFFE3AE, begins: formed - 0.02, size: 1.2)
        shake(s, at: formed, strength: 13, lasting: 0.5)
        shock(s, at: rest, hex: 0xFFB13B, begins: closes, to: 640 * u)
        embers(s, at: rest, hex: 0xFFB13B, begins: closes, lasting: 0.4, under: s.card)
        burst(s, at: rest, count: 18, from: 160 * u, to: 520 * u, dot: 12 * u, hex: 0xF4F7FA, begins: closes + 0.02, lasting: 0.6, under: s.card)

        settle(s, landed: formed + 0.12)
    }

    // MARK: Satellite

    /// A satellite drifts in at the upper right, folds out its panels, charges, and draws the
    /// picture with a ray, from the top down, with sparks where the ray touches.
    func satellite(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let tall = s.cardSize.height, broad = s.cardSize.width
        let station = CGPoint(x: rest.x + 430 * u, y: rest.y + 250 * u)
        let from = CGPoint(x: s.width + 200 * u, y: s.height + 100 * u)
        let enters = 0.1, parked = 0.7, open = 1.0, fires = 1.2, drawn = 2.3

        stars(s, from: 0, until: s.leave, falling: 30)

        // The picture is there from the first; a cover over it is drawn back from the top as the ray writes.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        let margin = 60 * u
        let cover = CALayer()
        cover.backgroundColor = NSColor.black.cgColor
        cover.anchorPoint = CGPoint(x: 0.5, y: 1)
        cover.position = CGPoint(x: broad / 2, y: tall + margin)
        cover.bounds = CGRect(x: 0, y: 0, width: broad + margin * 2, height: 0)
        s.card.mask = cover
        s.root.addSublayer(s.card)
        key(cover, "bounds.size.height", [0, tall + margin * 2], at: fires, for: drawn - fires, timing: .linear)

        // Where the ray touches: across and back, sixteen times on the way down.
        let targets: [CGPoint] = (0...64).map { step in
            let t = CGFloat(step) / 64
            return CGPoint(x: rest.x + sin(t * 16 * CGFloat.pi) * broad / 2, y: rest.y + tall / 2 - t * tall)
        }
        let ray = CALayer()
        ray.bounds = CGRect(x: 0, y: 0, width: 1, height: max(5 * u, 1))
        ray.anchorPoint = CGPoint(x: 0, y: 0.5)
        ray.position = station
        ray.backgroundColor = ink(0xE86A5C)
        ray.opacity = 0
        s.root.addSublayer(ray)
        let aims: [NSValue] = targets.map { target in
            let dx = target.x - station.x, dy = target.y - station.y
            var made = CATransform3DMakeRotation(atan2(dy, dx), 0, 0, 1)
            made = CATransform3DScale(made, hypot(dx, dy), 1, 1)
            return NSValue(caTransform3D: made)
        }
        key(ray, "transform", aims, at: fires, for: drawn - fires, timing: .linear)
        key(ray, "opacity", [0, 1], at: fires, for: 0.04)
        key(ray, "opacity", [1, 0], at: drawn, for: 0.08, fill: .forwards)
        let tip = emitter(s, at: targets[0], cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 160, life: 0.4, speed: 200, side: 7, gravity: 500, spin: 5, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 90, life: 0.3, speed: 150, side: 5, gravity: 400, spin: 5, u: u),
        ], glow: true)
        key(tip, "emitterPosition", targets.map(pt), at: fires, for: drawn - fires, timing: .linear)
        key(tip, "birthRate", [0, 1, 1, 0], times: [0, 0.02, 0.98, 1], at: fires, for: drawn - fires, timing: .linear)
        let spot = light(s, at: targets[0], side: 120 * u, inner: 0xFFFFFF, outer: 0xE86A5C)
        key(spot, "position", targets.map(pt), at: fires, for: drawn - fires, timing: .linear)
        key(spot, "opacity", [0, 1], at: fires, for: 0.05)
        key(spot, "opacity", [1, 0], at: drawn, for: 0.1, fill: .forwards)

        // The satellite. It comes folded: only its body shows, and then the panels run out to both sides.
        let craft = PortalArt.layer("satellite", width: 460 * u)
        let shutter = CALayer()
        shutter.backgroundColor = NSColor.black.cgColor
        shutter.frame = craft.bounds
        craft.mask = shutter
        key(shutter, "transform.scale.x", [0.27, 1.04, 1], times: [0, 0.8, 1], at: parked, for: open - parked)
        craft.position = from
        s.root.addSublayer(craft)
        key(craft, "position", [pt(from), pt(station)], at: enters, for: parked - enters)
        key(craft, "transform.rotation.z", [0.6, -0.1], at: enters, for: parked - enters)
        key(craft, "position", [pt(station), pt(CGPoint(x: s.width + 300 * u, y: station.y + 160 * u))], at: drawn + 0.35, for: 0.7, timing: .easeIn, fill: .forwards)

        let charge = light(s, at: station, side: 300 * u, inner: 0xFFFFFF, outer: 0xE86A5C)
        key(charge, "opacity", [0, 1], at: open, for: fires - open)
        key(charge, "transform.scale", [0.2, 1], at: open, for: fires - open)
        key(charge, "opacity", [1, 0], at: drawn, for: 0.15, fill: .forwards)
        ripple(s, at: station, radius: 110 * u, hex: 0xE86A5C, begins: fires - 0.05, to: 1.6)

        flare(s, at: rest, hex: 0xE86A5C, begins: drawn, size: 0.9)
        shake(s, at: drawn, strength: 6, lasting: 0.3)
        ripple(s, at: rest, radius: 320 * u, hex: 0xF4F7FA, begins: drawn, to: 1.5)
        embers(s, at: rest, hex: 0xFFB13B, begins: drawn, lasting: 0.25, under: s.card)

        settle(s, landed: drawn + 0.1)
    }

    // MARK: Lightning

    /// Dark and cloud come over the top of the screen, with rain. Two bolts strike to the sides;
    /// the third strikes the middle, and the picture is where it hit, with light running round
    /// its edge. Only that last one lights the whole screen.
    func lightning(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let strikes: [(at: Double, x: CGFloat, y: CGFloat)] = [(0.75, -330, -140), (1.2, 300, -60), (1.65, 0, 0)]
        let hit = strikes[2].at

        let dark = CALayer()
        dark.frame = CGRect(x: 0, y: 0, width: s.width, height: s.height)
        dark.backgroundColor = ink(0x05060A)
        dark.opacity = 0
        s.root.addSublayer(dark)
        key(dark, "opacity", [0, 0.35], at: 0, for: 0.6)
        key(dark, "opacity", [0.35, 0], at: hit + 0.5, for: 0.8, fill: .forwards)

        let rain = emitter(s, at: CGPoint(x: s.width / 2, y: s.height), cells: [
            // It falls by a pull, not by a throw.
            bit(PortalSprite.streak, hex: 0xBFE6FF, alpha: 0.85, rate: 260, life: 0.85, speed: 0, side: 34, gravity: 2600, u: u),
        ])
        rain.emitterShape = .line
        rain.emitterSize = CGSize(width: s.width, height: 1)
        key(rain, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: 0.35, for: hit + 0.55, timing: .linear)

        for index in 0..<9 {
            let bank = PortalArt.layer("cloud", width: (420 + CGFloat(index % 3) * 100) * u)
            // Every other one is turned round, so that no two look the same.
            if index % 2 == 1 { bank.transform = CATransform3DMakeScale(-1, 1, 1) }
            bank.position = CGPoint(
                x: s.width * (0.02 + 0.96 * CGFloat((index * 4) % 9) / 8),
                y: s.height - bank.bounds.height * (0.02 + 0.1 * CGFloat(index % 3))
            )
            bank.opacity = 0
            s.root.addSublayer(bank)
            let side: CGFloat = index % 2 == 0 ? -1 : 1
            key(bank, "transform.translation.x", [side * 500 * u, 0], at: 0.03 * Double(index), for: 0.7)
            key(bank, "opacity", [0, 0.95], at: 0.03 * Double(index), for: 0.4)
            key(bank, "transform.translation.x", [0, -side * 40 * u], at: 0.75, for: 2.0, timing: .linear, fill: .forwards)
            key(bank, "opacity", [0.95, 0], at: hit + 0.7, for: 0.7, fill: .forwards)
        }

        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: hit - 0.02, for: 0.05)
        key(s.card, "transform.scale", [1.3, 0.96, 1], times: [0, 0.6, 1], at: hit - 0.02, for: 0.3)

        for (index, strike) in strikes.enumerated() {
            let last = index == strikes.count - 1
            let ground = CGPoint(x: rest.x + strike.x * u, y: rest.y + strike.y * u)
            let top = CGPoint(x: ground.x + CGFloat((index * 97) % 160 - 80) * u, y: s.height)
            // A bolt is a line with corners, and a branch off the middle of it.
            var corners: [CGPoint] = [top]
            let joints = 9
            for joint in 1...joints {
                let t = CGFloat(joint) / CGFloat(joints)
                let swing = joint == joints ? 0 : CGFloat(((index * 31 + joint * 53) % 90) - 45) * 1.4 * u
                corners.append(CGPoint(x: top.x + (ground.x - top.x) * t + swing, y: top.y + (ground.y - top.y) * t))
            }
            let drawn = CGMutablePath()
            drawn.addLines(between: corners)
            let fork = corners[4], lean: CGFloat = index % 2 == 0 ? 1 : -1
            drawn.addLines(between: [
                fork,
                CGPoint(x: fork.x + lean * 70 * u, y: fork.y - 60 * u),
                CGPoint(x: fork.x + lean * 60 * u, y: fork.y - 130 * u),
                CGPoint(x: fork.x + lean * 130 * u, y: fork.y - 190 * u),
            ])
            let coats: [(width: CGFloat, hex: UInt32, alpha: CGFloat)] = [(22, 0x56C2FF, 0.35), (9, 0xBFE6FF, 0.8), (3.5, 0xFFFFFF, 1)]
            for coat in coats {
                let bolt = CAShapeLayer()
                bolt.path = drawn
                bolt.fillColor = nil
                bolt.strokeColor = ink(coat.hex, coat.alpha)
                bolt.lineWidth = coat.width * u
                bolt.lineJoin = .round
                bolt.lineCap = .round
                bolt.opacity = 0
                s.root.addSublayer(bolt)
                key(bolt, "strokeEnd", [0, 1], at: strike.at - 0.06, for: 0.06, timing: .linear)
                key(bolt, "opacity", [0, 1, 0.3, 1, 0], times: [0, 0.15, 0.4, 0.55, 1], at: strike.at - 0.06, for: 0.42)
            }
            let glare = light(s, at: ground, side: (last ? 900 : 480) * u, inner: 0xFFFFFF, outer: 0x56C2FF)
            key(glare, "opacity", [0, 1, 0], times: [0, 0.15, 1], at: strike.at - 0.02, for: 0.45)
            burst(s, at: ground, count: 10, from: 10 * u, to: (last ? 360 : 200) * u, dot: 8 * u, hex: 0xBFE6FF, begins: strike.at, lasting: 0.4, under: s.card)
            shake(s, at: strike.at, strength: last ? 16 : 6, lasting: last ? 0.55 : 0.25)
            if !last {
                let scorch = emitter(s, at: ground, cells: [
                    smoke(hex: 0x8C96AA, alpha: 0.16, rate: 160, life: 0.8, speed: 120, side: 56, toward: CGFloat.pi / 2, spread: 2.2, u: u),
                ])
                puff(scorch, at: strike.at, lasting: 0.1)
            }
        }
        flash(s, at: hit - 0.03, strength: 0.28)
        shock(s, at: rest, hex: 0xBFE6FF, begins: hit, to: 600 * u)
        flare(s, at: rest, hex: 0x56C2FF, begins: hit - 0.03, size: 1.3)
        embers(s, at: rest, hex: 0xBFE6FF, begins: hit, lasting: 0.4, under: s.card)

        // What is left of it runs round the edge of the picture.
        for index in 0..<2 {
            let arc = CAShapeLayer()
            arc.frame = CGRect(x: -8 * u, y: -8 * u, width: s.cardSize.width + 16 * u, height: s.cardSize.height + 16 * u)
            arc.path = CGPath(roundedRect: arc.bounds, cornerWidth: 20 * u, cornerHeight: 20 * u, transform: nil)
            arc.fillColor = nil
            arc.strokeColor = ink(index == 0 ? 0xFFFFFF : 0x56C2FF)
            arc.lineWidth = (index == 0 ? 3 : 6) * u
            arc.lineDashPattern = [NSNumber(value: Double(46 * u)), NSNumber(value: Double(150 * u))]
            arc.opacity = 0
            s.card.addSublayer(arc)
            key(arc, "lineDashPhase", [0, (index == 0 ? -900 : 900) * u], at: hit, for: 1.1, timing: .linear)
            key(arc, "opacity", [0, 1, 0.3, 1, 0.5, 1, 0], times: [0, 0.1, 0.25, 0.4, 0.6, 0.8, 1], at: hit, for: 1.1)
        }

        settle(s, landed: hit + 0.3)
    }

    // MARK: Volcano

    /// The screen rumbles and a hill comes up at its foot, glowing at the top. It goes off: a
    /// fountain of fire, and the picture thrown up out of it, turning, hot. It comes down onto
    /// its place and cools to its own colours while ash falls.
    func volcano(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let erupts = 0.8, landed = 1.7
        let hill = PortalArt.layer("volcano", width: 620 * u)
        // Its mouth is a little under its top.
        let rim = CGPoint(x: rest.x, y: hill.bounds.height * 0.84)

        shake(s, at: 0.05, strength: 6, lasting: 0.8)
        let glow = light(s, at: CGPoint(x: rest.x, y: 0), side: 1500 * u, inner: 0xFFB13B, outer: 0xE86A5C)
        key(glow, "opacity", [0, 0.7, 1, 0.5], times: [0, 0.3, 0.45, 1], at: 0, for: 2.2)
        key(glow, "opacity", [0.5, 0], at: s.leave - 0.3, for: 0.5, fill: .forwards)

        let fumes = emitter(s, at: rim, cells: [
            smoke(hex: 0x8C96AA, alpha: 0.3, rate: 30, life: 1.4, speed: 120, side: 120, toward: CGFloat.pi / 2, spread: 0.6, u: u),
        ])
        key(fumes, "birthRate", [0, 1, 1, 0.4, 0], times: [0, 0.1, 0.3, 0.6, 1], at: 0.2, for: landed + 0.7, timing: .linear)

        let fountain = emitter(s, at: rim, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 520, life: 1.1, speed: 1500, side: 14, gravity: 1900, spin: 6, toward: CGFloat.pi / 2, spread: 0.42, u: u),
            bit(PortalSprite.spark, hex: 0xE86A5C, rate: 380, life: 1.2, speed: 1300, side: 16, gravity: 1800, spin: 6, toward: CGFloat.pi / 2, spread: 0.6, u: u),
            bit(PortalSprite.spark, hex: 0xFFE3AE, rate: 260, life: 0.8, speed: 1700, side: 9, gravity: 2000, spin: 6, toward: CGFloat.pi / 2, spread: 0.3, u: u),
            bit(PortalSprite.disc, hex: 0xFFB13B, alpha: 0.3, rate: 60, life: 0.5, speed: 700, side: 170, toward: CGFloat.pi / 2, spread: 0.3, u: u),
        ], glow: true)
        key(fountain, "birthRate", [0, 1, 1, 0.25, 0.1, 0], times: [0, 0.04, 0.3, 0.5, 0.8, 1], at: erupts, for: 1.6, timing: .linear)

        // The picture: up out of the mouth, past its place, and down onto it.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rim
        s.card.opacity = 0
        let hot = heat(on: s)
        let peak = rest.y + 190 * u
        let flight: [CGPoint] = (0...40).map { step in
            let t = CGFloat(step) / 40
            let y = t < 0.6 ? rim.y + (peak - rim.y) * (1 - pow(1 - t / 0.6, 2)) : peak - (peak - rest.y) * pow((t - 0.6) / 0.4, 2)
            return CGPoint(x: rest.x + sin(t * CGFloat.pi) * 40 * u, y: y)
        }
        let flying = landed - erupts - 0.02
        let sparks = emitter(s, at: rim, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 140, life: 0.8, speed: 90, side: 9, gravity: 500, spin: 4, u: u),
            bit(PortalSprite.spark, hex: 0xE86A5C, rate: 80, life: 0.9, speed: 70, side: 12, gravity: 450, spin: 4, u: u),
        ], glow: true)
        key(sparks, "emitterPosition", flight.map(pt), at: erupts + 0.02, for: flying, timing: .linear)
        key(sparks, "birthRate", [0, 1, 1, 0], times: [0, 0.03, 0.9, 1], at: erupts + 0.02, for: flying + 0.3, timing: .linear)
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: erupts + 0.02, for: 0.06)
        key(s.card, "position", flight.map(pt), at: erupts + 0.02, for: flying, timing: .linear)
        key(s.card, "transform.scale", [0.15, 1.05, 1], times: [0, 0.6, 1], at: erupts + 0.02, for: flying)
        key(s.card, "transform.rotation.z", [-CGFloat.pi * 3, 0], at: erupts + 0.02, for: flying + 0.07)
        key(hot, "opacity", [1, 1, 0], times: [0, 0.35, 1], at: erupts, for: 1.9)

        // The hill stands on the foot of the screen, in front of what comes out of it. It goes once
        // the picture is up, so that the words under the picture are clear of it.
        hill.anchorPoint = CGPoint(x: 0.5, y: 0)
        hill.position = CGPoint(x: rest.x, y: -4 * u)
        s.root.addSublayer(hill)
        key(hill, "transform.translation.y", [-hill.bounds.height - 20 * u, 0], at: 0.05, for: 0.6)
        key(hill, "transform.translation.y", [0, -hill.bounds.height - 20 * u], at: landed + 0.9, for: 0.6, timing: .easeIn, fill: .forwards)
        let pool = light(s, at: rim, side: 360 * u, inner: 0xFFE3AE, outer: 0xFFB13B)
        key(pool, "opacity", [0, 1], at: 0.4, for: 0.3)
        key(pool, "opacity", [1, 0], at: landed + 0.9, for: 0.3, fill: .forwards)

        flash(s, at: erupts, strength: 0.2)
        shake(s, at: erupts, strength: 15, lasting: 0.8)
        shock(s, at: rim, hex: 0xFFB13B, begins: erupts, to: 700 * u)
        flare(s, at: rim, hex: 0xFFB13B, begins: erupts - 0.02, size: 1.2)
        burst(s, at: rim, count: 9, from: 40 * u, to: 700 * u, dot: 16 * u, hex: 0xE86A5C, begins: erupts + 0.02, lasting: 0.8)
        ripple(s, at: rest, radius: 300 * u, hex: 0xFFB13B, begins: landed - 0.04, to: 1.5)
        shake(s, at: landed, strength: 6, lasting: 0.3)

        let ash = emitter(s, at: CGPoint(x: s.width / 2, y: s.height + 20 * u), cells: [
            bit(PortalSprite.spark, hex: 0x8C96AA, alpha: 0.7, rate: 70, life: 2.2, speed: 0, side: 6, gravity: 420, spin: 2, u: u),
            bit(PortalSprite.spark, hex: 0xC9D0DC, alpha: 0.6, rate: 40, life: 2.4, speed: 0, side: 4, gravity: 300, spin: 2, u: u),
        ])
        ash.emitterShape = .line
        ash.emitterSize = CGSize(width: s.width, height: 1)
        key(ash, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: erupts + 0.3, for: s.leave - erupts - 0.6, timing: .linear)

        settle(s, landed: landed + 0.05)
    }

    // MARK: Tornado

    /// A funnel of turning dots comes over from the left, bending as it goes, with dust and
    /// things flying off it. The picture is in it, spinning; the funnel stops over the middle,
    /// lets the picture drop into its place, and goes off to the right.
    func tornado(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let base = rest.y - 340 * u
        let enters = 0.1, centred = 1.2, drops = 1.65, leaves = 1.85, gone = 2.7
        func middle(_ time: Double) -> CGFloat {
            if time <= centred {
                let e = 1 - pow(1 - CGFloat(max(time - enters, 0) / (centred - enters)), 2)
                return -300 * u + (rest.x + 300 * u) * e
            }
            if time <= leaves { return rest.x }
            let t = CGFloat(min((time - leaves) / (gone - leaves), 1))
            return rest.x + (s.width + 400 * u - rest.x) * t * t
        }
        let steps = 90
        let span = gone - enters
        let xs: [CGFloat] = (0...steps).map { middle(enters + span * Double($0) / Double(steps)) }
        let ground: [NSValue] = xs.map { pt(CGPoint(x: $0, y: base + 40 * u)) }

        shake(s, at: 0.4, strength: 5, lasting: 1.6)
        let dust = emitter(s, at: CGPoint(x: xs[0], y: base + 40 * u), cells: [
            smoke(hex: 0xC9D0DC, alpha: 0.25, rate: 40, life: 1.1, speed: 160, side: 130, toward: CGFloat.pi / 2, spread: 2.4, u: u),
        ])

        // The funnel stands on its foot, and sways and churns as it goes.
        let funnel = PortalArt.layer("tornado", width: 500 * u)
        funnel.anchorPoint = CGPoint(x: 0.42, y: 0.03)
        funnel.position = CGPoint(x: xs[0], y: base)
        s.root.addSublayer(funnel)
        key(funnel, "position.x", xs, at: enters, for: span, timing: .linear)
        key(funnel, "opacity", [1, 0], at: gone - 0.3, for: 0.3, fill: .forwards)
        loop(funnel, "transform.rotation.z", [-0.07, 0.06, -0.07], at: 0, for: 0.8, count: 6)
        loop(funnel, "transform.scale.x", [1, 0.9, 1.07, 1], at: 0, for: 0.3, count: 16)

        let debris = emitter(s, at: CGPoint(x: xs[0], y: base + 40 * u), cells: [
            // Thrown out and pulled up.
            bit(PortalSprite.spark, hex: 0x8C96AA, rate: 120, life: 0.9, speed: 380, side: 10, gravity: -500, spin: 8, u: u),
            bit(PortalSprite.spark, hex: 0xDDE2EA, rate: 80, life: 0.8, speed: 300, side: 7, gravity: -400, spin: 8, u: u),
            bit(PortalSprite.spark, hex: 0xE08A1C, rate: 40, life: 1.0, speed: 420, side: 12, gravity: -450, spin: 8, u: u),
        ])
        for source in [dust, debris] {
            key(source, "emitterPosition", ground, at: enters, for: span, timing: .linear)
            key(source, "birthRate", [0, 1, 1, 0], times: [0, 0.05, 0.9, 1], at: enters, for: span, timing: .linear)
        }

        // The picture rides in it: round the middle of the funnel, nearer and nearer, turning all the way.
        let caught = 0.35
        let riding = drops - caught
        var places: [NSValue] = [], turns: [NSValue] = []
        for step in 0...60 {
            let t = CGFloat(step) / 60
            let e = 1 - pow(1 - t, 2)
            let round = t * CGFloat.pi * 7
            let x = middle(caught + riding * Double(t)) + cos(round) * 90 * u * (1 - t)
            let y = rest.y - 200 * u * (1 - t) + sin(t * CGFloat.pi) * 110 * u
            places.append(pt(CGPoint(x: x, y: y)))
            var made = CATransform3DMakeRotation(0.3 * (1 - e), 0, 0, 1)
            made = CATransform3DRotate(made, CGFloat.pi * 8 * (1 - e), 0, 1, 0)
            made = CATransform3DScale(made, 0.35 + 0.65 * e, 0.35 + 0.65 * e, 1)
            turns.append(NSValue(caTransform3D: made))
        }
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        space(s, around: rest).addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: caught, for: 0.15)
        key(s.card, "position", places, at: caught, for: riding, timing: .linear)
        key(s.card, "transform", turns, at: caught, for: riding, timing: .linear)

        ripple(s, at: rest, radius: 300 * u, hex: 0xF4F7FA, begins: drops - 0.03, to: 1.5)
        shake(s, at: drops, strength: 6, lasting: 0.3)
        burst(s, at: rest, count: 14, from: 150 * u, to: 420 * u, dot: 10 * u, hex: 0xDDE2EA, begins: drops, lasting: 0.5, under: s.card.superlayer)
        rush(s, count: 12, from: leaves, spaced: 0.03, rightward: true)

        settle(s, landed: drops + 0.08)
    }

    // MARK: Hologram

    /// A projector comes up under the middle and lights. A line of light builds the picture
    /// above it from the bottom up, blue and lined and not quite steady; it breaks up for a
    /// moment, and then it is solid.
    func hologram(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let tall = s.cardSize.height, broad = s.cardSize.width
        let blue: UInt32 = 0x56C2FF
        let lens = CGPoint(x: rest.x, y: rest.y - tall / 2 - 150 * u)
        let lights = 0.35, builds = 0.55, built = 1.5, breaks = 1.62, solid = 1.98

        let base = PortalArt.layer("projector", width: 300 * u)
        // Its lens is on its top face.
        base.position = CGPoint(x: lens.x, y: lens.y - base.bounds.height * 0.2)
        s.root.addSublayer(base)
        let sunk = -(lens.y + 20 * u)
        key(base, "transform.translation.y", [sunk, 0], at: 0.02, for: 0.32)
        key(base, "transform.translation.y", [0, sunk], at: s.leave - 0.5, for: 0.4, timing: .easeIn, fill: .forwards)


        // The light it throws: narrow at the lens, as wide as the picture above.
        let box = CGRect(x: rest.x - broad * 0.6, y: lens.y, width: broad * 1.2, height: rest.y + tall / 2 - lens.y)
        let beam = CAGradientLayer()
        beam.frame = box
        beam.colors = [ink(blue, 0.45), ink(blue, 0.04)]
        let cone = CAShapeLayer()
        let drawn = CGMutablePath()
        drawn.addLines(between: [
            CGPoint(x: box.width / 2 - 60 * u, y: 0), CGPoint(x: box.width / 2 + 60 * u, y: 0),
            CGPoint(x: box.width, y: box.height), CGPoint(x: 0, y: box.height),
        ])
        drawn.closeSubpath()
        cone.path = drawn
        beam.mask = cone
        beam.opacity = 0
        s.root.addSublayer(beam)
        key(beam, "opacity", [0, 1, 0.5, 1, 0.7, 1], times: [0, 0.2, 0.35, 0.55, 0.75, 1], at: lights, for: 0.35)
        key(beam, "opacity", [1, 0.75, 1, 0.8, 1], at: builds + 0.2, for: built - builds, fill: .forwards)
        key(beam, "opacity", [1, 0], at: solid + 0.05, for: 0.25, fill: .forwards)
        let motes = emitter(s, at: lens, cells: [
            bit(PortalSprite.spark, hex: 0xBFE6FF, rate: 50, life: 0.9, speed: 30, side: 7, gravity: -700, u: u),
            bit(PortalSprite.spark, hex: 0xF4F7FA, rate: 30, life: 0.8, speed: 40, side: 5, gravity: -900, u: u),
        ])
        key(motes, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.9, 1], at: lights, for: solid - lights, timing: .linear)

        // The picture, with a cover over it that is drawn back from the bottom up as it is built.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        let margin = 60 * u
        let cover = CALayer()
        cover.backgroundColor = NSColor.black.cgColor
        cover.anchorPoint = CGPoint(x: 0.5, y: 0)
        cover.position = CGPoint(x: broad / 2, y: -margin)
        cover.bounds = CGRect(x: 0, y: 0, width: broad + margin * 2, height: 0)
        s.card.mask = cover
        key(cover, "bounds.size.height", [0, tall + margin * 2], at: builds, for: built - builds, timing: .linear)
        // While it is only light: blue over it, and lines across it.
        let tint = CALayer()
        tint.frame = CGRect(origin: .zero, size: s.cardSize)
        tint.cornerRadius = 16 * u
        tint.backgroundColor = ink(blue, 0.5)
        s.card.addSublayer(tint)
        let pitch = max(6 * u, 2)
        let lines = CAReplicatorLayer()
        lines.frame = CGRect(origin: .zero, size: s.cardSize)
        lines.masksToBounds = true
        lines.cornerRadius = 16 * u
        lines.instanceCount = Int(tall / pitch) + 1
        lines.instanceTransform = CATransform3DMakeTranslation(0, pitch, 0)
        let line = CALayer()
        line.frame = CGRect(x: 0, y: 0, width: broad, height: max(pitch * 0.4, 0.5))
        line.backgroundColor = ink(0x05060A, 0.45)
        lines.addSublayer(line)
        s.card.addSublayer(lines)
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0.75, 0.55, 0.8, 0.6, 0.78], at: builds, for: built - builds)
        // It breaks up for a moment.
        jump(s.card, "transform.translation.x", [0, 16 * u, -12 * u, 0, 9 * u, -5 * u, 0], at: breaks, for: 0.3)
        jump(s.card, "opacity", [0.75, 0.3, 0.8, 0.2, 0.7, 0.4, 0.78], at: breaks, for: 0.3, fill: .forwards)
        // And is solid.
        key(s.card, "opacity", [0.78, 1], at: solid, for: 0.08, fill: .forwards)
        key(tint, "opacity", [1, 0], at: solid, for: 0.12)
        key(lines, "opacity", [1, 0], at: solid, for: 0.12)
        key(s.card, "transform.scale", [1.08, 0.98, 1], times: [0, 0.6, 1], at: solid, for: 0.25, fill: .forwards)

        let bar = CALayer()
        bar.bounds = CGRect(x: 0, y: 0, width: broad + 30 * u, height: max(5 * u, 1))
        bar.position = CGPoint(x: rest.x, y: rest.y - tall / 2)
        bar.backgroundColor = ink(0xFFFFFF)
        bar.shadowColor = ink(blue)
        bar.shadowOpacity = 1
        bar.shadowRadius = 12 * u
        bar.shadowOffset = .zero
        bar.shadowPath = CGPath(rect: bar.bounds, transform: nil)
        bar.opacity = 0
        s.root.addSublayer(bar)
        key(bar, "position.y", [rest.y - tall / 2, rest.y + tall / 2], at: builds, for: built - builds, timing: .linear)
        key(bar, "opacity", [0, 1], at: builds, for: 0.05)
        key(bar, "opacity", [1, 0], at: built, for: 0.1, fill: .forwards)

        let eye = light(s, at: lens, side: 150 * u, inner: 0xFFFFFF, outer: blue)
        key(eye, "opacity", [0, 1, 0.5, 1], times: [0, 0.3, 0.5, 1], at: lights, for: 0.2)
        key(eye, "opacity", [1, 0], at: solid + 0.25, for: 0.2, fill: .forwards)
        let bright = light(s, at: rest, side: 700 * u, inner: 0xFFFFFF, outer: blue)
        key(bright, "opacity", [0, 0.9, 0], times: [0, 0.15, 1], at: solid - 0.02, for: 0.4)
        shock(s, at: rest, hex: blue, begins: solid, to: 520 * u)
        flare(s, at: rest, hex: blue, begins: solid - 0.02, size: 1.0)
        shake(s, at: solid, strength: 7, lasting: 0.3)
        embers(s, at: rest, hex: blue, begins: solid, lasting: 0.3, under: s.card)

        settle(s, landed: solid + 0.12)
    }

    // MARK: Dragon

    /// A dragon flies in from the right, beating its wings, rears, and breathes a stream of fire
    /// at the middle of the screen. The picture is made in the fire, hot, and cools; the dragon
    /// goes off to the upper left.
    func dragon(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        // Two pictures of it, wings up and wings down, with the head in the same place in both.
        let up = PortalArt.image("dragon"), down = PortalArt.image("dragon2")
        let beast = PortalArt.layer("dragon", width: 430 * u)
        let size = beast.bounds.size
        let perch = CGPoint(x: rest.x + 430 * u, y: rest.y + 250 * u)
        let from = CGPoint(x: s.width + size.width, y: rest.y + 120 * u)
        let enters = 0.1, there = 0.95, breathes = 1.05, forged = 1.8, leaves = 1.95, gone = 2.8

        stars(s, from: 0, until: s.leave, falling: 40)
        let furnace = light(s, at: rest, side: 900 * u, inner: 0xFFE3AE, outer: 0xE86A5C)
        key(furnace, "opacity", [0, 1, 1, 0], times: [0, 0.2, 0.7, 1], at: breathes + 0.1, for: 1.3)
        key(furnace, "transform.scale", [0.3, 1], at: breathes + 0.1, for: 0.5)

        // Its mouth, when it has reared, and the way from there to the middle.
        let mouth = CGPoint(x: perch.x - size.width * 0.45, y: perch.y + size.height * (0.5 - 0.6) - 48 * u)
        let aim = atan2(rest.y - mouth.y, rest.x - mouth.x)
        let reek = emitter(s, at: rest, cells: [
            smoke(hex: 0x3A4660, alpha: 0.3, rate: 60, life: 1.2, speed: 200, side: 130, toward: aim, spread: 1.6, u: u),
        ])
        key(reek, "birthRate", [0, 1, 1, 0], times: [0, 0.1, 0.8, 1], at: breathes + 0.15, for: 0.7, timing: .linear)
        embers(s, at: rest, hex: 0xFFB13B, begins: breathes + 0.2, lasting: 0.9)

        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        let hot = heat(on: s)
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: breathes + 0.25, for: 0.35)
        key(s.card, "transform.scale", [0.6, 1.06, 1], times: [0, 0.7, 1], at: breathes + 0.25, for: forged - breathes - 0.2)
        key(hot, "opacity", [1, 1, 0], times: [0, 0.45, 1], at: breathes + 0.25, for: 1.5)

        let fire = emitter(s, at: mouth, cells: [
            bit(PortalSprite.spark, hex: 0xFFB13B, rate: 520, life: 0.5, speed: 900, side: 16, spin: 6, toward: aim, spread: 0.2, u: u),
            bit(PortalSprite.spark, hex: 0xFFE3AE, rate: 300, life: 0.36, speed: 1000, side: 11, toward: aim, spread: 0.12, u: u),
            bit(PortalSprite.spark, hex: 0xE86A5C, rate: 300, life: 0.62, speed: 760, side: 18, spin: 6, toward: aim, spread: 0.3, u: u),
            bit(PortalSprite.disc, hex: 0xFFB13B, alpha: 0.28, rate: 90, life: 0.45, speed: 800, side: 150, toward: aim, spread: 0.15, u: u),
        ], glow: true)
        key(fire, "birthRate", [0, 1, 1, 0], times: [0, 0.05, 0.9, 1], at: breathes, for: forged - breathes, timing: .linear)
        shake(s, at: breathes, strength: 6, lasting: forged - breathes)

        // The wings: two pictures of it, one after the other.
        if let up, let down {
            let flap = CAKeyframeAnimation(keyPath: "contents")
            // One fades into the other quickly, as a wing in motion blurs.
            flap.values = [up, up, down, down, up]
            flap.keyTimes = [0, 0.3, 0.5, 0.8, 1]
            flap.duration = 0.36
            flap.repeatCount = 14
            flap.beginTime = start
            beast.add(flap, forKey: "flap")
        }
        let way: [CGPoint] = (0...40).map { step in
            let e = 1 - pow(1 - CGFloat(step) / 40, 2.2)
            return CGPoint(x: from.x + (perch.x - from.x) * e, y: from.y + (perch.y - from.y) * e + sin(e * CGFloat.pi) * 90 * u)
        }
        beast.position = from
        s.root.addSublayer(beast)
        key(beast, "position", way.map(pt), at: enters, for: there - enters, timing: .linear)
        key(beast, "transform.translation.y", [0, 10 * u, 0, -10 * u, 0, 10 * u, 0], at: there, for: leaves - there, timing: .linear)
        key(beast, "transform.rotation.z", [0, 0.28, 0.22, 0.26, 0], times: [0, 0.12, 0.5, 0.85, 1], at: breathes - 0.1, for: forged - breathes + 0.25)
        key(beast, "position", [pt(perch), pt(CGPoint(x: perch.x - 200 * u, y: perch.y + 40 * u)), pt(CGPoint(x: -size.width, y: s.height + size.height * 0.2))],
            times: [0, 0.3, 1], at: leaves, for: gone - leaves, timing: .easeIn, fill: .forwards)

        burst(s, at: rest, count: 16, from: 150 * u, to: 480 * u, dot: 12 * u, hex: 0xFFB13B, begins: forged - 0.05, lasting: 0.6, under: s.card)
        shock(s, at: rest, hex: 0xFFB13B, begins: forged - 0.05, to: 560 * u)
        flare(s, at: rest, hex: 0xFFB13B, begins: forged - 0.06, size: 1.1)

        settle(s, landed: forged + 0.1)
    }

    // MARK: Magic hat

    /// A hat drops in and stands under the middle. A wand taps it twice, with stars; then smoke,
    /// and the picture shoots up out of it, turning, with birds and paper. The hat falls away.
    func hat(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let topper = PortalArt.layer("hat", width: 210 * u)
        let size = topper.bounds.size
        let stand = CGPoint(x: rest.x, y: max(rest.y - s.cardSize.height / 2 - 70 * u - size.height / 2, size.height / 2 + 8 * u))
        let brim = CGPoint(x: stand.x, y: stand.y + size.height * 0.36)
        let lands = 0.55, taps: [Double] = [0.95, 1.2], poof = 1.4, out = 1.95

        stars(s, from: 0, until: s.leave, falling: 30)
        let aura = light(s, at: stand, side: 520 * u, inner: 0xBFE6FF, outer: 0x56C2FF)
        key(aura, "opacity", [0, 0.7], at: lands, for: 0.3)
        key(aura, "opacity", [0.7, 0], at: out + 0.5, for: 0.3, fill: .forwards)

        // The picture is behind the hat until it is out of it.
        let peak = rest.y + 70 * u
        let flight: [CGPoint] = (0...36).map { step in
            let t = CGFloat(step) / 36
            let y = t < 0.65 ? brim.y + (peak - brim.y) * (1 - pow(1 - t / 0.65, 2)) : peak - (peak - rest.y) * pow((t - 0.65) / 0.35, 2)
            return CGPoint(x: rest.x + sin(t * CGFloat.pi) * 24 * u, y: y)
        }
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = brim
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: poof, for: 0.06)
        key(s.card, "position", flight.map(pt), at: poof, for: out - poof, timing: .linear)
        key(s.card, "transform.scale", [0.08, 1.05, 1], times: [0, 0.65, 1], at: poof, for: out - poof)
        key(s.card, "transform.rotation.z", [CGFloat.pi * 2, 0], at: poof, for: out - poof + 0.05)

        topper.position = CGPoint(x: stand.x, y: s.height + size.height)
        s.root.addSublayer(topper)
        key(topper, "position.y", [s.height + size.height, stand.y, stand.y + 26 * u, stand.y], times: [0, 0.7, 0.85, 1], at: 0.1, for: lands + 0.05, timing: .easeIn)
        key(topper, "transform.rotation.z", [-0.5, 0.1, 0], times: [0, 0.75, 1], at: 0.1, for: lands + 0.05)
        key(topper, "transform.scale.y", [1, 0.8, 1.1, 1], at: lands - 0.02, for: 0.25, fill: .forwards)
        key(topper, "transform.scale.y", [1, 0.75, 1.15, 1], at: poof - 0.03, for: 0.3, fill: .forwards)
        key(topper, "position.y", [stand.y, stand.y + 30 * u, -size.height], times: [0, 0.25, 1], at: out + 0.45, for: 0.5, timing: .easeIn, fill: .forwards)
        key(topper, "transform.rotation.z", [0, 0.6], at: out + 0.45, for: 0.5, fill: .forwards)
        shake(s, at: lands, strength: 6, lasting: 0.25)
        burst(s, at: CGPoint(x: stand.x, y: stand.y - size.height / 2), count: 10, from: 30 * u, to: 190 * u, dot: 8 * u, hex: 0xDDE2EA, begins: lands, lasting: 0.4)

        // The wand, held at its right end. Its white tip comes down on the brim twice.
        let wand = CALayer()
        wand.bounds = CGRect(x: 0, y: 0, width: 150 * u, height: 11 * u)
        wand.anchorPoint = CGPoint(x: 1, y: 0.5)
        wand.backgroundColor = ink(0x14171F)
        wand.borderColor = ink(0xF4F7FA)
        wand.borderWidth = max(u, 0.5)
        let white = CALayer()
        white.frame = CGRect(x: 0, y: 0, width: 30 * u, height: 11 * u)
        white.backgroundColor = ink(0xF4F7FA)
        wand.addSublayer(white)
        let hand = CGPoint(x: stand.x + 205 * u, y: brim.y + 105 * u)
        let aside = CGPoint(x: hand.x + 760 * u, y: hand.y + 300 * u)
        wand.position = aside
        s.root.addSublayer(wand)
        let waving = poof + 0.3 - 0.6
        func part(_ time: Double) -> Double { (time - 0.6) / waving }
        key(wand, "position", [pt(aside), pt(hand)], at: 0.6, for: 0.25)
        key(wand, "transform.rotation.z", [0.1, 0.1, 0.72, 0.3, 0.3, 0.72, 0.25, 0.25, -0.6],
            times: [0, part(0.85), part(taps[0]), part(taps[0] + 0.1), part(taps[1] - 0.08), part(taps[1]), part(taps[1] + 0.1), part(poof), 1],
            at: 0.6, for: waving, timing: .linear)
        key(wand, "position", [pt(hand), pt(aside)], at: poof + 0.05, for: 0.35, timing: .easeIn, fill: .forwards)
        let touch = CGPoint(x: hand.x - cos(0.72) * 150 * u, y: hand.y - sin(0.72) * 150 * u)
        for tap in taps {
            burst(s, at: touch, count: 8, from: 6 * u, to: 90 * u, dot: 7 * u, hex: 0xFFE3AE, begins: tap, lasting: 0.35)
            flare(s, at: touch, hex: 0xFFE3AE, begins: tap, size: 0.35, lasting: 0.3)
            ripple(s, at: touch, radius: 60 * u, hex: 0xFFE3AE, begins: tap, to: 1.5)
        }

        // Smoke, light, paper.
        let cloud = emitter(s, at: brim, cells: [
            smoke(hex: 0xF4F7FA, alpha: 0.4, rate: 300, life: 1.0, speed: 300, side: 130, toward: CGFloat.pi / 2, spread: 2.4, u: u),
            smoke(hex: 0xBFE6FF, alpha: 0.3, rate: 200, life: 0.9, speed: 380, side: 100, toward: CGFloat.pi / 2, spread: 2.8, u: u),
        ])
        puff(cloud, at: poof, lasting: 0.12)
        let glare = light(s, at: brim, side: 600 * u, inner: 0xFFFFFF, outer: 0xFFE3AE)
        key(glare, "opacity", [0, 1, 0], times: [0, 0.15, 1], at: poof - 0.02, for: 0.5)
        shake(s, at: poof, strength: 9, lasting: 0.35)
        let paper = emitter(s, at: brim, cells: [
            bit(PortalSprite.square, hex: 0xFFB13B, rate: 380, life: 1.4, speed: 760, side: 11, gravity: 900, spin: 8, toward: CGFloat.pi / 2, spread: 0.9, u: u),
            bit(PortalSprite.square, hex: 0x56C2FF, rate: 300, life: 1.3, speed: 680, side: 9, gravity: 850, spin: 8, toward: CGFloat.pi / 2, spread: 1.1, u: u),
            bit(PortalSprite.square, hex: 0xE86A5C, rate: 260, life: 1.5, speed: 820, side: 10, gravity: 950, spin: 8, toward: CGFloat.pi / 2, spread: 0.8, u: u),
            bit(PortalSprite.square, hex: 0xF4F7FA, rate: 220, life: 1.2, speed: 600, side: 7, gravity: 800, spin: 8, toward: CGFloat.pi / 2, spread: 1.3, u: u),
        ])
        puff(paper, at: poof, lasting: 0.12)

        // Birds out of it, to both sides and up.
        for index in 0..<6 {
            // Each bird is in a layer of its own, turned to face the way it flies; the picture faces left.
            let dove = CALayer()
            dove.bounds = CGRect(x: 0, y: 0, width: 10, height: 10)
            let bird = PortalArt.layer("dove", width: (90 + CGFloat(index % 3) * 28) * u)
            bird.position = CGPoint(x: 5, y: 5)
            if index % 2 == 1 { bird.transform = CATransform3DMakeScale(-1, 1, 1) }
            dove.addSublayer(bird)
            dove.position = brim
            dove.opacity = 0
            s.root.addSublayer(dove)
            let side: CGFloat = index % 2 == 0 ? -1 : 1
            let end = CGPoint(x: brim.x + side * (300 + CGFloat(index) * 90) * u, y: s.height + 80 * u)
            let bend = CGPoint(x: brim.x + side * (260 + CGFloat(index) * 50) * u, y: brim.y + 120 * u)
            let route: [NSValue] = (0...24).map { step in
                let t = CGFloat(step) / 24
                let a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
                return pt(CGPoint(x: a * brim.x + b * bend.x + c * end.x, y: a * brim.y + b * bend.y + c * end.y))
            }
            let begins = poof + 0.05 + 0.07 * Double(index), lasts = 1.1 + 0.1 * Double(index % 3)
            key(dove, "position", route, at: begins, for: lasts, timing: .easeIn)
            key(dove, "opacity", [0, 1, 1, 0], times: [0, 0.08, 0.85, 1], at: begins, for: lasts)
            loop(dove, "transform.scale.y", [1, 0.72, 1], at: begins, for: 0.22, count: 8)
        }

        flare(s, at: rest, hex: 0xFFE3AE, begins: out - 0.05, size: 0.8)
        ripple(s, at: rest, radius: 300 * u, hex: 0xFFE3AE, begins: out - 0.04, to: 1.5)
        embers(s, at: rest, hex: 0xFFE3AE, begins: out, lasting: 0.3, under: s.card)

        settle(s, landed: out + 0.06)
    }

    // MARK: Glitch

    /// Static, lines across the screen, and bars of colour that jump about. The picture is in it
    /// in strips that will not line up, with a red and a blue shadow of itself to the sides;
    /// then everything snaps into place at once. Once more, later, it twitches.
    func glitch(_ s: PortalStage) {
        let u = s.u, rest = s.rest
        let snaps = 1.45
        let whole = CGRect(x: 0, y: 0, width: s.width, height: s.height)

        let noise = emitter(s, at: CGPoint(x: s.width / 2, y: s.height / 2), cells: [
            bit(PortalSprite.square, hex: 0xF4F7FA, alpha: 0.5, rate: 900, life: 0.09, speed: 0, side: 7, u: u),
            bit(PortalSprite.square, hex: 0x56C2FF, alpha: 0.5, rate: 400, life: 0.09, speed: 0, side: 10, u: u),
            bit(PortalSprite.square, hex: 0xE86A5C, alpha: 0.5, rate: 300, life: 0.09, speed: 0, side: 9, u: u),
        ])
        noise.emitterShape = .rectangle
        noise.emitterSize = whole.size
        key(noise, "birthRate", [0, 1, 1, 0.25, 0], times: [0, 0.08, 0.6, 0.9, 1], at: 0.02, for: snaps, timing: .linear)

        let pitch = max(8 * u, 3)
        let lines = CAReplicatorLayer()
        lines.frame = whole
        lines.instanceCount = Int(s.height / pitch) + 1
        lines.instanceTransform = CATransform3DMakeTranslation(0, pitch, 0)
        let line = CALayer()
        line.frame = CGRect(x: 0, y: 0, width: s.width, height: max(pitch * 0.3, 0.5))
        line.backgroundColor = ink(0x05060A, 0.35)
        lines.addSublayer(line)
        lines.opacity = 0
        s.root.addSublayer(lines)
        key(lines, "opacity", [0, 1], at: 0.02, for: 0.1)
        key(lines, "opacity", [1, 0], at: snaps, for: 0.15, fill: .forwards)

        let tints: [UInt32] = [0x56C2FF, 0xE86A5C, 0xF4F7FA]
        for index in 0..<16 {
            let bar = CALayer()
            bar.bounds = CGRect(x: 0, y: 0, width: s.width * 1.2, height: (8 + CGFloat((index * 37) % 9) * 9) * u)
            bar.position = CGPoint(x: s.width / 2, y: s.height * CGFloat((index * 53) % 17) / 16.5)
            bar.backgroundColor = ink(tints[index % 3], 0.22)
            bar.opacity = 0
            s.root.addSublayer(bar)
            let begins = 0.03 + 0.045 * Double(index)
            var hops: [Any] = [], shows: [Any] = [0]
            for hop in 0..<9 {
                hops.append(CGFloat(((index * 29 + hop * 71) % 240) - 120) * u)
                shows.append((index + hop) % 3 == 0 ? 0 : 1)
            }
            shows.append(0)
            jump(bar, "transform.translation.x", hops, at: begins, for: snaps - begins)
            jump(bar, "opacity", shows, at: begins, for: snaps - begins + 0.02)
        }

        // A red and a blue shadow of the picture, to the sides, that close on it.
        let inner = CGRect(origin: .zero, size: s.cardSize).insetBy(dx: s.edge, dy: s.edge)
        let ghosts: [(hex: UInt32, side: CGFloat)] = [(0xE86A5C, -1), (0x56C2FF, 1)]
        for ghost in ghosts {
            let copy = CALayer()
            copy.bounds = CGRect(origin: .zero, size: inner.size)
            copy.position = rest
            copy.contents = s.picture
            copy.contentsGravity = .resizeAspectFill
            copy.masksToBounds = true
            let tint = CALayer()
            tint.frame = copy.bounds
            tint.backgroundColor = ink(ghost.hex, 0.6)
            copy.addSublayer(tint)
            copy.opacity = 0
            s.root.addSublayer(copy)
            key(copy, "opacity", [0, 0.55, 0.4, 0.55, 0], times: [0, 0.15, 0.5, 0.9, 1], at: 0.5, for: snaps - 0.4)
            key(copy, "transform.translation.x", [ghost.side * 90 * u, ghost.side * 34 * u, ghost.side * 50 * u, ghost.side * 12 * u, 0], at: 0.5, for: snaps - 0.5)
            jump(copy, "transform.translation.y", [0, 8 * u * ghost.side, -6 * u * ghost.side, 4 * u * ghost.side, 0], at: 0.5, for: snaps - 0.5)
        }

        // The picture in strips, each off to one side and the other, less each time.
        let part = shown(s)
        let rows = 10
        let high = inner.height / CGFloat(rows)
        let strips = CALayer()
        strips.bounds = CGRect(origin: .zero, size: s.cardSize)
        strips.position = rest
        s.root.addSublayer(strips)
        for row in 0..<rows {
            let piece = CALayer()
            piece.bounds = CGRect(x: 0, y: 0, width: inner.width, height: high + 0.5)
            piece.position = CGPoint(x: inner.midX, y: inner.minY + (CGFloat(row) + 0.5) * high)
            piece.contents = s.picture
            piece.contentsGravity = .resize
            piece.contentsRect = CGRect(x: part.minX, y: part.minY + part.height * CGFloat(row) / CGFloat(rows), width: part.width, height: part.height / CGFloat(rows))
            piece.opacity = 0
            strips.addSublayer(piece)
            let begins = 0.45 + 0.05 * Double((row * 7) % rows)
            var hops: [Any] = []
            for hop in 0..<8 {
                hops.append(CGFloat(((row * 41 + hop * 67) % 200) - 100) * 2.2 * u * CGFloat(8 - hop) / 8)
            }
            hops.append(0)
            jump(piece, "transform.translation.x", hops, at: begins, for: snaps - begins)
            jump(piece, "opacity", [0, 1, 0.4, 1, 1, 0.5, 1, 1, 1], at: begins, for: snaps - begins)
        }

        // The snap: the card itself takes the place of the strips.
        s.card.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        s.card.position = rest
        s.card.opacity = 0
        s.root.addSublayer(s.card)
        key(s.card, "opacity", [0, 1], at: snaps, for: 0.02)
        key(strips, "opacity", [1, 0], at: snaps, for: 0.03)
        key(s.card, "transform.scale", [1.07, 0.985, 1], times: [0, 0.5, 1], at: snaps, for: 0.2)
        flash(s, at: snaps - 0.02, strength: 0.18)
        flare(s, at: rest, hex: 0xF4F7FA, begins: snaps - 0.02, size: 1.3, lasting: 0.4)
        shake(s, at: snaps, strength: 11, lasting: 0.3)

        // Once more, a moment later.
        let again = snaps + 0.5
        jump(s.card, "transform.translation.x", [0, 18 * u, -12 * u, 7 * u, 0], at: again, for: 0.16)
        for index in 0..<4 {
            let bar = CALayer()
            bar.bounds = CGRect(x: 0, y: 0, width: s.width, height: (10 + CGFloat(index) * 8) * u)
            bar.position = CGPoint(x: s.width / 2, y: rest.y + (CGFloat(index) - 1.5) * 90 * u)
            bar.backgroundColor = ink(tints[index % 3], 0.25)
            bar.opacity = 0
            s.root.addSublayer(bar)
            jump(bar, "opacity", [0, 1, 0, 1, 0], at: again + 0.01 * Double(index), for: 0.16)
        }

        settle(s, landed: snaps + 0.12)
    }
}
