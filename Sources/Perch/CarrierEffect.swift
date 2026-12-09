import AppKit
import ImageIO
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers

// The arrival of a Carrier picture, drawn over the whole screen: a gate of dots opens on the
// right edge, Perch's bird flies out of it with the picture on a cord, holds it up, and lets it
// go into the notch. Everything is Core Animation, so the window server moves it.

/// The bird in flight. It faces left, the way it flies across the screen. The character maps below
/// set its size; the bird itself is drawn from Perch's mark.
enum CarrierBird {
    // b body, d wing, w belly, k eye, o beak and feet. Sixteen columns.
    static let up = [
        "........dd......",
        ".......dddd.....",
        "......ddddd.....",
        "...bbbbdddd.....",
        "..bkbbbbdddbb...",
        "oobbbbbbbbbbbbb.",
        ".obbbbbbbbbbbbbb",
        "..bbwwwwwwbbb...",
        "...bwwwwwwb.....",
        "....bbbbbb......",
        "......o..o......",
    ]
    static let down = [
        "................",
        "................",
        "................",
        "...bbbb.........",
        "..bkbbbbbbbbb...",
        "oobbbbbbbbbbbbb.",
        ".obbbbddddbbbbbb",
        "..bbwwddddbbb...",
        "...bwwwddddb....",
        "....bbbbdddd....",
        "......o..odd....",
    ]
    static let columns = 16
    /// The plain grey screen of the checks and of the small screens in the settings.
    static let standIn: UInt32 = 0x333333

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
        )
    }

    private static func ink(_ cell: Character) -> CGColor {
        switch cell {
        case "b": return color(0x56C2FF)
        case "d": return color(0x2F8FCC)
        case "k": return color(0x14161A)
        case "o": return color(0xFFB13B)
        default: return color(0xF4F7FA)
        }
    }

    private static func fill(_ rows: [String], in context: CGContext, origin: CGPoint, cell: CGFloat) {
        for (r, line) in rows.enumerated() {
            for (c, character) in line.enumerated() where character != "." {
                context.setFillColor(ink(character))
                context.fill(CGRect(
                    x: origin.x + CGFloat(c) * cell, y: origin.y + CGFloat(rows.count - 1 - r) * cell,
                    width: cell, height: cell
                ))
            }
        }
    }

    /// One frame as a small picture, a few pixels for each cell. The layer scales it without blur.
    static func image(_ rows: [String], cell: Int = 4) -> CGImage? {
        let width = (rows.first?.count ?? 0) * cell, height = rows.count * cell
        guard width > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        fill(rows, in: context, origin: .zero, cell: CGFloat(cell))
        return context.makeImage()
    }

    /// The bird of Perch's mark, facing left the way it flies, tipped up or down a little for each
    /// beat of its wings. The same bird as the app icon.
    static func markImage(size: CGSize, tilt: CGFloat, scale: CGFloat = 2) -> CGImage? {
        let width = Int(size.width * scale), height = Int(size.height * scale)
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let w = CGFloat(width), h = CGFloat(height)
        let shape = PerchMark.bird
        let path = PerchMark.fitted(shape, into: CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: w * 0.1, dy: h * 0.1), box: shape.boundingBoxOfPath)
        context.translateBy(x: w / 2, y: h / 2)
        context.scaleBy(x: -1, y: 1)
        context.rotate(by: tilt)
        context.translateBy(x: -w / 2, y: -h / 2)
        // A soft shadow, so the light bird reads over a light window too.
        context.setShadow(offset: .zero, blur: 5 * scale, color: color(0x000000, 0.4))
        context.addPath(path)
        context.setFillColor(color(PerchMark.ink))
        context.fillPath()
        return context.makeImage()
    }

    /// The icon the phone puts on its Home Screen: Perch's app icon, filling the square, since the
    /// phone rounds the corners itself.
    static func icon(side: Int) -> Data? {
        guard let image = PerchMark.iconImage(side: side, rounded: false) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

@MainActor
final class CarrierOverlay {
    static let shared = CarrierOverlay()
    nonisolated static let length = 3.2

    private(set) var panel: NSPanel?
    private var run = 0

    private init() {}

    /// Plays the arrival of one picture, or of the first of several. Without a file it shows a
    /// drawn picture, for the button in the settings and for the checks.
    /// Without a style it plays the one the settings name.
    func play(file: URL?, count: Int, backdrop: Bool = false, style: PortalStyle? = nil) {
        run += 1
        let mine = run
        let style = style ?? PortalStyle.next
        guard let file else {
            let sample = Decoded(image: Self.samplePicture())
            DispatchQueue.global(qos: .userInitiated).async {
                PortalStyle.warm(style)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.show(sample.image, count: count, backdrop: backdrop, style: style, run: mine) }
                }
            }
            return
        }
        // The picture is read away from the main thread: a large one takes a moment. Clay and Glass
        // get the graphics card ready there too.
        DispatchQueue.global(qos: .userInitiated).async {
            let read = Decoded(image: Self.thumbnail(file))
            PortalStyle.warm(style)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.show(read.image, count: count, backdrop: backdrop, style: style, run: mine) }
            }
        }
    }

    private struct Decoded: @unchecked Sendable {
        let image: CGImage?
    }

    /// Takes the arrival off the screen, and stops what draws by its own clock in it (Clay, Glass):
    /// a window put away keeps its views, so they would not stop by themselves.
    private func close() {
        (panel?.contentView as? CarrierScene)?.players.forEach { $0.stop() }
        panel?.orderOut(nil)
    }

    private func show(_ picture: CGImage?, count: Int, backdrop: Bool, style: PortalStyle, run mine: Int) {
        guard run == mine, let picture, let screen = NSScreen.screens.first else { return }
        close()

        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let scene = CarrierScene(frame: NSRect(origin: .zero, size: screen.frame.size))
        panel.contentView = scene
        panel.setFrame(screen.frame, display: false)
        panel.orderFrontRegardless()
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        scene.build(
            picture: picture, count: max(count, 1),
            notchDrop: max(screen.safeAreaInsets.top, 24) / 2,
            reduced: reduced,
            backdrop: backdrop, scale: screen.backingScaleFactor, style: style
        )
        self.panel = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduced ? Self.length : style.length) + 0.15) {
            MainActor.assumeIsolated {
                guard self.run == mine else { return }
                self.close()
                self.panel = nil
            }
        }
    }

    /// A small copy of the picture, turned the right way up. The file itself is not changed.
    nonisolated static func thumbnail(_ url: URL, side: Int = 1000) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// A drawn evening sky, so the checks and the settings button need no picture of anyone's.
    nonisolated static func samplePicture() -> CGImage? {
        let width = 880, height = 660
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let colors = [CarrierBird.color(0xFFB13B), CarrierBird.color(0xE86A5C), CarrierBird.color(0x24376A), CarrierBird.color(0x101A33)] as CFArray
        if let sky = CGGradient(colorsSpace: nil, colors: colors, locations: [0, 0.3, 0.72, 1]) {
            context.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        }
        context.setFillColor(CarrierBird.color(0xFFF1D0))
        context.fillEllipse(in: CGRect(x: 560, y: 150, width: 150, height: 150))
        context.setFillColor(CarrierBird.color(0x0B0D13))
        context.move(to: CGPoint(x: 0, y: 0))
        context.addLine(to: CGPoint(x: 0, y: 150))
        context.addCurve(to: CGPoint(x: 880, y: 110), control1: CGPoint(x: 280, y: 290), control2: CGPoint(x: 560, y: 40))
        context.addLine(to: CGPoint(x: 880, y: 0))
        context.closePath()
        context.fillPath()
        return context.makeImage()
    }
}

/// The layers of one arrival. Times are seconds from the moment the picture is whole on this Mac.
final class CarrierScene: NSView {
    private(set) var start: CFTimeInterval = 0
    /// What draws by its own clock in this scene (Clay, Glass), held and stopped with it.
    var players: [PortalPlayer] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { players.forEach { $0.stop() } }
    }

    /// Adds one animation that keeps its last value. The first one on a key path also holds its
    /// first value until it begins; a later one takes over from it at its own time.
    func key(
        _ layer: CALayer, _ path: String, _ values: [Any], times: [Double]? = nil, at delay: Double, for duration: Double,
        timing: CAMediaTimingFunctionName = .easeOut, fill: CAMediaTimingFillMode = .both
    ) {
        let animation = CAKeyframeAnimation(keyPath: path)
        animation.values = values
        animation.keyTimes = times?.map { NSNumber(value: $0) }
        animation.beginTime = start + delay
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: timing)
        animation.fillMode = fill
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: path + "@" + String(delay))
    }

    /// Stops the scene at one moment of the arrival, for a still picture of it.
    func hold(at time: Double) {
        layer?.speed = 0
        layer?.timeOffset = start + time
        players.forEach { $0.hold(at: time) }
    }

    func build(picture: CGImage, count: Int, notchDrop: CGFloat, reduced: Bool, backdrop: Bool, scale: CGFloat, style: PortalStyle = .courier) {
        guard let root = layer else { return }
        let width = bounds.width, height = bounds.height
        let u = min(width, height) / 900
        start = root.convertTime(CACurrentMediaTime(), from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if backdrop {
            // A plain grey screen stands in for the desktop in the checks and the settings.
            let back = CALayer()
            back.frame = bounds
            back.backgroundColor = CarrierBird.color(CarrierBird.standIn)
            root.addSublayer(back)
        }

        // The picture is let go a second before the end. The longer arrivals hold it up for as long as the bird does.
        let leave = reduced ? 2.3 : style.length - 1

        // The screen dims a little, so the arrival reads over any window.
        let veil = CALayer()
        veil.frame = bounds
        veil.backgroundColor = NSColor.black.cgColor
        veil.opacity = 0
        root.addSublayer(veil)
        key(veil, "opacity", [0, 0.38], at: 0, for: 0.35)
        key(veil, "opacity", [0.38, 0], at: leave + 0.3, for: 0.6, fill: .forwards)

        // The card: the picture in a white edge, square, hung by the middle of its top.
        let aspect = CGFloat(picture.width) / CGFloat(max(picture.height, 1))
        let longest = 330 * u
        let inner = aspect >= 1
            ? CGSize(width: longest, height: max(longest / aspect, 110 * u))
            : CGSize(width: max(longest * aspect, 110 * u), height: longest)
        let edge = 7 * u
        let cardSize = CGSize(width: inner.width + edge * 2, height: inner.height + edge * 2)
        let card = CALayer()
        card.bounds = CGRect(origin: .zero, size: cardSize)
        card.anchorPoint = CGPoint(x: 0.5, y: 1)
        // More pictures on the way show as sheets behind the first.
        for turn in count > 1 ? [0.075, -0.05] : [] {
            let sheet = CALayer()
            sheet.frame = card.bounds
            sheet.backgroundColor = CarrierBird.color(0xD9D9D9)
            sheet.borderColor = CarrierBird.color(0x000000, 0.14)
            sheet.borderWidth = 1
            sheet.transform = CATransform3DMakeRotation(turn, 0, 0, 1)
            card.addSublayer(sheet)
        }
        let paper = CALayer()
        paper.frame = card.bounds
        paper.backgroundColor = CarrierBird.color(0xFFFFFF)
        card.addSublayer(paper)
        let photo = CALayer()
        photo.frame = card.bounds.insetBy(dx: edge, dy: edge)
        photo.contents = picture
        photo.contentsGravity = .resizeAspectFill
        photo.masksToBounds = true
        card.addSublayer(photo)

        let words = (count == 1 ? "1 PICTURE" : String(count) + " PICTURES") + " FROM YOUR PHONE"
        let caption = CATextLayer()
        caption.string = NSAttributedString(string: words, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 15 * u, weight: .medium),
            .foregroundColor: NSColor.white,
            .kern: 1.2 * u,
        ])
        caption.alignmentMode = .center
        caption.contentsScale = scale
        caption.bounds = CGRect(x: 0, y: 0, width: 780 * u, height: 24 * u)
        caption.opacity = 0
        // On the small screens in the settings the words would be a smudge.
        caption.isHidden = u < 0.4

        let notch = CGPoint(x: width / 2, y: height - notchDrop)

        if reduced {
            // No flight: the picture shows in the middle, then fades.
            let top = CGPoint(x: width / 2, y: height / 2 + cardSize.height / 2)
            card.position = top
            card.opacity = 0
            root.addSublayer(card)
            caption.position = CGPoint(x: width / 2, y: top.y - cardSize.height - 30 * u)
            root.addSublayer(caption)
            for layer in [card, caption] {
                key(layer, "opacity", [0, 1], at: 0.1, for: 0.3)
                key(layer, "opacity", [1, 0], at: leave, for: 0.4, fill: .forwards)
            }
            return
        }

        // Every arrival but the bird's is built in Portal.swift.
        if style != .courier {
            arrive(style, PortalStage(
                root: root, width: width, height: height, u: u, card: card, cardSize: cardSize, edge: edge,
                caption: caption, notch: notch, notchDrop: notchDrop, leave: leave, picture: picture
            ))
            return
        }

        // The gate: rings of dots around a point on the right edge, half of it off the screen.
        let gatePoint = CGPoint(x: width, y: height * 0.54)
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.bounds = CGRect(x: 0, y: 0, width: 1500 * u, height: 1500 * u)
        glow.position = gatePoint
        glow.colors = [CarrierBird.color(0xFFB13B, 0.75), CarrierBird.color(0x56C2FF, 0.3), CarrierBird.color(0x56C2FF, 0)]
        glow.locations = [0, 0.45, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.opacity = 0
        root.addSublayer(glow)
        key(glow, "opacity", [0, 1], at: 0.05, for: 0.4)
        key(glow, "transform.scale", [0.35, 1], at: 0.05, for: 0.5)
        key(glow, "opacity", [1, 0], at: 1.3, for: 0.6, fill: .forwards)

        // A thin ring runs out from the gate as it opens, and another as it shuts.
        for (index, begins) in [0.02, 1.28].enumerated() {
            let wave = CAShapeLayer()
            wave.bounds = CGRect(x: 0, y: 0, width: 1240 * u, height: 1240 * u)
            wave.position = gatePoint
            wave.path = CGPath(ellipseIn: wave.bounds.insetBy(dx: 4 * u, dy: 4 * u), transform: nil)
            wave.fillColor = nil
            wave.strokeColor = CarrierBird.color(index == 0 ? 0xFFB13B : 0xF4F7FA)
            wave.lineWidth = 3 * u
            wave.opacity = 0
            root.addSublayer(wave)
            key(wave, "opacity", [0, 0.9, 0], times: [0, 0.15, 1], at: begins, for: 0.75)
            key(wave, "transform.scale", index == 0 ? [0.05, 1] : [0.5, 1.15], at: begins, for: 0.75)
        }

        // Lines of dots stream out of the gate, the wind the bird rides in on.
        for index in 0..<10 {
            let length = (240 + CGFloat((index * 53) % 5) * 60) * u
            let streak = CAShapeLayer()
            let drawn = CGMutablePath()
            drawn.move(to: .zero)
            drawn.addLine(to: CGPoint(x: length, y: 0))
            streak.path = drawn
            streak.strokeColor = CarrierBird.color(index % 3 == 0 ? 0x56C2FF : 0xF4F7FA, 0.6)
            streak.lineWidth = (4 + CGFloat(index % 2) * 2) * u
            streak.lineCap = .round
            streak.lineDashPattern = [0.01, NSNumber(value: Double(14 * u))]
            streak.opacity = 0
            let y = gatePoint.y + (CGFloat(index) - 4.5) * 64 * u + CGFloat((index * 29) % 17) * u
            streak.position = CGPoint(x: width, y: y)
            root.addSublayer(streak)
            let begins = 0.22 + 0.07 * Double(index)
            key(streak, "position.x", [width, width * 0.12 - length], at: begins, for: 0.8, timing: .easeIn)
            key(streak, "opacity", [0, 1, 1, 0], times: [0, 0.15, 0.6, 1], at: begins, for: 0.8)
        }

        let ringColors: [UInt32] = [0xFFB13B, 0xF4F7FA, 0x56C2FF, 0xFFB13B, 0x2F8FCC, 0xF4F7FA, 0x56C2FF]
        for index in 0..<7 {
            let radius = (150 + 66 * CGFloat(index)) * u
            let dot = (14 - 1.3 * CGFloat(index)) * u
            let dots = max(Int((2 * CGFloat.pi * radius / (dot * 2.7)).rounded()), 12)
            let ring = CAReplicatorLayer()
            ring.bounds = CGRect(x: 0, y: 0, width: (radius + dot) * 2, height: (radius + dot) * 2)
            ring.position = gatePoint
            ring.instanceCount = dots
            ring.instanceTransform = CATransform3DMakeRotation(2 * CGFloat.pi / CGFloat(dots), 0, 0, 1)
            ring.instanceDelay = 1.2 / Double(dots)
            ring.opacity = 0
            let bead = CALayer()
            bead.bounds = CGRect(x: 0, y: 0, width: dot, height: dot)
            bead.cornerRadius = dot / 2
            bead.position = CGPoint(x: ring.bounds.midX + radius, y: ring.bounds.midY)
            bead.backgroundColor = CarrierBird.color(ringColors[index])
            ring.addSublayer(bead)
            // A wave of light runs round each ring.
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 1
            twinkle.toValue = 0.25
            twinkle.duration = 0.6
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            bead.add(twinkle, forKey: "twinkle")
            root.addSublayer(ring)

            let wait = 0.045 * Double(index)
            key(ring, "opacity", [0, 1], at: wait, for: 0.22)
            key(ring, "transform.scale", [0.2, 1.08, 1], times: [0, 0.7, 1], at: wait, for: 0.5)
            key(ring, "transform.rotation.z", [0, index % 2 == 0 ? 1.1 : -1.1], at: 0, for: 2.2, timing: .linear)
            key(ring, "opacity", [1, 0], at: 1.3 + wait, for: 0.45, fill: .forwards)
            key(ring, "transform.scale", [1, 1.3], at: 1.3 + wait, for: 0.45, timing: .easeIn, fill: .forwards)
        }

        // The bird and the way it flies: out of the gate, down a little, up to the middle.
        let cell = u < 0.4 ? 13 * u : max((13 * u).rounded(), 5)
        let birdSize = CGSize(width: cell * CGFloat(CarrierBird.columns), height: cell * CGFloat(CarrierBird.up.count))
        let cord = 44 * u
        let together = birdSize.height + cord + cardSize.height
        let from = CGPoint(x: width + 260 * u, y: gatePoint.y)
        let hold = CGPoint(x: width / 2, y: height / 2 + together / 2 - birdSize.height / 2)
        let bend = CGPoint(x: width * 0.8, y: height * 0.4)
        func along(_ s: CGFloat) -> CGPoint {
            let a = (1 - s) * (1 - s), b = 2 * (1 - s) * s, c = s * s
            return CGPoint(x: a * from.x + b * bend.x + c * hold.x, y: a * from.y + b * bend.y + c * hold.y)
        }
        let takeoff = 0.3, flying = 1.15
        let steps = 48
        let flight: [CGPoint] = (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps)
            return along(1 - pow(1 - t, 3))
        }
        let hang = CGPoint(x: 0, y: -(birdSize.height / 2 + cord))

        // Dots stay behind where the bird has been.
        let trailColors: [UInt32] = [0xFFB13B, 0xF4F7FA, 0x56C2FF]
        for index in 0..<24 {
            let s = CGFloat(index + 1) / 25
            let point = along(s)
            let side = (7 + CGFloat(index % 3) * 4) * u
            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            // The same scatter every time, so the trail looks placed and not random.
            let scatter = CGFloat((index * 37) % 23) - 11
            dot.position = CGPoint(x: point.x + scatter * 1.2 * u, y: point.y + (scatter * 2.4 + 30) * u)
            dot.backgroundColor = CarrierBird.color(trailColors[index % 3])
            dot.opacity = 0
            root.addSublayer(dot)
            let passed = takeoff + flying * Double(1 - pow(1 - s, 1.0 / 3.0))
            key(dot, "opacity", [0, 1, 1, 0], times: [0, 0.12, 0.5, 1], at: passed + 0.06, for: 0.85)
            key(dot, "transform.scale", [0.3, 1.4, 1], times: [0, 0.3, 1], at: passed + 0.06, for: 0.4)
        }

        card.position = CGPoint(x: from.x + hang.x, y: from.y + hang.y)
        root.addSublayer(card)
        caption.position = CGPoint(x: width / 2, y: hold.y + hang.y - cardSize.height - 36 * u)
        root.addSublayer(caption)

        let bird = CALayer()
        bird.bounds = CGRect(origin: .zero, size: birdSize)
        bird.position = from
        let wingsUp = CarrierBird.markImage(size: birdSize, tilt: 0.14)
        let wingsDown = CarrierBird.markImage(size: birdSize, tilt: -0.06)
        bird.contents = wingsUp
        if let wingsUp, let wingsDown {
            let flap = CAKeyframeAnimation(keyPath: "contents")
            flap.values = [wingsUp, wingsDown]
            flap.calculationMode = .discrete
            flap.duration = 0.24
            flap.repeatCount = .infinity
            bird.add(flap, forKey: "flap")
        }
        let line = CAShapeLayer()
        let drawn = CGMutablePath()
        drawn.move(to: CGPoint(x: birdSize.width / 2, y: cell * 0.5))
        drawn.addLine(to: CGPoint(x: birdSize.width / 2, y: -cord))
        line.path = drawn
        line.strokeColor = CarrierBird.color(0xF4F7FA, 0.85)
        line.lineWidth = max(2 * u, 1.5)
        bird.addSublayer(line)
        root.addSublayer(bird)

        // Flight.
        key(bird, "position", flight.map { NSValue(point: $0) }, at: takeoff, for: flying, timing: .linear)
        key(card, "position", flight.map { NSValue(point: CGPoint(x: $0.x + hang.x, y: $0.y + hang.y)) }, at: takeoff, for: flying, timing: .linear)
        key(bird, "transform.rotation.z", [0.1, -0.06, 0], times: [0, 0.6, 1], at: takeoff, for: flying)
        // The card swings behind the bird, then settles.
        key(card, "transform.rotation.z", [0, 0.3, 0.2, -0.11, 0.05, 0], times: [0, 0.22, 0.58, 0.78, 0.92, 1], at: takeoff, for: 1.65, timing: .linear)

        // Holding it up.
        let landed = takeoff + flying
        for layer in [bird, card] {
            key(layer, "transform.translation.y", [0, 7 * u, 0, -5 * u, 0], at: landed, for: leave - landed, timing: .easeInEaseOut)
        }
        key(caption, "opacity", [0, 1], at: landed + 0.05, for: 0.25)
        key(caption, "transform.translation.y", [-8 * u, 0], at: landed + 0.05, for: 0.3)
        key(caption, "opacity", [1, 0], at: leave - 0.05, for: 0.2, fill: .forwards)

        // Letting go: the picture goes up into the notch, the bird flies on.
        key(line, "opacity", [1, 0], at: leave, for: 0.06, fill: .forwards)
        let cardHold = CGPoint(x: hold.x + hang.x, y: hold.y + hang.y)
        key(card, "position", [NSValue(point: cardHold), NSValue(point: CGPoint(x: cardHold.x, y: cardHold.y - 26 * u)), NSValue(point: notch)],
            times: [0, 0.28, 1], at: leave, for: 0.6, timing: .easeIn, fill: .forwards)
        key(card, "transform.scale", [1, 1.03, 0.04], times: [0, 0.28, 1], at: leave, for: 0.6, timing: .easeIn, fill: .forwards)
        key(card, "opacity", [1, 1, 0], times: [0, 0.8, 1], at: leave, for: 0.6, fill: .forwards)
        let away = CGMutablePath()
        away.move(to: hold)
        away.addQuadCurve(to: CGPoint(x: -width * 0.12, y: height * 0.88), control: CGPoint(x: width * 0.28, y: hold.y - 30 * u))
        let exit = CAKeyframeAnimation(keyPath: "position")
        exit.path = away
        exit.beginTime = start + leave
        exit.duration = 0.85
        exit.timingFunction = CAMediaTimingFunction(name: .easeIn)
        exit.fillMode = .forwards
        exit.isRemovedOnCompletion = false
        bird.add(exit, forKey: "exit")
        key(bird, "transform.rotation.z", [0, -0.3], at: leave, for: 0.5, fill: .forwards)
    }
}

// MARK: Checks (development aids)

/// --carrier-frames <dir>   plays the arrival over a grey backdrop and saves pictures of it.
///                          --picture <file> and --count <n> choose what arrives, --style <name>
///                          which arrival (courier, signal, comet, clay, glass). With --watch it saves
///                          nothing: taking a picture holds the main thread, which stops Glass, so to
///                          see that one move, record the screen while it plays.
/// --carrier-serve <dir>    runs the server alone with a key it prints and saves into <dir>, until it
///                          is stopped. --port <n>, --pages <dir>, --effect. No setting is read or written.
/// --carrier-try            the real thing without the rest of Perch: the server on the real port
///                          with the real key and folder, the arrival on the screen, and a window
///                          with the code for the phone. For trying a build beside a running Perch.
@MainActor
enum CarrierCheck {
    private static var server: CarrierServer?
    private static var window: NSWindow?
    private static var seen: Set<String> = []

    private static func value(_ flag: String) -> String? {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    /// True when one of the checks was asked for and now runs.
    static func run() -> Bool {
        if let directory = value("--carrier-frames") {
            let style = value("--style").flatMap { PortalStyle(rawValue: $0) } ?? .courier
            CarrierOverlay.shared.play(
                file: value("--picture").map { URL(fileURLWithPath: $0) },
                count: value("--count").flatMap { Int($0) } ?? 1, backdrop: true,
                style: style
            )
            let times = style == .courier
                ? [0.3, 0.6, 0.9, 1.25, 1.6, 2.1, 2.45, 2.7]
                : [0.25, 0.5, 0.75, 1.0, 1.2, 1.4, 1.6, 1.85, 2.2, 2.7, 3.05, 3.3].map { $0 * style.length / 4.0 }
            for (index, time) in times.enumerated() where !CommandLine.arguments.contains("--watch") {
                DispatchQueue.main.asyncAfter(deadline: .now() + time) {
                    MainActor.assumeIsolated { capture(to: directory + "/arrival-" + String(index + 1) + ".png") }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + style.length + 0.1) { exit(0) }
            return true
        }
        if CommandLine.arguments.contains("--carrier-try") {
            let carrier = Carrier.shared
            let server = CarrierServer(
                key: carrier.key, folder: carrier.folder, pages: Carrier.pages, macName: Carrier.macName, look: PortalStyle.look,
                onState: { ok, problem in
                    print(ok ? "listening on " + String(Carrier.port) : "not listening: " + (problem ?? "stopped"))
                    fflush(stdout)
                },
                onArrival: { arrival in
                    print("saved " + arrival.file.path)
                    fflush(stdout)
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            guard seen.insert(arrival.batch).inserted else { return }
                            CarrierOverlay.shared.play(file: arrival.file, count: arrival.count, style: PortalStyle(rawValue: arrival.style))
                        }
                    }
                }
            )
            self.server = server
            server.start(port: Carrier.port)
            let base = ":" + String(Carrier.port) + "/?k=" + carrier.key
            let view = CarrierTryView(
                nameLink: Carrier.localName().map { "http://" + $0 + ".local" + base },
                addressLink: Carrier.address().map { "http://" + $0 + base },
                folder: carrier.folder.path
            )
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 520), styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Carrier test"
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = Film.groundNS
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.center()
            window.level = .floating
            window.orderFrontRegardless()
            self.window = window
            return true
        }
        if let directory = value("--carrier-serve") {
            let port = value("--port").flatMap { Int($0) } ?? Carrier.port + 1
            let effect = CommandLine.arguments.contains("--effect")
            // A key for this run only, so no copy of Perch ever listens with a key that is written down.
            let key = Carrier.newKey()
            print("key " + key)
            let server = CarrierServer(
                key: key, folder: URL(fileURLWithPath: directory, isDirectory: true),
                pages: value("--pages").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? Carrier.pages,
                macName: "Check Mac", look: value("--style") ?? PortalStyle.courier.rawValue,
                onState: { ok, problem in
                    print(ok ? "listening on " + String(port) : "not listening: " + (problem ?? "stopped"))
                    fflush(stdout)
                },
                onArrival: { arrival in
                    print("saved " + arrival.file.lastPathComponent + ", batch " + arrival.batch + ", of " + String(arrival.count))
                    fflush(stdout)
                    guard effect else { return }
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { CarrierOverlay.shared.play(file: arrival.file, count: arrival.count, style: PortalStyle(rawValue: arrival.style)) }
                    }
                }
            )
            self.server = server
            server.start(port: port)
            return true
        }
        return false
    }

    /// A picture of the arrival window as the window server draws it.
    /// (The window of --carrier-try is the view below.)
    private static func capture(to path: String) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let window = CarrierOverlay.shared.panel,
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        // Only this window (option 8), at the size of a point (16), so the files stay small.
        guard let image = capture(.null, 8, UInt32(window.windowNumber), 1 | 16)?.takeRetainedValue() else {
            print("no picture of the window")
            return
        }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

/// The window of --carrier-try: the code for the phone, and a way to stop.
struct CarrierTryView: View {
    let nameLink: String?
    let addressLink: String?
    let folder: String
    @State private var byAddress = false

    private var link: String? { byAddress ? addressLink ?? nameLink : nameLink ?? addressLink }

    var body: some View {
        VStack(spacing: 14) {
            Text("Scan with the phone's camera").filmHeading(17).foregroundStyle(Film.ink)
            if let link, let code = Carrier.code(link) {
                Image(code, scale: 1, label: Text("Code that opens the Carrier page on a phone"))
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                    .padding(12)
                    .background(Color.white, in: Film.shape(Film.Radius.l))
                Text(link)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Film.secondary)
                    .textSelection(.enabled)
                    .multilineTextAlignment(.center)
            } else {
                Text("No network").foregroundStyle(Film.secondary)
            }
            HStack(spacing: 10) {
                Text("Use this Mac's address in the code").font(.system(size: 12)).foregroundStyle(Film.ink)
                FilmSwitch(isOn: $byAddress)
                    .accessibilityLabel("Use this Mac's address in the code")
            }
            .disabled(nameLink == nil || addressLink == nil)
            Text("Saved to " + folder)
                .font(.system(size: 11))
                .foregroundStyle(Film.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Play the Arrival") { CarrierOverlay.shared.play(file: nil, count: 1) }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                Button("Stop the Test") { exit(0) }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }
}
