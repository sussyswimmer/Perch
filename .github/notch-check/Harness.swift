import AppKit
import SwiftUI

// Only for the temporary check on GitHub's Mac. It takes the place of App.swift's entry point.
@main
@MainActor
struct Harness {
    static func main() {
        // Reduce Motion is on for the runner's user. The system's transitions ask for it themselves.
        if let method = class_getInstanceMethod(NSWorkspace.self, #selector(getter: NSWorkspace.accessibilityDisplayShouldReduceMotion)) {
            let off: @convention(block) (AnyObject) -> Bool = { _ in false }
            method_setImplementation(method, imp_implementationWithBlock(off))
        }
        let app = NSApplication.shared
        let delegate = HarnessDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class ProbeModel: ObservableObject { @Published var title = "Weightless" }

/// The system's own push beside one made by hand, to know what the runner does to transitions.
struct Probe: View {
    @ObservedObject var model: ProbeModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Slide: ViewModifier {
        let y: CGFloat, alpha: Double
        func body(content: Content) -> some View { content.offset(y: y).opacity(alpha) }
    }

    var body: some View {
        HStack(spacing: 20) {
            ZStack { Text(model.title).id(model.title).transition(.push(from: .bottom)) }
                .frame(width: 130, height: 24).clipped().animation(.spring(duration: 0.4), value: model.title)
            ZStack {
                Text(model.title).id(model.title).transition(.asymmetric(
                    insertion: .modifier(active: Slide(y: 24, alpha: 0), identity: Slide(y: 0, alpha: 1)),
                    removal: .modifier(active: Slide(y: -24, alpha: 0), identity: Slide(y: 0, alpha: 1))))
            }
            .frame(width: 130, height: 24).clipped().animation(.spring(duration: 0.4), value: model.title)
            Text(reduceMotion ? "reduced" : "full")
        }
        .font(.system(size: 16, weight: .bold)).foregroundStyle(.white).frame(width: 400, height: 40).background(.black)
    }
}

@MainActor
final class HarnessDelegate: NSObject, NSApplicationDelegate {
    let perch = AppDelegate()
    var out = "/tmp"
    var surface: NotchSurface { NotchController.shared.surfaces[0] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setvbuf(stdout, nil, _IOLBF, 0)
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--out"), i + 1 < args.count { out = args[i + 1] }
        Task { await self.run() }
    }

    func rest(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
    func say(_ ok: Bool, _ what: String) { print((ok ? "PASS  " : "FAIL  ") + what) }

    /// Moves the real pointer. The point counts y up from the bottom, as in Cocoa.
    func point(_ p: CGPoint) {
        let flipped = CGPoint(x: p.x, y: NSScreen.screens[0].frame.height - p.y)
        CGWarpMouseCursorPosition(flipped)
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: flipped, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    var pill: CGPoint {
        let f = NSScreen.screens[0].frame, g = surface.geometry
        return CGPoint(x: f.midX, y: f.maxY - g.gap - g.pill.height / 2)
    }
    func on() { point(pill) }
    func off() { let f = NSScreen.screens[0].frame; point(CGPoint(x: f.midX, y: f.minY + 200)) }

    /// The first hover of a fresh panel, look by look.
    func first(_ name: String) async {
        let start = CACurrentMediaTime()
        var log: [String] = [], last = "", opened: Double?, seen: Double?
        on()
        while CACurrentMediaTime() - start < 3 {
            let t = CACurrentMediaTime() - start, m = NSEvent.mouseLocation
            if seen == nil, surface.hovering || surface.expanded { seen = t }
            let state = "(\(Int(m.x)),\(Int(m.y))) buttons \(NSEvent.pressedMouseButtons) hover \(surface.hovering) open \(surface.expanded) mode \(RunLoop.current.currentMode?.rawValue ?? "-")"
            if state != last { log.append(String(format: "%.0f ms ", t * 1000) + state); last = state }
            if surface.expanded { opened = t; break }
            await rest(0.002)
        }
        print("      " + name + ", pill at \(pill), canvas \(surface.panel.frame)\n        " + log.joined(separator: "\n        "))
        say(opened != nil && seen != nil && opened! - seen! < 0.2, name + ": seen after " + (seen.map { String(format: "%.0f ms", $0 * 1000) } ?? "never") + ", open after " + (opened.map { String(format: "%.0f ms", $0 * 1000) } ?? "never"))
        await rest(0.6)
        off()
        await rest(1)
    }

    /// Seconds from the moment Perch sees the pointer arrive or leave until the panel has answered.
    func answer(_ open: Bool, within limit: Double) async -> Double? {
        let start = CACurrentMediaTime()
        var seen: Double?
        while CACurrentMediaTime() - start < limit {
            let now = CACurrentMediaTime()
            if open, seen == nil, surface.hovering { seen = now }
            if surface.expanded == open { return now - (seen ?? start) }
            await rest(0.001)
        }
        return nil
    }

    /// Seconds until the panel is open or closed, or nil.
    func until(_ open: Bool, within limit: Double) async -> Double? {
        let start = CACurrentMediaTime()
        while CACurrentMediaTime() - start < limit {
            if surface.expanded == open { return CACurrentMediaTime() - start }
            await rest(0.002)
        }
        return nil
    }
    func check(_ name: String, _ got: Double?, _ range: ClosedRange<Double>?) {
        let ok = range.map { r in got.map(r.contains) ?? false } ?? (got == nil)
        say(ok, name + ": " + (got.map { String(format: "%.0f ms", $0 * 1000) } ?? "never"))
    }

    func grab() -> CGImage? {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        // This window alone, at one pixel a point.
        return unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32(surface.panel.windowNumber), 1 | 16)?.takeRetainedValue()
    }

    /// The size of the solid black shape in a picture of the window, and the alpha 5 pt below it.
    func shape(_ image: CGImage) -> (width: Int, height: Int, below: Double) {
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        func alpha(_ x: Int, _ y: Int) -> UInt8 { px[(y * w + x) * 4 + 3] }
        let row = Int(surface.geometry.gap + surface.geometry.pill.height / 2), column = w / 2
        let width = (0..<w).filter { alpha($0, row) > 250 }.count
        let height = (0..<h).filter { alpha(column, $0) > 250 }.count
        let under = Int(surface.geometry.gap) + height + 5
        return (width, height, under < h ? Double(alpha(column, under)) / 255 : 0)
    }

    /// The window over a mid grey, at full resolution.
    func shot(_ name: String) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let image = unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32(surface.panel.windowNumber), 1 | 8)?.takeRetainedValue() else { return print("no picture") }
        let w = image.width, h = image.height
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(red: 0.62, green: 0.68, blue: 0.76, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let made = c.makeImage() else { return }
        try? NSBitmapImageRep(cgImage: made).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out + "/" + name + ".png"))
    }

    /// Follows the width of the shape for a second and compares it with the spring.
    func follow(_ name: String, from a: Double, to b: Double, tab: Bool) async {
        var samples: [(t: Double, w: Double, below: Double)] = []
        let start = CACurrentMediaTime()
        while CACurrentMediaTime() - start < 0.9 {
            let t = CACurrentMediaTime() - start
            if let image = grab() { let s = shape(image); samples.append((t, Double(s.width), s.below)) }
            await rest(0.004)
        }
        let omega = 2 * Double.pi / 0.38, zeta = 0.82, wd = omega * (1 - zeta * zeta).squareRoot()
        func spring(_ t: Double) -> Double { t <= 0 ? 0 : 1 - exp(-zeta * omega * t) * (cos(wd * t) + zeta * omega / wd * sin(wd * t)) }
        // A picture lags what is asked for by a frame or two: the lag that fits best is reported.
        var best = (lag: 0.0, error: Double.infinity)
        for step in -10...30 {
            let lag = Double(step) * 0.005
            let error = samples.map { abs(($0.w - a) / (b - a) - spring($0.t - lag)) }.reduce(0, +) / Double(max(samples.count, 1))
            if error < best.error { best = (lag, error) }
        }
        let far = samples.map { ($0.w - a) / (b - a) }.max() ?? 0
        print("      " + name + " " + samples.map { String(format: "%.0f:%.0f", $0.t * 1000, $0.w) }.joined(separator: " "))
        say(samples.count > 12 && best.error < 0.03, String(format: "%@ follows the spring: mean error %.1f%% of the way, lag %.0f ms, %d pictures, goes to %.1f%%", name, best.error * 100, best.lag * 1000, samples.count, far * 100))
        print(String(format: "      shade 5 pt below, last picture: %.2f", samples.last?.below ?? -1))
    }

    func run() async {
        let c = NotchController.shared, prefs = NotchPrefs.shared
        LayoutStore.shared.persists = false
        NotchStore.shared.persists = false
        NotchStore.shared.set([TileSpec(.music, .wide), TileSpec(.numeralClock, .compact)])
        prefs.dim = false
        print("delay read from settings:", prefs.openDelay, "| screen", NSScreen.screens[0].frame, "| reduce motion", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        off()
        if CommandLine.arguments.contains("--time") {
            let start = CACurrentMediaTime()
            _ = LineFieldRenderer.shared
            print(String(format: "      line renderer made on the main thread in %.0f ms", (CACurrentMediaTime() - start) * 1000))
            exit(0)
        }
        await rest(0.5)
        c.apply()
        if CommandLine.arguments.contains("--warm") { LineFieldRenderer.warm() }
        var fade: [String] = []
        let born = CACurrentMediaTime()
        while CACurrentMediaTime() - born < 0.4 { fade.append(String(format: "%.0f:%.2f", (CACurrentMediaTime() - born) * 1000, surface.panel.alphaValue)); await rest(0.03) }
        print("      fade " + fade.joined(separator: " "))
        say(surface.panel.alphaValue == 1, "the panel has faded in")
        await rest(0.6)

        // Where the time of the first opening goes.
        let sampler = Process()
        sampler.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        sampler.arguments = ["/usr/bin/sample", String(ProcessInfo.processInfo.processIdentifier), "4", "1", "-mayDie", "-file", out + "/sample.txt"]
        if !CommandLine.arguments.contains("--brief") { try? sampler.run(); await rest(1.5) }
        await first("first hover")
        if CommandLine.arguments.contains("--brief") { print("DONE"); exit(0) }
        sampler.waitUntilExit()
        prefs.enabled = false
        c.apply()
        await rest(0.5)
        prefs.enabled = true
        c.apply()
        await rest(1)
        await first("first hover of a new panel")

        for notch in [false, true] {
            let kind = notch ? "notch" : "pill"
            if notch {
                // The runner's display has no housing, so the measurements of one are put in.
                var g = surface.geometry
                g.hasNotch = true; g.gap = 0; g.pill = CGSize(width: 200, height: 32)
                surface.geometry = g
                await rest(0.8)
            }
            for i in 1...3 {
                on(); check("\(kind) opens \(i)", await answer(true, within: 1.5), 0.110...0.160)
                await rest(0.6)
                off(); check("\(kind) closes \(i)", await until(false, within: 1.5), 0.248...0.300)
                await rest(0.6)
            }
            on(); await rest(0.07); off(); check("\(kind) brushed past", await until(true, within: 0.7), nil)
            guard let rested = grab().map(shape) else { say(false, "a picture"); break }
            print("      at rest \(rested.width)x\(rested.height), shade \(rested.below)")
            shot(kind + "-0-rest")
            on(); _ = await until(true, within: 1)
            await follow(kind + " opening", from: Double(rested.width), to: Double(surface.geometry.expanded.width), tab: true)
            shot(kind + "-1-open")
            off(); _ = await until(false, within: 1)
            await follow(kind + " closing", from: Double(surface.geometry.expanded.width), to: Double(rested.width), tab: false)
        }

        // Music beside the notch: playing, just paused, and resting.
        MediaController.shared.showDemoTrack()
        await rest(1)
        shot("music-0-playing")
        MediaController.shared.now?.playing = false
        await rest(1.2)
        shot("music-1-paused-1.2s")
        await rest(1.8)
        shot("music-2-paused-3s")
        MediaController.shared.now?.playing = true
        await rest(0.8)
        shot("music-3-again")

        // A track change in the open panel, picture by picture.
        on(); _ = await until(true, within: 1)
        await rest(0.8)
        shot("title-0")
        MediaController.shared.now?.title = "An Ending"
        for i in 1...8 { await rest(0.02); shot("title-\(i)") }
        await rest(0.6)
        shot("title-9-after")
        off(); _ = await until(false, within: 1)

        let model = ProbeModel()
        let window = NSWindow(contentRect: CGRect(x: 100, y: 200, width: 400, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Probe(model: model))
        window.orderFrontRegardless()
        await rest(0.5)
        model.title = "An Ending"
        for i in 1...6 { await rest(0.02); AppDelegate.captureWindow(window, to: out + "/probe-\(i).png") }

        // The slider in Settings.
        perch.showSettings(pane: .notch)
        await rest(2.5)
        if let settings = NSApp.windows.first(where: { $0.title == "Perch Settings" }) { AppDelegate.captureWindow(settings, to: out + "/settings-notch.png") }
        print("DONE")
        exit(0)
    }
}
