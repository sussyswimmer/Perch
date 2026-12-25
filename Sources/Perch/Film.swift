import AppKit
import Metal
import QuartzCore
import SwiftUI

// The Perch line style, softened. The look of the Perch film carried into the whole app: white
// type and hairlines on a dark ground, and a few thin lines that follow one line and run out of the
// frame, with light like a reflection in chrome travelling along them. Still no colour, no glass
// and no glow. What changed from the first pass: the ground is graphite instead of pure black,
// panes step up from it in brightness so a screen has a near and a far, the white is the warm
// white of the mark, and every pane and control has continuous rounded corners from one scale.
// Everything here is the one place those values live.

enum Film {
    // MARK: Colour

    /// The ground of a window: graphite. Panes sit lighter than it, wells darker.
    static let ground = Color(white: 0.11)
    /// A card on the ground.
    static let raised = Color(white: 0.15)
    /// A pane on a card, a popover, a menu.
    static let lifted = Color(white: 0.19)
    /// A field or an inset that takes typing or holds a picture.
    static let well = Color(white: 0.075)
    /// The white of the mark (#F4F3EF): type, and the block of a main button.
    static let ink = Color(red: 0.957, green: 0.953, blue: 0.937)
    /// Type on an ink block.
    static let onInk = Color(white: 0.09)
    /// Secondary text, about 7:1 on the ground.
    static let secondary = Color.white.opacity(0.68)
    /// Small labels, about 5:1 on a card.
    static let label = Color.white.opacity(0.56)
    static let hairline = Color.white.opacity(0.12)
    static let strong = Color.white.opacity(0.26)
    /// The resting fill of a control that is not the main one.
    static let control = Color.white.opacity(0.06)
    /// Under the pointer.
    static let hover = Color.white.opacity(0.09)
    /// A chosen row, or a control held down.
    static let selected = Color.white.opacity(0.14)

    static let groundNS = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.11, alpha: 1)
    static let inkNS = NSColor(srgbRed: 0.957, green: 0.953, blue: 0.937, alpha: 1)
    static let hairlineNS = NSColor(white: 1, alpha: 0.12)
    static let strongNS = NSColor(white: 1, alpha: 0.26)

    /// A level as brightness instead of colour: quiet while there is room, full white when it is
    /// nearly gone.
    static func level(_ value: Double) -> Color {
        Color.white.opacity(value >= 0.9 ? 1 : value >= 0.75 ? 0.86 : 0.64)
    }

    // MARK: Shape

    /// The corner radii. Every rounded corner in Perch takes one of these, or a tile's own radius.
    /// A shape inside another takes the outer radius less the space between them, so corners stay
    /// concentric.
    enum Radius {
        /// Check boxes, key caps, the smallest chips.
        static let xs: CGFloat = 4
        /// Controls up to 24 pt tall, the chosen segment, thumbnails in a row.
        static let s: CGFloat = 6
        /// Buttons, fields, menus, rows of a list.
        static let m: CGFloat = 8
        /// Cards and panes.
        static let l: CGFloat = 12
        /// Floating panels and windows without a title bar.
        static let xl: CGFloat = 16
    }

    /// A continuous rounded rectangle, the one shape of panes and controls.
    static func shape(_ radius: CGFloat = Radius.l) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    /// The corner of a square picture or tile of a given side, as on an app icon.
    static func corner(_ side: CGFloat) -> CGFloat {
        (side * 0.225).rounded()
    }

    // MARK: Type

    /// Headings: SF Pro, tracked in at large sizes.
    static func heading(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight)
    }

    static func tracking(_ size: CGFloat) -> CGFloat {
        size >= 18 ? -0.035 * size : 0
    }

    /// Small labels over a group: SF Mono, upper case, tracked out.
    static let labelFont = Font.system(size: 11, weight: .medium, design: .monospaced)
    static let labelTracking: CGFloat = 0.88

    // MARK: Motion

    /// Colour and state changes.
    static let ease = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.16)
    /// The light sweeping along an edge.
    static let sweep = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.7)
}

extension View {
    /// A pane: its fill in a rounded shape with a 1 px hairline edge, and its content cut to the
    /// same shape. Never a shadow. Pass the radius that fits the pane's size (Film.Radius).
    func filmPane(_ fill: Color = Film.raised, edge: Color = Film.hairline, radius: CGFloat = Film.Radius.l) -> some View {
        let shape = Film.shape(radius)
        return background(fill, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(edge, lineWidth: 1).allowsHitTesting(false))
    }

    /// A heading in the film's type: SF Pro, tracked in at large sizes.
    func filmHeading(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View {
        font(Film.heading(size, weight)).tracking(Film.tracking(size))
    }
}

/// The small label over a group: mono, upper case, tracked out, in the quieter white.
struct FilmLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(Film.labelFont)
            .tracking(Film.labelTracking)
            .foregroundStyle(Film.label)
            .lineLimit(1)
            .accessibilityLabel(text)
    }
}

/// A rule across a pane.
struct FilmRule: View {
    var color: Color = Film.hairline
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle().fill(color).frame(height: 1 / max(scale, 1)).accessibilityHidden(true)
    }
}

// MARK: Buttons

/// The film's buttons. Primary is a block of the ink with dark type. Secondary is a quiet rounded
/// box with a short light that slides along its top edge under the pointer. Quiet is type only.
struct FilmButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }
    var kind: Kind = .secondary
    var height: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        FilmButtonBody(configuration: configuration, kind: kind, height: height)
    }
}

private struct FilmButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: FilmButtonStyle.Kind
    let height: CGFloat
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = Film.shape(height < 26 ? Film.Radius.s : Film.Radius.m)
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, kind == .quiet ? 6 : 14)
            .frame(minHeight: height)
            .foregroundStyle(kind == .primary ? Film.onInk : (kind == .quiet && !hover ? Film.secondary : Film.ink))
            .background(fill, in: shape)
            .overlay {
                if kind == .secondary {
                    shape.strokeBorder(hover ? Film.strong : Film.hairline, lineWidth: 1)
                }
            }
            .overlay(alignment: .top) {
                if kind == .secondary { EdgeLight(on: hover && enabled && !reduceMotion).padding(.horizontal, Film.Radius.m) }
            }
            .contentShape(shape)
            .opacity(enabled ? 1 : 0.4)
            .onHover { hover = $0 }
            .animation(Film.ease, value: hover)
            .animation(Film.ease, value: configuration.isPressed)
    }

    private var fill: Color {
        switch kind {
        case .primary: return Film.ink.opacity(configuration.isPressed ? 0.8 : hover ? 0.92 : 1)
        case .secondary: return configuration.isPressed ? Film.selected : hover ? Film.hover : Film.control
        case .quiet: return configuration.isPressed ? Film.selected : hover ? Film.hover : .clear
        }
    }
}

/// A short hard-edged light that slides once along the top edge of a control.
struct EdgeLight: View {
    let on: Bool

    var body: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(Film.ink)
                .frame(width: geo.size.width * 0.32, height: 1)
                .offset(x: on ? geo.size.width * 0.68 : 0)
                .opacity(on ? 1 : 0)
                .animation(on ? Film.sweep : Film.ease, value: on)
        }
        .frame(height: 1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The drawing of a switch, shared by every switch in Perch: a capsule track with a round knob.
/// Off is a quiet grey track, on is the ink with a dark knob. It slides with an ease-out and never
/// bounces.
struct FilmSwitchFace: View {
    let isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? Film.ink : Color.white.opacity(0.16))
            Circle()
                .fill(isOn ? Film.onInk : Color.white.opacity(0.82))
                .frame(width: 16, height: 16)
                .padding(2)
        }
        .frame(width: 34, height: 20)
        .animation(reduceMotion ? nil : Film.ease, value: isOn)
    }
}

/// The film's switch.
struct FilmSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { isOn.toggle() } label: {
            FilmSwitchFace(isOn: isOn).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Segments: one rounded track, and the chosen one is a block of the ink with dark text. Stands in
/// for the system's segmented control, which takes the accent colour.
struct FilmSegments<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    var height: CGFloat = 28
    let label: (Value) -> String
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: String, selection: Binding<Value>, options: [Value], height: CGFloat = 28, label: @escaping (Value) -> String) {
        self.title = title
        _selection = selection
        self.options = options
        self.height = height
        self.label = label
    }

    var body: some View {
        let outer = height < 26 ? Film.Radius.s : Film.Radius.m
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                FilmSegment(text: label(option), on: option == selection, height: height - 4, radius: outer - 2) {
                    if reduceMotion { selection = option } else { withAnimation(Film.ease) { selection = option } }
                }
            }
        }
        .padding(2)
        .frame(height: height)
        .background(Film.control, in: Film.shape(outer))
        .overlay(Film.shape(outer).strokeBorder(Film.hairline, lineWidth: 1))
        .opacity(enabled ? 1 : 0.4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct FilmSegment: View {
    let text: String
    let on: Bool
    let height: CGFloat
    let radius: CGFloat
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: height < 22 ? 11 : 13, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(on ? Film.onInk : hovering ? Film.ink : Film.secondary)
                .padding(.horizontal, height < 22 ? 7 : 11)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
                .background(on ? Film.ink : hovering ? Film.hover : Color.clear, in: Film.shape(radius))
                .contentShape(Film.shape(radius))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Film.ease, value: hovering)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension View {
    /// A pop-up menu without the system's bezel: its text and arrows in the film's rounded box.
    func filmMenu(height: CGFloat = 28) -> some View {
        let shape = Film.shape(height < 26 ? Film.Radius.s : Film.Radius.m)
        return self
            .buttonStyle(.borderless)
            .fixedSize()
            .padding(.leading, 10)
            .padding(.trailing, 6)
            .frame(height: height)
            .background(Film.control, in: shape)
            .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1))
    }
}

// MARK: The lines

/// The lines of the Perch film as a live view: hairlines offset from the rise line (the line of the
/// bird's back, level to the right and falling away to the left) or from a level line, run out of
/// both sides, with chrome light travelling along them. Drawn by Metal; in snapshots, under Reduce
/// Motion and for still light it is one rendered picture instead.
struct LineField: View {
    enum Shape: Int { case rise, level }
    enum Light: Int { case drift, pointer, still, off }

    var shape: Shape = .rise
    /// Height of the shape (100 units) as a share of the view's height.
    var size: CGFloat = 0.5
    var x: CGFloat = 0.5
    var y: CGFloat = 0.5
    var lines = 7
    var gap: CGFloat = 12.75
    var light: Light = .pointer
    var speed: CGFloat = 0.6
    var rest: CGFloat = 0.12
    var mirror = false
    /// Black ink on a light ground.
    var inked = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geo in
            let still = reduceMotion || light == .still || light == .off || LineFieldRenderer.stillsOnly
            if still {
                if let image = LineFieldRenderer.shared.still(params, size: geo.size, scale: scale) {
                    Image(decorative: image, scale: max(scale, 1))
                        .resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            } else {
                LineFieldLive(params: params)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    fileprivate var params: LineFieldParams {
        LineFieldParams(shape: shape, size: size, x: x, y: y, lines: lines, gap: gap, light: light,
                        speed: speed, rest: rest, mirror: mirror, inked: inked)
    }
}

struct LineFieldParams: Hashable {
    var shape: LineField.Shape
    var size: CGFloat
    var x: CGFloat
    var y: CGFloat
    var lines: Int
    var gap: CGFloat
    var light: LineField.Light
    var speed: CGFloat
    var rest: CGFloat
    var mirror: Bool
    var inked: Bool
}

/// Distance from the line (positive above it) and length along it, on a grid of cells.
private struct LineFieldGrid {
    var data: [Float]
    var gw: Int
    var gh: Int
    var cell: CGFloat
    var unit: CGFloat
    var sRight: CGFloat
    var sLeft: CGFloat
    var sViewRight: CGFloat
    var sViewLeft: CGFloat

    init(_ p: LineFieldParams, width: Int, height: Int, scale: CGFloat) {
        let W = CGFloat(width), H = CGFloat(height)
        let U = p.size * H / 80
        let R = (W + H) * 2
        let cx = (p.mirror ? 1 - p.x : p.x) * W, cy = p.y * H
        var pts: [CGPoint] = []
        var crownX = cx, rightX = cx + 24 * U, leftX = cx - 80 * U
        if p.shape == .level {
            pts = [CGPoint(x: cx + R, y: cy), CGPoint(x: cx, y: cy), CGPoint(x: cx - R, y: cy)]
        } else {
            func P(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint { CGPoint(x: cx + (ux - 64) * U, y: cy - (uy - 80) * U) }
            pts = [CGPoint(x: cx + R, y: cy), P(64, 80)]
            let c: [(CGFloat, CGFloat)] = [(64, 80), (52, 80), (40, 62), (27, 45)]
            for i in 1...24 {
                let t = CGFloat(i) / 24, u = 1 - t
                let b = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
                pts.append(P(b[0] * c[0].0 + b[1] * c[1].0 + b[2] * c[2].0 + b[3] * c[3].0,
                             b[0] * c[0].1 + b[1] * c[1].1 + b[2] * c[2].1 + b[3] * c[3].1))
            }
            pts.append(P(9, 31))
            let dx = 9.0 - 27, dy = 31.0 - 45, l = (dx * dx + dy * dy).squareRoot()
            pts.append(P(9 + dx / l * (R / U), 31 + dy / l * (R / U)))
            crownX = cx
            rightX = cx + 24 * U
            leftX = cx - 55 * U
        }

        let n = pts.count - 1
        var sx = [CGFloat](repeating: 0, count: n), sy = sx, dx = sx, dy = sx, l2 = sx, len = sx, start = sx
        var total: CGFloat = 0
        for k in 0..<n {
            sx[k] = pts[k].x; sy[k] = pts[k].y
            dx[k] = pts[k + 1].x - sx[k]; dy[k] = pts[k + 1].y - sy[k]
            l2[k] = max(dx[k] * dx[k] + dy[k] * dy[k], 1e-9)
            len[k] = l2[k].squareRoot()
            start[k] = total
            total += len[k]
        }
        func at(_ x: CGFloat) -> (y: CGFloat, along: CGFloat) {
            for k in 0..<n {
                let xa = sx[k], xb = sx[k] + dx[k]
                if x <= xa && x >= xb {
                    let h = dx[k] == 0 ? 0 : (x - xa) / dx[k]
                    return (sy[k] + dy[k] * h, start[k] + len[k] * h)
                }
            }
            return x > sx[0] ? (sy[0], 0) : (sy[n - 1] + dy[n - 1], total)
        }
        let crown = at(crownX).along
        let C = max(2, (4 * scale / 2).rounded())
        let gw = Int((W / C).rounded(.up)) + 2, gh = Int((H / C).rounded(.up)) + 2
        var ys = [CGFloat](repeating: 0, count: gw)
        for i in 0..<gw { ys[i] = at(CGFloat(i) * C).y }
        var data = [Float](repeating: 0, count: gw * gh * 2)
        for j in 0..<gh {
            let py = CGFloat(j) * C
            for i in 0..<gw {
                let px = CGFloat(i) * C
                var best = CGFloat.infinity, along: CGFloat = 0
                for k in 0..<n {
                    let ax = px - sx[k], ay = py - sy[k]
                    var h = (ax * dx[k] + ay * dy[k]) / l2[k]
                    h = h < 0 ? 0 : h > 1 ? 1 : h
                    let qx = ax - dx[k] * h, qy = ay - dy[k] * h
                    let dd = qx * qx + qy * qy
                    if dd < best { best = dd; along = start[k] + h * len[k] }
                }
                let o = (j * gw + i) * 2
                data[o] = Float(py <= ys[i] ? best.squareRoot() : -best.squareRoot())
                data[o + 1] = Float(along - crown)
            }
        }
        self.data = data
        self.gw = gw
        self.gh = gh
        self.cell = C
        self.unit = U
        sRight = (at(rightX).along - crown) / U
        sLeft = (at(leftX).along - crown) / U
        sViewRight = (at(W).along - crown) / U
        sViewLeft = (at(0).along - crown) / U
    }

    /// Distance and length (in units) at a point of the view, in pixels.
    func sample(_ x: CGFloat, _ y: CGFloat) -> (d: CGFloat, s: CGFloat) {
        let gx = min(max(x / cell, 0), CGFloat(gw) - 1.001), gy = min(max(y / cell, 0), CGFloat(gh) - 1.001)
        let i = Int(gx), j = Int(gy), u = gx - CGFloat(i), v = gy - CGFloat(j)
        func at(_ ii: Int, _ jj: Int, _ c: Int) -> CGFloat { CGFloat(data[(jj * gw + ii) * 2 + c]) }
        func value(_ c: Int) -> CGFloat {
            (at(i, j, c) * (1 - u) + at(i + 1, j, c) * u) * (1 - v) + (at(i, j + 1, c) * (1 - u) + at(i + 1, j + 1, c) * u) * v
        }
        return (value(0) / unit, value(1) / unit)
    }
}

/// Where the lights are at a moment, as the shader takes them.
private struct LineFieldLights {
    var pools: [SIMD4<Float>] = Array(repeating: .zero, count: 4)
    var gains = SIMD4<Float>(repeating: 0)

    private struct Pool { let near: Bool; let phase, dir, d0, d1, ws, wd, gain: CGFloat }
    private static let all = [
        Pool(near: false, phase: 0.08, dir: 1, d0: 40, d1: 11, ws: 24, wd: 17, gain: 1.1),
        Pool(near: true, phase: 0.55, dir: -1, d0: 20, d1: 3, ws: 22, wd: 14, gain: 0.95),
        Pool(near: false, phase: 0.62, dir: 1, d0: 50, d1: 26, ws: 18, wd: 11, gain: 0.75),
    ]

    init(_ grid: LineFieldGrid, light: LineField.Light, time t: CGFloat, pointer: (s: CGFloat, d: CGFloat, gain: CGFloat)) {
        guard light != .off else { return }
        let dim: CGFloat = light == .pointer ? 0.45 : 1
        for (i, p) in Self.all.enumerated() {
            var a: CGFloat, b: CGFloat
            if p.near {
                a = grid.sLeft + 160; b = grid.sRight + 20
            } else {
                a = min(grid.sViewRight, grid.sRight - 160) - 60; b = max(grid.sViewLeft, grid.sLeft + 120) + 60
            }
            if p.dir < 0 { swap(&a, &b) }
            let period = max(abs(b - a) / 55, 0.001)
            let k = ((t / period + p.phase).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
            let e = 1 - pow(1 - k, 1.6)
            pools[i] = SIMD4(Float(a + (b - a) * k), Float(p.d0 + (p.d1 - p.d0) * e), Float(p.ws), Float(p.wd))
            gains[i] = Float(p.gain * dim * pow(sin(.pi * k), 0.6))
        }
        pools[3] = SIMD4(Float(pointer.s), Float(pointer.d), 26, 16)
        gains[3] = Float(pointer.gain)
    }
}

/// The device, the shader and the stills, shared by every field.
@MainActor
final class LineFieldRenderer {
    static let shared = LineFieldRenderer()

    /// Snapshots copy views without their Metal layers, so every field is a picture then.
    static let stillsOnly = CommandLine.arguments.contains("--snapshot")

    /// The parts from Metal. Compiling the shader can take longer than the notch panel takes to open.
    private struct Parts: @unchecked Sendable {
        let device: MTLDevice?
        let queue: MTLCommandQueue?
        let pipeline: MTLRenderPipelineState?

        nonisolated static let made = Parts()

        private init() {
            let device = MTLCreateSystemDefaultDevice()
            self.device = device
            queue = device?.makeCommandQueue()
            var pipeline: MTLRenderPipelineState?
            if let device, let library = try? device.makeLibrary(source: LineFieldRenderer.shader, options: nil) {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: "lf_vertex")
                descriptor.fragmentFunction = library.makeFunction(name: "lf_fragment")
                descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
                pipeline = try? device.makeRenderPipelineState(descriptor: descriptor)
            }
            self.pipeline = pipeline
        }
    }

    /// Makes the parts in the background, so the first field on screen does not wait for them.
    static func warm() {
        Task.detached(priority: .userInitiated) { _ = Parts.made }
    }

    let device = Parts.made.device
    let queue = Parts.made.queue
    let pipeline = Parts.made.pipeline
    private var stills: [String: CGImage] = [:]
    private var order: [String] = []
    private var stillBytes = 0

    private init() {}

    fileprivate func texture(for grid: LineFieldGrid) -> MTLTexture? {
        guard let device else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg32Float, width: grid.gw, height: grid.gh, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        grid.data.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                texture.replace(region: MTLRegionMake2D(0, 0, grid.gw, grid.gh), mipmapLevel: 0,
                                withBytes: base, bytesPerRow: grid.gw * 2 * MemoryLayout<Float>.size)
            }
        }
        return texture
    }

    /// Encodes one frame of a field into a pass.
    fileprivate func encode(_ encoder: MTLRenderCommandEncoder, params p: LineFieldParams, grid: LineFieldGrid,
                            field: MTLTexture, width: Int, height: Int, time t: CGFloat, seed: Int,
                            pointer: (s: CGFloat, d: CGFloat, gain: CGFloat)) {
        guard let pipeline else { return }
        let lights = LineFieldLights(grid, light: p.light, time: t, pointer: pointer)
        let lines = CGFloat(max(1, p.lines))
        var u: [SIMD4<Float>] = [
            SIMD4(Float(width), Float(height), Float(grid.cell), Float(grid.unit)),
            SIMD4(Float(grid.gw), Float(grid.gh), Float(t), Float(seed)),
            SIMD4(Float(lines), Float(-0.2745 * (lines - 1) * p.gap), Float(p.gap), Float(pow(p.rest, 2.2))),
            SIMD4(p.inked ? 1 : 0, p.mirror ? 1 : 0, p.light == .pointer ? 0 : 1, 0),
        ]
        u += lights.pools
        u.append(lights.gains)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: u.count * MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.setFragmentTexture(field, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// One frame as a picture, kept for the next view of the same size.
    func still(_ p: LineFieldParams, size: CGSize, scale: CGFloat) -> CGImage? {
        let s = max(scale, 1)
        let width = Int((size.width * s).rounded()), height = Int((size.height * s).rounded())
        guard width > 1, height > 1, width < 8192, height < 8192 else { return nil }
        let key = "\(p.hashValue)-\(width)x\(height)"
        if let image = stills[key] { return image }
        guard let device, let queue, pipeline != nil else { return nil }
        let grid = LineFieldGrid(p, width: width, height: height, scale: s)
        guard let field = texture(for: grid) else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let target = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        // A moment when the lights are well inside the frame.
        encode(encoder, params: p, grid: grid, field: field, width: width, height: height,
               time: 6 + 4.2 * p.speed, seed: 1, pointer: (0, 0, 0))
        encoder.endEncoding()
        if !device.hasUnifiedMemory, let blit = buffer.makeBlitCommandEncoder() {
            blit.synchronize(resource: target)
            blit.endEncoding()
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard
            let provider = CGDataProvider(data: Data(bytes) as CFData),
            let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        stills[key] = image
        order.append(key)
        stillBytes += width * height * 4
        // At most 24 pictures and 96 MB, so resizing a window with a still in it cannot pile them up.
        while order.count > 1, order.count > 24 || stillBytes > 96 << 20 {
            let old = order.removeFirst()
            if let gone = stills.removeValue(forKey: old) { stillBytes -= gone.bytesPerRow * gone.height }
        }
        return image
    }

    private nonisolated static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct VOut { float4 position [[position]]; };

    vertex VOut lf_vertex(uint vid [[vertex_id]]) {
        float2 p = float2(float((vid << 1) & 2), float(vid & 2));
        VOut o;
        o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
        return o;
    }

    static float2 fieldAt(texture2d<float, access::read> f, float2 q, float cell, int2 fs) {
        float2 g = q / cell;
        int2 i = clamp(int2(floor(g)), int2(0), fs - 2);
        float2 r = clamp(g - float2(i), 0.0, 1.0);
        float2 a = f.read(uint2(i)).rg;
        float2 b = f.read(uint2(i + int2(1, 0))).rg;
        float2 c = f.read(uint2(i + int2(0, 1))).rg;
        float2 d = f.read(uint2(i + int2(1, 1))).rg;
        return mix(mix(a, b, r.x), mix(c, d, r.x), r.y);
    }

    static float hash2(float2 p) {
        float3 p3 = fract(float3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z) - 0.5;
    }

    fragment float4 lf_fragment(VOut in [[stage_in]], constant float4 *u [[buffer(0)]],
                                texture2d<float, access::read> field [[texture(0)]]) {
        float2 size = u[0].xy;
        float cell = u[0].z;
        float unit = u[0].w;
        int2 fsz = int2(u[1].xy);
        float t = u[1].z;
        float seed = u[1].w;
        float lines = u[2].x;
        float first = u[2].y;
        float gap = u[2].z;
        float rest = u[2].w;
        bool inked = u[3].x > 0.5;
        // With pointer light the drifting pools only wake the rims; chrome comes from the pointer alone.
        float driftLit = u[3].z;
        float2 q = in.position.xy;
        if (u[3].y > 0.5) q.x = size.x - q.x;

        float2 fs = fieldAt(field, q, cell, fsz);
        float d = fs.x / unit;
        float s = fs.y / unit;
        float fp = 1.0 / unit;
        float grain = hash2(floor(q) + float2(seed * 7.13, seed * 3.71));

        float light = 0.0;
        float wide = 0.0;
        for (int i = 0; i < 4; i++) {
            float4 p = u[4 + i];
            float gain = u[8][i];
            float ds = (s - p.x) / p.z;
            float dd = (d - p.y) / p.w;
            light += gain * (i < 3 ? driftLit : 1.0) * exp(-ds * ds - dd * dd);
            ds /= 2.2;
            dd /= 2.2;
            wide += gain * exp(-ds * ds - dd * dd);
        }

        float gapW = max(1.0, 1.3 * fp);
        float rimW = max(0.32, fp);
        float last = first + gap * (lines - 1.0);
        float v = 0.0;
        if (d >= first - 0.5 && d <= last + 0.5) {
            float k = clamp(floor((d - first) / gap), 0.0, lines - 1.0);
            float a = s + k * 7.0;
            float liquid = 0.66 * sin(a * 0.031 - t * 1.45 + 1.2 * sin(d * 0.04 + a * 0.012 + t * 0.5))
                         + 0.34 * sin(a * 0.056 + d * 0.06 - t * 2.0 + 0.7 * sin(a * 0.022 - t * 0.8));
            float w = 0.015 + 0.36 * min(light, 1.25);
            float fieldV = w - abs(liquid - 0.3) + grain * 0.07;
            float lit = smoothstep(-0.03, 0.03, fieldV) * smoothstep(0.03, 0.12, light);
            float surface = sin(a * 0.058 + d * 0.16 - t * 1.9 + 1.4 * sin(a * 0.029 + d * 0.05 + t * 0.85)) + grain * 0.05;
            float horizon = smoothstep(-0.04, 0.0, surface) * (1.0 - smoothstep(0.02, 0.32, surface));
            lit *= 1.0 - 0.82 * horizon * smoothstep(0.1, 0.35, fieldV);
            float j = clamp(floor((d - first) / gap + 0.5), 0.0, lines - 1.0);
            float nearest = abs(d - (first + j * gap));
            float r = clamp(floor((d - first - 0.5 * gapW - 0.5 * rimW) / gap + 0.5), 0.0, lines - 1.0);
            float rimAt = abs(d - (first + r * gap + 0.5 * gapW + 0.5 * rimW));
            float open = clamp((nearest - 0.5 * gapW) / fp + 0.5, 0.0, 1.0);
            float rim = clamp((0.5 * rimW - rimAt) / fp + 0.5, 0.0, 1.0);
            float rimLight = rest + min(wide * 1.5, 1.0) * (0.5 + 0.5 * sin(s * 0.05 - t * 2.0 + k * 1.3));
            v = max(lit * open, rim * rimLight);
        }

        float g = pow(clamp(v, 0.0, 1.0), 1.0 / 2.2);
        return inked ? float4(0.0, 0.0, 0.0, g) : float4(g, g, g, g);
    }
    """
}

/// The live field: a Metal layer that draws at 30 frames a second while its window is in front and
/// visible, and holds still otherwise.
private struct LineFieldLive: NSViewRepresentable {
    let params: LineFieldParams

    func makeNSView(context: Context) -> LineFieldView {
        LineFieldView(params: params)
    }

    func updateNSView(_ view: LineFieldView, context: Context) {
        view.params = params
    }
}

@MainActor
private final class LineFieldView: NSView {
    var params: LineFieldParams {
        didSet {
            guard params != oldValue else { return }
            if params.light != oldValue.light { updateTrackingAreas() }
            rebuild()
        }
    }
    private var pendingRebuild: DispatchWorkItem?
    private var grid: LineFieldGrid?
    private var field: MTLTexture?
    private var link: CADisplayLink?
    private var observers: [NSObjectProtocol] = []
    private var tracking: NSTrackingArea?
    private let start = CACurrentMediaTime()
    private var frameCount = 0
    private var pointer: (s: CGFloat, d: CGFloat, gain: CGFloat) = (0, 0, 0)
    private var target: (s: CGFloat, d: CGFloat) = (0, 0)
    private var pointerUntil: CFTimeInterval = 0
    private var metal: CAMetalLayer? { layer as? CAMetalLayer }

    init(params: LineFieldParams) {
        self.params = params
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.device = LineFieldRenderer.shared.device
        layer.pixelFormat = .bgra8Unorm
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.framebufferOnly = true
        layer.isOpaque = false
        layer.maximumDrawableCount = 2
        layer.allowsNextDrawableTimeout = true
        return layer
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        guard let window else { stop(); return }
        let names: [Notification.Name] = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                                          NSWindow.didResignKeyNotification, NSWindow.didMiniaturizeNotification]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        }
        rebuild()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // While a window is dragged larger or smaller the field is rebuilt once it rests.
        guard inLiveResize else { rebuild(); return }
        pendingRebuild?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.rebuild() } }
        pendingRebuild = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        pendingRebuild?.cancel()
        pendingRebuild = nil
        rebuild()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = nil
        guard params.light == .pointer else { return }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        guard let grid, params.light == .pointer else { return }
        let point = convert(event.locationInWindow, from: nil)
        let scale = window?.backingScaleFactor ?? 2
        var x = point.x * scale
        let y = (bounds.height - point.y) * scale
        if params.mirror { x = bounds.width * scale - x }
        let hit = grid.sample(x, y)
        target = (hit.s, hit.d)
        if pointer.gain < 0.02 { pointer.s = hit.s; pointer.d = hit.d }
        pointerUntil = CACurrentMediaTime() + 1.4
    }

    private func rebuild() {
        guard window != nil, let metal else { return }
        let scale = window?.backingScaleFactor ?? 2
        let width = Int((bounds.width * scale).rounded()), height = Int((bounds.height * scale).rounded())
        guard width > 1, height > 1 else { return }
        metal.contentsScale = scale
        metal.drawableSize = CGSize(width: width, height: height)
        let grid = LineFieldGrid(params, width: width, height: height, scale: scale)
        self.grid = grid
        field = LineFieldRenderer.shared.texture(for: grid)
        draw(at: CACurrentMediaTime())
        update()
    }

    /// Runs the clock while the window is in front and can be seen.
    private func update() {
        let visible = window.map { $0.occlusionState.contains(.visible) && !$0.isMiniaturized } ?? false
        let wanted = visible && (window?.isKeyWindow ?? false) && params.light != .still && params.light != .off
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if wanted, link == nil {
            let link = displayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !wanted {
            stop()
        }
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let goal: CGFloat = now < pointerUntil ? 1.3 : 0
        pointer.gain += (goal - pointer.gain) * 0.08
        pointer.s += (target.s - pointer.s) * 0.16
        pointer.d += (target.d - pointer.d) * 0.16
        frameCount = (frameCount + 1) % 997
        draw(at: now)
    }

    private func draw(at now: CFTimeInterval) {
        let renderer = LineFieldRenderer.shared
        guard let metal, let grid, let field, let queue = renderer.queue,
              let drawable = metal.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let t = CGFloat(now - start) * params.speed + 6
        renderer.encode(encoder, params: params, grid: grid, field: field, width: Int(metal.drawableSize.width),
                        height: Int(metal.drawableSize.height), time: t, seed: frameCount, pointer: pointer)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    deinit {
        let observers = self.observers
        let link = self.link
        MainActor.assumeIsolated {
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            link?.invalidate()
        }
    }
}
