import AppKit
import SwiftUI

/// Measurement only, never merged: several ways to bring an open folder to the display, and what happens
/// inside Perch meanwhile. /tmp/edges/variant names the way, /tmp/edges/look switches the looks at the
/// layers on, /tmp/edges/log takes what was seen.
enum EdgeProbe {
    nonisolated(unsafe) static var variant = 0
    nonisolated(unsafe) private static var number = 0
    nonisolated(unsafe) private static var opened = 0.0
    nonisolated(unsafe) private static var ticks: [(Double, Double)] = []
    nonisolated(unsafe) private static var lines: [String] = []
    nonisolated(unsafe) private static var link: CADisplayLink?
    nonisolated(unsafe) private static var beats: [Double] = []
    private static let lock = NSLock()
    private static let folder = "/tmp/edges/"

    static func write(_ line: String) {
        let path = folder + "log"
        guard let data = (line + "\n").data(using: .utf8) else { return }
        guard let file = FileHandle(forWritingAtPath: path) else { try? data.write(to: URL(fileURLWithPath: path)); return }
        file.seekToEndOfFile(); file.write(data); try? file.close()
    }

    static func tick(_ value: Double) {
        lock.lock(); ticks.append((CACurrentMediaTime(), value)); lock.unlock()
    }

    @MainActor static func began(_ id: String) {
        variant = Int((try? String(contentsOfFile: folder + "variant", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
        number += 1; opened = CACurrentMediaTime()
        lock.lock(); ticks = []; lock.unlock(); lines = []; beats = []
        write(String(format: "OPEN %d variant %d at %.4f %@", number, variant, opened, id))
    }

    @MainActor private static func describe(_ layer: CALayer?, _ depth: Int = 0) -> String {
        guard let layer, depth < 7 else { return "" }
        var out = ""
        let shown = layer.presentation() ?? layer
        if layer.backgroundColor != nil || layer.opacity < 1 || layer.contents != nil || depth < 3 {
            let kind = String(String(describing: type(of: layer)).suffix(14))
            let size = "\(Int(layer.bounds.width))x\(Int(layer.bounds.height))"
            out = " \(depth):\(kind) \(size) o" + String(format: "%.2f/%.2f", Double(layer.opacity), Double(shown.opacity))
        }
        for sub in (layer.sublayers ?? []).prefix(5) { out += describe(sub, depth + 1) }
        return out
    }

    @MainActor static func watch(_ panel: NSWindow) {
        let mine = number, look = FileManager.default.fileExists(atPath: folder + "look")
        if look {
            for delay in [0.05, 0.1, 0.2, 0.3, 0.5, 0.8, 1.2] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    MainActor.assumeIsolated {
                        guard mine == number else { return }
                        let at = CACurrentMediaTime() - opened
                        let seen = panel.occlusionState.contains(.visible) ? "yes" : "NO"
                        let keys = panel.isKeyWindow ? "yes" : "no"
                        let layers = String(describe(panel.contentView?.layer).prefix(700))
                        lines.append(String(format: "  +%.3f (for %.2f)", at, delay) + " seen \(seen) key \(keys) alpha \(panel.alphaValue)" + layers)
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            MainActor.assumeIsolated {
                guard mine == number else { return }
                lock.lock(); let all = ticks; lock.unlock()
                var gap = 0.0
                for (a, b) in zip(all, all.dropFirst()) { gap = max(gap, b.0 - a.0) }
                let first: Double = (all.first?.0 ?? opened) - opened
                let last: Double = (all.last?.0 ?? opened) - opened
                let end: Double = all.last?.1 ?? -1
                let times = String(format: "first %.3f last %.3f longest gap %.3f value %.2f", first, last, gap, end)
                write("TICKS \(mine) variant \(variant) count \(all.count) \(times) beats \(beats.count)")
                for line in lines { write(line) }
            }
        }
    }

    @MainActor static func occlusion(_ panel: NSWindow) {
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: panel, queue: nil) { _ in
            MainActor.assumeIsolated {
                let state = panel.occlusionState.contains(.visible) ? "visible" : "not visible"
                lines.append(String(format: "  +%.3f", CACurrentMediaTime() - opened) + " occlusion now " + state)
            }
        }
    }

    /// Runs after the folder has been told to open.
    @MainActor static func help(_ panel: NSWindow) {
        guard let host = panel.contentView else { return }
        func push() {
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            CATransaction.flush()
        }
        switch variant {
        case 2:
            DispatchQueue.main.async { MainActor.assumeIsolated { push() } }
        case 3:
            let end = CACurrentMediaTime() + 0.7
            let timer = Timer(timeInterval: 1 / 60, repeats: true) { timer in
                MainActor.assumeIsolated {
                    if CACurrentMediaTime() > end { timer.invalidate() }
                    push()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
        case 8:
            guard let layer = host.layer else { return }
            let start = FolderOverlay.shared.request?.origin ?? .zero
            let from = CGPoint(x: start.midX - panel.frame.minX, y: start.midY - panel.frame.minY)
            let small = CATransform3DMakeTranslation(from.x * 0.9, from.y * 0.9, 0)
            let grow = CABasicAnimation(keyPath: "transform")
            grow.fromValue = NSValue(caTransform3D: CATransform3DScale(small, 0.1, 0.1, 1))
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            let both = CAAnimationGroup()
            both.animations = [grow, fade]
            both.duration = 0.3
            both.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(both, forKey: "edge")
            CATransaction.flush()
        case 9:
            link?.invalidate()
            let made = host.displayLink(target: EdgeBeat.shared, selector: #selector(EdgeBeat.beat))
            made.add(to: .main, forMode: .common)
            link = made
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { MainActor.assumeIsolated { made.invalidate() } }
        default: break
        }
    }

    static func beat() { beats.append(CACurrentMediaTime()) }

    static func flat(_ image: NSImage) -> NSImage {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        return NSImage(cgImage: bitmap, size: image.size)
    }
}

final class EdgeBeat: NSObject {
    nonisolated(unsafe) static let shared = EdgeBeat()
    @objc func beat() { EdgeProbe.beat() }
}

/// Says when SwiftUI takes a step of the opening.
struct EdgeTick: Shape {
    var value: Double
    var animatableData: Double {
        get { value }
        set {
            value = newValue
            EdgeProbe.tick(newValue)
        }
    }
    func path(in rect: CGRect) -> Path { Path(CGRect(x: 0, y: 0, width: 1, height: 1)) }
}
