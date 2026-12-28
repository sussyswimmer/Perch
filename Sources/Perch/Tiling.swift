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

    static func focused(in app: NSRunningApplication? = NSWorkspace.shared.frontmostApplication) -> AXUIElement? {
        guard let app else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.4)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    /// The app whose window lies over all others, as the window server has them. Perch's own windows do not
    /// count, and neither do those of `other`.
    static func appOnTop(except other: pid_t? = nil) -> NSRunningApplication? {
        let mine = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let owner = info[kCGWindowOwnerPID as String] as? pid_t, owner != other, owner != mine,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  (bounds["Width"] ?? 0) > 120, (bounds["Height"] ?? 0) > 80
            else { continue }
            return NSRunningApplication(processIdentifier: owner)
        }
        return nil
    }

    /// The window under a point of the screen, unless it is one of Perch's own.
    static func at(_ point: CGPoint) -> AXUIElement? {
        var silent = false
        return at(point, silent: &silent)
    }

    /// The same. `silent` turns true when an app did not answer in time, so nil may not mean that there
    /// is no window.
    static func at(_ point: CGPoint, silent: inout Bool) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit)
        guard result == .success, var element = hit else {
            silent = result != .success && result != .noValue
            return nil
        }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        for _ in 0..<12 {
            if read(element, kAXRoleAttribute, &silent) as? String == kAXWindowRole { return element }
            if let window = child(element, kAXWindowAttribute, &silent) { return window }
            guard let parent = child(element, kAXParentAttribute, &silent) else { return nil }
            element = parent
        }
        return nil
    }

    /// The window under a point of the screen, in AppKit's coordinates, and its frame, as the window server
    /// has them. No app is asked, so this is right at once and costs next to nothing.
    @MainActor
    static func under(_ point: CGPoint) -> (number: CGWindowID, frame: CGRect)? {
        let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        guard number > 0,
              let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]])?.first,
              let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
              let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"]
        else { return nil }
        return (CGWindowID(number), CGRect(x: x, y: y, width: width, height: height))
    }

    private static func read(_ element: AXUIElement, _ attribute: String, _ silent: inout Bool) -> CFTypeRef? {
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &ref)
        if result == .cannotComplete { silent = true }
        return result == .success ? ref : nil
    }

    private static func child(_ element: AXUIElement, _ attribute: String, _ silent: inout Bool) -> AXUIElement? {
        guard let value = read(element, attribute, &silent), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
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

    /// The frame of a window whose app may be busy: it gets longer to answer. Not for the main thread.
    static func patientFrame(_ window: AXUIElement) -> CGRect? {
        AXUIElementSetMessagingTimeout(window, 1.5)
        defer { AXUIElementSetMessagingTimeout(window, 0) }
        return frame(window)
    }

    /// The window with this number of the window server, and its frame. A drag looks for its window like this
    /// when the pointer has left it, or when its app is busy: the app gets as long as `patience` says to
    /// answer, and more than a moment is not for the main thread. `silent` turns true when it took longer.
    static func numbered(_ number: CGWindowID, patience: Float, silent: inout Bool) -> (window: AXUIElement, frame: CGRect)? {
        func row() -> [String: Any]? { (CGWindowListCopyWindowInfo(.optionIncludingWindow, number) as? [[String: Any]])?.first }
        guard let pid = row()?[kCGWindowOwnerPID as String] as? pid_t, pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, patience)
        var ref: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &ref)
        if result == .cannotComplete { silent = true }
        guard result == .success, let windows = ref as? [AXUIElement] else { return nil }
        for window in windows {
            AXUIElementSetMessagingTimeout(window, patience)
            defer { AXUIElementSetMessagingTimeout(window, 0) }
            guard AX.number(of: window) == number else { continue }
            // Where it is by now: it may have gone on while the app took its time.
            guard !isFullScreen(window), let bounds = row()?[kCGWindowBounds as String] as? [String: Any] else { return nil }
            return CGRect(dictionaryRepresentation: bounds as CFDictionary).map { (window, $0) }
        }
        return nil
    }

    static func size(_ window: AXUIElement) -> CGSize? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var extent = CGSize.zero
        AXValueGetValue(value as! AXValue, .cgSize, &extent)
        return extent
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

/// Where a window goes that does not get as small as it was asked to, because its app has a smallest
/// size for it, one size only, or sizes in steps. It keeps the edge of the area it was meant for, or
/// its middle when it was meant for neither edge, and stays inside the area. One that is too large
/// for the area keeps its top left corner in it, where the buttons are.
struct WindowFit {
    let asked: CGRect
    let area: CGRect
    /// What stays in place on each side: 0 the first edge, 1 the last, a half the middle.
    private let across: CGFloat
    private let down: CGFloat

    /// A frame asked for past the edge of the area, such as a window's own from before, is meant so.
    init(asked: CGRect, area: CGRect) {
        self.asked = asked
        self.area = area.union(asked)
        func held(_ first: CGFloat, _ last: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            first <= low + 1 ? 0 : last >= high - 1 ? 1 : 0.5
        }
        across = held(asked.minX, asked.maxX, self.area.minX, self.area.maxX)
        down = held(asked.minY, asked.maxY, self.area.minY, self.area.maxY)
    }

    func tooLarge(_ size: CGSize) -> Bool { size.width > asked.width + 1 || size.height > asked.height + 1 }

    /// The corner for a frame on the way, or the one asked for, when the window has this size there.
    /// A window that got the size, or a smaller one, has the corner it was given.
    func corner(_ frame: CGRect, taking size: CGSize) -> CGPoint {
        func start(_ first: CGFloat, _ length: CGFloat, _ taken: CGFloat, _ hold: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            guard taken > length + 1 else { return first }
            let kept = min(first - (taken - length) * hold, max(first + length, high) - taken)
            return max(kept, min(first, low)).rounded()
        }
        return CGPoint(
            x: start(frame.minX, frame.width, size.width, across, area.minX, area.maxX),
            y: start(frame.minY, frame.height, size.height, down, area.minY, area.maxY)
        )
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
    /// called for a glide that a newer one for the same window took over. With an area, a window that
    /// does not get as small as asked stays inside it.
    func run(_ window: AXUIElement, from: CGRect, to: CGRect, inside area: CGRect? = nil, animated: Bool, fps: Int, landed: @escaping @MainActor (CGRect?) -> Void) {
        lock.lock()
        newest += 1
        let ticket = newest
        newestWindow = window
        lock.unlock()
        let tick = 1 / Double(min(max(fps, 30), 120))
        // A window that only grows gets the size it is asked to, or a smaller one.
        let shrinks = to.width < from.width || to.height < from.height
        let fit = area.map { WindowFit(asked: to, area: $0) }
        queue.async { [self] in
            if animated {
                // A step that an app takes too long over is given up, not waited for.
                AXUIElementSetMessagingTimeout(window, 0.25)
                let start = CACurrentMediaTime()
                var last = from
                var spot = from.origin
                var sizes = true
                // The size a window stays at, on the sides that did not follow the last step.
                var stuck = CGSize.zero
                while true {
                    let now = CACurrentMediaTime()
                    guard now - start < Self.limit else { break }
                    if let taken = overtaken(ticket, window) {
                        // The same window is on a new way from here. Another window: this one lands now.
                        if taken == .bySame { return }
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
                    // The place comes once more when a side turned out to stay as large as it was.
                    let grows = next.width * next.height >= last.width * last.height
                    var failed = false
                    for part in grows ? [0, 1, 0] : [1, 0] {
                        var result = AXError.success
                        if part == 0 {
                            let place = fit?.corner(next, taking: stuck) ?? next.origin
                            if place != spot { result = AXWindow.setOrigin(window, place) }
                            spot = place
                        } else if sizes, next.size != last.size {
                            result = AXWindow.setSize(window, next.size)
                            // A window that cannot be sized still glides to its place.
                            if result != .success, result != .cannotComplete, result != .invalidUIElement { sizes = false }
                            if shrinks, fit != nil, result != .cannotComplete, result != .invalidUIElement, let size = AXWindow.size(window) {
                                stuck.width = sizes && size.width <= next.width + 1 ? 0 : size.width
                                stuck.height = sizes && size.height <= next.height + 1 ? 0 : size.height
                            }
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
            var place = to.origin
            if let fit, shrinks {
                // The size first: what the window makes of it decides where it goes.
                AXWindow.setSize(window, to.size)
                if let size = AXWindow.size(window) { place = fit.corner(to, taking: size) }
            }
            AXWindow.setFrame(window, CGRect(origin: place, size: to.size))
            if let fit { settle(window, fit, at: place, shrinks: shrinks, ticket: ticket) }
            if animated || fit != nil, overtaken(ticket, window) == .bySame { return }
            // What a busy app says late counts: the place kept for the window has the size it really took.
            let end = AXWindow.patientFrame(window)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { landed(end) }
            }
        }
    }

    private enum Overtaken { case bySame, byOther }

    /// Whether a newer glide was asked for since, and for which window.
    private func overtaken(_ ticket: Int, _ window: AXUIElement) -> Overtaken? {
        lock.lock()
        defer { lock.unlock() }
        guard newest != ticket else { return nil }
        return newestWindow.map { CFEqual($0, window) } ?? false ? .bySame : .byOther
    }

    /// Looks at a window for a moment after its last frame. Some apps take a size late or bit by bit, and
    /// some make a window larger again once they have laid it out. So each size that two looks in a row
    /// find gets its place, once. A window that got what it was asked for is only looked at. One that only
    /// had to grow, and did, is not looked at any longer.
    private func settle(_ window: AXUIElement, _ fit: WindowFit, at start: CGPoint, shrinks: Bool, ticket: Int) {
        guard var size = AXWindow.size(window) else { return }
        let fits = abs(size.width - fit.asked.width) <= 1 && abs(size.height - fit.asked.height) <= 1
        guard shrinks || !fits else { return }
        AXUIElementSetMessagingTimeout(window, 0.25)
        defer { AXUIElementSetMessagingTimeout(window, 0) }
        var spot = start
        var calm = 0
        for _ in 0..<50 {
            Thread.sleep(forTimeInterval: 0.02)
            // A hand on the window, or a newer glide, has the last word.
            guard overtaken(ticket, window) == nil, !FocusCheck.dragging, let now = AXWindow.frame(window) else { return }
            calm = now.size == size ? calm + 1 : 0
            size = now.size
            let large = fit.tooLarge(size)
            if calm == 1 {
                let place = fit.corner(fit.asked, taking: size)
                let off = abs(now.minX - place.x) > 1 || abs(now.minY - place.y) > 1
                if place != spot || (large && off) { AXWindow.setOrigin(window, place) }
                spot = place
            }
            // One that is still too large may only be slow, and is watched longer.
            if calm >= (large ? 25 : 10) { return }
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

    /// Off switches both kinds of edge tiling off and remembers how each was set. On puts each
    /// back as it was, so one the user had off before stays off, and one that was changed by hand
    /// since stays as it is. DefaultsKeeper does the same when Perch quits or ends suddenly.
    @MainActor
    static func setEdgeDrag(_ on: Bool) {
        for key in keys {
            if on {
                DefaultsKeeper.release("tiling." + key)
            } else {
                DefaultsKeeper.hold("tiling." + key, domain: domain as String, key: key, .bool(false))
            }
        }
    }

    /// True while both kinds are written down as switched off by Perch.
    @MainActor
    static var noted: Bool { keys.allSatisfy { DefaultsKeeper.isNoted("tiling." + $0) } }

    /// When Perch starts after a run that had switched it off: off again if `wanted`, and as it was if
    /// not. False when it is off without Perch, since the user switched it off in System Settings.
    @MainActor
    static func resume(_ wanted: Bool) -> Bool {
        // A helper that still waits on a run that just ended leaves it alone from here on.
        DefaultsKeeper.arm()
        giveBackNoted()
        guard edgeDragOn || keys.contains(where: { DefaultsKeeper.holds("tiling." + $0) }) else { return false }
        setEdgeDrag(!wanted)
        return true
    }

    /// Up to 0.19.0 Perch kept how both were set in its own settings, where the helper does not look.
    /// The note is still there when such a version ended suddenly.
    @MainActor
    private static func giveBackNoted() {
        let defaults = UserDefaults.standard
        guard let before = defaults.dictionary(forKey: "tiling.systemBefore") as? [String: Bool] else { return }
        // On again: that was the user, and it stands. Held by DefaultsKeeper: then the note is an old one.
        if !edgeDragOn, !keys.contains(where: { DefaultsKeeper.holds("tiling." + $0) }) {
            for key in keys { CFPreferencesSetAppValue(key as CFString, before[key].map { NSNumber(value: $0) }, domain) }
            CFPreferencesAppSynchronize(domain)
        }
        defaults.removeObject(forKey: "tiling.systemBefore")
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}
