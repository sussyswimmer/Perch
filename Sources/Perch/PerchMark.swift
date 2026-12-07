import CoreGraphics

/// Perch's mark: the bar of tiles, which is the product, with a small bird sitting on its right
/// end. Built from circles, one ellipse and straight edges on a 100-unit box (y up), so every
/// curve is exact: no hand-placed control points. The app icon, the menu bar icon, the opening
/// animation and Settings all draw the same mark. Pure CoreGraphics: Scripts/make-icon.sh compiles
/// this file too, to draw Resources/AppIcon.icns and Resources/Brand.
///
/// Two drawings: the full mark, and a small one for 32 pixels and below, where the bird is larger
/// against the bar, the bar is thicker and the eye is left out.
enum PerchMark {
    // MARK: Geometry

    /// One drawing of the mark: the bar, the gap above it and the bird.
    struct Drawing {
        /// Left and right end of the bar.
        var barFrom: CGFloat
        var barTo: CGFloat
        var barBottom: CGFloat
        var barHeight: CGFloat
        /// Space between the top of the bar and the bird's belly.
        var gap: CGFloat
        /// Size of the bird against its own 24-unit drawing.
        var birdScale: CGFloat
        /// Where the bird's belly sits, measured from the right end of the bar.
        var birdInset: CGFloat
        var eye: Bool
    }

    static let full = Drawing(barFrom: 6, barTo: 94, barBottom: 32, barHeight: 12, gap: 2.4, birdScale: 1.36, birdInset: 22, eye: true)
    static let small = Drawing(barFrom: 4, barTo: 96, barBottom: 26, barHeight: 17, gap: 5, birdScale: 1.72, birdInset: 24, eye: false)

    /// The bird on a box of its own: belly at the origin, facing right, about 24 units tall.
    private static func birdShape(eye: Bool) -> CGPath {
        // Body: one ellipse, tipped up toward the head.
        var tilt = CGAffineTransform(translationX: 0, y: 7.4).rotated(by: 0.34)
        let body = CGPath(ellipseIn: CGRect(x: -12.6, y: -7.4, width: 25.2, height: 14.8), transform: &tilt)
        // Head: a circle up and forward.
        let head = CGPath(ellipseIn: CGRect(x: 9.4 - 5.9, y: 16.4 - 5.9, width: 11.8, height: 11.8), transform: nil)
        // Beak: a short wedge out of the front of the head.
        let beak = CGMutablePath()
        beak.move(to: CGPoint(x: 13.6, y: 18.9))
        beak.addLine(to: CGPoint(x: 20.2, y: 16.6))
        beak.addLine(to: CGPoint(x: 14.0, y: 14.2))
        beak.closeSubpath()
        // Tail: a straight-edged wedge out of the back, lifted a little.
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -7.0, y: 9.4))
        tail.addLine(to: CGPoint(x: -22.0, y: 13.6))
        tail.addLine(to: CGPoint(x: -19.6, y: 9.2))
        tail.addLine(to: CGPoint(x: -9.6, y: 2.0))
        tail.closeSubpath()
        var bird = body.union(head).union(beak).union(tail)
        if eye {
            bird = bird.subtracting(CGPath(ellipseIn: CGRect(x: 10.9 - 1.4, y: 17.6 - 1.4, width: 2.8, height: 2.8), transform: nil))
        }
        return bird
    }

    static func bar(_ d: Drawing) -> CGPath {
        let rect = CGRect(x: d.barFrom, y: d.barBottom, width: d.barTo - d.barFrom, height: d.barHeight)
        return CGPath(roundedRect: rect, cornerWidth: d.barHeight / 2, cornerHeight: d.barHeight / 2, transform: nil)
    }

    static func bird(_ d: Drawing) -> CGPath {
        var place = CGAffineTransform(translationX: d.barTo - d.birdInset, y: d.barBottom + d.barHeight + d.gap)
            .scaledBy(x: d.birdScale, y: d.birdScale)
        return birdShape(eye: d.eye).copy(using: &place) ?? birdShape(eye: d.eye)
    }

    /// The bird of the full drawing, with its eye.
    static let bird: CGPath = bird(full)
    /// The bird without the eye, for small sizes.
    static let plainBird: CGPath = bird(small)
    /// The bar the bird sits on: the dock itself.
    static let branch: CGPath = bar(full)
    static let perch: CGPath = branch

    /// Bar and bird as one shape, for one color.
    static let whole: CGPath = bird.union(branch)
    static let plainWhole: CGPath = plainBird.union(bar(small))

    /// The part of the 100-unit box the full mark covers.
    static let bounds: CGRect = whole.boundingBoxOfPath

    /// Puts `path`'s own bounds (or `box`) in the middle of `rect`, as large as `fill` of it allows.
    /// With `flipped`, y runs down, as in SwiftUI and flipped AppKit views.
    static func transform(into rect: CGRect, fill: CGFloat = 1, flipped: Bool = false, box: CGRect = bounds) -> CGAffineTransform {
        let scale = min(rect.width / box.width, rect.height / box.height) * fill
        return CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: flipped ? -scale : scale)
            .translatedBy(x: -box.midX, y: -box.midY)
    }

    /// `path` moved into `rect` by `transform(into:)`. Parts of the mark keep their places
    /// against each other, since they share the box of the whole mark.
    static func fitted(_ path: CGPath, into rect: CGRect, fill: CGFloat = 1, flipped: Bool = false, box: CGRect = bounds) -> CGPath {
        var t = transform(into: rect, fill: fill, flipped: flipped, box: box)
        return path.copy(using: &t) ?? path
    }

    // MARK: Colors

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
        )
    }

    /// The plate: one off-black, no gradient.
    static let plate: UInt32 = 0x161719
    /// The mark: one warm white.
    static let ink: UInt32 = 0xF4F3EF

    // MARK: The plate

    /// A rounded square with continuous corners, the shape of a macOS app icon: the curve starts
    /// further along each edge than a plain rounded rectangle's and eases into the corner.
    static func squircle(_ rect: CGRect, radius r: CGFloat) -> CGPath {
        // One corner of the curve, as offsets in units of the radius from the corner itself:
        // along the edge the path arrives on (x), then along the edge it leaves on (y).
        let curve: [(CGFloat, CGFloat)] = [
            (-1.08849323, 0), (-0.86840689, 0), (-0.66993427, 0.06549600),
            (-0.36745999, 0.17605311), (-0.17605311, 0.36745999), (-0.06549600, 0.66993427),
            (0, 0.86840689), (0, 1.08849323), (0, 1.52866471),
        ]
        // Corners in drawing order (y up): top right, bottom right, bottom left, top left, each
        // with the direction the path arrives in and the one it leaves in.
        let corners: [(CGPoint, CGVector, CGVector)] = [
            (CGPoint(x: rect.maxX, y: rect.maxY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: -1)),
            (CGPoint(x: rect.maxX, y: rect.minY), CGVector(dx: 0, dy: -1), CGVector(dx: -1, dy: 0)),
            (CGPoint(x: rect.minX, y: rect.minY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: 1)),
            (CGPoint(x: rect.minX, y: rect.maxY), CGVector(dx: 0, dy: 1), CGVector(dx: 1, dy: 0)),
        ]
        let path = CGMutablePath()
        for (index, (corner, arrive, leave)) in corners.enumerated() {
            func point(_ offset: (CGFloat, CGFloat)) -> CGPoint {
                CGPoint(
                    x: corner.x + r * (offset.0 * arrive.dx + offset.1 * leave.dx),
                    y: corner.y + r * (offset.0 * arrive.dy + offset.1 * leave.dy)
                )
            }
            let start = point((-1.52866471, 0))
            if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
            for step in stride(from: 0, to: curve.count, by: 3) {
                path.addCurve(to: point(curve[step + 2]), control1: point(curve[step]), control2: point(curve[step + 1]))
            }
        }
        path.closeSubpath()
        return path
    }

    // MARK: The icon

    /// Draws the app icon into `rect` of a y-up context: the mark in one color on a plate of one
    /// color. `rounded` draws the plate on Apple's icon grid (824 of 1024, continuous corners)
    /// with the shadow every icon in the Dock has; without it the plate fills the square, for
    /// places that round the corners themselves, such as a phone's Home Screen. At 32 pixels and
    /// below the small drawing is used.
    static func drawIcon(in context: CGContext, rect: CGRect, rounded: Bool = true) {
        let pixels = max(rect.width, rect.height) * (context.userSpaceToDeviceSpaceTransform.a.magnitude)
        let drawing = pixels <= 40 ? small : full
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 1024, y: rect.height / 1024)
        context.interpolationQuality = .high

        let plateRect = rounded ? CGRect(x: 100, y: 100, width: 824, height: 824) : CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let platePath = rounded ? squircle(plateRect, radius: 185.4) : CGPath(rect: plateRect, transform: nil)
        context.saveGState()
        if rounded {
            context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.3))
        }
        context.addPath(platePath)
        context.setFillColor(color(plate))
        context.fillPath()
        context.restoreGState()

        // The mark sits on the plate's middle, a touch above it, as the eye expects.
        let shape = bird(drawing).union(bar(drawing))
        let box = shape.boundingBoxOfPath
        let width = plateRect.width * (drawing.eye ? 0.64 : 0.78)
        let area = CGRect(x: plateRect.midX - width / 2, y: plateRect.midY - width / 2 + plateRect.height * 0.015, width: width, height: width)
        context.addPath(fitted(shape, into: area, box: box))
        context.setFillColor(color(ink))
        context.fillPath()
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
