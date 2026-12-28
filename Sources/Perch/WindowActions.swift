import AppKit
import ApplicationServices
import SwiftUI

// What can be done to a window, and the one place that does it. The window ring and its keys,
// dragging to an edge, the launcher, the panel's Window Layout page and custom shortcuts all
// end here. Windows of other apps are moved through Accessibility.

enum WindowAction: String, CaseIterable, Identifiable, Codable {
    case maximize, almostMaximize, fullScreen, center
    case left, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case topThird, middleThird, bottomThird, topTwoThirds, bottomTwoThirds
    case larger, smaller
    case nextDisplay, previousDisplay
    case stashLeft, stashRight
    case minimize, hide
    case undo, restore

    var id: String { rawValue }

    enum Group: String, CaseIterable, Identifiable {
        case whole = "Whole Screen"
        case halves = "Halves"
        case quarters = "Quarters"
        case across = "Thirds Across"
        case down = "Thirds Down"
        case size = "Size"
        case displays = "Displays"
        case stash = "Stash"
        case more = "More"

        var id: String { rawValue }
    }

    var group: Group {
        switch self {
        case .maximize, .almostMaximize, .fullScreen, .center: return .whole
        case .left, .right, .top, .bottom: return .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .quarters
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds: return .across
        case .topThird, .middleThird, .bottomThird, .topTwoThirds, .bottomTwoThirds: return .down
        case .larger, .smaller: return .size
        case .nextDisplay, .previousDisplay: return .displays
        case .stashLeft, .stashRight: return .stash
        case .minimize, .hide, .undo, .restore: return .more
        }
    }

    var title: String {
        switch self {
        case .maximize: return "Maximize"
        case .almostMaximize: return "Almost Maximize"
        case .fullScreen: return "Full Screen"
        case .center: return "Center"
        case .left: return "Left Half"
        case .right: return "Right Half"
        case .top: return "Top Half"
        case .bottom: return "Bottom Half"
        case .topLeft: return "Top Left Quarter"
        case .topRight: return "Top Right Quarter"
        case .bottomLeft: return "Bottom Left Quarter"
        case .bottomRight: return "Bottom Right Quarter"
        case .firstThird: return "Left Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Right Third"
        case .firstTwoThirds: return "Left Two Thirds"
        case .lastTwoThirds: return "Right Two Thirds"
        case .topThird: return "Top Third"
        case .middleThird: return "Middle Third"
        case .bottomThird: return "Bottom Third"
        case .topTwoThirds: return "Top Two Thirds"
        case .bottomTwoThirds: return "Bottom Two Thirds"
        case .larger: return "Larger"
        case .smaller: return "Smaller"
        case .nextDisplay: return "Next Display"
        case .previousDisplay: return "Previous Display"
        case .stashLeft: return "Stash at the Left Edge"
        case .stashRight: return "Stash at the Right Edge"
        case .minimize: return "Minimize"
        case .hide: return "Hide the App"
        case .undo: return "Undo"
        case .restore: return "Size Before"
        }
    }

    var symbol: String {
        switch self {
        case .maximize: return "rectangle.inset.filled"
        case .almostMaximize: return "rectangle.center.inset.filled"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .center: return "square.dashed.inset.filled"
        case .left: return "rectangle.lefthalf.filled"
        case .right: return "rectangle.righthalf.filled"
        case .top: return "rectangle.tophalf.filled"
        case .bottom: return "rectangle.bottomhalf.filled"
        case .topLeft: return "rectangle.inset.topleft.filled"
        case .topRight: return "rectangle.inset.topright.filled"
        case .bottomLeft: return "rectangle.inset.bottomleft.filled"
        case .bottomRight: return "rectangle.inset.bottomright.filled"
        case .firstThird: return "rectangle.leadingthird.inset.filled"
        case .centerThird, .middleThird: return "rectangle.center.inset.filled"
        case .lastThird: return "rectangle.trailingthird.inset.filled"
        case .firstTwoThirds: return "rectangle.lefthalf.filled"
        case .lastTwoThirds: return "rectangle.righthalf.filled"
        case .topThird: return "rectangle.topthird.inset.filled"
        case .bottomThird: return "rectangle.bottomthird.inset.filled"
        case .topTwoThirds: return "rectangle.tophalf.filled"
        case .bottomTwoThirds: return "rectangle.bottomhalf.filled"
        case .larger: return "plus.square"
        case .smaller: return "minus.square"
        case .nextDisplay: return "rectangle.righthalf.inset.filled.arrow.right"
        case .previousDisplay: return "rectangle.lefthalf.inset.filled.arrow.left"
        case .stashLeft: return "arrow.left.to.line"
        case .stashRight: return "arrow.right.to.line"
        case .minimize: return "minus.rectangle"
        case .hide: return "eye.slash"
        case .undo: return "arrow.uturn.backward"
        case .restore: return "arrow.counterclockwise"
        }
    }

    /// The part of the screen the window takes, in fractions, measured from the top left.
    var unit: CGRect? {
        let third = 1.0 / 3
        switch self {
        case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
        case .almostMaximize: return CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
        case .left: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .right: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .top: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottom: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: return CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: return CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: return CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: return CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .firstThird: return CGRect(x: 0, y: 0, width: third, height: 1)
        case .centerThird: return CGRect(x: third, y: 0, width: third, height: 1)
        case .lastThird: return CGRect(x: 2 * third, y: 0, width: third, height: 1)
        case .firstTwoThirds: return CGRect(x: 0, y: 0, width: 2 * third, height: 1)
        case .lastTwoThirds: return CGRect(x: third, y: 0, width: 2 * third, height: 1)
        case .topThird: return CGRect(x: 0, y: 0, width: 1, height: third)
        case .middleThird: return CGRect(x: 0, y: third, width: 1, height: third)
        case .bottomThird: return CGRect(x: 0, y: 2 * third, width: 1, height: third)
        case .topTwoThirds: return CGRect(x: 0, y: 0, width: 1, height: 2 * third)
        case .bottomTwoThirds: return CGRect(x: 0, y: third, width: 1, height: 2 * third)
        default: return nil
        }
    }

    /// What the small picture of the action shows: its part of the screen, or a window in the
    /// middle for Center. Nil for an action that is not a place.
    var glyphUnit: CGRect? {
        if self == .center { return CGRect(x: 0.25, y: 0.22, width: 0.5, height: 0.56) }
        return unit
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
        // The edges are rounded, not the sizes: two parts that meet round the same edge and leave no line between them.
        return CGRect(x: x0.rounded(), y: y0.rounded(), width: x1.rounded() - x0.rounded(), height: y1.rounded() - y0.rounded())
    }

    /// The actions that a second press of the same key, or a click while the ring is open, goes round.
    var cycle: [WindowAction] {
        switch self {
        case .left, .firstTwoThirds, .firstThird: return [.left, .firstTwoThirds, .firstThird]
        case .right, .lastTwoThirds, .lastThird: return [.right, .lastTwoThirds, .lastThird]
        case .top, .topTwoThirds, .topThird: return [.top, .topTwoThirds, .topThird]
        case .bottom, .bottomTwoThirds, .bottomThird: return [.bottom, .bottomTwoThirds, .bottomThird]
        case .maximize, .almostMaximize: return [.maximize, .almostMaximize]
        case .centerThird, .middleThird: return [.centerThird, .middleThird]
        default: return [self]
        }
    }

    func cycled(backwards: Bool = false) -> WindowAction {
        let list = cycle
        guard list.count > 1, let index = list.firstIndex(of: self) else { return self }
        return list[(index + (backwards ? list.count - 1 : 1)) % list.count]
    }

    /// The part of the ring that points at this action, counted from the right against the
    /// clock, eight in all. Nil for the middle of the ring.
    var sector: Int? {
        switch self {
        case .right, .lastTwoThirds, .lastThird, .stashRight: return 0
        case .topRight: return 1
        case .top, .topTwoThirds, .topThird: return 2
        case .topLeft: return 3
        case .left, .firstTwoThirds, .firstThird, .stashLeft: return 4
        case .bottomLeft: return 5
        case .bottom, .bottomTwoThirds, .bottomThird: return 6
        case .bottomRight: return 7
        default: return nil
        }
    }

    /// The actions on the panel's Window Layout page, which has room for a few rows only.
    var inPanel: Bool {
        switch group {
        case .whole, .halves, .quarters, .displays: return true
        default: return self == .firstThird || self == .centerThird || self == .lastThird || self == .restore
        }
    }

    /// What each part of the ring does, in the order of sector.
    static let ring: [WindowAction] = [.right, .topRight, .top, .topLeft, .left, .bottomLeft, .bottom, .bottomRight]

    /// The actions the middle of the ring can have.
    static let middles: [WindowAction] = [.maximize, .almostMaximize, .center, .fullScreen]
}

/// Moves and sizes windows, and remembers enough to put them back.
@MainActor
final class WindowMover {
    static let shared = WindowMover()

    /// The frame each window had before Perch first gave it a place, for Size Before.
    private var initial: [AXUIElement: CGRect] = [:]
    /// The frames a window had before each move, newest last, for Undo.
    private var history: [AXUIElement: [Before]] = [:]
    /// The frame and the action each window was given last.
    private var placed: [AXUIElement: (frame: CGRect, action: WindowAction)] = [:]
    /// The window that is gliding now, and where to.
    private var flight: (window: AXUIElement, target: CGRect)?
    /// True while Perch is being opened, until its own window has been there for a moment.
    private var opening = false

    private init() {}

    private var gap: CGFloat { CGFloat(SystemPrefs.shared.tilingGap) }

    /// The part of a screen windows are placed in, in Accessibility coordinates.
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

    /// The screen that has the most of a frame given in Accessibility coordinates.
    func screen(of frame: CGRect) -> NSScreen? {
        let cocoa = AXWindow.flip(frame)
        func shared(_ screen: NSScreen) -> CGFloat {
            let common = screen.frame.intersection(cocoa)
            return common.isNull ? 0 : common.width * common.height
        }
        return NSScreen.screens.max { shared($0) < shared($1) } ?? NSScreen.main
    }

    /// The screen under a point in AppKit coordinates.
    static func screen(at point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(point) }
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }

    // MARK: What a window remembers

    /// Where a window was before a hand or an edge had it. One that is let go at the edge of the screen is
    /// half outside of it, and a stashed one shows a strip: neither is a place to go back to.
    struct Before {
        /// The frame it had then, for Undo.
        var frame: CGRect
        /// The frame before Perch first gave it a place, for Size Before. Nil when it had none.
        var first: CGRect?
    }

    /// A window still on its way counts as being where it is going. Any other is where it was seen.
    func goal(of window: AXUIElement, seen: CGRect) -> CGRect {
        flight.flatMap { CFEqual($0.window, window) ? $0.target : nil } ?? seen
    }

    /// What to note about a window at this frame, before it is dragged or stashed. `known` says that it is
    /// where Perch put it, also when its app tells that late.
    func before(_ window: AXUIElement, at seen: CGRect, placed known: Bool = false) -> Before {
        let frame = goal(of: window, seen: seen)
        guard let spot = placed[window]?.frame, known || Self.close(spot, frame) else { return Before(frame: frame) }
        return Before(frame: spot, first: initial[window])
    }

    /// A frame from earlier, made good for the screens there are now: a display may be gone, or smaller.
    /// Where enough of the title bar can be taken hold of, the window goes exactly there. If not, it comes
    /// wholly onto the screen that has the most of it, or onto `home` when none has any.
    func reachable(_ frame: CGRect, home: NSScreen? = nil) -> CGRect {
        let screens = NSScreen.screens
        if screens.contains(where: { Self.holds(area(of: $0), titleOf: frame) }) { return frame }
        let some = screens.contains { $0.frame.intersects(AXWindow.flip(frame)) }
        guard let screen = some ? screen(of: frame) : home ?? screens.first else { return frame }
        return Self.whole(frame, in: area(of: screen))
    }

    /// Whether an area shows enough of a window's title bar to drag it by.
    static func holds(_ area: CGRect, titleOf frame: CGRect) -> Bool {
        let seen = area.intersection(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: 28))
        return !seen.isNull && seen.height >= 20 && seen.width >= min(120, frame.width)
    }

    /// A frame moved just as far as it takes to be inside an area, and made smaller when it is larger.
    static func whole(_ frame: CGRect, in area: CGRect) -> CGRect {
        let width = min(frame.width, area.width)
        let height = min(frame.height, area.height)
        return CGRect(
            x: min(max(frame.minX, area.minX), area.maxX - width),
            y: min(max(frame.minY, area.minY), area.maxY - height),
            width: width, height: height
        )
    }

    /// True while a window is still where Perch put it.
    func isPlaced(_ window: AXUIElement, at frame: CGRect) -> Bool {
        placed[window].map { Self.close($0.frame, frame) } ?? false
    }

    /// True when a window that is `dragged` this far was where Perch had put it. The app may say where the
    /// window is now or where it still was. One that Perch is still looking after counts too: it can be
    /// larger than its place, or a little smaller. macOS holds a window back at the edge of the screen and
    /// then lets it jump, so it can also be a little ahead of the pointer.
    func wasPlaced(_ window: AXUIElement, at frame: CGRect, dragged: CGSize) -> Bool {
        guard let spot = placed[window]?.frame else { return false }
        let ahead: CGFloat = 40
        let dx = -abs(dragged.width) - ahead
        let dy = -abs(dragged.height) - ahead
        if let flight, CFEqual(flight.window, window) {
            // Edge by edge. With the pointer between two points, contains() can miss by a hair.
            func within(_ a: CGRect, _ b: CGRect) -> Bool {
                a.minX - b.minX > dx && a.minY - b.minY > dy && b.maxX - a.maxX > dx && b.maxY - a.maxY > dy
            }
            return within(spot, frame) || within(frame, spot)
        }
        return abs(spot.width - frame.width) < 3 && abs(spot.height - frame.height) < 3
            && abs(spot.minX - frame.minX) < -dx && abs(spot.minY - frame.minY) < -dy
    }

    /// True when a window has left the place Perch had put it at together with the pointer. A slow app starts a
    /// little late, so half the way will do. A window that was moved by other means before does not fit the way.
    func wentAlong(_ window: AXUIElement, at frame: CGRect, by way: CGSize) -> Bool {
        guard let spot = placed[window]?.frame else { return false }
        func fits(_ gone: CGFloat, _ way: CGFloat) -> Bool { abs(gone) > 6 && gone * way > 0 && abs(gone) > abs(way) / 2 }
        return fits(frame.minX - spot.minX, way.width) || fits(frame.minY - spot.minY, way.height)
    }

    func initialFrame(_ window: AXUIElement) -> CGRect? { initial[window] }

    /// The person took the window somewhere else: it has no place of Perch's any more.
    func forgetPlace(_ window: AXUIElement) {
        placed[window] = nil
        initial[window] = nil
    }

    private func trim() {
        if initial.count > 80 { initial.removeAll() }
        if history.count > 80 { history.removeAll() }
        if placed.count > 80 { placed.removeAll() }
    }

    // MARK: Doing it

    /// Does an action to the window in front.
    func perform(_ action: WindowAction) {
        guard AX.trusted else {
            NoticeCenter.shared.post(.info(symbol: "macwindow.on.rectangle", title: "Moving needs Accessibility", detail: "Allow Perch in Settings, Windows"), hold: 5)
            return
        }
        // Perch's own windows answer Accessibility on this thread, which would wait for itself.
        let mine = ProcessInfo.processInfo.processIdentifier
        let app = opening ? AXWindow.appOnTop() : NSWorkspace.shared.frontmostApplication
        guard let app, app.processIdentifier != mine, let window = AXWindow.focused(in: app) else {
            NSSound.beep()
            return
        }
        perform(action, on: window)
    }

    /// Perch has just been opened, and its own window comes to the front. That takes a second or more, and a
    /// shortcut pressed meanwhile is heard only after it. It is meant for the window that was in front then,
    /// which lies right under Perch's own.
    func noteOpening() {
        opening = true
        // The first wait ends when the window is there. The second one is for the keys that waited.
        after(0.05) { after(0.5) { self.opening = false } }
    }

    /// Where an action takes a window, in Accessibility coordinates. Nil for an action that is
    /// not a place, such as Minimize, or one that cannot be done now. `chosen` is the display to
    /// use; nil means the one the window is on.
    func target(_ action: WindowAction, for window: AXUIElement, from current: CGRect, on chosen: NSScreen? = nil) -> CGRect? {
        guard let home = screen(of: current) else { return nil }
        let place = chosen ?? home
        let area = area(of: place)
        switch action {
        case .fullScreen, .minimize, .hide:
            return nil
        case .undo:
            // One that is stashed was somewhere before that.
            return (WindowStash.shared.before(window) ?? history[window]?.last).map { reachable($0.frame, home: home) }
        case .restore:
            let stashed = WindowStash.shared.before(window)
            return (stashed.map { $0.first ?? $0.frame } ?? initial[window]).map { reachable($0, home: home) }
        case .stashLeft, .stashRight:
            return WindowStash.shared.hiddenFrame(for: current, side: action == .stashLeft ? .left : .right, on: home)
        case .center:
            let width = min(current.width, area.width)
            let height = min(current.height, area.height)
            return CGRect(x: (area.midX - width / 2).rounded(), y: (area.midY - height / 2).rounded(), width: width, height: height)
        case .larger, .smaller:
            let sign: CGFloat = action == .larger ? 1 : -1
            var next = current.insetBy(dx: -sign * (area.width * 0.04).rounded(), dy: -sign * (area.height * 0.04).rounded())
            next.size.width = min(max(next.width, 240), area.width)
            next.size.height = min(max(next.height, 160), area.height)
            // Grown from its middle, then kept inside the area.
            next.origin.x = min(max(current.midX - next.width / 2, area.minX), area.maxX - next.width)
            next.origin.y = min(max(current.midY - next.height / 2, area.minY), area.maxY - next.height)
            return next.integral
        case .nextDisplay, .previousDisplay:
            let screens = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
            guard screens.count > 1, let index = screens.firstIndex(of: home) else { return nil }
            let other = screens[(index + (action == .nextDisplay ? 1 : screens.count - 1)) % screens.count]
            let from = self.area(of: home)
            let to = self.area(of: other)
            if let last = placed[window], Self.close(last.frame, current), let same = last.action.frame(in: to, gap: gap) {
                // A window with a place keeps that place on the other display.
                return same
            }
            // A free window keeps its size where it fits, and its place in proportion.
            let width = min(current.width, to.width)
            let height = min(current.height, to.height)
            let fx = from.width > current.width ? (current.minX - from.minX) / (from.width - current.width) : 0
            let fy = from.height > current.height ? (current.minY - from.minY) / (from.height - current.height) : 0
            return CGRect(
                x: (to.minX + min(max(fx, 0), 1) * (to.width - width)).rounded(),
                y: (to.minY + min(max(fy, 0), 1) * (to.height - height)).rounded(),
                width: width, height: height
            )
        default:
            return action.frame(in: area, gap: gap)
        }
    }

    /// Does an action to a window. `chosen` is the display to place it on; nil keeps the one it is on.
    /// `before` is what was noted when a drag began that ends here.
    func perform(_ action: WindowAction, on window: AXUIElement, screen chosen: NSScreen? = nil, before given: Before? = nil) {
        switch action {
        case .fullScreen:
            let on = AXWindow.isFullScreen(window)
            AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, on ? kCFBooleanFalse : kCFBooleanTrue)
            return
        case .minimize:
            AppWindows.setMinimized(window, true)
            return
        case .hide:
            var pid: pid_t = 0
            AXUIElementGetPid(window, &pid)
            NSRunningApplication(processIdentifier: pid)?.hide()
            return
        case .stashLeft, .stashRight:
            WindowStash.shared.toggle(window, side: action == .stashLeft ? .left : .right)
            return
        default:
            break
        }
        guard !AXWindow.isFullScreen(window), let seen = AXWindow.frame(window) else {
            NSSound.beep()
            return
        }
        let current = goal(of: window, seen: seen)
        let stillPlaced = isPlaced(window, at: current)
        let last = placed[window]
        guard let target = target(action, for: window, from: current, on: chosen) else {
            NSSound.beep()
            return
        }
        // A stashed window that is given a place is stashed no longer.
        let stashed = WindowStash.shared.forget(window)
        switch action {
        case .undo:
            // Back in a place Perch gave it, it still knows the frame from before the first one.
            let first = (stashed ?? history[window]?.popLast())?.first
            if let first { initial[window] = first }
            placed[window] = first.map { _ in (target, .undo) }
        case .restore:
            initial[window] = nil
            history[window] = nil
            placed[window] = nil
        default:
            let left = given ?? stashed ?? WindowDragSnap.shared.before(window) ?? before(window, at: current)
            // Size Before goes back to the frame before the first move, not one in between.
            if !stillPlaced { initial[window] = left.first ?? left.frame }
            // A window that ends where it was took no step that Undo could take back.
            if !Self.close(left.frame, target) { history[window] = Array(((history[window] ?? []) + [left]).suffix(12)) }
            let moved = action == .nextDisplay || action == .previousDisplay
            placed[window] = (target, moved && stillPlaced ? (last?.action ?? action) : action)
            trim()
        }
        send(window, from: seen, to: target)
        if NativeDock.leaving { placeAgain(window) }
    }

    /// Moves a window to the place it was just given.
    private func send(_ window: AXUIElement, from seen: CGRect, to target: CGRect) {
        let place = screen(of: target).map { area(of: $0).insetBy(dx: gap, dy: gap) }
        move(window, from: seen, to: target, inside: place ?? target) { landed in
            // Some windows have a smallest size and end up larger than asked. What they took is kept.
            let mover = WindowMover.shared
            if let now = mover.placed[window], now.frame == target { mover.placed[window] = (landed, now.action) }
        }
    }

    /// While the system Dock goes, macOS still counts its room, and a window placed then comes out too
    /// small. So it is looked at for these seconds, and gets its place once more when the free room gives
    /// it another one. One that was moved since, or no longer has a place, is left alone.
    private func placeAgain(_ window: AXUIElement) {
        Task {
            var due: CGRect?
            var asked: CGRect?
            while NativeDock.leaving {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let spot = placed[window], let place = screen(of: spot.frame),
                      let target = spot.action.frame(in: area(of: place), gap: gap) else { return }
                // The app of the window hears of the new room a moment later than Perch.
                let new = target != due
                due = target
                // One with a smallest size, or sizes in steps, never gets quite there: once is enough.
                if new || target == asked || Self.close(spot.frame, target) { continue }
                // Off the main thread: a busy app takes its time.
                let seen = await Task.detached { AXWindow.frame(window) }.value
                guard let now = placed[window], now == spot else { continue }
                if let seen, isPlaced(window, at: seen) {
                    asked = target
                    placed[window] = (target, spot.action)
                    send(window, from: seen, to: target)
                } else if flight.map({ CFEqual($0.window, window) }) != true {
                    // It is not on its way there any more either, so somebody else has moved it.
                    return
                }
            }
        }
    }

    /// Takes a window to a frame: in a glide, or at once when the setting or Reduce Motion asks
    /// for that. `landed` gets the frame the window took. A window that does not get as small as the
    /// target stays inside the area, when one is given.
    func move(_ window: AXUIElement, from: CGRect, to target: CGRect, inside area: CGRect? = nil, landed: @escaping @MainActor (CGRect) -> Void = { _ in }) {
        let animated = SystemPrefs.shared.tilingAnimate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !Self.close(from, target)
        // Nothing gliding, nothing to animate and nothing to look after: the frame is set here and now.
        if !animated, flight == nil, area == nil {
            AXWindow.setFrame(window, target)
            landed(AXWindow.frame(window) ?? target)
            return
        }
        flight = (window, target)
        let fps = (screen(of: target) ?? NSScreen.main)?.maximumFramesPerSecond ?? 60
        WindowGlide.shared.run(window, from: from, to: target, inside: area, animated: animated, fps: fps) { end in
            let mover = WindowMover.shared
            if let now = mover.flight, CFEqual(now.window, window), now.target == target { mover.flight = nil }
            landed(end ?? target)
        }
    }
}
