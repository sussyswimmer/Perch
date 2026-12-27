import AppKit
import ApplicationServices
import SwiftUI

// The ground under every window move: windows of other apps through Accessibility, the glide
// that takes a window to its new frame, and the edge tiling macOS has itself. What is done to a
// window is in WindowActions.swift; the ring, dragging and stashing in WindowRing.swift.

/// Windows of other apps, through the Accessibility API. Its coordinates start at the top left
/// of the main display; the helpers here turn them into AppKit's and back.
enum AXWindow {
    static var mainHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// Turns a frame between the two coordinate systems. The same sum works both ways.
    static func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func focused() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.4)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    /// The window under a point of the screen, unless it is one of Perch's own.
    static func at(_ point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, var element = hit else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        for _ in 0..<12 {
            if axString(element, kAXRoleAttribute) == kAXWindowRole { return element }
            if let window = child(element, kAXWindowAttribute) { return window }
            guard let parent = child(element, kAXParentAttribute) else { return nil }
            element = parent
        }
        return nil
    }

    private static func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    static func frame(_ window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let p = position, let s = size, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        AXValueGetValue(s as! AXValue, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    static func isFullScreen(_ window: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &ref) == .success else { return false }
        return (ref as? Bool) ?? false
    }

    /// Moves and sizes a window. The size is set before and after the move: on the way to
    /// another display a window can only grow once it is there.
    static func setFrame(_ window: AXUIElement, _ frame: CGRect) {
        var origin = frame.origin
        var extent = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let size = AXValueCreate(.cgSize, &extent) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size)
    }

    @discardableResult
    static func setOrigin(_ window: AXUIElement, _ point: CGPoint) -> AXError {
        var origin = point
        guard let value = AXValueCreate(.cgPoint, &origin) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    @discardableResult
    static func setSize(_ window: AXUIElement, _ size: CGSize) -> AXError {
        var extent = size
        guard let value = AXValueCreate(.cgSize, &extent) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }
}

/// Takes a window to a frame over a moment instead of at once. The Accessibility API has no
/// animation of its own, so the frame is set again and again along the way. That happens off
/// the main thread, by the clock: an app that is slow to answer costs the glide some of its
/// steps, and costs Perch nothing.
final class WindowGlide: @unchecked Sendable {
    static let shared = WindowGlide()

    /// The spring the rest of Perch moves on, without the bounce.
    private static let response = 0.28
    /// The longest a glide may take. The spring has all but arrived well before.
    private static let limit = 0.5

    private let queue = DispatchQueue(label: "dev.perch.window-glide", qos: .userInteractive)
    private let lock = NSLock()
    /// The glide asked for last, and its window. An older one stops when it sees a newer.
    private var newest = 0
    private var newestWindow: AXUIElement?

    private init() {}

    /// How far along a spring with no bounce is after a time: a soft start, most of the way
    /// in the first half, and a long settle.
    static func progress(_ time: Double) -> Double {
        let x = 2 * Double.pi / response * max(time, 0)
        return 1 - (1 + x) * exp(-x)
    }

    /// Starts a glide, or with `animated` off sets the frame at once, after any glide that is
    /// still running has stopped. `landed` gets the frame the window took in the end. It is not
    /// called for a glide that a newer one for the same window took over.
    func run(_ window: AXUIElement, from: CGRect, to: CGRect, animated: Bool, fps: Int, landed: @escaping @MainActor (CGRect?) -> Void) {
        lock.lock()
        newest += 1
        let ticket = newest
        newestWindow = window
        lock.unlock()
        let tick = 1 / Double(min(max(fps, 30), 120))
        queue.async { [self] in
            if animated {
                // A step that an app takes too long over is given up, not waited for.
                AXUIElementSetMessagingTimeout(window, 0.25)
                let start = CACurrentMediaTime()
                var last = from
                var sizes = true
                while true {
                    let now = CACurrentMediaTime()
                    guard now - start < Self.limit else { break }
                    lock.lock()
                    let newer = newest != ticket
                    let sameWindow = newestWindow.map { CFEqual($0, window) } ?? false
                    lock.unlock()
                    if newer {
                        // The same window is on a new way from here. Another window: this one lands now.
                        if sameWindow { return }
                        break
                    }
                    let k = Self.progress(now - start)
                    let next = CGRect(
                        x: (from.minX + (to.minX - from.minX) * k).rounded(),
                        y: (from.minY + (to.minY - from.minY) * k).rounded(),
                        width: (from.width + (to.width - from.width) * k).rounded(),
                        height: (from.height + (to.height - from.height) * k).rounded()
                    )
                    if abs(next.minX - to.minX) < 1, abs(next.minY - to.minY) < 1, abs(next.width - to.width) < 1, abs(next.height - to.height) < 1 { break }
                    // A growing window moves first and a shrinking one shrinks first, so that
                    // between the two calls it never reaches past where it started or will end.
                    let grows = next.width * next.height >= last.width * last.height
                    var failed = false
                    for part in grows ? [0, 1] : [1, 0] {
                        var result = AXError.success
                        if part == 0, next.origin != last.origin {
                            result = AXWindow.setOrigin(window, next.origin)
                        } else if part == 1, sizes, next.size != last.size {
                            result = AXWindow.setSize(window, next.size)
                            // A window that cannot be sized still glides to its place.
                            if result != .success, result != .cannotComplete, result != .invalidUIElement { sizes = false }
                        }
                        if result == .cannotComplete || result == .invalidUIElement { failed = true }
                    }
                    // An app that does not answer gets the last frame and no more steps.
                    if failed { break }
                    last = next
                    let spent = CACurrentMediaTime() - now
                    if spent < tick { Thread.sleep(forTimeInterval: tick - spent) }
                }
                // Back to the usual patience for the frame that has to hold.
                AXUIElementSetMessagingTimeout(window, 0)
            }
            AXWindow.setFrame(window, to)
            let end = AXWindow.frame(window)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { landed(end) }
            }
        }
    }
}

/// The edge tiling macOS has itself, from version 15.
enum SystemTiling {
    private static let domain = "com.apple.WindowManager" as CFString
    private static let keys = ["EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag"]

    static var exists: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0))
    }

    /// True while macOS snaps a window dragged to an edge. Not set means on.
    static var edgeDragOn: Bool {
        guard exists else { return false }
        CFPreferencesAppSynchronize(domain)
        return keys.contains { value($0) ?? true }
    }

    private static func value(_ key: String) -> Bool? { CFPreferencesCopyAppValue(key as CFString, domain) as? Bool }

    /// How both are set, to put them back later. One that is not set is left out. Nil when both
    /// are off already: then Perch has them off, and what was noted before stands.
    static func noted(_ value: (String) -> Bool?) -> [String: Bool]? {
        guard keys.contains(where: { value($0) ?? true }) else { return nil }
        return keys.reduce(into: [:]) { $0[$1] = value($1) }
    }

    /// What a key gets when edge tiling goes on again. Nil takes the setting away, as it was.
    static func original(_ key: String, _ before: [String: Bool]?) -> Bool? {
        guard let before else { return true }
        return before[key]
    }

    /// Off switches both kinds of edge tiling off and remembers how each was set. On puts each
    /// back as it was, so one the user had off before stays off.
    static func setEdgeDrag(_ on: Bool) {
        let defaults = UserDefaults.standard
        CFPreferencesAppSynchronize(domain)
        if on {
            let before = defaults.dictionary(forKey: "tiling.systemBefore") as? [String: Bool]
            for key in keys { CFPreferencesSetAppValue(key as CFString, original(key, before).map { NSNumber(value: $0) }, domain) }
            defaults.removeObject(forKey: "tiling.systemBefore")
        } else {
            if let before = noted(value) { defaults.set(before, forKey: "tiling.systemBefore") }
            for key in keys { CFPreferencesSetAppValue(key as CFString, kCFBooleanFalse, domain) }
        }
        CFPreferencesAppSynchronize(domain)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}
