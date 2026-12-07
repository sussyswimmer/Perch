// Draws Perch's first-launch film, Resources/Intro/intro.mp4, and its last frame, intro-end.png.
// Run through Scripts/make-intro.sh, which compiles this file together with
// Sources/Perch/PerchMark.swift, so the bird the film ends on is the bird the app draws.
//
// Black, and white light only. A few thin lines follow the line of the bird's back, level over
// the crown and down to the tail, carried on across the frame. Chrome light runs along them from
// the head toward the tail and gathers; the lines close in on the bird and fill with light, the
// perch line draws in to the branch, and the film rests on the plain white mark.
//
// The frame is the Settings window (840 x 800 points) at twice its size, and the mark ends
// exactly where OpeningAnimation puts it, so the app carries on from the last frame without a
// jump. The last 0.5 seconds are that frame, still.
//
// Usage: make-intro --video out.mp4 --end end.png [--scale 2] [--stills dir 0.5,1.2,...]
//                   [--ffmpeg /opt/homebrew/bin/ffmpeg]
import CoreGraphics
import Foundation
import ImageIO

// MARK: Frame

let stagePoints = CGSize(width: 840, height: 800)
let fps = 30
let seconds = 4.3

var scale: CGFloat = 2
var videoPath: String?
var endPath: String?
var stillsDir: String?
var stillTimes: [Double] = []
var ffmpeg = "/opt/homebrew/bin/ffmpeg"
do {
    var args = Array(CommandLine.arguments.dropFirst())
    while !args.isEmpty {
        let flag = args.removeFirst()
        func value() -> String {
            guard !args.isEmpty else { fatalError("missing value after " + flag) }
            return args.removeFirst()
        }
        switch flag {
        case "--video": videoPath = value()
        case "--end": endPath = value()
        case "--scale": scale = CGFloat(Double(value()) ?? 2)
        case "--ffmpeg": ffmpeg = value()
        case "--stills":
            stillsDir = value()
            stillTimes = value().split(separator: ",").compactMap { Double($0) }
        default: fatalError("unknown flag " + flag)
        }
    }
}

let width = Int(stagePoints.width * scale)
let height = Int(stagePoints.height * scale)
let count = width * height

/// Where OpeningAnimation draws the mark: a 128-point square in the middle of the window, the
/// mark in the part of it the app icon gives the bird.
let side: CGFloat = 128
let box = CGRect(x: stagePoints.width / 2 - side / 2, y: stagePoints.height / 2 - side / 2, width: side, height: side)
let area = CGRect(x: box.minX + side / 2 - side * 0.334, y: box.minY + side * 0.183, width: side * 0.668, height: side * 0.668)
/// Mark units (the 100-unit box of PerchMark, y up) to points, and back.
let toPoints = PerchMark.transform(into: area)
let toUnits = toPoints.inverted()
/// Mark units across one pixel.
let unitPerPixel = Float(1 / (toPoints.a * scale))

// MARK: Small math

@inline(__always) func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
@inline(__always) func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp01((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}
@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
/// 0 before a, 1 after b, an S between: in seconds.
@inline(__always) func phase(_ t: Float, _ a: Float, _ b: Float) -> Float { smooth(a, b, t) }

/// Even noise in -0.5...0.5 for a pixel and a frame: the grain.
@inline(__always) func hash(_ a: Int, _ b: UInt32) -> Float {
    var h = UInt32(truncatingIfNeeded: a) &* 2654435761 ^ b &* 2246822519
    h ^= h >> 15
    h = h &* 2246822519
    h ^= h >> 13
    h = h &* 3266489917
    h ^= h >> 16
    return Float(h & 0xFFFF) / 65535 - 0.5
}

// MARK: Paths as straight pieces

/// A point on a cubic curve.
func cubic(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p3: CGPoint, _ t: CGFloat) -> CGPoint {
    let u: CGFloat = 1 - t
    let a: CGFloat = u * u * u
    let b: CGFloat = 3 * u * u * t
    let c: CGFloat = 3 * u * t * t
    let d: CGFloat = t * t * t
    let x: CGFloat = a * p0.x + b * c1.x + c * c2.x + d * p3.x
    let y: CGFloat = a * p0.y + b * c1.y + c * c2.y + d * p3.y
    return CGPoint(x: x, y: y)
}

/// Straight pieces along a path, as (x0, y0, x1, y1).
func segments(of path: CGPath, steps: Int = 28) -> [SIMD4<Float>] {
    var out: [SIMD4<Float>] = []
    var start = CGPoint.zero
    var last = CGPoint.zero
    func line(_ a: CGPoint, _ b: CGPoint) {
        out.append(SIMD4<Float>(Float(a.x), Float(a.y), Float(b.x), Float(b.y)))
    }
    func curve(_ c1: CGPoint, _ c2: CGPoint, _ p: CGPoint) {
        var previous = last
        for i in 1...steps {
            let q = cubic(last, c1, c2, p, CGFloat(i) / CGFloat(steps))
            line(previous, q)
            previous = q
        }
        last = p
    }
    path.applyWithBlock { (element: UnsafePointer<CGPathElement>) in
        let e = element.pointee
        switch e.type {
        case .moveToPoint:
            start = e.points[0]
            last = start
        case .addLineToPoint:
            line(last, e.points[0])
            last = e.points[0]
        case .addQuadCurveToPoint:
            // A quadratic as the cubic it equals.
            let c = e.points[0], p = e.points[1]
            let c1 = CGPoint(x: last.x + (c.x - last.x) * 2 / 3, y: last.y + (c.y - last.y) * 2 / 3)
            let c2 = CGPoint(x: p.x + (c.x - p.x) * 2 / 3, y: p.y + (c.y - p.y) * 2 / 3)
            curve(c1, c2, p)
        case .addCurveToPoint:
            curve(e.points[0], e.points[1], e.points[2])
        case .closeSubpath:
            if last != start { line(last, start) }
            last = start
        @unknown default:
            break
        }
    }
    return out
}

@inline(__always) func distance(_ px: Float, _ py: Float, _ segs: UnsafeBufferPointer<SIMD4<Float>>) -> Float {
    var best = Float.greatestFiniteMagnitude
    for s in segs {
        let ax = px - s.x, ay = py - s.y
        let bx = s.z - s.x, by = s.w - s.y
        let h = clamp01((ax * bx + ay * by) / max(bx * bx + by * by, 1e-9))
        let dx = ax - bx * h, dy = ay - by * h
        best = min(best, dx * dx + dy * dy)
    }
    return best.squareRoot()
}

// MARK: The mark

/// The mark filled white on black, drawn by Core Graphics as the app draws it: the last frame.
let markCover: [UInt8] = {
    var pixels = [UInt8](repeating: 0, count: count)
    pixels.withUnsafeMutableBytes { raw in
        let context = CGContext(
            data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        context.setShouldAntialias(true)
        context.scaleBy(x: scale, y: scale)
        context.addPath(PerchMark.fitted(PerchMark.whole, into: area))
        context.setFillColor(gray: 1, alpha: 1)
        context.fillPath()
    }
    return pixels
}()

let markSegs = segments(of: PerchMark.whole)

/// Signed distance to the mark (units, < 0 inside) on a fine grid over its box, so the film can
/// draw the bird at any zoom.
let gridStep: Float = 0.08
let gridOrigin: Float = -12
let gridSide = 1550
let markGrid: [Float] = {
    var inside = [UInt8](repeating: 0, count: gridSide * gridSide)
    inside.withUnsafeMutableBytes { raw in
        let context = CGContext(
            data: raw.baseAddress, width: gridSide, height: gridSide, bitsPerComponent: 8, bytesPerRow: gridSide,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        context.scaleBy(x: CGFloat(1 / gridStep), y: CGFloat(1 / gridStep))
        context.translateBy(x: CGFloat(-gridOrigin), y: CGFloat(-gridOrigin))
        context.addPath(PerchMark.whole)
        context.setFillColor(gray: 1, alpha: 1)
        context.fillPath()
    }
    var grid = [Float](repeating: 0, count: gridSide * gridSide)
    markSegs.withUnsafeBufferPointer { marks in
        grid.withUnsafeMutableBufferPointer { g in
            let base = g.baseAddress!
            DispatchQueue.concurrentPerform(iterations: gridSide) { r in
                // Bitmap rows run top down; grid rows run bottom up.
                let memoryRow = gridSide - 1 - r
                for c in 0..<gridSide {
                    let x = gridOrigin + (Float(c) + 0.5) * gridStep
                    let y = gridOrigin + (Float(r) + 0.5) * gridStep
                    let d = distance(x, y, marks)
                    base[r * gridSide + c] = inside[memoryRow * gridSide + c] >= 128 ? -d : d
                }
            }
        }
    }
    return grid
}()

@inline(__always) func markDistance(_ x: Float, _ y: Float, _ g: UnsafeBufferPointer<Float>) -> Float {
    let fx = (x - gridOrigin) / gridStep - 0.5, fy = (y - gridOrigin) / gridStep - 0.5
    let limit = Float(gridSide - 2)
    if fx < 0 || fy < 0 || fx > limit || fy > limit { return 40 }
    let ix = Int(fx), iy = Int(fy)
    let tx = fx - Float(ix), ty = fy - Float(iy)
    let i = iy * gridSide + ix
    let a = mix(g[i], g[i + 1], tx), b = mix(g[i + gridSide], g[i + gridSide + 1], tx)
    return mix(a, b, ty)
}

// MARK: The line of the back

/// Level across the crown, down the back to the tip of the tail (the curves of PerchMark's
/// outline), carried on straight past both ends.
let crown = CGPoint(x: 64, y: 80)
let back: CGPath = {
    let p = CGMutablePath()
    let reach: CGFloat = 900
    let tail = CGPoint(x: 9, y: 31), rump = CGPoint(x: 27, y: 45)
    let dx = tail.x - rump.x, dy = tail.y - rump.y, l = (dx * dx + dy * dy).squareRoot()
    p.move(to: CGPoint(x: crown.x + reach, y: crown.y))
    p.addLine(to: crown)
    p.addCurve(to: rump, control1: CGPoint(x: 52, y: 80), control2: CGPoint(x: 40, y: 62))
    p.addLine(to: tail)
    p.addLine(to: CGPoint(x: tail.x + dx / l * reach, y: tail.y + dy / l * reach))
    return p
}()
let backSegs = segments(of: back)

/// The line as y over x (it runs one way in x), for which side of it a point is on.
let backProfile: [(Float, Float)] = backSegs.map { (($0.x + $0.z) / 2, ($0.y + $0.w) / 2) }.sorted { $0.0 < $1.0 }
func backY(_ x: Float) -> Float {
    var lo = 0, hi = backProfile.count - 1
    if x <= backProfile[lo].0 { return backProfile[lo].1 }
    if x >= backProfile[hi].0 { return backProfile[hi].1 }
    while hi - lo > 1 {
        let mid = (lo + hi) / 2
        if backProfile[mid].0 < x { lo = mid } else { hi = mid }
    }
    let (x0, y0) = backProfile[lo], (x1, y1) = backProfile[hi]
    return y0 + (y1 - y0) * (x - x0) / max(x1 - x0, 1e-6)
}

/// Arc length along the line at the start of each piece.
let backStarts: [Float] = {
    var out: [Float] = []
    var total: Float = 0
    for s in backSegs {
        out.append(total)
        total += ((s.z - s.x) * (s.z - s.x) + (s.w - s.y) * (s.w - s.y)).squareRoot()
    }
    return out
}()
/// Arc length at the crown, so that "along" counts from there toward the tail.
let crownAlong: Float = {
    var best = Float.greatestFiniteMagnitude, at: Float = 0
    for (i, s) in backSegs.enumerated() {
        let d = (s.x - Float(crown.x)) * (s.x - Float(crown.x)) + (s.y - Float(crown.y)) * (s.y - Float(crown.y))
        if d < best { best = d; at = backStarts[i] }
    }
    return at
}()

/// Distance to the line, signed (+ above), and how far along it the nearest point is: 0 at the
/// crown, about 80 at the tip of the tail, less than 0 out past the head.
@inline(__always) func backField(_ px: Float, _ py: Float, _ segs: UnsafeBufferPointer<SIMD4<Float>>, _ starts: UnsafeBufferPointer<Float>) -> (Float, Float) {
    var best = Float.greatestFiniteMagnitude
    var along: Float = 0
    for k in 0..<segs.count {
        let s = segs[k]
        let ax = px - s.x, ay = py - s.y
        let bx = s.z - s.x, by = s.w - s.y
        let l2 = max(bx * bx + by * by, 1e-9)
        let h = clamp01((ax * bx + ay * by) / l2)
        let dx = ax - bx * h, dy = ay - by * h
        let d = dx * dx + dy * dy
        if d < best {
            best = d
            along = starts[k] + h * l2.squareRoot()
        }
    }
    let d = best.squareRoot()
    return (py >= backY(px) ? d : -d, along - crownAlong)
}

// MARK: Pixels to mark units

/// The middle of the mark: the film zooms out around it.
let centre = SIMD2<Float>(Float(PerchMark.bounds.midX), Float(PerchMark.bounds.midY))
/// Each pixel's place in mark units when the film is at rest.
var unitX = [Float](repeating: 0, count: count)
var unitY = [Float](repeating: 0, count: count)
unitX.withUnsafeMutableBufferPointer { ux in
    unitY.withUnsafeMutableBufferPointer { uy in
        let uxB = ux.baseAddress!, uyB = uy.baseAddress!
        DispatchQueue.concurrentPerform(iterations: height) { row in
            for col in 0..<width {
                let point = CGPoint(x: (CGFloat(col) + 0.5) / scale, y: (CGFloat(height - row) - 0.5) / scale)
                let u = point.applying(toUnits)
                uxB[row * width + col] = Float(u.x)
                uyB[row * width + col] = Float(u.y)
            }
        }
    }
}

// MARK: The light

/// Light that travels: where it is along the back (s) and above it (d), how wide, how bright.
struct Pool {
    var t0: Float, t1: Float
    var s0: Float, s1: Float
    var d0: Float, d1: Float
    var ws: Float, wd: Float
    var gain: Float
}

/// In mark units before the zoom. The first comes in over the head and runs down the back, the
/// second up from past the tail, the third along the outer lines, the last gathers on the body.
let pools: [Pool] = [
    Pool(t0: 0.2, t1: 2.3, s0: -150, s1: 26, d0: 40, d1: 11, ws: 24, wd: 17, gain: 1.1),
    Pool(t0: 0.8, t1: 2.5, s0: 185, s1: 44, d0: 20, d1: 3, ws: 22, wd: 14, gain: 0.95),
    Pool(t0: 1.25, t1: 2.6, s0: -70, s1: 8, d0: 50, d1: 26, ws: 18, wd: 11, gain: 0.75),
    Pool(t0: 2.05, t1: 3.4, s0: 30, s1: 34, d0: 0, d1: -20, ws: 52, wd: 28, gain: 1.4),
]

@inline(__always) func poolLight(_ p: Pool, _ t: Float, _ s: Float, _ d: Float, spread: Float = 1) -> Float {
    guard t > p.t0 - 0.05, t < p.t1 + 0.7 else { return 0 }
    let k = clamp01((t - p.t0) / (p.t1 - p.t0))
    let e = 1 - powf(1 - k, 2.2)
    let cs = mix(p.s0, p.s1, e)
    let cd = mix(p.d0, p.d1, e)
    let life = smooth(p.t0, p.t0 + 0.55, t) * (1 - smooth(p.t1 - 0.2, p.t1 + 0.6, t))
    let ds = (s - cs) / (p.ws * spread * (1 + 0.6 * k))
    let dd = (d - cd) / (p.wd * spread)
    return p.gain * life * expf(-ds * ds - dd * dd)
}

/// The lines, as heights above the back line (mark units before the zoom), at the start and
/// once they have closed in on the bird.
let lineStart: [Float] = [-21, -10, 1.5, 13.5, 26.5, 40.5, 55.5]
let lineEnd: [Float] = [-64, -50, -38, -26.5, -15.5, -6, 0.6]
/// The perch: a line at the height of the branch that becomes the branch.
let branchY: Float = 15 + 3.2
let branchLeft: Float = 18 + 3.2, branchRight: Float = 88 - 3.2

/// Where the film looks (the point at the middle of the mark's place) and how far it is zoomed in.
func camera(_ t: Float) -> (x: Float, y: Float, z: Float) {
    let k = phase(t, 0.0, 3.7)
    // A slow start, most of the way in the middle, a long landing.
    let e = k < 0.42 ? 0.42 * powf(k / 0.42, 2.2) : 0.42 + 0.58 * (1 - powf(1 - (k - 0.42) / 0.58, 3))
    let z = mix(3.4, 1, e)
    let p = phase(t, 0.15, 3.35)
    return (mix(46, centre.x, p), mix(84, centre.y, p), z)
}

func frame(_ t: Float, into out: UnsafeMutablePointer<UInt8>) {
    let cam = camera(t)
    let z = cam.z
    let footprint = unitPerPixel / z

    // The timeline, in seconds.
    let converge = phase(t, 1.8, 3.2)             // the lines close in on the bird
    let shorten = phase(t, 1.2, 2.6)              // their ends draw in to the head and the tail
    let flood = phase(t, 2.7, 3.1)                // the lines on the bird fill with light
    let reflections = 1 - phase(t, 3.1, 3.5)      // and the last reflections slide off
    let gapsClose = phase(t, 3.12, 3.45)          // the lines close up into one shape
    let pour = phase(t, 3.3, 3.55)                // anything of the bird the lines missed
    let outside = 1 - phase(t, 2.75, 3.25)        // what is outside the bird goes
    let branchIn = phase(t, 0.55, 1.5)
    let drawIn = phase(t, 1.9, 3.25)              // the perch line's ends come in to the branch's
    let branchTo = phase(t, 3.0, 3.4)             // and it thickens to the branch
    let below = phase(t, 2.55, 2.85)              // the lines may reach below the perch: the legs
    let settle = phase(t, 3.55, 3.8)              // the exact mark takes over
    let seed = UInt32(truncatingIfNeeded: Int(t * 30 + 0.5) &* 7919)
    let sFar: Float = mix(-900, -30, shorten), sNear: Float = mix(1000, 82, shorten)
    // How far outside the bird the lines may still reach: all the way, then nowhere.
    let marginK = phase(t, 1.8, 2.65)
    let margin: Float = marginK >= 1 ? 0 : 3 / max(marginK * marginK, 0.0001) - 3

    var lines = [Float](repeating: 0, count: lineStart.count)
    for k in lines.indices {
        let delay = Float(lines.count - 1 - k) * 0.035   // the outer lines move first
        lines[k] = mix(lineStart[k], lineEnd[k], phase(t, 1.8 - delay, 3.2 - delay * 0.5))
    }
    let gap: Float = mix(1.0, 0.55, converge) * (1 - gapsClose)
    let rimWidth: Float = mix(0.32, 0.2, converge)
    let branchHalf = mix(0.32, 3.2, branchTo)

    backSegs.withUnsafeBufferPointer { segs in
        backStarts.withUnsafeBufferPointer { starts in
            markGrid.withUnsafeBufferPointer { mg in
                markCover.withUnsafeBufferPointer { mc in
                    DispatchQueue.concurrentPerform(iterations: height) { row in
                        for col in 0..<width {
                            let i = row * width + col
                            let x = cam.x + (unitX[i] - centre.x) / z
                            let y = cam.y + (unitY[i] - centre.y) / z
                            let (dTrue, s) = backField(x, y, segs, starts)
                            // Late on, height over the back is measured straight down, so the
                            // lines can run deep into the body without folding.
                            let d = mix(dTrue, y - backY(x), converge)
                            let grain = hash(i, seed)
                            let sm = markDistance(x, y, mg)

                            var light: Float = 0
                            var wide: Float = 0
                            for p in pools {
                                light += poolLight(p, t, s, d)
                                wide += poolLight(p, t, s, d, spread: 2.2)
                            }

                            // Which slat this is: between which two lines.
                            var k = 0
                            while k < lines.count - 1 && d > lines[k + 1] { k += 1 }
                            let within = d >= lines[0] - 0.5 && d <= lines[lines.count - 1] + 0.5
                            let ends = smooth(sFar - 8, sFar + 8, s) * (1 - smooth(sNear - 8, sNear + 8, s))
                            let aboveBranch = max(smooth(branchY + 3.4, branchY + 9, y), below * smooth(branchY + 3.1, branchY + 3.7, y))

                            var value: Float = 0
                            if within && ends > 0 {
                                // The liquid behind the slats, shifted a little in each one.
                                let a = s + Float(k) * 7
                                let liquid = 0.66 * sinf(a * 0.031 - t * 1.45 + 1.2 * sinf(d * 0.04 + a * 0.012 + t * 0.5))
                                    + 0.34 * sinf(a * 0.056 + d * 0.06 - t * 2.0 + 0.7 * sinf(a * 0.022 - t * 0.8))
                                // Chrome shows a light as bands that follow its curves: thin bent
                                // strokes where the light is faint, broad pools where it gathers.
                                // On the bird the light rises until the whole of it is lit.
                                let flooded = sm < 0 ? flood : 0
                                let w = 0.015 + 0.36 * min(light, 1.25)
                                let band = w - abs(liquid - 0.3)
                                let field = band + grain * 0.07 + flooded * flooded * 3.2
                                var lit = smooth(-0.03, 0.03, field) * smooth(0.03, 0.12, light + flooded)
                                // A horizon in the reflection: a hard dark edge, light again
                                // gradually above it.
                                let surface = sinf(a * 0.058 + d * 0.16 - t * 1.9 + 1.4 * sinf(a * 0.029 + d * 0.05 + t * 0.85)) + grain * 0.05
                                let horizon = smooth(-0.04, 0.0, surface) * (1 - smooth(0.02, 0.32, surface))
                                lit *= 1 - 0.82 * horizon * smooth(0.1, 0.35, field) * mix(1, reflections, flooded)
                                // The thin gaps between slats, and the bright rim each slat has
                                // along its edge where light is near.
                                var nearest = Float.greatestFiniteMagnitude
                                var rimAt = Float.greatestFiniteMagnitude
                                for line in lines {
                                    nearest = min(nearest, abs(d - line))
                                    rimAt = min(rimAt, abs(d - (line + gap * 0.5 + rimWidth * 0.5)))
                                }
                                let open = gap > 0 ? clamp01((nearest - gap * 0.5) / footprint + 0.5) : 1
                                let rim = clamp01((rimWidth * 0.5 - rimAt) / footprint + 0.5)
                                let fade = expf(-(s - 20) * (s - 20) / (260 * 260)) * expf(-d * d / (90 * 90))
                                let rimLight = 0.007 * phase(t, 0.2, 1.0) * fade
                                    + min(wide * 1.5, 1) * (0.5 + 0.5 * sinf(s * 0.05 - t * 2 + Float(k) * 1.3))
                                // Late on, only what lies on the bird stays.
                                let keep = clamp01((margin - sm) / max(footprint * 2, 0.6))
                                value = max(lit * open, rim * rimLight) * ends * aboveBranch * keep
                            }

                            // The perch line, with its own light running along it.
                            let span = 1600 * powf(1 - drawIn, 3)
                            let ex = max(branchLeft - span - x, x - branchRight - span, 0)
                            let bd = (ex * ex + (y - branchY) * (y - branchY)).squareRoot()
                            let bCover = clamp01((branchHalf - bd) / footprint + 0.5) * branchIn
                            if bCover > 0 {
                                let slide = mix(-170, 150, phase(t, 0.5, 2.7))
                                let ds = (x - slide) / 44
                                let glow = expf(-ds * ds) * 1.25
                                let bLiquid = 0.6 * sinf(x * 0.06 - t * 2.3 + 0.8 * sinf(x * 0.021 + t))
                                let gather = phase(t, 2.5, 3.2)
                                let bField = glow * 1.4 + bLiquid * 0.35 - 0.55 + grain * 0.13 + gather * 3
                                let bLit = 0.05 + 0.95 * smooth(-0.045, 0.045, bField)
                                value = max(value, bCover * bLit * mix(min(glow * 2 + 0.06, 1), 1, gather))
                            }

                            // Whatever of the bird the lines did not cover.
                            if pour > 0 { value = max(value, clamp01(-sm / footprint + 0.5) * pour) }
                            if sm > 0 { value *= outside }

                            // Light to an 8-bit code on a 2.2 curve, then the exact mark.
                            let code = mix(powf(clamp01(value), 1 / 2.2), Float(mc[i]) / 255, settle)
                            out[i] = UInt8(clamp01(code) * 255 + 0.5)
                        }
                    }
                }
            }
        }
    }
}

// MARK: Output

func writePNG(_ pixels: UnsafePointer<UInt8>, to path: String) {
    let data = Data(bytes: pixels, count: count)
    let provider = CGDataProvider(data: data as CFData)!
    let space = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
    let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
        space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
    )!
    let url = URL(fileURLWithPath: path) as CFURL
    let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("could not write " + path) }
}

let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
defer { buffer.deallocate() }

if let stillsDir {
    try? FileManager.default.createDirectory(atPath: stillsDir, withIntermediateDirectories: true)
    for time in stillTimes {
        frame(Float(time), into: buffer)
        writePNG(buffer, to: stillsDir + String(format: "/still-%.2f.png", time))
    }
}

if let endPath {
    markCover.withUnsafeBufferPointer { writePNG($0.baseAddress!, to: endPath) }
}

if let videoPath {
    // Gray frames into x264. Full-range gray becomes video-range BT.709 Y with flat chroma, which
    // AVFoundation shows as the same black and white the app draws.
    let process = Process()
    process.executableURL = URL(fileURLWithPath: ffmpeg)
    process.arguments = [
        "-v", "error", "-y",
        "-f", "rawvideo", "-pix_fmt", "gray", "-s", "\(width)x\(height)", "-r", "\(fps)", "-i", "-",
        "-vf", "scale=in_range=full:out_range=tv,format=yuv420p,setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709",
        "-c:v", "libx264", "-preset", "veryslow", "-crf", "16", "-tune", "film",
        "-profile:v", "high", "-pix_fmt", "yuv420p",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv",
        "-movflags", "+faststart", "-an", videoPath,
    ]
    let pipe = Pipe()
    process.standardInput = pipe
    try process.run()
    let frames = Int((seconds * Double(fps)).rounded())
    for index in 0..<frames {
        frame(Float(Double(index) / Double(fps)), into: buffer)
        pipe.fileHandleForWriting.write(Data(bytes: buffer, count: count))
    }
    try pipe.fileHandleForWriting.close()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fatalError("ffmpeg failed") }
    FileHandle.standardError.write(Data("wrote \(videoPath): \(frames) frames, \(width)x\(height), \(fps) fps\n".utf8))
}
