import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

// Window tiling. A window dragged to an edge or a corner of the screen snaps to a half or a
// quarter, with a pane that shows where it will land. Keys do the same, and more: thirds, the
// whole screen, back to the size before, and on to the next display.
//
// Windows are moved through the Accessibility API, so this needs that permission. macOS has
// edge tiling of its own since version 15; while that is on, Perch leaves dragging to it and
// only answers the keys, so the two never pull at the same window.

enum TileAction: String, CaseIterable, Identifiable, Codable {
    case left, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird
    case maximize, restore, nextDisplay, previousDisplay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return "Left Half"
        case .right: return "Right Half"
        case .top: return "Top Half"
        case .bottom: return "Bottom Half"
        case .topLeft: return "Top Left Quarter"
        case .topRight: return "Top Right Quarter"
        case .bottomLeft: return "Bottom Left Quarter"
        case .bottomRight: return "Bottom Right Quarter"
        case .firstThird: return "First Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Last Third"
        case .maximize: return "Maximize"
        case .restore: return "Size Before Tiling"
        case .nextDisplay: return "Next Display"
        case .previousDisplay: return "Previous Display"
        }
    }

    var symbol: String {
        switch self {
        case .left: return "rectangle.lefthalf.filled"
        case .right: return "rectangle.righthalf.filled"
        case .top: return "rectangle.tophalf.filled"
        case .bottom: return "rectangle.bottomhalf.filled"
        case .topLeft: return "rectangle.inset.topleft.filled"
        case .topRight: return "rectangle.inset.topright.filled"
        case .bottomLeft: return "rectangle.inset.bottomleft.filled"
        case .bottomRight: return "rectangle.inset.bottomright.filled"
        case .firstThird: return "rectangle.leadingthird.inset.filled"
        case .centerThird: return "rectangle.center.inset.filled"
        case .lastThird: return "rectangle.trailingthird.inset.filled"
        case .maximize: return "rectangle.inset.filled"
        case .restore: return "arrow.uturn.backward"
        case .nextDisplay: return "rectangle.righthalf.inset.filled.arrow.right"
        case .previousDisplay: return "rectangle.lefthalf.inset.filled.arrow.left"
        }
    }

    var group: String {
        switch self {
        case .left, .right, .top, .bottom: return "Halves"
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return "Quarters"
        case .firstThird, .centerThird, .lastThird: return "Thirds"
        default: return "Whole window"
        }
    }

    var defaultCombo: KeyCombo {
        let base = KeyCombo.control | KeyCombo.option
        switch self {
        case .left: return KeyCombo(kVK_LeftArrow, base)
        case .right: return KeyCombo(kVK_RightArrow, base)
        case .top: return KeyCombo(kVK_UpArrow, base)
        case .bottom: return KeyCombo(kVK_DownArrow, base)
        case .topLeft: return KeyCombo(kVK_ANSI_U, base)
        case .topRight: return KeyCombo(kVK_ANSI_I, base)
        case .bottomLeft: return KeyCombo(kVK_ANSI_J, base)
        case .bottomRight: return KeyCombo(kVK_ANSI_K, base)
        case .firstThird: return KeyCombo(kVK_ANSI_D, base)
        case .centerThird: return KeyCombo(kVK_ANSI_F, base)
        case .lastThird: return KeyCombo(kVK_ANSI_G, base)
        case .maximize: return KeyCombo(kVK_Return, base)
        case .restore: return KeyCombo(kVK_Delete, base)
        case .nextDisplay: return KeyCombo(kVK_RightArrow, base | KeyCombo.command)
        case .previousDisplay: return KeyCombo(kVK_LeftArrow, base | KeyCombo.command)
        }
    }

    /// The part of the screen the window takes, in fractions, measured from the top left.
    var unit: CGRect? {
        switch self {
        case .left: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .right: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .top: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottom: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .firstThird: return CGRect(x: 0, y: 0, width: 1.0 / 3, height: 1)
        case .centerThird: return CGRect(x: 1.0 / 3, y: 0, width: 1.0 / 3, height: 1)
        case .lastThird: return CGRect(x: 2.0 / 3, y: 0, width: 1.0 / 3, height: 1)
        case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .restore, .nextDisplay, .previousDisplay: return nil
        }
    }

    /// The frame for this action inside an area, with the gap at the edges and between windows.
    func frame(in area: CGRect, gap: CGFloat) -> CGRect? {
        guard let unit else { return nil }
        let inner = area.insetBy(dx: gap, dy: gap)
        let half = gap / 2
        let x0 = inner.minX + unit.minX * inner.width + (unit.minX > 0.001 ? half : 0)
        let x1 = inner.minX + unit.maxX * inner.width - (unit.maxX < 0.999 ? half : 0)
        let y0 = inner.minY + unit.minY * inner.height + (unit.minY > 0.001 ? half : 0)
        let y1 = inner.minY + unit.maxY * inner.height - (unit.maxY < 0.999 ? half : 0)
        return CGRect(x: x0.rounded(), y: y0.rounded(), width: (x1 - x0).rounded(), height: (y1 - y0).rounded())
    }
}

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
            if string(element, kAXRoleAttribute) == kAXWindowRole { return element }
            if let window = child(element, kAXWindowAttribute) { return window }
            guard let parent = child(element, kAXParentAttribute) else { return nil }
            element = parent
        }
        return nil
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &ref) == .success else { return nil }
        return ref as? String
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
        return keys.contains { (CFPreferencesCopyAppValue($0 as CFString, domain) as? Bool) ?? true }
    }

    /// Off switches both kinds of edge tiling off and remembers how each was set. On puts each
    /// back as it was, so one the user had off before stays off.
    static func setEdgeDrag(_ on: Bool) {
        let defaults = UserDefaults.standard
        CFPreferencesAppSynchronize(domain)
        if on {
            let before = defaults.dictionary(forKey: "tiling.systemBefore") as? [String: Bool] ?? [:]
            for key in keys { CFPreferencesSetAppValue(key as CFString, (before[key] ?? true) ? kCFBooleanTrue : kCFBooleanFalse, domain) }
            defaults.removeObject(forKey: "tiling.systemBefore")
        } else {
            var before: [String: Bool] = [:]
            for key in keys { before[key] = (CFPreferencesCopyAppValue(key as CFString, domain) as? Bool) ?? true }
            if before.values.contains(true) { defaults.set(before, forKey: "tiling.systemBefore") }
            for key in keys { CFPreferencesSetAppValue(key as CFString, kCFBooleanFalse, domain) }
        }
        CFPreferencesAppSynchronize(domain)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}

@MainActor
final class WindowTiler: ObservableObject {
    static let shared = WindowTiler()

    private struct Saved: Codable {
        var combos: [String: KeyCombo] = [:]
        var cleared: [String] = []
    }

    private struct Drag {
        var start: CGPoint
        var resolved = false
        var window: AXUIElement?
        var origin = CGRect.zero
        var moving = false
        var lastLook = Date.distantPast
        var zone: TileAction?
    }

    @Published private var saved: Saved
    /// Where the dragged window will land, in the top-left coordinates of the preview panel.
    @Published private(set) var previewRect: CGRect?
    /// True while Perch watches for windows dragged to an edge.
    @Published private(set) var watchingDrags = false

    /// The frame each window had before it was tiled, and the frame and action it was given.
    private var before: [AXUIElement: CGRect] = [:]
    private var placed: [AXUIElement: (frame: CGRect, action: TileAction)] = [:]
    /// The window that is gliding now, and where to.
    private var flight: (window: AXUIElement, target: CGRect)?
    private var monitors: [Any] = []
    private var drag: Drag?
    private var overlay: NSPanel?

    private init() {
        saved = UserDefaults.standard.data(forKey: "tiling.keys").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    // MARK: Keys

    func combo(_ action: TileAction) -> KeyCombo? {
        if saved.cleared.contains(action.rawValue) { return nil }
        return saved.combos[action.rawValue] ?? action.defaultCombo
    }

    func setCombo(_ combo: KeyCombo?, for action: TileAction) {
        saved.cleared.removeAll { $0 == action.rawValue }
        if let combo {
            saved.combos[action.rawValue] = combo
        } else {
            saved.combos[action.rawValue] = nil
            saved.cleared.append(action.rawValue)
        }
        persist()
        apply()
    }

    func resetKeys() {
        saved = Saved()
        persist()
        apply()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "tiling.keys") }
    }

    static func hotkeyID(_ action: TileAction) -> String { "tile." + action.rawValue }

    // MARK: On and off

    /// Follows the settings: takes the keys and watches drags, or gives both back.
    func apply() {
        let prefs = SystemPrefs.shared
        let center = HotkeyCenter.shared
        center.clear(prefix: "tile.")
        guard prefs.tiling else {
            stopWatching()
            // The system's edge tiling comes back with the switch, if Perch was the one to turn it off.
            if prefs.tilingTurnedOffSystem {
                SystemTiling.setEdgeDrag(true)
                prefs.tilingTurnedOffSystem = false
            }
            before = [:]
            placed = [:]
            flight = nil
            return
        }
        for action in TileAction.allCases {
            guard let combo = combo(action) else { continue }
            center.set(Self.hotkeyID(action), combo, title: "Tiling: " + action.title) {
                WindowTiler.shared.perform(action)
            }
        }
        sync()
    }

    /// The permission and the system's own tiling can change while Perch runs.
    func sync() {
        let prefs = SystemPrefs.shared
        // Switched on again in System Settings: that is the user's word, and Perch no longer
        // counts the edge tiling of macOS as something it turned off.
        if center.enabled, prefs.tilingTurnedOffSystem, SystemTiling.edgeDragOn { prefs.tilingTurnedOffSystem = false }
        let wanted = prefs.tiling && prefs.tilingDrag && center.enabled && AX.trusted && !SystemTiling.edgeDragOn
        if wanted, monitors.isEmpty {
            startWatching()
        } else if !wanted, !monitors.isEmpty {
            stopWatching()
        }
    }

    private var center: HotkeyCenter { HotkeyCenter.shared }

    private func startWatching() {
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp], handler: { event in
            let type = event.type
            MainActor.assumeIsolated { WindowTiler.shared.pointer(type) }
        }) { monitors.append(monitor) }
        watchingDrags = !monitors.isEmpty
    }

    private func stopWatching() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        drag = nil
        showPreview(nil, on: nil)
        if watchingDrags { watchingDrags = false }
    }

    // MARK: Tiling

    /// The part of a screen windows are tiled into, in Accessibility coordinates.
    func area(of screen: NSScreen) -> CGRect {
        var frame = screen.visibleFrame
        if SystemPrefs.shared.tilingAboveDock, screen == NSScreen.screens.first {
            let top = screen.frame.minY + DockController.shared.reservedHeight
            if top > frame.minY, top < frame.maxY - 200 {
                frame = CGRect(x: frame.minX, y: top, width: frame.width, height: frame.maxY - top)
            }
        }
        return AXWindow.flip(frame)
    }

    private func screen(of frame: CGRect) -> NSScreen? {
        let cocoa = AXWindow.flip(frame)
        func shared(_ screen: NSScreen) -> CGFloat {
            let common = screen.frame.intersection(cocoa)
            return common.isNull ? 0 : common.width * common.height
        }
        return NSScreen.screens.max { shared($0) < shared($1) } ?? NSScreen.main
    }

    func perform(_ action: TileAction) {
        guard AX.trusted else {
            NoticeCenter.shared.post(.info(symbol: "rectangle.split.2x1", title: "Tiling needs Accessibility", detail: "Allow Perch in Settings, Windows"), hold: 5)
            return
        }
        guard let window = AXWindow.focused() else {
            NSSound.beep()
            return
        }
        tile(window, action)
    }

    private func tile(_ window: AXUIElement, _ action: TileAction) {
        guard !AXWindow.isFullScreen(window), let seen = AXWindow.frame(window) else {
            NSSound.beep()
            return
        }
        // A window still on its way counts as being where it is going.
        let current = flight.flatMap { CFEqual($0.window, window) ? $0.target : nil } ?? seen
        if action == .restore {
            guard let old = before[window] else {
                NSSound.beep()
                return
            }
            move(window, from: seen, to: old)
            before[window] = nil
            placed[window] = nil
            return
        }
        guard let home = screen(of: current) else { return }
        let gap = CGFloat(SystemPrefs.shared.tilingGap)
        let last = placed[window]
        let stillPlaced = last.map { Self.close($0.frame, current) } ?? false
        var target: CGRect?
        var kept = action
        if action == .nextDisplay || action == .previousDisplay {
            let screens = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
            guard screens.count > 1, let index = screens.firstIndex(of: home) else {
                NSSound.beep()
                return
            }
            let other = screens[(index + (action == .nextDisplay ? 1 : screens.count - 1)) % screens.count]
            let from = area(of: home)
            let to = area(of: other)
            if stillPlaced, let last, let same = last.action.frame(in: to, gap: gap) {
                // A tiled window keeps its place on the other display.
                target = same
                kept = last.action
            } else {
                // A free window keeps its size where it fits, and its place in proportion.
                let width = min(current.width, to.width)
                let height = min(current.height, to.height)
                let fx = from.width > current.width ? (current.minX - from.minX) / (from.width - current.width) : 0
                let fy = from.height > current.height ? (current.minY - from.minY) / (from.height - current.height) : 0
                target = CGRect(
                    x: (to.minX + min(max(fx, 0), 1) * (to.width - width)).rounded(),
                    y: (to.minY + min(max(fy, 0), 1) * (to.height - height)).rounded(),
                    width: width, height: height
                )
            }
        } else {
            target = action.frame(in: area(of: home), gap: gap)
        }
        guard let target else { return }
        // The size to come back to is the one before the first tiling, not the one in between.
        if !stillPlaced { before[window] = current }
        if before.count > 80 { before.removeAll() }
        if placed.count > 80 { placed.removeAll() }
        if action.unit != nil || stillPlaced {
            placed[window] = (target, kept)
        } else {
            placed[window] = nil
        }
        move(window, from: seen, to: target) { landed in
            // Some windows have a smallest size and end up larger than asked. What they took is kept.
            let tiler = WindowTiler.shared
            if let now = tiler.placed[window], now.frame == target { tiler.placed[window] = (landed, now.action) }
        }
    }

    /// Takes a window to a frame: in a glide, or at once when the setting or Reduce Motion asks
    /// for that. `landed` gets the frame the window took.
    private func move(_ window: AXUIElement, from: CGRect, to target: CGRect, landed: @escaping @MainActor (CGRect) -> Void = { _ in }) {
        let animated = SystemPrefs.shared.tilingAnimate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !Self.close(from, target)
        // Nothing gliding and nothing to animate: the frame is set here and now.
        if !animated, flight == nil {
            AXWindow.setFrame(window, target)
            landed(AXWindow.frame(window) ?? target)
            return
        }
        flight = (window, target)
        let fps = (screen(of: target) ?? NSScreen.main)?.maximumFramesPerSecond ?? 60
        WindowGlide.shared.run(window, from: from, to: target, animated: animated, fps: fps) { end in
            let tiler = WindowTiler.shared
            if let now = tiler.flight, CFEqual(now.window, window), now.target == target { tiler.flight = nil }
            landed(end ?? target)
        }
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }

    // MARK: Dragging to an edge

    private func pointer(_ type: NSEvent.EventType) {
        let mouse = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown:
            drag = Drag(start: mouse)
            showPreview(nil, on: nil)
        case .leftMouseDragged:
            guard var now = drag else { return }
            defer { if drag != nil { drag = now } }
            if !now.resolved {
                guard abs(mouse.x - now.start.x) > 6 || abs(mouse.y - now.start.y) > 6 else { return }
                now.resolved = true
                // The window under the place the drag began. Asked once per drag.
                let point = CGPoint(x: now.start.x, y: AXWindow.mainHeight - now.start.y)
                if let window = AXWindow.at(point), !AXWindow.isFullScreen(window), let frame = AXWindow.frame(window) {
                    now.window = window
                    now.origin = frame
                }
            }
            guard let window = now.window else { return }
            if !now.moving {
                // Only a window that moves without changing size is being dragged by its title bar.
                guard Date().timeIntervalSince(now.lastLook) > 0.08 else { return }
                now.lastLook = Date()
                guard let frame = AXWindow.frame(window) else { return }
                if abs(frame.width - now.origin.width) > 2 || abs(frame.height - now.origin.height) > 2 {
                    now.window = nil
                    return
                }
                guard abs(frame.minX - now.origin.minX) > 2 || abs(frame.minY - now.origin.minY) > 2 else { return }
                now.moving = true
            }
            let screen = NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(mouse) }
            let zone = screen.flatMap { here in Self.zone(mouse, in: here.frame, beside: NSScreen.screens.filter { $0 !== here }.map(\.frame)) }
            if zone != now.zone {
                now.zone = zone
                showPreview(zone, on: screen)
            }
        case .leftMouseUp:
            let ended = drag
            drag = nil
            showPreview(nil, on: nil)
            guard let ended, ended.moving, let zone = ended.zone, let window = ended.window else { return }
            // A moment for the app to finish its own drag before the window is moved again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                MainActor.assumeIsolated {
                    if let frame = AXWindow.frame(window), WindowTiler.shared.placed[window] == nil { WindowTiler.shared.before[window] = CGRect(origin: frame.origin, size: ended.origin.size) }
                    WindowTiler.shared.tile(window, zone)
                }
            }
        default:
            break
        }
    }

    /// What a pointer at the edge of a screen asks for. The bottom edge between its corners
    /// asks for nothing: the dock lives there.
    static func zone(_ mouse: CGPoint, in frame: CGRect, beside others: [CGRect] = []) -> TileAction? {
        let edge: CGFloat = 5
        let corner: CGFloat = 110
        // Where another display goes on past an edge, the edge is a way through and asks for nothing.
        func open(_ dx: CGFloat, _ dy: CGFloat) -> Bool {
            others.contains { $0.contains(CGPoint(x: mouse.x + dx, y: mouse.y + dy)) }
        }
        let left = mouse.x <= frame.minX + edge && !open(-14, 0)
        let right = mouse.x >= frame.maxX - edge - 1 && !open(14, 0)
        let top = mouse.y >= frame.maxY - edge - 1 && !open(0, 14)
        let bottom = mouse.y <= frame.minY + edge && !open(0, -14)
        let high = mouse.y >= frame.maxY - corner
        let low = mouse.y <= frame.minY + corner
        let west = mouse.x <= frame.minX + corner
        let east = mouse.x >= frame.maxX - corner
        if left { return high ? .topLeft : low ? .bottomLeft : .left }
        if right { return high ? .topRight : low ? .bottomRight : .right }
        if top { return west ? .topLeft : east ? .topRight : .maximize }
        if bottom { return west ? .bottomLeft : east ? .bottomRight : nil }
        return nil
    }

    // MARK: Preview

    private func showPreview(_ action: TileAction?, on screen: NSScreen?) {
        guard let action, let screen, let target = action.frame(in: area(of: screen), gap: CGFloat(SystemPrefs.shared.tilingGap)) else {
            if previewRect != nil { previewRect = nil }
            // The panel leaves once the pane has faded.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                MainActor.assumeIsolated {
                    if WindowTiler.shared.previewRect == nil { WindowTiler.shared.overlay?.orderOut(nil) }
                }
            }
            return
        }
        if overlay == nil {
            let made = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.level = .floating
            made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            made.backgroundColor = .clear
            made.isOpaque = false
            made.hasShadow = false
            made.ignoresMouseEvents = true
            made.hidesOnDeactivate = false
            let host = NSHostingView(rootView: TilePreview())
            host.sizingOptions = []
            made.contentView = host
            overlay = made
        }
        overlay?.setFrame(screen.frame, display: true)
        overlay?.orderFrontRegardless()
        // From Accessibility coordinates to the top-left coordinates of the panel on that screen.
        let screenTop = AXWindow.flip(screen.frame)
        previewRect = target.offsetBy(dx: -screenTop.minX, dy: -screenTop.minY)
    }

    /// A pane for the snapshot development aid.
    func showDemo(_ action: TileAction, in size: CGSize) {
        previewRect = action.frame(in: CGRect(origin: .zero, size: size), gap: 10)
    }
}

/// The pane that shows where a dragged window will land.
struct TilePreview: View {
    @ObservedObject private var tiler = WindowTiler.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last place, kept so the pane fades out where it was.
    @State private var last = CGRect.zero

    private var mark: Color {
        let accent = Prefs.shared.accent
        return accent.luminance < 0.3 ? .white : accent
    }

    var body: some View {
        let rect = tiler.previewRect ?? last
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color.clear
            shape
                .fill(Color.black.opacity(Glass.usable ? 0.28 : 0.2))
                .background {
                    if Glass.usable {
                        Glass(radius: 16)
                    } else {
                        VisualEffect(material: .hudWindow).clipShape(shape)
                    }
                }
                .overlay(shape.strokeBorder(mark.opacity(0.9), lineWidth: 2))
                .overlay(shape.inset(by: 2).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .frame(width: max(rect.width - 12, 0), height: max(rect.height - 12, 0))
                .offset(x: rect.minX + 6, y: rect.minY + 6)
                .opacity(tiler.previewRect == nil ? 0 : 1)
                .scaleEffect(tiler.previewRect == nil && !reduceMotion ? 0.97 : 1, anchor: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.8), value: tiler.previewRect)
        .onChange(of: tiler.previewRect) { _, new in
            if let new { last = new }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
