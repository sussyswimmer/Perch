import AppKit
import SwiftUI
// Temporary: does a picture of an icon that was drawn ahead help the view that shows it afterwards, and does it have to be as fine as the display?
// bench AHEAD SHOW COUNT : AHEAD none | draw1 | draw2 (as Perch draws them, for a display of that fineness) | ctm2 | bmp2 (two other ways); SHOW 1 | 2, the fineness of the display it is shown on
// bench mode2 W H : the second display shows W by H points with two pixels a point
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
if args.first == "mode2" {
    var ids = [CGDirectDisplayID](repeating: 0, count: 8), n = UInt32(0); CGGetActiveDisplayList(8, &ids, &n)
    guard args.count > 2, let id = ids.prefix(Int(n)).first(where: { $0 != CGMainDisplayID() }) else { print("no second display"); exit(1) }
    let modes = CGDisplayCopyAllDisplayModes(id, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? []
    guard let m = modes.first(where: { $0.width == Int(args[1])! && $0.pixelWidth == Int(args[1])! * 2 }) else { print("no such mode"); exit(1) }
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config); CGConfigureDisplayWithDisplayMode(config, id, m, nil); print("set", CGCompleteDisplayConfiguration(config, .permanently).rawValue); exit(0)
}
guard args.count > 2, let show = Double(args[1]), let count = Int(args[2]) else { print("?"); exit(2) }
let ahead = args[0], side: CGFloat = 22
let apps = ((try? FileManager.default.contentsOfDirectory(atPath: "/System/Applications")) ?? []).filter { $0.hasSuffix(".app") }.sorted().prefix(count).map { "/System/Applications/" + $0 }
func now() -> Double { CFAbsoluteTimeGetCurrent() }
func draw(_ paths: [String], scale: CGFloat) {
    guard let context = CGContext(data: nil, width: Int(side * scale), height: Int(side * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
    context.scaleBy(x: scale, y: scale)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    for path in paths { autoreleasepool { NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side)) } }
    NSGraphicsContext.restoreGraphicsState()
}
func other(_ paths: [String], _ way: String) {
    for path in paths {
        autoreleasepool {
            let icon = NSWorkspace.shared.icon(forFile: path)
            if way == "ctm2" {
                var r = NSRect(x: 0, y: 0, width: side, height: side); let t = NSAffineTransform(); t.scale(by: 2); _ = icon.cgImage(forProposedRect: &r, context: nil, hints: [.ctm: t])
            } else if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 44, pixelsHigh: 44, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                rep.size = NSSize(width: side, height: side); NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side)); NSGraphicsContext.restoreGraphicsState()
            }
        }
    }
}
MainActor.assumeIsolated {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    guard let screen = NSScreen.screens.first(where: { Double($0.backingScaleFactor) == show }) else { print("VOID no display of scale \(show)"); exit(1) }
    guard apps.count == count else { print("VOID only \(apps.count) apps"); exit(1) }
    // How long the main thread is at work, as the launcher's would be.
    var busy = 0.0, since = now()
    let watch = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { _, what in
        if what == .afterWaiting { since = now() } else { busy += now() - since; since = now() }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), watch, .commonModes)
    let window = NSWindow(contentRect: NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 60, height: 60), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua); window.level = .floating
    let host = NSHostingView(rootView: AnyView(Color.black)); window.contentView = host; window.orderFrontRegardless()
    func rest(_ s: Double) { since = now(); RunLoop.main.run(until: Date(timeIntervalSinceNow: s)) }
    func put(_ v: AnyView) -> Double {
        busy = 0; let t = now(); host.rootView = v; host.layoutSubtreeIfNeeded(); window.displayIfNeeded(); CATransaction.flush(); let sync = now() - t
        rest(0.05); return (sync + busy) * 1000
    }
    func one(_ path: String) -> Double { put(AnyView(Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high).frame(width: side, height: side).environment(\.colorScheme, .dark).id(path + String(now())))) }
    rest(0.5)
    // Finder first: what is slow only once in a program is not to count.
    _ = one("/System/Library/CoreServices/Finder.app"); _ = one("/System/Library/CoreServices/Finder.app")
    let begin = now(), done = DispatchSemaphore(value: 0)
    if ahead != "none" {
        DispatchQueue.global(qos: .utility).async {
            NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
                switch ahead { case "draw1": draw(apps, scale: 1); case "draw2": draw(apps, scale: 2); default: other(apps, ahead) }
            }
            done.signal()
        }
        done.wait()
    }
    let took = (now() - begin) * 1000
    let first = apps.map(one), again = apps.map(one)
    func line(_ v: [Double]) -> String { let s = v.sorted(); return String(format: "middle %.0f, longest %.0f, all %.0f ms", s[s.count / 2], s.last ?? 0, v.reduce(0, +)) }
    print("BENCH ahead \(ahead) show \(Int(show)): \(line(first)); shown again: \(line(again)); drawing ahead took \(Int(took)) ms; window at scale \(window.backingScaleFactor); each: \(first.map { String(Int($0)) }.joined(separator: " "))")
}
