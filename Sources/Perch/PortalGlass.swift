import AppKit
import Metal
import MetalKit
import QuartzCore

// Glass: a drop of liquid glass wells up under the notch, is drawn down on a neck, lets go and
// falls. Where it lands it flattens and spreads into a pane the size of the card, the picture comes
// into focus under it, and at the end the pane gathers back into a drop that rises into the notch.
//
// The glass is drawn here, in Metal, not with a system material: every piece is a rounded shape,
// and pieces that come near each other run together like liquid (a smooth union of their distance
// fields). Near its edge the glass bends what is under it, splits the colours a little and catches
// the light; it throws a soft shadow. Every frame is worked out from the time alone, so the
// settings can show it stopped and the checks can draw it frame by frame.

final class GlassArrival: NSObject, PortalPlayer, CAMetalDisplayLinkDelegate, @unchecked Sendable {
    static let length = 4.0
    /// When the pane has spread and the words can show under it.
    static let held = 1.75

    let layout: PortalLayout
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let picture: MTLTexture
    private let sampler: MTLSamplerState
    private let surface = CAMetalLayer()
    private var started: CFTimeInterval = 0
    private var link: CAMetalDisplayLink?

    /// What every glass arrival draws with: made once, the first time, because Metal takes a moment
    /// to compile the shader.
    private struct Kit: @unchecked Sendable {
        let device: MTLDevice
        let queue: MTLCommandQueue
        let pipeline: MTLRenderPipelineState
        let sampler: MTLSamplerState
    }

    private static let making = NSLock()
    nonisolated(unsafe) private static var made: Kit?
    nonisolated(unsafe) private static var failed = false

    private static func kit() -> Kit? {
        making.lock()
        defer { making.unlock() }
        if let made { return made }
        if failed { return nil }
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: shader, options: nil),
              let vertex = library.makeFunction(name: "glassVertex"), let fragment = library.makeFunction(name: "glassFragment") else {
            failed = true
            return nil
        }
        let described = MTLRenderPipelineDescriptor()
        described.vertexFunction = vertex
        described.fragmentFunction = fragment
        described.colorAttachments[0].pixelFormat = .bgra8Unorm
        let sampling = MTLSamplerDescriptor()
        sampling.minFilter = .linear
        sampling.magFilter = .linear
        sampling.mipFilter = .linear
        sampling.sAddressMode = .clampToEdge
        sampling.tAddressMode = .clampToEdge
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: described),
              let sampler = device.makeSamplerState(descriptor: sampling) else {
            failed = true
            return nil
        }
        made = Kit(device: device, queue: queue, pipeline: pipeline, sampler: sampler)
        return made
    }

    /// The picture redrawn as 8-bit sRGB with alpha. A picture can come in many layouts (a PNG with
    /// three bytes to a pixel, grey, 16 bits), and the texture loader reads some of them wrongly:
    /// a dark grey picture came out bright blue.
    private static func plain(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    /// Makes the shader ahead of the first arrival. Safe from any thread.
    static func warm() { _ = kit() }

    /// Nil when this Mac has no Metal device to draw with.
    init?(layout: PortalLayout) {
        guard let kit = Self.kit(), let plain = Self.plain(layout.picture),
              let picture = try? MTKTextureLoader(device: kit.device).newTexture(cgImage: plain, options: [
                  .generateMipmaps: true, .SRGB: false, .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
              ]) else { return nil }
        self.layout = layout
        self.device = kit.device
        self.queue = kit.queue
        self.pipeline = kit.pipeline
        self.picture = picture
        self.sampler = kit.sampler
        super.init()
    }

    // MARK: Showing

    /// A view that shows it, clear where there is no glass.
    func makeView(frame: CGRect, scale: CGFloat) -> NSView {
        let view = NSView(frame: frame)
        surface.device = device
        surface.pixelFormat = .bgra8Unorm
        surface.isOpaque = false
        surface.framebufferOnly = true
        surface.contentsScale = scale
        surface.frame = CGRect(origin: .zero, size: frame.size)
        surface.drawableSize = CGSize(width: frame.width * scale, height: frame.height * scale)
        surface.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.layer = surface
        view.wantsLayer = true
        return view
    }

    /// Plays it, counting from this moment of the host clock, until it is over.
    /// A Metal display link hands over a drawable when one is free, so the main thread never waits
    /// for one, and says when the frame will be seen, so the moment drawn is the moment shown.
    func run(from start: CFTimeInterval, on view: NSView) {
        started = start
        link?.invalidate()
        let link = CAMetalDisplayLink(metalLayer: surface)
        link.delegate = self
        link.preferredFrameLatency = 2
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Shows one moment and stays there.
    func hold(at moment: Double) {
        link?.invalidate()
        link = nil
        draw(at: moment)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    // The run loop keeps a display link going until it is invalidated, even once the arrival is
    // gone: the overlay can close a moment before the last frame would have stopped it.
    deinit { link?.invalidate() }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        let t = update.targetPresentationTimestamp - started
        guard let commands = queue.makeCommandBuffer() else { return }
        encode(at: t, into: update.drawable.texture, scale: surface.contentsScale, commands: commands)
        commands.present(update.drawable)
        commands.commit()
        if t > Self.length + 0.2 { stop() }
    }

    private func draw(at t: Double) {
        guard surface.drawableSize.width > 0, let drawable = surface.nextDrawable(),
              let commands = queue.makeCommandBuffer() else { return }
        encode(at: t, into: drawable.texture, scale: surface.contentsScale, commands: commands)
        commands.present(drawable)
        commands.commit()
    }

    /// One moment as a picture, for the checks.
    func picture(at t: Double, scale: CGFloat) -> CGImage? {
        let described = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(layout.width * scale), height: Int(layout.height * scale), mipmapped: false)
        described.usage = [.renderTarget, .shaderRead]
        described.storageMode = .shared
        guard let target = device.makeTexture(descriptor: described), let commands = queue.makeCommandBuffer() else { return nil }
        encode(at: t, into: target, scale: scale, commands: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let row = target.width * 4
        var bytes = [UInt8](repeating: 0, count: row * target.height)
        target.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, target.width, target.height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: target.width, height: target.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private func encode(at t: Double, into target: MTLTexture, scale: CGFloat, commands: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let frame = moment(t)
        // Only the pixels near the glass are worked out; the rest of the screen stays clear.
        guard let area = Self.area(of: frame.blobs, in: layout, scale: scale, limit: target) else {
            encoder.endEncoding()
            return
        }
        encoder.setScissorRect(area)
        var params = frame.params(layout: layout, scale: scale, picture: CGSize(width: picture.width, height: picture.height))
        var blobs = frame.blobs.flatMap { [SIMD4<Float>(Float($0.x), Float($0.y), Float($0.w / 2), Float($0.h / 2)), SIMD4<Float>(Float($0.corner), 0, 0, 0)] }
        if blobs.isEmpty { blobs = [SIMD4<Float>(-1e4, -1e4, 0, 0), SIMD4<Float>(0, 0, 0, 0)] }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&params, length: MemoryLayout<Params>.stride, index: 0)
        encoder.setFragmentBytes(&blobs, length: MemoryLayout<SIMD4<Float>>.stride * blobs.count, index: 1)
        encoder.setFragmentTexture(picture, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    /// The pixels the glass and its shadow can reach, nil when there is no glass.
    private static func area(of blobs: [Blob], in layout: PortalLayout, scale: CGFloat, limit: MTLTexture) -> MTLScissorRect? {
        guard !blobs.isEmpty else { return nil }
        var box = CGRect.null
        for blob in blobs {
            box = box.union(CGRect(x: blob.x - blob.w / 2, y: blob.y - blob.h / 2, width: blob.w, height: blob.h))
        }
        // Room for the soft shadow below and the edge light.
        let margin = 80 * layout.u
        let left = max(0, Int(((box.minX - margin) * scale).rounded(.down)))
        let right = min(limit.width, Int(((box.maxX + margin) * scale).rounded(.up)))
        let top = max(0, Int(((layout.height - box.maxY - margin) * scale).rounded(.down)))
        let bottom = min(limit.height, Int(((layout.height - box.minY + margin) * scale).rounded(.up)))
        guard right > left, bottom > top else { return nil }
        return MTLScissorRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    // MARK: Motion

    /// One piece of glass: its middle (y up), its size and its corner, in points.
    struct Blob {
        var x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        var corner: CGFloat
    }

    struct Frame {
        var blobs: [Blob] = []
        /// The pane the picture is in, and how far the picture has come into focus.
        var pane = Blob(x: 0, y: 0, w: 0, h: 0, corner: 0)
        var develop: Double = 0
        var shown: Double = 0

        func params(layout: PortalLayout, scale: CGFloat, picture: CGSize) -> Params {
            let inner = CGSize(width: max(pane.w, 1), height: max(pane.h, 1))
            // The picture fills the pane and is cut to it.
            let aspect = picture.width / max(picture.height, 1), frame = inner.width / inner.height
            let fit = aspect > frame ? SIMD2<Float>(Float(frame / aspect), 1) : SIMD2<Float>(1, Float(aspect / frame))
            return Params(
                size: SIMD4(Float(layout.width), Float(layout.height), Float(scale), Float(layout.u)),
                pane: SIMD4(Float(pane.x), Float(pane.y), Float(inner.width / 2), Float(inner.height / 2)),
                look: SIMD4(Float(pane.corner), Float(develop), Float((1 - develop) * 5.5), Float(shown)),
                fit: SIMD4(fit.x, fit.y, Float(46 * layout.u), Float(blobs.count)),
                more: SIMD4(Float(min(30 * layout.u, min(pane.w, pane.h) * 0.3)), Float(layout.notch.y * 2 - layout.height), 0, 0)
            )
        }
    }

    struct Params {
        var size: SIMD4<Float>
        var pane: SIMD4<Float>
        var look: SIMD4<Float>
        var fit: SIMD4<Float>
        /// x: how far the glass bends what is under it at its edge; y: the bottom of the notch.
        var more: SIMD4<Float>
    }

    func moment(_ t: Double) -> Frame {
        let u = layout.u
        let bottom = layout.notch.y * 2 - layout.height
        let rest = layout.rest
        let card = layout.cardSize
        var frame = Frame()

        // The bead: liquid gathering under the notch at the start, and again at the end.
        let well = smooth(clamp(t / 0.32)) * (1 - smooth(clamp((t - 0.8) / 0.4)))
        let back = smooth(clamp((t - layout.leave - 0.15) / 0.22)) * (1 - smooth(clamp((t - layout.leave - 0.55) / 0.3)))
        let bead = CGFloat(max(well, back))
        if bead > 0.01 {
            frame.blobs.append(Blob(x: layout.notch.x, y: bottom - 2 * u * bead, w: 170 * u * bead, h: 34 * u * bead, corner: 17 * u * bead))
        }

        // The drop: swells in the bead, is drawn down on a neck, lets go and falls.
        var drop = Blob(x: layout.notch.x, y: bottom - 16 * u, w: 0, h: 0, corner: 0)
        let landed = 1.08
        if t < landed {
            let swell = CGFloat(smooth(clamp((t - 0.1) / 0.3)))
            let draw = CGFloat(clamp((t - 0.34) / 0.38))
            let fall = CGFloat(clamp((t - 0.72) / 0.36))
            let size = 66 * u * swell
            drop.w = size * (1 - 0.14 * draw)
            drop.h = size * (1 + 0.3 * draw)
            let sag: CGFloat = draw * draw * 74 * u
            let hung: CGFloat = bottom - 16 * u - sag
            drop.y = hung + (rest.y - hung) * fall * fall
            drop.h *= 1 + 0.28 * sin(fall * .pi)
            drop.w *= 1 - 0.12 * sin(fall * .pi)
            drop.corner = min(drop.w, drop.h) / 2
            frame.pane = drop
        } else {
            // It lands flat, then spreads into the pane with a spring.
            let after = t - landed
            let squash = CGFloat(after < 0.09 ? sin(after / 0.09 * .pi / 2) : max(0, 1 - (after - 0.09) / 0.1))
            let spread = CGFloat(spring(after - 0.04, damping: 0.48, speed: 11))
            let round: CGFloat = 66 * u
            drop.x = rest.x
            drop.y = rest.y
            drop.w = round * (1 + 0.55 * squash) + (card.width - round) * spread
            drop.h = round * (1 - 0.4 * squash) + (card.height - round) * spread
            let roundCorner = min(drop.w, drop.h) / 2
            let settled: CGFloat = min(max(spread, 0), 1)
            let finalCorner: CGFloat = 22 * u
            drop.corner = roundCorner + (finalCorner - roundCorner) * settled
            let held = t - 1.8
            if held > 0 {
                let breath = CGFloat(sin(held * 3.2) * 0.01)
                drop.w *= 1 + breath
                drop.h *= 1 - breath
            }
            frame.pane = drop
        }

        // At the end the pane gathers into a drop again and rises into the notch.
        let gather = clamp((t - layout.leave) / 0.3)
        if gather > 0 {
            let g = CGFloat(smooth(gather))
            let round: CGFloat = 72 * u
            drop.w += (round - drop.w) * g
            drop.h += (round - drop.h) * g
            drop.corner += (round / 2 - drop.corner) * g
            let rise = CGFloat(clamp((t - layout.leave - 0.18) / 0.42))
            let r = rise * rise
            drop.y += (bottom - 6 * u - drop.y) * r
            drop.x += (layout.notch.x - drop.x) * r
            drop.h *= 1 + 0.4 * sin(rise * .pi)
            drop.w *= 1 - 0.25 * sin(rise * .pi)
            drop.corner = min(drop.corner, min(drop.w, drop.h) / 2)
            let shrink = 1 - CGFloat(smooth(clamp((t - layout.leave - 0.55) / 0.22)))
            drop.w *= shrink
            drop.h *= shrink
            drop.corner *= shrink
            frame.pane = drop
        }
        if drop.w > 0.5 { frame.blobs.append(drop) }

        // Splashes: thrown out where it lands, they fall back into the pane.
        if t > landed, t < landed + 0.7 {
            let s = (t - landed) / 0.7
            for index in 0..<6 {
                let angle = -0.35 + Double(index) * (Double.pi + 0.7) / 5
                let out = sin(s * .pi) * (70 + Double(index % 2) * 46)
                let size = (24 - CGFloat(index % 3) * 6) * u * CGFloat(1 - s * 0.5)
                frame.blobs.append(Blob(x: rest.x + CGFloat(cos(angle) * out * 1.9) * u, y: rest.y + CGFloat(sin(angle) * out) * u,
                                        w: size, h: size, corner: size / 2))
            }
        }

        frame.develop = smooth(clamp((t - 0.95) / 0.95))
        frame.shown = 1 - smooth(clamp((t - layout.leave - 0.1) / 0.35))
        return frame
    }

    private func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
    private func smooth(_ v: Double) -> Double { v * v * (3 - 2 * v) }
    private func spring(_ t: Double, damping: Double, speed: Double) -> CGFloat {
        guard t > 0 else { return 0 }
        let wd = speed * sqrt(1 - damping * damping)
        return CGFloat(1 - exp(-damping * speed * t) * (cos(wd * t) + damping * speed / wd * sin(wd * t)))
    }

    // MARK: The glass

    static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct Params { float4 size; float4 pane; float4 look; float4 fit; float4 more; };
    struct Out { float4 position [[position]]; };

    vertex Out glassVertex(uint id [[vertex_id]]) {
        float2 corner = float2((id << 1) & 2, id & 2);
        Out out;
        out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
        return out;
    }

    float roundBox(float2 p, float2 half_, float r) {
        r = min(r, min(half_.x, half_.y));
        float2 q = abs(p) - half_ + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }

    float field(float2 p, constant float4 *blobs, int count, float k) {
        float d = 1e5;
        for (int i = 0; i < count; i++) {
            float4 box = blobs[i * 2];
            d = blend(d, roundBox(p - box.xy, box.zw, blobs[i * 2 + 1].x), k);
        }
        return d;
    }

    // The picture at a point: it fills the drop or pane it rides in, out of focus by lod.
    float4 photo(float2 q, constant Params &P, texture2d<float> picture, sampler s) {
        float2 local = q - P.pane.xy;
        float cut = roundBox(local, P.pane.zw, P.look.x);
        float inside = 1.0 - smoothstep(-1.0, 6.0 * P.size.w, cut);
        float2 uv = clamp(local / max(P.pane.zw * 2.0, 1.0), -0.5, 0.5) * P.fit.xy + 0.5;
        uv.y = 1.0 - uv.y;
        float4 c = picture.sample(s, uv, level(P.look.z));
        return float4(c.rgb, 1.0) * inside;
    }

    fragment float4 glassFragment(Out in [[stage_in]], constant Params &P [[buffer(0)]], constant float4 *blobs [[buffer(1)]],
                                  texture2d<float> picture [[texture(0)]], sampler s [[sampler(0)]]) {
        float scale = P.size.z, u = P.size.w, k = P.fit.z;
        int count = int(P.fit.w);
        float2 p = float2(in.position.x, P.size.y * scale - in.position.y) / scale;
        float d = field(p, blobs, count, k);

        // The soft shadow a little below the glass; none right under the notch.
        float under = field(p + float2(0.0, 10.0 * u), blobs, count, k);
        float away = smoothstep(P.more.y - 30.0 * u, P.more.y - 150.0 * u, p.y);
        float4 shadow = float4(0.0, 0.0, 0.0, (1.0 - smoothstep(-8.0 * u, 34.0 * u, under)) * 0.22 * away);

        float edge = clamp(0.5 - d * scale, 0.0, 1.0);
        if (edge <= 0.0) { return shadow; }

        // Which way the surface faces: flat in the middle, rounding over near the edge.
        float e = 0.6;
        float2 g = float2(field(p + float2(e, 0.0), blobs, count, k) - field(p - float2(e, 0.0), blobs, count, k),
                          field(p + float2(0.0, e), blobs, count, k) - field(p - float2(0.0, e), blobs, count, k));
        g = length(g) > 1e-4 ? normalize(g) : float2(0.0);
        float bevel = 22.0 * u;
        float depth = clamp(-d / bevel, 0.0, 1.0);
        float x = 1.0 - depth;
        float3 n = normalize(float3(g * x, sqrt(max(1.0 - x * x, 0.03))));

        // Seen through the glass: the nearer the edge, the further in it looks, each colour a little apart.
        float2 bend = -n.xy * P.more.x * x * x;
        float4 seen = float4(photo(p + bend * 0.84, P, picture, s).r, photo(p + bend, P, picture, s).g,
                             photo(p + bend * 1.16, P, picture, s).b, photo(p + bend, P, picture, s).a);
        seen *= P.look.w;
        // Thick glass near its edge darkens what is seen through it a little.
        seen.rgb *= 1.0 - 0.22 * x * x;

        // Light: a key from above left, a weaker one from below right, the room in the rim.
        float3 view = float3(0.0, 0.0, 1.0);
        float3 key = normalize(float3(-0.5, 0.7, 0.55));
        float3 back = normalize(float3(0.6, -0.65, 0.45));
        float shine = pow(max(dot(reflect(-key, n), view), 0.0), 22.0) * 0.85;
        float glint = pow(max(dot(reflect(-back, n), view), 0.0), 30.0) * 0.35;
        float fresnel = pow(x, 2.6);
        float room = mix(0.15, 1.0, 0.5 + 0.5 * n.y) * fresnel * 0.32;
        float line = exp(-(-d) * scale / 1.3) * (0.35 + 0.4 * max(dot(n, key), 0.0));
        float glow = shine + glint + room + line;
        float body = 0.045;

        float3 tint = float3(0.97, 0.985, 1.0);
        float alpha = clamp(seen.a + body + glow, 0.0, 1.0);
        float3 rgb = seen.rgb * (1.0 - body - glow * 0.5) + tint * (body + glow);
        float4 glass = float4(min(rgb, float3(alpha)), alpha) * edge;
        return glass + shadow * (1.0 - glass.a);
    }
    """
}
