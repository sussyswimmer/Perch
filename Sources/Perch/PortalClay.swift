import AppKit
import SceneKit

// Clay: a puffy clay envelope is tossed out of the notch onto the screen, as if the screen were a
// table seen from above. It lands with a squash, its seal pops, the flap swings open and the
// picture, a thick clay tile, comes up out of it and is held up while the envelope slides away.
// It is real 3D: SceneKit draws it, with a soft key light, its shadow on the screen and a little
// grain in the clay. Every pose is worked out from the time alone, so the same moment always looks
// the same: the settings show it stopped, and the checks draw it frame by frame.

/// What the clay and glass arrivals need to know of the screen they play on. Sizes are in points, y up.
struct PortalLayout {
    var width: CGFloat
    var height: CGFloat
    var u: CGFloat
    var notch: CGPoint
    var rest: CGPoint
    var cardSize: CGSize
    var edge: CGFloat
    var picture: CGImage
    var leave: Double
}

final class ClayArrival: NSObject, SCNSceneRendererDelegate, PortalPlayer, @unchecked Sendable {
    static let length = 4.2
    /// When the tile is up and held, and the words can show under it.
    static let held = 2.32

    let stage: PortalLayout
    let scene = SCNScene()
    let eye = SCNNode()
    private var started: CFTimeInterval = 0
    private weak var view: SCNView?
    /// pose() runs on SceneKit's thread while playing and on the main thread when held; one at a time.
    private let posing = NSLock()
    private var heldAt: Double?

    // The envelope: a node at its middle on the table, one inside it for the squash, and its parts.
    private let key = SCNLight()
    private let envelope = SCNNode()
    private let squash = SCNNode()
    private let flap = SCNNode()
    private let seal = SCNNode()
    private let card = SCNNode()
    private let tile = SCNNode()
    private var blobs: [(node: SCNNode, spin: SCNVector3, flight: SIMD3<Double>, size: CGFloat)] = []

    // Envelope sizes, in u.
    private let wide: CGFloat = 300, tall: CGFloat = 200
    private var landed: CGPoint { CGPoint(x: stage.rest.x, y: stage.rest.y - 30 * stage.u) }

    /// Draws one arrival off the screen so SceneKit has made its shaders before a real one plays.
    /// Made while an arrival plays, they hold it still for a second or more. Safe from any thread.
    /// Set once warm() has drawn one arrival in this run of Perch.
    nonisolated(unsafe) private(set) static var warmed = false
    private static let warming = NSLock()

    static func warm() {
        warming.lock()
        defer { warming.unlock() }
        if warmed { return }
        let side = 64
        guard let device = MTLCreateSystemDefaultDevice(),
              let context = CGContext(data: nil, width: side, height: side * 3 / 4, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side * 3 / 4))
        guard let picture = context.makeImage() else { return }
        let width: CGFloat = 1200, height: CGFloat = 800, u = height / 900
        let arrival = ClayArrival(layout: PortalLayout(
            width: width, height: height, u: u, notch: CGPoint(x: width / 2, y: height - 16),
            rest: CGPoint(x: width / 2, y: height / 2), cardSize: CGSize(width: 344 * u, height: 260 * u),
            edge: 7 * u, picture: picture, leave: length - 1
        ))
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = arrival.scene
        renderer.pointOfView = arrival.eye
        renderer.prepare(arrival.scene, shouldAbortBlock: nil)
        for moment in [0.5, 1.3, 2.0, 3.6] {
            arrival.pose(moment)
            _ = renderer.snapshot(atTime: moment, with: CGSize(width: 300, height: 200), antialiasingMode: .multisampling4X)
        }
        warmed = true
    }

    init(layout: PortalLayout) {
        self.stage = layout
        super.init()
        build()
        pose(0)
    }

    // MARK: Building

    private func build() {
        let u = stage.u
        let root = scene.rootNode

        // The eye sees the table (z = 0) at exactly the size of the screen in points.
        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.projectionDirection = .vertical
        let distance = (stage.height / 2) / tan(15 * .pi / 180)
        camera.zNear = Double(distance * 0.2)
        camera.zFar = Double(distance * 2)
        camera.screenSpaceAmbientOcclusionIntensity = 0.9
        camera.screenSpaceAmbientOcclusionRadius = 9 * u
        camera.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        camera.screenSpaceAmbientOcclusionDepthThreshold = 0.08
        eye.camera = camera
        eye.position = SCNVector3(stage.width / 2, stage.height / 2, distance)
        root.addChildNode(eye)

        // A soft studio around it, for the clay to pick up light from every side.
        scene.lightingEnvironment.contents = Self.studio()
        scene.lightingEnvironment.intensity = 0.55

        // One warm key light from above left and in front, with a soft shadow on the table.
        key.type = .directional
        key.intensity = 950
        key.color = NSColor.white
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowRadius = 26
        key.shadowSampleCount = 32
        // Sharp on the whole screen; the small screens in the settings need far less.
        let shadowSide = min(4096, max(1024, max(stage.width, stage.height) * 2))
        key.shadowMapSize = CGSize(width: shadowSide, height: shadowSide)
        key.shadowColor = NSColor(white: 0, alpha: 0.46)
        key.automaticallyAdjustsShadowProjection = false
        key.orthographicScale = max(stage.width, stage.height) * 0.6
        key.zNear = 1
        key.zFar = Double(distance * 3)
        let keyNode = SCNNode()
        keyNode.light = key
        let middle = SCNVector3(stage.width / 2, stage.height / 2, 0)
        keyNode.position = SCNVector3(middle.x - 0.55 * distance, middle.y + 0.75 * distance, 0.9 * distance)
        keyNode.look(at: middle)
        root.addChildNode(keyNode)

        // A cool fill so nothing goes black.
        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 90
        fill.color = NSColor(srgbRed: 0.9, green: 0.93, blue: 1, alpha: 1)
        fill.categoryBitMask = 1
        let fillNode = SCNNode()
        fillNode.light = fill
        root.addChildNode(fillNode)

        // The table: the screen itself, which shows only the shadows on it.
        let table = SCNPlane(width: stage.width * 3, height: stage.height * 3)
        // Lit by the key light alone, it draws nothing where the light falls and black, part clear,
        // where something is in the way.
        let catcher = SCNMaterial()
        catcher.lightingModel = .lambert
        catcher.diffuse.contents = NSColor.white
        catcher.writesToDepthBuffer = false
        catcher.blendMode = .alpha
        catcher.shaderModifiers = [.fragment: """
        #pragma arguments
        float peak;
        #pragma body
        float lit = _lightingContribution.diffuse.g;
        float shade = clamp(1.0 - lit / peak, 0.0, 1.0);
        _output.color = float4(0.0, 0.0, 0.0, shade);
        """]
        let toward = simd_normalize(SIMD3<Double>(0.55, -0.75, -0.9))
        catcher.setValue(NSNumber(value: Double(key.intensity) / 1000 * -toward.z), forKey: "peak")
        table.materials = [catcher]
        let tableNode = SCNNode(geometry: table)
        tableNode.position = SCNVector3(stage.width / 2, stage.height / 2, 0)
        tableNode.castsShadow = false
        tableNode.categoryBitMask = 2
        root.addChildNode(tableNode)

        // The envelope. Its own units are u; the node's origin is the middle of its back, on the table.
        root.addChildNode(envelope)
        envelope.addChildNode(squash)
        let w = wide * u, h = tall * u
        let back = Self.shape(Self.rounded([CGPoint(x: -w / 2, y: -h / 2), CGPoint(x: w / 2, y: -h / 2), CGPoint(x: w / 2, y: h / 2), CGPoint(x: -w / 2, y: h / 2)], radius: 26 * u),
                              depth: 26 * u, chamfer: 11 * u, color: 0xE7CFAE)
        back.position = SCNVector3(0, 0, 13 * u)
        squash.addChildNode(back)
        let pocket = Self.shape(Self.rounded([
            CGPoint(x: -w / 2, y: -h / 2), CGPoint(x: w / 2, y: -h / 2), CGPoint(x: w / 2, y: h / 2 - 20 * u),
            CGPoint(x: 0, y: -h * 0.06), CGPoint(x: -w / 2, y: h / 2 - 20 * u),
        ], radius: 22 * u), depth: 10 * u, chamfer: 4.6 * u, color: 0xF6EBDB)
        pocket.position = SCNVector3(0, 0, 41 * u)
        squash.addChildNode(pocket)

        // The flap turns on its top edge, which sits on the front of the back.
        flap.position = SCNVector3(0, h / 2, 27 * u)
        squash.addChildNode(flap)
        let lid = Self.shape(Self.rounded([CGPoint(x: -w / 2, y: 0), CGPoint(x: w / 2, y: 0), CGPoint(x: 0, y: -h * 0.66)], radius: 24 * u),
                             depth: 10 * u, chamfer: 4.6 * u, color: 0xF1AE6C)
        lid.position = SCNVector3(0, 0, 25 * u)
        flap.addChildNode(lid)

        // The seal at the tip of the flap, with Perch's bird pressed into it.
        seal.position = SCNVector3(0, -h * 0.66 + 36 * u, 35 * u)
        flap.addChildNode(seal)
        let disc = Self.shape(NSBezierPath(ovalIn: CGRect(x: -31 * u, y: -31 * u, width: 62 * u, height: 62 * u)),
                              depth: 9 * u, chamfer: 4.4 * u, color: 0xDE5440)
        seal.addChildNode(disc)
        let bird = PerchMark.bird
        let box = bird.boundingBoxOfPath
        let fit = 34 * u / max(box.width, box.height)
        var place = CGAffineTransform(scaleX: fit, y: fit).translatedBy(x: -box.midX, y: -box.midY)
        if let small = bird.copy(using: &place) {
            let mark = Self.shape(NSBezierPath(cgPath: small), depth: 3 * u, chamfer: 1.3 * u, color: 0xEE7460)
            mark.position = SCNVector3(0, 0, 5 * u)
            seal.addChildNode(mark)
        }

        // The card: a clay tile with the picture on its face, in a white edge.
        let size = stage.cardSize
        let slab = SCNBox(width: size.width, height: size.height, length: 9 * u, chamferRadius: 4 * u)
        let face = Self.clay(0xFBF6EE, rough: 0.55)
        face.diffuse.contents = Self.print(stage.picture, size: size, edge: stage.edge)
        let side = Self.clay(0xF7F0E4)
        slab.materials = [face, side, side, side, side, side]
        tile.geometry = slab
        card.addChildNode(tile)
        root.addChildNode(card)

        // Crumbs of clay thrown up where the envelope lands.
        let inks: [UInt32] = [0xF1AE6C, 0xDE5440, 0x8DC3E6, 0xA5D8B6, 0xF4D77B, 0xF6EBDB]
        for index in 0..<11 {
            let size = (7 + CGFloat((index * 7) % 5) * 2.2) * u
            let ball = SCNNode(geometry: SCNSphere(radius: size))
            ball.geometry?.materials = [Self.clay(inks[index % inks.count])]
            let angle = Double(index) / 11 * 2 * .pi + Double((index * 13) % 5) * 0.12
            let reach = 50 + Double((index * 29) % 7) * 14
            ball.isHidden = true
            root.addChildNode(ball)
            blobs.append((ball, SCNVector3(Double(index % 3) - 1, 1, 0.5), SIMD3(cos(angle) * reach, sin(angle) * reach * 0.8, 70 + Double((index * 31) % 5) * 18), size))
        }
    }

    // MARK: Moving

    /// Puts everything where it is at a moment of the arrival.
    func pose(_ t: Double) {
        let u = stage.u
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        defer { SCNTransaction.commit() }

        // Thrown: out of the notch, up toward the eye and down onto the table, turning as it goes.
        let toss = 0.06, land = 0.68
        let p = clamp((t - toss) / (land - toss))
        let start = CGPoint(x: stage.notch.x, y: stage.notch.y - 30 * u)
        let ground = landed
        let fall = p * p * (3 - 2 * p)
        var x = start.x + (ground.x - start.x) * fall + sin(p * .pi) * 70 * u
        var y = start.y + (ground.y - start.y) * (1 - pow(1 - p, 1.6))
        var z = sin(p * .pi) * 330 * u * (1 - p * 0.25)
        var turn = SCNVector3((1 - p) * (1 - p) * -1.9, (1 - p) * 0.5, (1 - p) * (1 - p) * 0.9)
        let grow = 0.18 + 0.82 * smooth(clamp(p / 0.4))
        // Then it hops once and settles.
        var squashed = SCNVector3(1, 1, 1)
        if t > land {
            let after = t - land
            z += hop(after, height: 26 * u, lasting: 0.3)
            let thud = squashCurve(after)
            squashed = SCNVector3(1 + 0.1 * thud, 1 + 0.07 * thud, 1 - 0.42 * thud)
            turn = SCNVector3(0, 0, 0)
        }
        // Empty, it slides away down the table and off the screen.
        let away = smooth(clamp((t - 1.85) / 0.55))
        if away > 0 {
            y -= away * away * (ground.y + tall * u * 1.4)
            x += away * 40 * u
            turn.z += away * 0.35
        }
        envelope.position = SCNVector3(x, y, z)
        envelope.eulerAngles = turn
        envelope.scale = SCNVector3(grow, grow, grow)
        envelope.isHidden = t < toss || away >= 1
        squash.scale = squashed

        // The seal pops off, then the flap swings open over the top.
        let pop = clamp((t - 1.0) / 0.22)
        let swell = pop < 0.35 ? 1 + 0.25 * smooth(pop / 0.35) : 1.25 * (1 - smooth((pop - 0.35) / 0.65))
        seal.scale = SCNVector3(swell, swell, swell)
        seal.isHidden = pop >= 1
        let open = spring(t - 1.12, damping: 0.55, speed: 13)
        flap.eulerAngles = SCNVector3(open * .pi * 0.97, 0, 0)

        // The crumbs: thrown up from the edges as it lands, they fall back and are gone.
        for (index, blob) in blobs.enumerated() {
            let begins = land + Double(index % 4) * 0.02
            let s = t - begins
            blob.node.isHidden = s < 0 || s > 0.95
            guard s >= 0 else { continue }
            let q = min(s / 0.5, 1)
            let spread = 1 - pow(1 - q, 2)
            // Out from under the edge of the envelope, the side it is thrown toward.
            let rim = CGPoint(x: CGFloat(blob.flight.x) / CGFloat(max(abs(blob.flight.x), abs(blob.flight.y) * 1.5)) * wide * 0.5 * u,
                              y: CGFloat(blob.flight.y) / CGFloat(max(abs(blob.flight.x) / 1.5, abs(blob.flight.y))) * tall * 0.5 * u)
            blob.node.position = SCNVector3(ground.x + rim.x + CGFloat(blob.flight.x * spread) * u,
                                            ground.y + rim.y + CGFloat(blob.flight.y * spread) * u,
                                            max(CGFloat(blob.flight.z * 4 * q * (1 - q)) * u, blob.size))
            let fade = s < 0.62 ? 1 : max(0, 1 - (s - 0.62) / 0.3)
            blob.node.scale = SCNVector3(fade, fade, fade)
        }

        // The card: inside until the flap is open, then up out of the pocket, then up to the eye
        // and down to where it is held.
        let w = wide * u, h = tall * u
        let inside = min((w * 0.84) / stage.cardSize.width, (h * 0.86) / stage.cardSize.height)
        let rise = smooth(clamp((t - 1.3) / 0.5))
        let lift = clamp((t - 1.72) / 0.6)
        let liftEase = 1 - pow(1 - lift, 3)
        let inPocket = CGPoint(x: ground.x, y: ground.y - h * 0.04 + rise * h * 0.62)
        let held = CGPoint(x: stage.rest.x, y: stage.rest.y)
        var cardPoint = CGPoint(x: inPocket.x + (held.x - inPocket.x) * liftEase, y: inPocket.y + (held.y - inPocket.y) * liftEase)
        var cardZ = 31 * u + (56 * u - 31 * u) * liftEase + sin(lift * .pi) * 150 * u
        var cardScale = inside + (1 - inside) * liftEase
        var cardTurn = SCNVector3(-0.35 * sin(lift * .pi), 0.12 * sin(lift * .pi * 2), -0.08 * sin(lift * .pi))
        // Held: it breathes.
        if t > 2.32 {
            let held = t - 2.32
            cardZ += CGFloat(sin(held * 3.4) * 5) * u
            cardTurn = SCNVector3(sin(held * 2.6) * 0.025, sin(held * 2.1 + 1) * 0.035, 0)
            let settle = spring(held, damping: 0.4, speed: 16)
            cardScale *= 1 + 0.04 * (1 - settle)
        }
        // Away: up toward the eye, then into the notch.
        let gone = clamp((t - stage.leave) / 0.6)
        if gone > 0 {
            let back = smooth(clamp(gone / 0.3))
            let shoot = clamp((gone - 0.2) / 0.8)
            let shootEase = shoot * shoot
            cardZ += back * 90 * u - shootEase * 40 * u
            cardPoint = CGPoint(x: cardPoint.x + (stage.notch.x - cardPoint.x) * shootEase,
                                y: cardPoint.y - back * 18 * u + (stage.notch.y - cardPoint.y + back * 18 * u) * shootEase)
            cardScale *= 1 - 0.95 * shootEase
            cardTurn.x += -0.5 * shootEase
        }
        card.position = SCNVector3(cardPoint.x, cardPoint.y, cardZ)
        card.eulerAngles = cardTurn
        let stretch = gone > 0.2 ? 1 + 0.25 * sin(clamp((gone - 0.2) / 0.8) * .pi) : 1
        card.scale = SCNVector3(cardScale / sqrt(stretch), cardScale * stretch, cardScale)
        // While it is in the envelope it is drawn behind the pocket; it is not seen before.
        card.isHidden = t < 1.2 || gone >= 1

        // The higher a thing is over the table, the fainter and softer its shadow.
        var high: CGFloat = 0
        if !envelope.isHidden { high = max(high, z * grow) }
        if !card.isHidden { high = max(high, cardZ - 40 * u) }
        let up = min(max(high / (320 * u), 0), 1)
        key.shadowColor = NSColor(white: 0, alpha: 0.48 * (1 - 0.55 * up))
        key.shadowRadius = 22 + 46 * up
    }

    // MARK: Playing

    /// Starts it, counting from this moment of the host clock.
    func run(from start: CFTimeInterval, in view: SCNView) {
        started = start
        self.view = view
        view.delegate = self
        view.isPlaying = true
        view.rendersContinuously = true
    }

    func hold(at moment: Double) {
        posing.lock()
        heldAt = moment
        pose(moment)
        posing.unlock()
        guard let view else { return }
        view.isPlaying = false
        view.rendersContinuously = false
        view.delegate = nil
        view.needsDisplay = true
    }

    func stop() {
        view?.isPlaying = false
        view?.rendersContinuously = false
        view?.delegate = nil
    }

    func renderer(_ renderer: any SCNSceneRenderer, updateAtTime time: TimeInterval) {
        posing.lock()
        defer { posing.unlock() }
        // A frame already on its way when the arrival was held shows the held moment too.
        if let heldAt {
            pose(heldAt)
            return
        }
        let t = CACurrentMediaTime() - started
        pose(t)
        // Past the end nothing moves; the view stops drawing.
        if t > Self.length + 0.2 {
            DispatchQueue.main.async { [weak self] in self?.stop() }
        }
    }

    /// A view that shows it, clear where nothing is.
    func makeView(frame: CGRect) -> SCNView {
        let view = SCNView(frame: frame, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        view.scene = scene
        view.pointOfView = eye
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.wantsLayer = true
        view.layer?.isOpaque = false
        return view
    }

    // MARK: Curves

    private func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    private func smooth(_ v: Double) -> Double { v * v * (3 - 2 * v) }
    /// A spring let go at time zero, from 0 toward 1.
    private func spring(_ t: Double, damping: Double, speed: Double) -> Double {
        guard t > 0 else { return 0 }
        let wd = speed * sqrt(1 - damping * damping)
        return 1 - exp(-damping * speed * t) * (cos(wd * t) + damping * speed / wd * sin(wd * t))
    }
    /// How flat it is pressed after it lands: at once, then it springs back past round and settles.
    private func squashCurve(_ t: Double) -> Double {
        let first = t < 0.07 ? sin(t / 0.07 * .pi / 2) : exp(-(t - 0.07) * 9) * cos((t - 0.07) * 24)
        let second = t > 0.3 ? 0.35 * exp(-(t - 0.3) * 12) * sin(min((t - 0.3) / 0.06, 1) * .pi / 2) : 0
        return first + second
    }
    /// One small hop after the landing.
    private func hop(_ t: Double, height: CGFloat, lasting: Double) -> CGFloat {
        let start = 0.06
        guard t > start, t < start + lasting else { return 0 }
        let q = (t - start) / lasting
        return height * CGFloat(4 * q * (1 - q))
    }

    // MARK: Clay

    static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func clay(_ hex: UInt32, rough: CGFloat = 0.86) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color(hex)
        material.roughness.contents = rough
        material.metalness.contents = 0.0
        material.normal.contents = grain
        material.normal.intensity = 0.55
        material.normal.wrapS = .repeat
        material.normal.wrapT = .repeat
        material.normal.contentsTransform = SCNMatrix4MakeScale(3, 3, 1)
        return material
    }

    /// A puffy shape: the path pushed out to a depth, its edges rounded over.
    static func shape(_ path: NSBezierPath, depth: CGFloat, chamfer: CGFloat, color hex: UInt32) -> SCNNode {
        path.flatness = 0.3
        let made = SCNShape(path: path, extrusionDepth: depth)
        made.chamferRadius = chamfer
        made.chamferMode = .both
        let profile = NSBezierPath()
        profile.move(to: CGPoint(x: 0, y: 1))
        profile.appendArc(withCenter: CGPoint(x: 1, y: 1), radius: 1, startAngle: 180, endAngle: 270)
        profile.flatness = 0.02
        made.chamferProfile = profile
        made.materials = [clay(hex)]
        return SCNNode(geometry: made)
    }

    /// A polygon with its corners rounded.
    static func rounded(_ points: [CGPoint], radius: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        let count = points.count
        let firstMid = CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
        path.move(to: firstMid)
        for index in 1...count {
            let corner = points[index % count], next = points[(index + 1) % count]
            path.appendArc(from: corner, to: next, radius: radius)
        }
        path.close()
        return path
    }

    /// The picture on the face of the tile, in its white edge.
    static func print(_ picture: CGImage, size: CGSize, edge: CGFloat) -> CGImage? {
        let scale: CGFloat = 1000 / max(size.width, size.height)
        let width = Int(size.width * scale), height = Int(size.height * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(color(0xFBF6EE).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let inner = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)).insetBy(dx: edge * scale, dy: edge * scale)
        let aspect = CGFloat(picture.width) / CGFloat(max(picture.height, 1))
        var drawn = inner
        if aspect > inner.width / inner.height {
            drawn.size.width = inner.height * aspect
            drawn.origin.x = inner.midX - drawn.width / 2
        } else {
            drawn.size.height = inner.width / aspect
            drawn.origin.y = inner.midY - drawn.height / 2
        }
        context.saveGState()
        context.addPath(CGPath(roundedRect: inner, cornerWidth: edge * scale * 0.6, cornerHeight: edge * scale * 0.6, transform: nil))
        context.clip()
        context.interpolationQuality = .high
        context.draw(picture, in: drawn)
        context.restoreGState()
        return context.makeImage()
    }

    /// The grain of clay: soft lumps and a few thumb marks, as a normal map that repeats.
    static let grain: CGImage? = {
        let side = 256
        var height = [Double](repeating: 0, count: side * side)
        func hash(_ x: Int, _ y: Int, _ seed: Int) -> Double {
            var h = UInt64(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ seed &* 2246822519)
            h = (h ^ (h >> 13)) &* 1274126177
            return Double(h & 0xFFFF) / 65535
        }
        func noise(_ x: Double, _ y: Double, cell: Int, seed: Int) -> Double {
            let cells = side / cell
            let fx = x / Double(cell), fy = y / Double(cell)
            let x0 = Int(floor(fx)), y0 = Int(floor(fy))
            let tx = fx - Double(x0), ty = fy - Double(y0)
            let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
            func at(_ a: Int, _ b: Int) -> Double { hash(((a % cells) + cells) % cells, ((b % cells) + cells) % cells, seed) }
            let top = at(x0, y0) + (at(x0 + 1, y0) - at(x0, y0)) * sx
            let bottom = at(x0, y0 + 1) + (at(x0 + 1, y0 + 1) - at(x0, y0 + 1)) * sx
            return top + (bottom - top) * sy
        }
        for y in 0..<side {
            for x in 0..<side {
                let fx = Double(x), fy = Double(y)
                var v = noise(fx, fy, cell: 64, seed: 1) * 0.55 + noise(fx, fy, cell: 32, seed: 2) * 0.3
                v += noise(fx, fy, cell: 8, seed: 3) * 0.1 + noise(fx, fy, cell: 4, seed: 4) * 0.05
                height[y * side + x] = v
            }
        }
        // Thumb marks: shallow rings of ridges.
        for mark in 0..<5 {
            let cx = hash(mark, 1, 9) * Double(side), cy = hash(mark, 2, 9) * Double(side)
            let r = 22 + hash(mark, 3, 9) * 26
            for y in 0..<side {
                for x in 0..<side {
                    var dx = Double(x) - cx, dy = Double(y) - cy
                    dx -= Double(side) * (dx / Double(side)).rounded()
                    dy -= Double(side) * (dy / Double(side)).rounded()
                    let d = sqrt(dx * dx + dy * dy * 1.6)
                    guard d < r else { continue }
                    let fadeOut = 1 - d / r
                    height[y * side + x] += sin(d * 1.1) * 0.05 * fadeOut
                }
            }
        }
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        let strength = 2.2
        for y in 0..<side {
            for x in 0..<side {
                let l = height[y * side + (x + side - 1) % side], r = height[y * side + (x + 1) % side]
                let d = height[((y + side - 1) % side) * side + x], up = height[((y + 1) % side) * side + x]
                var nx = (l - r) * strength, ny = (d - up) * strength
                var nz = 1.0
                let len = sqrt(nx * nx + ny * ny + nz * nz)
                nx /= len; ny /= len; nz /= len
                let i = (y * side + x) * 4
                pixels[i] = UInt8(max(0, min(255, (nx * 0.5 + 0.5) * 255)))
                pixels[i + 1] = UInt8(max(0, min(255, (ny * 0.5 + 0.5) * 255)))
                pixels[i + 2] = UInt8(max(0, min(255, (nz * 0.5 + 0.5) * 255)))
            }
        }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }()

    /// A soft studio: bright above, a large light up and to the left, dim below.
    static func studio() -> CGImage? {
        let width = 512, height = 256
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let sky = CGGradient(colorsSpace: nil, colors: [color(0x3A3632).cgColor, color(0x8F8A84).cgColor, color(0xD9D6D2).cgColor, color(0xF4F2EF).cgColor] as CFArray,
                             locations: [0, 0.42, 0.62, 1])!
        context.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        for (x, y, r) in [(0.38, 0.72, 0.16), (0.62, 0.7, 0.1), (0.88, 0.6, 0.12)] {
            let glow = CGGradient(colorsSpace: nil, colors: [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
            let center = CGPoint(x: Double(width) * x, y: Double(height) * y)
            context.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: CGFloat(Double(height) * r * 2), options: [])
        }
        return context.makeImage()
    }
}
