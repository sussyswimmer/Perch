import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

// The window ring. Hold the trigger key and a ring opens at the pointer; move the pointer
// toward a side or a corner and the window in front takes that half or quarter when the key is
// let go. The middle of the ring maximizes. While the key is held, the arrow keys and the other
// keys below choose too, a second press of the same key goes on to the next size, and a click
// does the same for the part of the ring the pointer is on. A pane shows where the window will
// land before it moves.
//
// Right ⌥ is also a key people type with. A key that types something with it that the keyboard has
// nowhere else (@ on a Spanish one, } on a French one) closes the ring and goes to the app.
//
// Also here: windows dragged to an edge snap into place, a placed window dragged away takes its
// own size back, and windows can be stashed at the left or right edge of the screen, with a
// strip left showing that brings them out when the pointer touches it.

// MARK: Trigger

enum RingTrigger: String, CaseIterable, Identifiable {
    case rightOption, rightCommand, rightControl, function, controlOption, hyper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rightOption: return "Right Option ⌥"
        case .rightCommand: return "Right Command ⌘"
        case .rightControl: return "Right Control ⌃"
        case .function: return "Globe 🌐"
        case .controlOption: return "Control and Option ⌃⌥"
        case .hyper: return "Hyper ⌃⌥⇧⌘"
        }
    }

    /// The name of the key in a heading.
    var short: String {
        switch self {
        case .rightOption: return "Right ⌥"
        case .rightCommand: return "Right ⌘"
        case .rightControl: return "Right ⌃"
        case .function: return "🌐"
        case .controlOption: return "⌃⌥"
        case .hyper: return "Hyper"
        }
    }

    /// True while the keys of the trigger are down. The right-hand keys are told apart from
    /// the left by the device bits of the flags.
    func down(_ flags: CGEventFlags) -> Bool {
        let raw = flags.rawValue
        switch self {
        case .rightOption: return raw & 0x40 != 0
        case .rightCommand: return raw & 0x10 != 0
        case .rightControl: return raw & 0x2000 != 0
        case .function: return flags.contains(.maskSecondaryFn)
        case .controlOption: return flags.contains(.maskControl) && flags.contains(.maskAlternate)
        case .hyper: return flags.contains(.maskControl) && flags.contains(.maskAlternate) && flags.contains(.maskShift) && flags.contains(.maskCommand)
        }
    }

    /// True when no other modifier is down with the trigger. Shift may be.
    func clean(_ flags: CGEventFlags) -> Bool {
        let command = flags.contains(.maskCommand)
        let option = flags.contains(.maskAlternate)
        let control = flags.contains(.maskControl)
        switch self {
        case .rightOption: return !command && !control
        case .rightCommand: return !option && !control
        case .rightControl: return !command && !option
        case .function: return !command && !option && !control
        case .controlOption: return !command
        case .hyper: return true
        }
    }

    /// What macOS does when the 🌐 key is pressed alone: 0 nothing, 1 input source, 2 Emoji &
    /// Symbols, 3 Dictation. Not set means the system's choice, which is not nothing.
    static var globeUse: Int {
        CFPreferencesAppSynchronize("com.apple.HIToolbox" as CFString)
        return (CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int) ?? 1
    }

    static var globeWords: String {
        switch globeUse {
        case 1: return "changes the input source"
        case 2: return "opens Emoji & Symbols"
        case 3: return "starts Dictation"
        default: return "does something of its own"
        }
    }

    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}

// MARK: Keys

/// The keys pressed with the trigger for an action: one key, or two held together, with Shift or not.
struct RingKey: Codable, Hashable {
    var keys: [UInt16]
    var shift = false

    @MainActor
    var display: String {
        (shift ? "⇧" : "") + keys.map { KeyNames.name(UInt32($0)) }.joined(separator: "")
    }
}

@MainActor
final class RingKeys: ObservableObject {
    static let shared = RingKeys()

    private struct Saved: Codable {
        var keys: [String: RingKey] = [:]
        var cleared: [String] = []
    }

    @Published private var saved: Saved

    static let standard: [WindowAction: RingKey] = [
        .left: RingKey(keys: [UInt16(kVK_LeftArrow)]),
        .right: RingKey(keys: [UInt16(kVK_RightArrow)]),
        .top: RingKey(keys: [UInt16(kVK_UpArrow)]),
        .bottom: RingKey(keys: [UInt16(kVK_DownArrow)]),
        .topLeft: RingKey(keys: [UInt16(kVK_LeftArrow), UInt16(kVK_UpArrow)]),
        .topRight: RingKey(keys: [UInt16(kVK_RightArrow), UInt16(kVK_UpArrow)]),
        .bottomLeft: RingKey(keys: [UInt16(kVK_LeftArrow), UInt16(kVK_DownArrow)]),
        .bottomRight: RingKey(keys: [UInt16(kVK_RightArrow), UInt16(kVK_DownArrow)]),
        .maximize: RingKey(keys: [UInt16(kVK_Return)]),
        .fullScreen: RingKey(keys: [UInt16(kVK_ANSI_F)]),
        .center: RingKey(keys: [UInt16(kVK_ANSI_C)]),
        .firstThird: RingKey(keys: [UInt16(kVK_ANSI_1)]),
        .centerThird: RingKey(keys: [UInt16(kVK_ANSI_2)]),
        .lastThird: RingKey(keys: [UInt16(kVK_ANSI_3)]),
        .larger: RingKey(keys: [UInt16(kVK_ANSI_Equal)]),
        .smaller: RingKey(keys: [UInt16(kVK_ANSI_Minus)]),
        .nextDisplay: RingKey(keys: [UInt16(kVK_ANSI_RightBracket)]),
        .previousDisplay: RingKey(keys: [UInt16(kVK_ANSI_LeftBracket)]),
        .stashLeft: RingKey(keys: [UInt16(kVK_LeftArrow)], shift: true),
        .stashRight: RingKey(keys: [UInt16(kVK_RightArrow)], shift: true),
        .minimize: RingKey(keys: [UInt16(kVK_ANSI_M)]),
        .hide: RingKey(keys: [UInt16(kVK_ANSI_H)]),
        .undo: RingKey(keys: [UInt16(kVK_ANSI_Z)]),
        .restore: RingKey(keys: [UInt16(kVK_Delete)]),
    ]

    private init() {
        saved = UserDefaults.standard.data(forKey: "ring.keys").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    func key(_ action: WindowAction) -> RingKey? {
        if saved.cleared.contains(action.rawValue) { return nil }
        return saved.keys[action.rawValue] ?? Self.standard[action]
    }

    /// Gives keys to an action, or takes them away with nil. Keys another action had are
    /// taken from it, so one press never means two things.
    func set(_ key: RingKey?, for action: WindowAction) {
        if let key {
            for other in WindowAction.allCases where other != action {
                if let theirs = self.key(other), Set(theirs.keys) == Set(key.keys), theirs.shift == key.shift { clear(other) }
            }
            saved.cleared.removeAll { $0 == action.rawValue }
            saved.keys[action.rawValue] = key
        } else {
            clear(action)
        }
        persist()
    }

    private func clear(_ action: WindowAction) {
        saved.keys[action.rawValue] = nil
        if !saved.cleared.contains(action.rawValue) { saved.cleared.append(action.rawValue) }
    }

    func reset() {
        saved = Saved()
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "ring.keys") }
        WindowRing.shared.updateGate()
    }

    /// Every key some action uses. Only these are kept from the app in front while the trigger is held.
    var codes: Set<UInt16> {
        Set(WindowAction.allCases.compactMap { key($0) }.flatMap(\.keys))
    }

    /// The keys the app gets all the same: with right ⌥ they type something this keyboard has nowhere
    /// else. A key the person recorded for the ring is the ring's.
    func typing(_ trigger: RingTrigger) -> Set<TypedKey> {
        guard trigger == .rightOption else { return [] }
        let recorded = WindowAction.allCases.compactMap { saved.keys[$0.rawValue] }
        return KeyNames.onlyWithOption.subtracting(recorded.flatMap { key in key.keys.map { TypedKey(code: $0, shift: key.shift) } })
    }

    /// The names of the ring's keys that go to the app, for Settings.
    func typingNames(_ trigger: RingTrigger) -> [String] {
        let typing = typing(trigger)
        return codes.sorted().filter { typing.contains(TypedKey(code: $0, shift: false)) }.map { KeyNames.name(UInt32($0)) }
    }

    func action(for held: Set<UInt16>, shift: Bool) -> WindowAction? {
        WindowAction.allCases.first { action in
            guard let key = key(action) else { return false }
            return Set(key.keys) == held && key.shift == shift
        }
    }
}

// MARK: Event tap

/// What the tap's thread knows: whether the trigger is held, and which keys to keep. It answers
/// at once for every key press and click, so it holds no more than that, and hands the rest to
/// the ring on the main thread.
final class RingGate: @unchecked Sendable {
    private let lock = NSLock()
    private var trigger = RingTrigger.rightOption
    private var codes: Set<UInt16> = []
    /// Keys that type with the trigger on this keyboard. The app gets them although the ring has a use for them.
    private var typing: Set<TypedKey> = []
    private var holding = false
    /// The trigger was down at the last change of the modifiers. A hold starts only when the
    /// trigger itself goes down, not when another modifier held with it is let go.
    private var wasDown = false
    /// Another key, a click or a modifier came with the trigger: this hold is typing or a
    /// modified click, not the ring. It ends without doing anything.
    private var interrupted = false
    private var shown = false
    /// Counts holds, so word from the main thread about an old hold leaves a new one alone.
    private var hold = 0
    /// Keys whose press was kept from the app, so their repeats and release are kept too.
    private var kept: Set<UInt16> = []
    private var keptClick = false

    func configure(trigger: RingTrigger, codes: Set<UInt16>, typing: Set<TypedKey>) {
        lock.withLock {
            self.trigger = trigger
            self.codes = codes
            self.typing = typing
        }
    }

    func setShown(_ on: Bool) {
        lock.withLock { shown = on }
    }

    /// The ring has nothing to act on this hold: every key goes to the app until the trigger is let go.
    func abandon(_ id: Int) {
        lock.withLock { if hold == id, holding { interrupted = true } }
    }

    /// Another feature kept a key press, as Hold ⌘Q to quit does: this hold is a shortcut, not the ring. Once the
    /// ring is up its own keys do not count: a worn key can send one twice, and the second press is dropped.
    func keyKept(_ code: UInt16) {
        let joined: Bool = lock.withLock {
            guard holding, !interrupted, !shown || !codes.contains(code) else { return false }
            interrupted = true
            return true
        }
        if joined { send { $0.cancel() } }
    }

    func reset() {
        lock.withLock {
            holding = false
            interrupted = false
            shown = false
            kept = []
            keptClick = false
            // Keys went by unseen. Only a new press of the trigger starts a hold.
            wasDown = trigger.down(CGEventSource.flagsState(.combinedSessionState))
        }
        send { $0.cancel() }
    }

    /// On the tap's thread. True keeps the event from the app in front.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        lock.lock()
        defer { lock.unlock() }
        switch type {
        case .flagsChanged:
            let flags = event.flags
            let down = trigger.down(flags)
            defer { wasDown = down }
            if down, !wasDown, !holding {
                holding = true
                shown = false
                // Held with another modifier, or with a mouse button down (an Option-drag): not the ring.
                let button = CGEventSource.buttonState(.combinedSessionState, button: .left) || CGEventSource.buttonState(.combinedSessionState, button: .right)
                interrupted = !trigger.clean(flags) || button
                hold &+= 1
                let id = hold
                if !interrupted { send { $0.pressed(id) } }
            } else if down, holding, !interrupted, !trigger.clean(flags) {
                interrupted = true
                send { $0.cancel() }
            } else if !down, holding {
                holding = false
                let commit = !interrupted
                interrupted = false
                send { $0.released(commit: commit) }
            }
            return false
        case .keyDown:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            // A repeat belongs to whoever took the first press.
            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return kept.contains(code) }
            guard holding, !interrupted else { return false }
            // Before the ring shows, a key with the trigger is typing: Option and an arrow
            // jumps a word, Option and Delete deletes one. A key that types a sign is that at any time.
            let types = typing.contains(TypedKey(code: code, shift: event.flags.contains(.maskShift)))
            guard shown, code == UInt16(kVK_Escape) || codes.contains(code), !types else {
                interrupted = true
                send { $0.cancel() }
                return false
            }
            kept.insert(code)
            if code == UInt16(kVK_Escape) {
                interrupted = true
                send { $0.cancel() }
                return true
            }
            // Hyper holds Shift itself, so Shift says nothing there.
            let shift = trigger != .hyper && event.flags.contains(.maskShift)
            send { $0.key(code, shift: shift) }
            return true
        case .keyUp:
            let code = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            guard kept.remove(code) != nil else { return false }
            if holding, !interrupted { send { $0.keyUp(code) } }
            return true
        case .leftMouseDown:
            guard holding, !interrupted else { return false }
            guard shown else {
                // An Option-click or the start of an Option-drag.
                interrupted = true
                send { $0.cancel() }
                return false
            }
            keptClick = true
            let shift = trigger != .hyper && event.flags.contains(.maskShift)
            send { $0.click(backwards: shift) }
            return true
        case .leftMouseUp:
            guard keptClick else { return false }
            keptClick = false
            return true
        case .rightMouseDown:
            guard holding, !interrupted else { return false }
            interrupted = true
            send { $0.cancel() }
            return false
        default:
            return false
        }
    }

    private func send(_ work: @escaping @MainActor (WindowRing) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { work(WindowRing.shared) }
        }
    }
}

// MARK: Ring

@MainActor
final class WindowRing: ObservableObject {
    static let shared = WindowRing()

    /// What letting go of the trigger will do.
    @Published private(set) var selection: WindowAction?
    @Published private(set) var shown = false
    /// The pointer's direction from the middle of the ring, against the clock from the right.
    /// Nil while it is in the middle or while keys choose.
    @Published private(set) var pointerAngle: Double?

    /// The size of the ring's panel, and the reach of its middle.
    static let side: CGFloat = 260
    static let middle: CGFloat = 16

    private let gate = RingGate()
    private var tap: KeyTap?
    private var window: AXUIElement?
    private var windowFrame: CGRect?
    /// The pointer when the trigger went down, in AppKit coordinates.
    private var origin = CGPoint.zero
    private var showWork: DispatchWorkItem?
    private var timer: Timer?
    private var held: [UInt16] = []
    private var lastHeld: Set<UInt16>?
    private var keyDriven = false
    /// The part of the ring the pointer is on: -1 the middle, -2 not looked at yet.
    private var place = -2
    private var panel: NSPanel?

    private init() {}

    var trigger: RingTrigger { RingTrigger(rawValue: SystemPrefs.shared.ringTrigger) ?? .rightOption }
    var middleAction: WindowAction? { WindowAction(rawValue: SystemPrefs.shared.ringCenter) }

    // MARK: On and off

    /// Follows the settings and the permission: takes the trigger, or gives it back.
    func apply() {
        let prefs = SystemPrefs.shared
        let live = HotkeyCenter.shared.enabled
        updateGate()
        // Windows a Perch that ended suddenly left at an edge come back first.
        if live, AX.trusted { WindowStash.shared.recover() }
        if prefs.windowRing, live, AX.trusted {
            if tap == nil {
                let gate = self.gate
                let made = KeyTap(name: "dev.perch.window-ring", events: [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .leftMouseUp, .rightMouseDown]) { type, event in
                    gate.handle(type, event)
                }
                made.reset = { gate.reset() }
                made.unseen = { gate.keyKept($0) }
                if made.start() { tap = made }
                // Made ahead, so the ring springs open the first time too.
                makePanel()
            }
        } else if tap != nil {
            tap?.stop()
            tap = nil
            cancel()
        }
        if !(prefs.windowRing && live) { WindowStash.shared.releaseAll() }
        WindowDragSnap.shared.sync()
    }

    /// Gives everything back. Perch is quitting.
    func shutdown() {
        tap?.stop()
        tap = nil
        cancel()
        WindowStash.shared.releaseAll()
        WindowDragSnap.shared.stop()
    }

    func updateGate() {
        KeyNames.look()
        gate.configure(trigger: trigger, codes: RingKeys.shared.codes, typing: RingKeys.shared.typing(trigger))
    }

    // MARK: The hold

    fileprivate func pressed(_ hold: Int) {
        cancel()
        // While a password field has the keyboard, macOS shows Perch this key and hides the ones typed with
        // it. The hold is typing for all Perch can tell.
        guard !FocusCheck.secureInput else {
            gate.abandon(hold)
            return
        }
        // Another keyboard may have been used since the last hold. Read before the ring can show.
        updateGate()
        let prefs = SystemPrefs.shared
        origin = NSEvent.mouseLocation
        let point = CGPoint(x: origin.x, y: AXWindow.mainHeight - origin.y)
        // Perch's own windows answer Accessibility on this thread, which would wait for itself.
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let mine = ProcessInfo.processInfo.processIdentifier
        let found = prefs.ringUnderPointer ? AXWindow.at(point) : (front == mine ? nil : AXWindow.focused())
        guard let found, !AXWindow.isFullScreen(found), let frame = AXWindow.frame(found) else {
            // Nothing to move: the keys held with the trigger are the app's.
            gate.abandon(hold)
            return
        }
        window = found
        windowFrame = frame
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { WindowRing.shared.show() }
        }
        showWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + min(max(prefs.ringDelay, 0), 1), execute: work)
    }

    private func show() {
        guard window != nil, !shown else { return }
        // The panel is on screen before the ring turns visible, so it springs open.
        if SystemPrefs.shared.ringShow { showPanel() }
        shown = true
        gate.setShown(true)
        if !keyDriven { pointerMoved(first: true) }
        let made = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
            MainActor.assumeIsolated { WindowRing.shared.pointerMoved(first: false) }
        }
        RunLoop.main.add(made, forMode: .common)
        timer = made
        updatePreview()
    }

    private func pointerMoved(first: Bool) {
        guard shown, !keyDriven else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - origin.x
        let dy = mouse.y - origin.y
        let next: Int
        if hypot(dx, dy) < Self.middle {
            next = -1
            if pointerAngle != nil { pointerAngle = nil }
        } else {
            let angle = atan2(Double(dy), Double(dx))
            if abs((pointerAngle ?? 99) - angle) > 0.02 { pointerAngle = angle }
            next = ((Int((angle / (Double.pi / 4)).rounded()) % 8) + 8) % 8
        }
        guard next != place else { return }
        place = next
        selection = next == -1 ? middleAction : WindowAction.ring[next]
        if !first { tick() }
        updatePreview()
    }

    fileprivate func key(_ code: UInt16, shift: Bool) {
        guard window != nil else { return }
        if !held.contains(code) { held.append(code) }
        let set = Set(held)
        let keys = RingKeys.shared
        var found = keys.action(for: set, shift: shift) ?? keys.action(for: [code], shift: shift)
        if found == nil, shift { found = keys.action(for: set, shift: false) ?? keys.action(for: [code], shift: false) }
        guard let found else { return }
        if keyDriven, lastHeld == set, let now = selection, now.cycle.contains(found) {
            selection = now.cycled()
        } else {
            selection = found
        }
        lastHeld = set
        keyDriven = true
        pointerAngle = nil
        showWork?.cancel()
        showWork = nil
        if !shown { show() }
        updatePreview()
    }

    fileprivate func keyUp(_ code: UInt16) {
        held.removeAll { $0 == code }
    }

    fileprivate func click(backwards: Bool) {
        guard let now = selection else { return }
        selection = now.cycled(backwards: backwards)
        tick()
        updatePreview()
    }

    fileprivate func released(commit: Bool) {
        let action = selection
        let acted = shown
        let target = window
        let display = SystemPrefs.shared.ringPointerDisplay ? WindowMover.screen(at: NSEvent.mouseLocation) : nil
        cancel()
        // The keyboard went to a password field in the meantime: keys may have been typed unseen.
        guard commit, acted, !FocusCheck.secureInput, let action, let target else { return }
        WindowMover.shared.perform(action, on: target, screen: display)
        if SystemPrefs.shared.ringUnderPointer, action != .minimize, action != .hide {
            AX.raise(target)
            var pid: pid_t = 0
            AXUIElementGetPid(target, &pid)
            AX.bringToFront(pid: pid)
        }
    }

    /// Closes the ring without doing anything.
    fileprivate func cancel() {
        showWork?.cancel()
        showWork = nil
        timer?.invalidate()
        timer = nil
        gate.setShown(false)
        if shown { shown = false }
        selection = nil
        pointerAngle = nil
        window = nil
        windowFrame = nil
        held = []
        lastHeld = nil
        keyDriven = false
        place = -2
        WindowPreview.shared.hide()
        // The panel leaves once the ring has faded.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            MainActor.assumeIsolated {
                if !WindowRing.shared.shown { WindowRing.shared.panel?.orderOut(nil) }
            }
        }
    }

    private func tick() {
        guard SystemPrefs.shared.ringHaptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func updatePreview() {
        let prefs = SystemPrefs.shared
        guard prefs.ringPreview, shown, let window, let frame = windowFrame, let action = selection else {
            WindowPreview.shared.hide()
            return
        }
        let display = prefs.ringPointerDisplay ? WindowMover.screen(at: NSEvent.mouseLocation) : nil
        guard let target = WindowMover.shared.target(action, for: window, from: frame, on: display),
              let screen = WindowMover.shared.screen(of: target)
        else {
            WindowPreview.shared.hide()
            return
        }
        WindowPreview.shared.show(target, on: screen)
    }

    private func showPanel() {
        makePanel()
        let side = Self.side
        panel?.setFrame(NSRect(x: origin.x - side / 2, y: origin.y - side / 2, width: side, height: side), display: false)
        panel?.orderFrontRegardless()
    }

    private func makePanel() {
        let side = Self.side
        if panel == nil {
            let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: side, height: side), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.level = .popUpMenu
            made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            made.backgroundColor = .clear
            made.isOpaque = false
            made.hasShadow = false
            made.ignoresMouseEvents = true
            made.hidesOnDeactivate = false
            let host = NSHostingView(rootView: RingView())
            host.sizingOptions = []
            made.contentView = host
            panel = made
        }
    }

    /// The ring as the snapshot development aid draws it.
    func showDemo(_ action: WindowAction?, angle: Double?) {
        shown = true
        selection = action
        pointerAngle = angle
    }
}

// MARK: Preview

/// The pane that shows where a window will land: for the ring, its keys and a drag to an edge.
@MainActor
final class WindowPreview: ObservableObject {
    static let shared = WindowPreview()
    /// Where the window will land, in the top-left coordinates of the panel.
    @Published private(set) var rect: CGRect?
    private var panel: NSPanel?

    private init() {}

    /// Shows a frame given in Accessibility coordinates, on one screen.
    func show(_ frame: CGRect, on screen: NSScreen) {
        if panel == nil {
            let made = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.level = .floating
            made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            made.backgroundColor = .clear
            made.isOpaque = false
            made.hasShadow = false
            made.ignoresMouseEvents = true
            made.hidesOnDeactivate = false
            let host = NSHostingView(rootView: WindowPreviewView())
            host.sizingOptions = []
            made.contentView = host
            panel = made
        }
        if panel?.frame != screen.frame { panel?.setFrame(screen.frame, display: true) }
        panel?.orderFrontRegardless()
        // From Accessibility coordinates to the top-left coordinates of the panel on that screen.
        let top = AXWindow.flip(screen.frame)
        let next = frame.offsetBy(dx: -top.minX, dy: -top.minY)
        if rect != next { rect = next }
    }

    func hide() {
        guard rect != nil else { return }
        rect = nil
        // The panel leaves once the pane has faded.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            MainActor.assumeIsolated {
                if WindowPreview.shared.rect == nil { WindowPreview.shared.panel?.orderOut(nil) }
            }
        }
    }

    func showDemo(_ rect: CGRect) {
        self.rect = rect
    }
}

// MARK: Dragging

/// The size a window gets back while it is dragged out of a half, until it has it. Two things can lose
/// it. macOS lets a window grow only as far as the screen goes, and at the start of the drag there is
/// less room than a moment later. And an app that is late can take the size and then put back the one
/// from before, when it hears where the drag has taken its window. Once the button is up, a size that is
/// none of these came from the person or from another app, and stays.
struct SizeBack {
    enum Step { case ask, wait, leave }

    let size: CGSize
    /// The sizes the window had on the way: the one at the edge, and what it made of the one asked for.
    private var own: [CGSize]
    /// How often it may still be asked for while the drag goes on, when each time costs the window its
    /// place under the pointer, and after it.
    private var dragging = 2
    private var dropped = 3

    init(size: CGSize, from: CGSize) {
        self.size = size
        own = [from]
    }

    private static func same(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1 }

    /// What to do about the size the window has now.
    mutating func look(_ got: CGSize, room: Bool, held: Bool) -> Step {
        if Self.same(got, size) { return .wait }
        if held {
            if !own.contains(where: { Self.same($0, got) }) { own.append(got) }
            guard room, dragging > 0 else { return .wait }
            dragging -= 1
            return .ask
        }
        guard own.contains(where: { Self.same($0, got) }) else { return .leave }
        guard room, dropped > 0 else { return .wait }
        dropped -= 1
        return .ask
    }
}

/// A window dragged to an edge or a corner snaps to a half or a quarter; a window Perch placed
/// takes its own size back when it is dragged away. macOS has edge tiling of its own from
/// version 15; while that is on, snapping is left to it so the two never pull at one window.
@MainActor
final class WindowDragSnap {
    static let shared = WindowDragSnap()

    private struct Drag {
        var start: CGPoint
        var resolved = false
        var window: AXUIElement?
        var origin = CGRect.zero
        var moving = false
        var lastLook = Date.distantPast
        var zone: WindowAction?
        /// Whether Perch snaps this drag, asked once when the drag begins.
        var snaps = false
        /// Whether the window was where Perch had put it when the drag began.
        var placed = false
        /// The window under the pointer when the button went down, and the frame it had then.
        var under: (number: CGWindowID, frame: CGRect)?
        /// What the window goes back to when the drag gives it a place.
        var before: WindowMover.Before?
        /// The app is busy: it has not said yet which window this is, or where it is now.
        var late = false
    }

    private var monitors: [Any] = []
    private var drag: Drag?
    /// Counts the drags, and one more when a window lands at an edge. Whoever still looks after an
    /// earlier drag stops.
    private var turn = 0
    /// The turn whose late app is being asked again.
    private var asking = 0
    /// Where the button was let go.
    private var dropped = CGPoint.zero

    private init() {}

    private var snapping: Bool {
        let prefs = SystemPrefs.shared
        return prefs.windowRing && prefs.tilingDrag && !SystemTiling.edgeDragOn
    }

    func sync() {
        let prefs = SystemPrefs.shared
        let live = HotkeyCenter.shared.enabled
        // Switched on again in System Settings: that is the user's word, and Perch no longer
        // counts the edge tiling of macOS as something it turned off. One of the two that is still as
        // Perch left it goes back to how it was. Unless it was another copy of Perch, which gave it back
        // when it quit: then this one takes it again.
        if live, prefs.tilingTurnedOffSystem, SystemTiling.edgeDragOn {
            let again = prefs.windowRing && !SystemTiling.noted
            SystemTiling.setEdgeDrag(!again)
            prefs.tilingTurnedOffSystem = again && SystemTiling.noted
        }
        let wanted = live && AX.trusted && prefs.windowRing && (snapping || prefs.ringRestoreOnDrag)
        if wanted, monitors.isEmpty {
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp], handler: { event in
                let type = event.type
                // On the screen: the event is not one of a window of Perch.
                let place = event.locationInWindow
                MainActor.assumeIsolated { WindowDragSnap.shared.pointer(type, at: place) }
            }) { monitors.append(monitor) }
        } else if !wanted, !monitors.isEmpty {
            stop()
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        drag = nil
        WindowPreview.shared.hide()
    }

    /// What a window goes back to that is in the hand now, for keys pressed during the drag.
    func before(_ window: AXUIElement) -> WindowMover.Before? {
        guard let drag, drag.moving, let held = drag.window, CFEqual(held, window) else { return nil }
        return drag.before
    }

    /// `place` is where the pointer was at that event. It can be further on by the time this runs.
    private func pointer(_ type: NSEvent.EventType, at place: CGPoint) {
        let mouse = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown:
            // The Mac went to sleep in the middle of a drag, say, and nobody heard the end of it.
            if drag?.zone != nil { WindowPreview.shared.hide() }
            // On a busy Mac the press comes late, and the window has already gone along with the pointer.
            // It stands on whole points, rounded down.
            let gone = Self.way(from: place, to: mouse)
            let under = AXWindow.under(mouse).map {
                (number: $0.number, frame: $0.frame.offsetBy(dx: -gone.width.rounded(.down), dy: -gone.height.rounded(.down)))
            }
            drag = Drag(start: place, under: under)
            turn += 1
        case .leftMouseDragged:
            guard var now = drag else { return }
            defer { if drag != nil { drag = now } }
            if !now.resolved {
                guard abs(mouse.x - now.start.x) > 6 || abs(mouse.y - now.start.y) > 6 else { return }
                now.resolved = true
                now.snaps = snapping
                // The window under the pointer, which has come along if this is its drag. Asked once per drag,
                // unless its app is late.
                let point = CGPoint(x: mouse.x, y: AXWindow.mainHeight - mouse.y)
                var window = AXWindow.at(point, silent: &now.late)
                if !now.late, let under = now.under?.number, window.flatMap(AX.number) != under {
                    // The pointer has left it: a window stops below the menu bar, and the pointer goes on.
                    let pressed = AXWindow.numbered(under, patience: 0.25, silent: &now.late)
                    if pressed != nil || now.late { window = pressed?.window }
                }
                if let window {
                    if AXWindow.isFullScreen(window) { return }
                    // A busy app takes a moment to answer, and the window has gone on with the pointer.
                    if let frame = AXWindow.frame(window) { hold(window, at: frame, mouse: NSEvent.mouseLocation, in: &now) } else { now.late = true }
                }
                if now.window == nil, now.late { askAgain(now) }
            }
            guard let window = now.window else { return }
            if !now.moving {
                // Only a window that moves without changing size is being dragged by its title bar.
                guard Date().timeIntervalSince(now.lastLook) > 0.08 else { return }
                now.lastLook = Date()
                let seen = AXWindow.frame(window)
                now.late = seen == nil
                guard let frame = seen else { return }
                if abs(frame.width - now.origin.width) > 2 || abs(frame.height - now.origin.height) > 2 {
                    now.window = nil
                    return
                }
                // Or it had left its place before its app answered.
                let pointer = NSEvent.mouseLocation
                guard abs(frame.minX - now.origin.minX) > 2 || abs(frame.minY - now.origin.minY) > 2
                    || Self.left(window, at: frame, mouse: pointer, now)
                else { return }
                now.moving = true
                if now.placed { restoreSize(window, frame: frame, mouse: pointer) }
            }
            guard now.snaps else { return }
            let screen = WindowMover.screen(at: mouse)
            let zone = screen.flatMap { here in Self.zone(mouse, in: here.frame, beside: NSScreen.screens.filter { $0 !== here }.map(\.frame)) }
            if zone != now.zone {
                now.zone = zone
                if let zone, let screen, let target = zone.frame(in: WindowMover.shared.area(of: screen), gap: CGFloat(SystemPrefs.shared.tilingGap)) {
                    WindowPreview.shared.show(target, on: screen)
                } else {
                    WindowPreview.shared.hide()
                }
            }
        case .leftMouseUp:
            let ended = drag
            drag = nil
            // Where it lands the window gets the size that belongs there: from Perch when it showed the place,
            // from macOS at an edge and, with ⌥ held, further in as well.
            let lands = ended?.snaps == true ? ended?.zone != nil : SystemTiling.edgeDragOn
                && (NSEvent.modifierFlags.contains(.option) || WindowMover.screen(at: mouse).flatMap { Self.zone(mouse, in: $0.frame) } != nil)
            dropped = mouse
            if lands {
                turn += 1
            } else if let ended, !ended.moving, ended.late || ended.placed {
                // A drag can also be over before the window was seen to move.
                askAgain(ended, after: ended.late ? 12 : 2)
            }
            guard let ended, ended.moving, let zone = ended.zone, let window = ended.window else {
                if ended?.zone != nil { WindowPreview.shared.hide() }
                return
            }
            WindowPreview.shared.hide()
            let screen = WindowMover.screen(at: mouse)
            let before = ended.before
            // A moment for the app to finish its own drag before the window is moved again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                MainActor.assumeIsolated { WindowMover.shared.perform(zone, on: window, screen: screen, before: before) }
            }
        default:
            break
        }
    }

    /// Notes the window this drag moves, and whether it comes from where Perch had put it.
    private func hold(_ window: AXUIElement, at frame: CGRect, mouse: CGPoint, in now: inout Drag) {
        now.window = window
        now.origin = frame
        now.placed = WindowMover.shared.wasPlaced(window, at: frame, dragged: Self.way(from: now.start, to: mouse))
        // By now the window has moved a little. Where it was is what the press found.
        var first = frame
        if let under = now.under, under.number == AX.number(of: window), under.frame.size == frame.size { first = under.frame }
        // A stashed one that is out at its edge was somewhere before that.
        now.before = WindowStash.shared.before(window) ?? WindowMover.shared.before(window, at: first, placed: now.placed)
    }

    /// Whether this drag has taken the window out of the place Perch had put it at. One that is still where it
    /// was when the button went down has not been taken anywhere, whatever moved it before: text is chosen in
    /// it, or something in it is dragged.
    private static func left(_ window: AXUIElement, at frame: CGRect, mouse: CGPoint, _ drag: Drag) -> Bool {
        if let under = drag.under, WindowMover.close(under.frame, frame) { return false }
        return drag.placed && WindowMover.shared.wentAlong(window, at: frame, by: way(from: drag.start, to: mouse))
    }

    /// How far the pointer went, the way Accessibility counts: down is more.
    private static func way(from start: CGPoint, to mouse: CGPoint) -> CGSize {
        CGSize(width: mouse.x - start.x, height: start.y - mouse.y)
    }

    /// The app of the window under the button is busy and did not answer in time. It is asked again off the
    /// main thread until a moment after the drag. A window that has left its place by then gets its size
    /// back; with any other the drag goes on as usual.
    private func askAgain(_ begun: Drag, after looks: Int = 12) {
        guard asking != turn, let number = begun.under?.number else { return }
        asking = turn
        let mine = turn
        Task {
            // Looks after the drag: those that found the window in its place, and those with no answer.
            var calm = 0
            var missed = 0
            while calm < looks, missed < 4 {
                let seen = await Task.detached { () -> (window: AXUIElement, frame: CGRect)? in
                    var silent = false
                    return AXWindow.numbered(number, patience: 1.5, silent: &silent)
                }.value
                guard mine == turn else { return }
                if let seen {
                    // The answer can be late too, and the window has gone on with the pointer.
                    let mouse = drag == nil ? dropped : NSEvent.mouseLocation
                    var now = drag ?? begun
                    hold(seen.window, at: seen.frame, mouse: mouse, in: &now)
                    let left = Self.left(seen.window, at: seen.frame, mouse: mouse, now)
                    if drag != nil {
                        now.moving = left
                        now.late = !left
                        drag = now
                        asking = 0
                    }
                    if left { restoreSize(seen.window, frame: seen.frame, mouse: mouse) }
                    if left || !now.placed || drag != nil { return }
                }
                if drag == nil {
                    if seen == nil { missed += 1 } else { calm += 1 }
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    /// A window Perch placed goes back to the size it had before, under the pointer at the same
    /// point of its title bar.
    private func restoreSize(_ window: AXUIElement, frame: CGRect, mouse: CGPoint) {
        let mover = WindowMover.shared
        guard SystemPrefs.shared.ringRestoreOnDrag else { return }
        defer { mover.forgetPlace(window) }
        guard let before = mover.initialFrame(window), abs(before.width - frame.width) > 4 || abs(before.height - frame.height) > 4 else { return }
        let pointer = mouse.x
        let along = frame.width > 0 ? (pointer - frame.minX) / frame.width : 0.5
        let next = CGRect(x: (pointer - along * before.width).rounded(), y: frame.minY, width: before.width, height: before.height)
        lookAfter(window, giving: next, SizeBack(size: next.size, from: frame.size))
    }

    /// Gives the window its frame and looks at it until a moment after the drag. When the size was lost it
    /// is asked for again. All of it off the main thread: a busy app takes its time.
    private func lookAfter(_ window: AXUIElement, giving frame: CGRect, _ back: SizeBack) {
        let mine = turn
        Task {
            await Task.detached { AXWindow.setFrame(window, frame) }.value
            var back = back
            var first = true
            // Looks after the drag: those in a row that left the window as it was, and those with no answer.
            var calm = 0
            var missed = 0
            var pause = 0.1
            while calm < 3, missed < 4 {
                try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
                pause = 0.12
                let seen = await Task.detached { AXWindow.patientFrame(window) }.value
                // The button went down again, or the window has a new place: it is in other hands.
                guard mine == turn, WindowMover.shared.initialFrame(window) == nil else { return }
                let held = drag != nil
                guard let seen else {
                    if !held { missed += 1 }
                    continue
                }
                let whole = AXWindow.flip(CGRect(origin: seen.origin, size: back.size))
                let room = NSScreen.screens.contains { $0.frame.contains(whole) }
                // The first look shows what the window made of the size, also when the drag is over by then.
                switch back.look(seen.size, room: room, held: held || first) {
                case .ask:
                    let size = back.size
                    await Task.detached { _ = AXWindow.setSize(window, size) }.value
                    calm = 0
                    pause = 0.25
                case .wait:
                    calm = held ? 0 : calm + 1
                case .leave:
                    return
                }
                first = false
            }
        }
    }

    /// What a pointer at the edge of a screen asks for. The bottom edge between its corners
    /// asks for nothing: the dock lives there.
    static func zone(_ mouse: CGPoint, in frame: CGRect, beside others: [CGRect] = []) -> WindowAction? {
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
}

// MARK: Stash

/// Windows parked at the left or right edge of a screen with a strip showing. Touching the strip
/// with the pointer brings the window out; leaving it sends the window back. Every stashed window
/// comes back when Perch quits or the ring is switched off, and after a Perch that ended
/// suddenly starts again.
@MainActor
final class WindowStash {
    static let shared = WindowStash()

    enum Side { case left, right }

    private struct Entry {
        let window: AXUIElement
        let pid: pid_t
        let side: Side
        /// What Size Before and Undo go back to.
        let origin: WindowMover.Before
        /// Where the window sits while it is out, whole on the screen.
        var shown: CGRect
        /// Where it waits, with a strip at the edge of the screen.
        var hidden: CGRect
        var out = false
        /// When it last came out. A window still gliding out is not one the person moved.
        var outAt = Date.distantPast
        /// The app that was in front before the window came out. It is in front again when the window goes back.
        var before: pid_t?
    }

    /// What is kept on disk, so windows are not lost at an edge if Perch ends without quitting.
    private struct Kept: Codable {
        var pid: Int32
        var shown: [Double]
        var hidden: [Double]
    }

    private static let keptKey = "ring.stashed"
    private var entries: [Entry] = [] {
        didSet { keep() }
    }
    private var monitors: [Any] = []
    private var screens: NSObjectProtocol?
    /// The look at the edges that comes a moment after the displays changed.
    private var look: DispatchWorkItem?
    private var recovered = false

    private init() {}

    /// The frame a window waits at, at the edge of its screen. Nil where another display goes
    /// on past that edge: the window would only move across to it.
    func hiddenFrame(for frame: CGRect, side: Side, on screen: NSScreen) -> CGRect? {
        let blocked = NSScreen.screens.contains { other in
            guard other != screen, other.frame.maxY > screen.frame.minY, other.frame.minY < screen.frame.maxY else { return false }
            return side == .left ? abs(other.frame.maxX - screen.frame.minX) < 2 : abs(other.frame.minX - screen.frame.maxX) < 2
        }
        guard !blocked else { return nil }
        let edge = AXWindow.flip(screen.frame)
        let area = WindowMover.shared.area(of: screen)
        let peek = CGFloat(SystemPrefs.shared.stashPeek)
        let height = min(frame.height, area.height)
        let y = min(max(frame.minY, area.minY), area.maxY - height)
        let x = side == .left ? edge.minX - frame.width + peek : edge.maxX - peek
        return CGRect(x: x.rounded(), y: y.rounded(), width: frame.width, height: height)
    }

    /// Where a window that waits here is while it is out: whole, at the same side of the screen.
    private func shownFrame(for hidden: CGRect, side: Side, on screen: NSScreen) -> CGRect {
        let area = WindowMover.shared.area(of: screen)
        let gap = CGFloat(SystemPrefs.shared.tilingGap)
        let width = min(hidden.width, area.width)
        return CGRect(x: side == .left ? area.minX + gap : area.maxX - width - gap, y: hidden.minY, width: width, height: hidden.height)
    }

    /// What a window that is stashed goes back to with Size Before and Undo. Nil for any other.
    func before(_ window: AXUIElement) -> WindowMover.Before? {
        entries.first { CFEqual($0.window, window) }?.origin
    }

    /// Stashes a window, or brings back one that is stashed.
    func toggle(_ window: AXUIElement, side: Side) {
        if let index = entries.firstIndex(where: { CFEqual($0.window, window) }) {
            let entry = entries.remove(at: index)
            if let now = AXWindow.frame(window) { WindowMover.shared.move(window, from: now, to: WindowMover.shared.reachable(entry.shown)) }
            watch()
            return
        }
        guard !AXWindow.isFullScreen(window), let seen = AXWindow.frame(window) else {
            NSSound.beep()
            return
        }
        let frame = WindowMover.shared.goal(of: window, seen: seen)
        guard let screen = WindowMover.shared.screen(of: frame) else { return }
        guard let hidden = hiddenFrame(for: frame, side: side, on: screen) else {
            NoticeCenter.shared.post(.info(symbol: side == .left ? "arrow.left.to.line" : "arrow.right.to.line", title: "No edge to stash at", detail: "Another display is past that side"), hold: 3)
            return
        }
        let shown = shownFrame(for: hidden, side: side, on: screen)
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        entries.append(Entry(window: window, pid: pid, side: side, origin: WindowMover.shared.before(window, at: frame), shown: shown, hidden: hidden))
        wait(window, from: seen, at: hidden)
        focusAnother(than: window)
        watch()
    }

    /// The window has another place now. Returns what it goes back to, when it was stashed.
    @discardableResult
    func forget(_ window: AXUIElement) -> WindowMover.Before? {
        guard let origin = before(window) else { return nil }
        entries.removeAll { CFEqual($0.window, window) }
        watch()
        return origin
    }

    /// The displays changed. A window waits at the same side of a screen that is there now. One that has no
    /// edge to wait at any more comes back whole, and one that was out stays where it is.
    private func settle() {
        let mover = WindowMover.shared
        for entry in entries {
            guard let screen = mover.screen(of: entry.shown), let now = AXWindow.frame(entry.window) else { continue }
            let hidden = entry.out ? nil : hiddenFrame(for: entry.shown, side: entry.side, on: screen)
            guard let hidden else {
                forget(entry.window)
                mover.move(entry.window, from: now, to: mover.reachable(entry.out ? now : entry.shown))
                continue
            }
            let shown = shownFrame(for: hidden, side: entry.side, on: screen)
            // The same edge as before: what the app made of the two frames stands.
            let edge = entry.side == .left ? shown.minX - entry.shown.minX : shown.maxX - entry.shown.maxX
            if abs(edge) < 3, abs(shown.minY - entry.shown.minY) < 3, WindowMover.close(now, entry.hidden) { continue }
            update(entry.window) { $0.shown = shown }
            wait(entry.window, from: now, at: hidden)
        }
    }

    /// Takes a window to the edge. An app may keep it from going all the way: where it stopped is where it waits.
    private func wait(_ window: AXUIElement, from now: CGRect, at hidden: CGRect) {
        update(window) { $0.hidden = hidden }
        WindowMover.shared.move(window, from: now, to: hidden) { landed in
            WindowStash.shared.update(window) { $0.hidden = landed }
        }
    }

    /// Brings every stashed window back, at once.
    func releaseAll() {
        guard !entries.isEmpty else { return }
        for entry in entries {
            let shown = WindowMover.shared.reachable(entry.shown)
            AXWindow.setFrame(entry.window, shown)
            // Stops a glide still on its way to the edge, which would take the window back there.
            WindowGlide.shared.run(entry.window, from: shown, to: shown, animated: false, fps: 60) { _ in }
        }
        entries = []
        watch()
    }

    /// Brings back windows a Perch that ended without quitting left at an edge. Once per launch.
    func recover() {
        guard !recovered else { return }
        recovered = true
        guard let data = UserDefaults.standard.data(forKey: Self.keptKey),
              let kept = try? JSONDecoder().decode([Kept].self, from: data), !kept.isEmpty
        else { return }
        UserDefaults.standard.removeObject(forKey: Self.keptKey)
        func rect(_ values: [Double]) -> CGRect? {
            values.count == 4 ? CGRect(x: values[0], y: values[1], width: values[2], height: values[3]) : nil
        }
        let mine = ProcessInfo.processInfo.processIdentifier
        for item in kept where item.pid != mine && NSRunningApplication(processIdentifier: item.pid) != nil {
            guard let shown = rect(item.shown), let hidden = rect(item.hidden) else { continue }
            for window in AppWindows.list(item.pid) {
                guard let frame = AXWindow.frame(window), abs(frame.minX - hidden.minX) < 8, abs(frame.minY - hidden.minY) < 8 else { continue }
                AXWindow.setFrame(window, WindowMover.shared.reachable(shown))
                break
            }
        }
    }

    private func keep() {
        let kept = entries.map { entry in
            Kept(pid: entry.pid,
                 shown: [entry.shown.minX, entry.shown.minY, entry.shown.width, entry.shown.height].map(Double.init),
                 hidden: [entry.hidden.minX, entry.hidden.minY, entry.hidden.width, entry.hidden.height].map(Double.init))
        }
        if kept.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.keptKey)
        } else if let data = try? JSONEncoder().encode(kept) {
            UserDefaults.standard.set(data, forKey: Self.keptKey)
        }
    }

    private func update(_ window: AXUIElement, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { CFEqual($0.window, window) }) else { return }
        change(&entries[index])
    }

    private func watch() {
        let wanted = !entries.isEmpty
        if wanted, monitors.isEmpty {
            if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: { _ in
                MainActor.assumeIsolated { WindowStash.shared.pointer() }
            }) { monitors.append(global) }
            if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { event in
                MainActor.assumeIsolated { WindowStash.shared.pointer() }
                return event
            }) { monitors.append(local) }
            screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { WindowStash.shared.screensChanged() }
            }
        } else if !wanted, !monitors.isEmpty {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
            if let screens { NotificationCenter.default.removeObserver(screens) }
            screens = nil
            look?.cancel()
            look = nil
        }
    }

    /// One change comes as several, and macOS moves windows itself meanwhile. So the look comes after both.
    private func screensChanged() {
        look?.cancel()
        let work = DispatchWorkItem {
            MainActor.assumeIsolated { WindowStash.shared.settle() }
        }
        look = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func pointer() {
        let mouse = NSEvent.mouseLocation
        guard let screen = WindowMover.screen(at: mouse) else { return }
        let point = CGPoint(x: mouse.x, y: AXWindow.mainHeight - mouse.y)
        let edge = AXWindow.flip(screen.frame)
        var gone: [Int] = []
        var revealed = false
        for index in entries.indices {
            let entry = entries[index]
            if entry.out {
                if entry.shown.insetBy(dx: -28, dy: -28).contains(point) { continue }
                guard let now = AXWindow.frame(entry.window) else {
                    gone.append(index)
                    continue
                }
                // Moved or sized while it was out: it stays there and is stashed no longer.
                if !WindowMover.close(now, entry.shown), Date().timeIntervalSince(entry.outAt) > 0.6 {
                    gone.append(index)
                    continue
                }
                entries[index].out = false
                entries[index].before = nil
                WindowMover.shared.move(entry.window, from: now, to: entry.hidden)
                // The app that had the keys before gets them back, so typing does not go to a window off the screen.
                if let before = entry.before, NSWorkspace.shared.frontmostApplication?.processIdentifier == entry.pid {
                    NSRunningApplication(processIdentifier: before)?.activate()
                }
            } else if !revealed {
                let touching = entry.side == .left ? point.x <= edge.minX + 1 : point.x >= edge.maxX - 2
                guard touching, entry.hidden.intersects(edge), point.y >= entry.hidden.minY, point.y <= entry.hidden.maxY else { continue }
                guard let now = AXWindow.frame(entry.window) else {
                    gone.append(index)
                    continue
                }
                revealed = true
                let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
                let mine = ProcessInfo.processInfo.processIdentifier
                entries[index].out = true
                entries[index].outAt = Date()
                entries[index].before = front != entry.pid && front != mine ? front : nil
                let window = entry.window
                WindowMover.shared.move(window, from: now, to: entry.shown) { landed in
                    // Where the app let the window go, a size it keeps to included, is where it is out.
                    WindowStash.shared.update(window) { entry in
                        entry.shown = landed
                        entry.outAt = Date()
                    }
                }
                AX.raise(window)
                AX.bringToFront(pid: entry.pid)
            }
        }
        if !gone.isEmpty {
            for index in gone.reversed() { entries.remove(at: index) }
            watch()
        }
    }

    /// The window that was in front is out of the way now, so the next app in front takes the keys.
    private func focusAnother(than window: AXUIElement) {
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        AXWindow.appOnTop(except: pid)?.activate()
    }
}
