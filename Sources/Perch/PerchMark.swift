import CoreGraphics

/// Perch's mark: a small songbird sitting on its perch, facing right. Drawn from curves on a
/// 100-unit box (y up), so the app icon, the menu bar icon, the opening animation and Settings
/// all draw the same bird at any size. Pure CoreGraphics: Scripts/make-icon.sh compiles this file
/// too, to draw Resources/AppIcon.icns.
enum PerchMark {
    /// The bird's outline: head, beak, back, tail, belly and chest in one closed curve.
    private static func outline() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 91, y: 63))                                   // beak tip
        p.addLine(to: CGPoint(x: 79.5, y: 68.5))                            // top of the beak
        p.addCurve(to: CGPoint(x: 64, y: 80), control1: CGPoint(x: 77.5, y: 76), control2: CGPoint(x: 71, y: 80))
        p.addCurve(to: CGPoint(x: 27, y: 45), control1: CGPoint(x: 52, y: 80), control2: CGPoint(x: 40, y: 62))
        p.addLine(to: CGPoint(x: 9, y: 31))                                 // tail, upper edge
        p.addCurve(to: CGPoint(x: 14.5, y: 26.5), control1: CGPoint(x: 8.2, y: 29), control2: CGPoint(x: 12, y: 26))
        p.addLine(to: CGPoint(x: 32, y: 35))                                // tail, lower edge
        p.addCurve(to: CGPoint(x: 64, y: 31), control1: CGPoint(x: 42, y: 27.5), control2: CGPoint(x: 54, y: 26.5))
        p.addCurve(to: CGPoint(x: 80, y: 60), control1: CGPoint(x: 76, y: 36), control2: CGPoint(x: 82, y: 49))
        p.closeSubpath()
        return p
    }

    /// The fold of the wing, one thin line from the shoulder to the tail.
    private static func wingLine() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 62, y: 59))
        p.addCurve(to: CGPoint(x: 33, y: 42.5), control1: CGPoint(x: 54, y: 61), control2: CGPoint(x: 41, y: 55))
        return p.copy(strokingWithWidth: 3, lineCap: .round, lineJoin: .round, miterLimit: 4)
    }

    private static func eye() -> CGPath {
        CGPath(ellipseIn: CGRect(x: 65.3, y: 65.6, width: 5.8, height: 5.8), transform: nil)
    }

    /// The bird with the eye and the fold of the wing cut out.
    static let bird: CGPath = outline().subtracting(eye()).subtracting(wingLine())

    /// The bird without the wing line, for small sizes such as the menu bar, where it would blur.
    static let plainBird: CGPath = outline().subtracting(eye())

    /// The branch the bird sits on.
    static let branch = CGPath(roundedRect: CGRect(x: 18, y: 15, width: 70, height: 6.4), cornerWidth: 3.2, cornerHeight: 3.2, transform: nil)

    /// The two legs, from the belly down into the branch.
    static let legs: CGPath = {
        let lines = CGMutablePath()
        lines.move(to: CGPoint(x: 49.5, y: 31)); lines.addLine(to: CGPoint(x: 48, y: 19))
        lines.move(to: CGPoint(x: 57, y: 31)); lines.addLine(to: CGPoint(x: 57.5, y: 19))
        return lines.copy(strokingWithWidth: 2.4, lineCap: .butt, lineJoin: .round, miterLimit: 4)
    }()

    /// The perch: the branch and the legs that hold on to it, drawn in the same warm color.
    static let perch: CGPath = branch.union(legs)

    /// Bird and perch as one shape, for one color.
    static let whole: CGPath = bird.union(perch)
    static let plainWhole: CGPath = plainBird.union(perch)

    /// The part of the 100-unit box the mark covers.
    static let bounds: CGRect = plainWhole.boundingBoxOfPath

    /// Puts the mark's bounds in the middle of `rect`, as large as `fill` of it allows.
    /// With `flipped`, y runs down, as in SwiftUI and flipped AppKit views.
    static func transform(into rect: CGRect, fill: CGFloat = 1, flipped: Bool = false) -> CGAffineTransform {
        let scale = min(rect.width / bounds.width, rect.height / bounds.height) * fill
        return CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: flipped ? -scale : scale)
            .translatedBy(x: -bounds.midX, y: -bounds.midY)
    }

    /// `path` moved into `rect` by `transform(into:)`.
    static func fitted(_ path: CGPath, into rect: CGRect, fill: CGFloat = 1, flipped: Bool = false) -> CGPath {
        var t = transform(into: rect, fill: fill, flipped: flipped)
        return path.copy(using: &t) ?? path
    }

    // MARK: Colors

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
        )
    }

    /// Night sky of the icon, top to bottom.
    static let sky: [UInt32] = [0x34508F, 0x1B2747, 0x0C111E]
    static let skyStops: [CGFloat] = [0, 0.55, 1]
    /// The bird, lit from above.
    static let feather: [UInt32] = [0xFFFFFF, 0xDCE3EE]
    /// The branch, warm.
    static let wood: [UInt32] = [0xFFC861, 0xF08A24]

    private static func gradient(_ hexes: [UInt32], _ stops: [CGFloat]? = nil) -> CGGradient {
        CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: hexes.map { color($0) } as CFArray,
            locations: stops ?? hexes.indices.map { CGFloat($0) / CGFloat(max(hexes.count - 1, 1)) }
        )!
    }

    // MARK: The icon

    /// Draws the app icon into `rect` of a y-up context. `rounded` draws the macOS plate with its
    /// margin and shadow (the .icns); without it the sky fills the whole square, for places that
    /// round the corners themselves, such as a phone's Home Screen.
    static func drawIcon(in context: CGContext, rect: CGRect, rounded: Bool = true) {
        // Everything is laid out on the 1024-unit grid of a macOS icon.
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 1024, y: rect.height / 1024)
        context.interpolationQuality = .high

        let plate = rounded ? CGRect(x: 100, y: 100, width: 824, height: 824) : CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let platePath = rounded
            ? CGPath(roundedRect: plate, cornerWidth: 186, cornerHeight: 186, transform: nil)
            : CGPath(rect: plate, transform: nil)

        if rounded {
            // The plate's own shadow, as on the other icons in the Dock.
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.35))
            context.addPath(platePath)
            context.setFillColor(color(0x101522))
            context.fillPath()
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(platePath)
        context.clip()
        context.drawLinearGradient(gradient(sky, skyStops), start: CGPoint(x: 512, y: plate.maxY), end: CGPoint(x: 512, y: plate.minY), options: [])
        // A soft light up and to the left.
        let sheen = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(0xFFFFFF, 0.10), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
        let light = CGPoint(x: plate.minX + plate.width * 0.28, y: plate.maxY - plate.height * 0.08)
        context.drawRadialGradient(sheen, startCenter: light, startRadius: 0, endCenter: light, endRadius: plate.width * 0.68, options: [])
        if rounded {
            // A thin light along the edge, as on glass.
            context.setStrokeColor(color(0xFFFFFF, 0.14))
            context.setLineWidth(4)
            context.addPath(CGPath(roundedRect: plate.insetBy(dx: 2, dy: 2), cornerWidth: 184, cornerHeight: 184, transform: nil))
            context.strokePath()
        }
        context.restoreGState()

        // The mark, with the branch low on the plate.
        let area = CGRect(x: plate.midX - plate.width * 0.334, y: plate.minY + plate.height * 0.183, width: plate.width * 0.668, height: plate.width * 0.668)
        let branch = fitted(perch, into: area)
        let body = fitted(bird, into: area)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -plate.width * 0.017), blur: plate.width * 0.036, color: color(0x000000, 0.45))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        for (shape, colors) in [(branch, wood), (body, feather)] {
            context.saveGState()
            context.addPath(shape)
            context.clip()
            let box = shape.boundingBoxOfPath
            context.drawLinearGradient(gradient(colors), start: CGPoint(x: box.midX, y: box.maxY), end: CGPoint(x: box.midX, y: box.minY), options: [])
            context.restoreGState()
        }
        context.endTransparencyLayer()
        context.restoreGState()
        context.restoreGState()
    }

    /// The icon as a picture of `side` pixels.
    static func iconImage(side: Int, rounded: Bool = true) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        drawIcon(in: context, rect: CGRect(x: 0, y: 0, width: side, height: side), rounded: rounded)
        return context.makeImage()
    }
}
