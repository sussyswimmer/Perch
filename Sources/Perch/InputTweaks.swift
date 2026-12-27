import AppKit
import Carbon.HIToolbox
import SwiftUI

// Fixes for the mouse and the keyboard, all on one event tap: the wheel (inverted, sideways,
// linear, smooth), the extra buttons, clicks and keys that fire twice, a key that stands for
// several modifiers, and ⌘Q and ⌘W that have to be held. Each one has its own switch, and
// with all of them off there is no tap at all. Needs the Accessibility permission.

final class InputTweaks: @unchecked Sendable {
    static let shared = InputTweaks()

    struct Config: Equatable {
        var invert = false
        var sideways = false
        var sidewaysFlag = CGEventFlags.maskAlternate.rawValue
        var smooth = false
        var linear = false
        var lines = 3
        var sideButtons = false
        var buttonKeys: [Int: KeyCombo] = [:]
        var clickFilter = false
        var clickGap = 0.04
        var debounce = false
        var debounceGap = 0.03
        var superKey = false
        /// The key code of the super key: F18 where Caps Lock was remapped, or a right modifier.
        var superCode: Int64 = Int64(kVK_F18)
        var superFlags = UInt64(0)
        var quitHold = false
        var closeHold = false
        var holdTime = 0.7
        /// ⌘Q and ⌘W pressed twice in a row instead of held.
        var doubleTap = false
        /// ⌘Q and ⌘W do nothing; ⇧⌘Q quits and ⇧⌘W closes.
        var shiftGuard = false
        /// Where Q and W are on the keyboard in use.
        var quitKey = Int64(kVK_ANSI_Q)
        var closeKey = Int64(kVK_ANSI_W)

        var wheel: Bool { invert || sideways || smooth || linear || buttonKeys[100] != nil || buttonKeys[101] != nil }
        var buttons: Bool { sideButtons || buttonKeys.keys.contains { $0 < 100 } }
        var keys: Bool { debounce || superKey || quitHold || closeHold || doubleTap || shiftGuard }
        var any: Bool { wheel || buttons || clickFilter || keys }

        var events: [CGEventType] {
            var list: [CGEventType] = []
            if wheel { list.append(.scrollWheel) }
            if buttons || clickFilter { list += [.otherMouseDown, .otherMouseUp] }
            if clickFilter { list += [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp] }
            if keys { list += [.keyDown, .keyUp, .flagsChanged] }
            return list
        }
    }

    private let lock = NSLock()
    private var config = Config()
    private let tapSlot = KeyTapSlot()
    private let scroller = SmoothScroller()

    // What the handler remembers. Only the tap's thread reads and writes these.
    private var lastUp: [Int: Double] = [:]
    private var dropped = Set<Int>()
    private var lastKeyUp: [Int64: Double] = [:]
    private var droppedKeys = Set<Int64>()
    private var superDown = false
    private var lastTilt = 0.0
    private var swallowedButtons = Set<Int>()
    private var tappedAt: [Int64: Double] = [:]
    private var keptUps = Set<Int64>()

    // The key that is being held to quit or close. Both threads use these, under the lock.
    private var holdCode: Int64?
    private var holdSerial = 0
    private var holdFired = false

    private init() {}

    private static let modifierMask = CGEventFlags.maskCommand.rawValue | CGEventFlags.maskAlternate.rawValue | CGEventFlags.maskControl.rawValue | CGEventFlags.maskShift.rawValue

    /// True when the tap is wanted but macOS has not granted Accessibility yet.
    @MainActor
    var waitingForPermission: Bool { lock.withLock { config.any } && Tools.running && !AX.trusted }

    /// Reads the switches again and starts, changes or stops the tap.
    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        var made = Config()
        made.invert = prefs.scrollInvert
        made.sideways = prefs.scrollSideways
        switch prefs.scrollSidewaysKey {
        case "control": made.sidewaysFlag = CGEventFlags.maskControl.rawValue
        case "command": made.sidewaysFlag = CGEventFlags.maskCommand.rawValue
        case "shift": made.sidewaysFlag = CGEventFlags.maskShift.rawValue
        default: made.sidewaysFlag = CGEventFlags.maskAlternate.rawValue
        }
        made.smooth = prefs.scrollSmooth
        made.linear = prefs.scrollLinear
        made.lines = max(1, min(10, Int(prefs.scrollLines.rounded())))
        made.sideButtons = prefs.sideButtons
        made.buttonKeys = prefs.buttonKeys ? MouseButtons.map() : [:]
        made.clickFilter = prefs.clickFilter
        made.clickGap = max(0.01, min(0.2, prefs.clickGap / 1000))
        made.debounce = prefs.keyDebounce
        made.debounceGap = max(0.005, min(0.2, prefs.keyDebounceGap / 1000))
        made.superKey = prefs.superKey
        switch prefs.superKeyChoice {
        case "rightCommand": made.superCode = Int64(kVK_RightCommand)
        case "rightOption": made.superCode = Int64(kVK_RightOption)
        case "rightControl": made.superCode = Int64(kVK_RightControl)
        default: made.superCode = Int64(kVK_F18)
        }
        made.superFlags = KeyCombo(0, UInt32(truncatingIfNeeded: prefs.superMods)).flags.rawValue
        made.quitHold = prefs.quitHold
        made.closeHold = prefs.closeHold
        made.holdTime = max(0.3, min(2, prefs.holdTime))
        made.doubleTap = prefs.quitDoubleTap
        made.shiftGuard = prefs.quitShift && !prefs.quitDoubleTap
        if made.quitHold || made.closeHold || made.doubleTap || made.shiftGuard { Self.readKeys(&made) }

        let wanted = made.any && Tools.running && AX.trusted
        lock.withLock { config = wanted ? made : Config() }
        tapSlot.apply(wanted: wanted, events: made.events, name: "perch.input",
                      handle: { [unowned self] type, event in self.handle(type, event) },
                      reset: { [unowned self] in self.forget() })
        if !wanted {
            scroller.stop()
            HoldHUD.shared.hide()
        }
        CapsLockRemap.apply(wanted && made.superKey && made.superCode == Int64(kVK_F18))
    }

    /// The keyboard layout is another one: Q and W may have moved.
    @MainActor
    func followLayout() {
        var made = Config()
        Self.readKeys(&made)
        lock.withLock {
            config.quitKey = made.quitKey
            config.closeKey = made.closeKey
        }
    }

    @MainActor
    private static func readKeys(_ config: inout Config) {
        config.quitKey = Int64(KeyNames.commandCode(for: "q") ?? UInt32(kVK_ANSI_Q))
        config.closeKey = Int64(KeyNames.commandCode(for: "w") ?? UInt32(kVK_ANSI_W))
    }

    /// The tap missed events for a moment, so nothing it remembers about held keys is sure.
    private func forget() {
        superDown = false
        keptUps.removeAll()
        tappedAt.removeAll()
        lock.withLock {
            holdCode = nil
            holdSerial += 1
        }
        DispatchQueue.main.async { MainActor.assumeIsolated { HoldHUD.shared.hide() } }
    }

    // MARK: The handler (on the tap's thread). True keeps the event from the app in front.

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        let now = lock.withLock { config }
        switch type {
        case .scrollWheel: return wheel(event, now)
        case .otherMouseDown, .otherMouseUp: return button(type == .otherMouseDown, event, now)
        case .leftMouseDown: return click(0, down: true, now)
        case .leftMouseUp: return click(0, down: false, now)
        case .rightMouseDown: return click(1, down: true, now)
        case .rightMouseUp: return click(1, down: false, now)
        case .keyDown: return key(down: true, event, now)
        case .keyUp: return key(down: false, event, now)
        case .flagsChanged: return flags(event, now)
        default: return false
        }
    }

    // MARK: Wheel

    private func wheel(_ event: CGEvent, _ now: Config) -> Bool {
        // A trackpad or a Magic Mouse sends continuous events. Those are left as they are.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return false }
        var linesY = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        var linesX = event.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        var pointsY = Double(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1))
        var pointsX = Double(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2))

        // The wheel pushed to a side, on a mouse that has that.
        if linesX != 0, linesY == 0, let combo = now.buttonKeys[linesX > 0 ? 100 : 101] {
            let clock = ProcessInfo.processInfo.systemUptime
            if clock - lastTilt > 0.3 {
                lastTilt = clock
                Synthetic.press(CGKeyCode(combo.code), flags: combo.flags)
            }
            return true
        }
        guard linesY != 0 || linesX != 0 else { return false }

        if now.linear {
            if linesY != 0 {
                linesY = linesY > 0 ? Int64(now.lines) : -Int64(now.lines)
                pointsY = Double(linesY) * 30
            }
            if linesX != 0 {
                linesX = linesX > 0 ? Int64(now.lines) : -Int64(now.lines)
                pointsX = Double(linesX) * 30
            }
        } else {
            if pointsY == 0 { pointsY = Double(linesY) * 10 }
            if pointsX == 0 { pointsX = Double(linesX) * 10 }
        }
        if now.invert {
            linesY = -linesY
            pointsY = -pointsY
        }
        var flags = event.flags
        let held = flags.rawValue & Self.modifierMask
        if now.sideways, held == now.sidewaysFlag, linesX == 0 {
            linesX = linesY
            pointsX = pointsY
            linesY = 0
            pointsY = 0
            // The key that turned the wheel is not passed on: with it, the app would zoom or do
            // whatever it does for that key and the wheel.
            flags = CGEventFlags(rawValue: flags.rawValue & ~now.sidewaysFlag)
        }
        if now.smooth {
            scroller.add(x: pointsX, y: pointsY, flags: flags)
            return true
        }
        // The line count first: setting it makes the system work out the other two again.
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: linesY)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: linesX)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(linesY))
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(linesX))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(pointsY))
        event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(pointsX))
        event.flags = flags
        return false
    }

    // MARK: Buttons and clicks

    private func button(_ down: Bool, _ event: CGEvent, _ now: Config) -> Bool {
        let number = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        if !down, swallowedButtons.remove(number) != nil { return true }
        if down {
            if let combo = now.buttonKeys[number] {
                swallowedButtons.insert(number)
                Synthetic.press(CGKeyCode(combo.code), flags: combo.flags)
                return true
            }
            if now.sideButtons, number == 3 || number == 4 {
                swallowedButtons.insert(number)
                // Back and forward, as browsers, Finder and most apps with a history have them.
                Synthetic.press(CGKeyCode(number == 3 ? kVK_ANSI_LeftBracket : kVK_ANSI_RightBracket), flags: .maskCommand)
                return true
            }
        }
        return click(number, down: down, now)
    }

    /// A worn switch closes twice for one press. A second press that comes sooner after the
    /// first was let go than a finger can do it is dropped, with its release.
    private func click(_ number: Int, down: Bool, _ now: Config) -> Bool {
        guard now.clickFilter else { return false }
        let clock = ProcessInfo.processInfo.systemUptime
        if down {
            if let last = lastUp[number], clock - last < now.clickGap {
                dropped.insert(number)
                return true
            }
            return false
        }
        if dropped.remove(number) != nil { return true }
        lastUp[number] = clock
        return false
    }

    // MARK: Keys

    private func key(down: Bool, _ event: CGEvent, _ now: Config) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let clock = ProcessInfo.processInfo.systemUptime
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

        if now.superKey, now.superCode == Int64(kVK_F18), code == Int64(kVK_F18) {
            superDown = down
            return true
        }
        if now.debounce {
            if down, !repeated, let last = lastKeyUp[code], clock - last < now.debounceGap {
                droppedKeys.insert(code)
                return true
            }
            if !down {
                if droppedKeys.remove(code) != nil { return true }
                lastKeyUp[code] = clock
            }
        }
        if now.superKey, superDown {
            event.flags = CGEventFlags(rawValue: (event.flags.rawValue & ~Self.modifierMask) | now.superFlags)
            return false
        }
        let held = event.flags.rawValue & Self.modifierMask
        // The release of a press that was kept is kept too, whatever the layout is by now.
        if !down, keptUps.remove(code) != nil { return true }
        if down, now.doubleTap || now.shiftGuard, code == now.quitKey || code == now.closeKey {
            return guardStyle(code, held: held, repeated: repeated, event, now)
        }
        let guarded = (code == now.quitKey && now.quitHold) || (code == now.closeKey && now.closeHold)
        if (guarded && held == CGEventFlags.maskCommand.rawValue) || lock.withLock({ holdCode == code }) {
            return hold(code, quit: code == now.quitKey, down: down, repeated: repeated, time: now.holdTime)
        }
        return false
    }

    private func flags(_ event: CGEvent, _ now: Config) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        // ⌘ was let go while Q or W was still down: the hold is over.
        if event.flags.rawValue & CGEventFlags.maskCommand.rawValue == 0 { endHold() }
        guard now.superKey, code == now.superCode else { return false }
        // The bit of the key itself, as the keyboard driver sets it.
        let bit: UInt64 = code == Int64(kVK_RightCommand) ? 0x10 : code == Int64(kVK_RightOption) ? 0x40 : 0x2000
        superDown = event.flags.rawValue & bit != 0
        return true
    }

    // MARK: Pressing ⌘Q and ⌘W twice, or with ⇧

    private func guardStyle(_ code: Int64, held: UInt64, repeated: Bool, _ event: CGEvent, _ now: Config) -> Bool {
        let command = CGEventFlags.maskCommand.rawValue
        let shift = CGEventFlags.maskShift.rawValue
        let quit = code == now.quitKey
        if now.shiftGuard {
            if held == command | shift {
                // ⇧⌘Q goes on as ⌘Q.
                event.flags = CGEventFlags(rawValue: event.flags.rawValue & ~shift)
                return false
            }
            guard held == command else { return false }
            keptUps.insert(code)
            if !repeated { prompt(quit ? "Press ⇧⌘Q to quit" : "Press ⇧⌘W to close", seconds: 1) }
            return true
        }
        guard held == command else { return false }
        keptUps.insert(code)
        if repeated { return true }
        let clock = ProcessInfo.processInfo.systemUptime
        if let last = tappedAt[code], clock - last < 0.6 {
            tappedAt[code] = nil
            keptUps.remove(code)
            DispatchQueue.main.async { MainActor.assumeIsolated { HoldHUD.shared.hide() } }
            return false
        }
        tappedAt[code] = clock
        prompt(quit ? "Press ⌘Q again to quit" : "Press ⌘W again to close", seconds: 0.6)
        return true
    }

    private func prompt(_ text: String, seconds: Double) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                HoldHUD.shared.show(text, seconds: seconds)
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.1) { MainActor.assumeIsolated { HoldHUD.shared.hide() } }
            }
        }
    }

    // MARK: Holding ⌘Q and ⌘W

    private func hold(_ code: Int64, quit: Bool, down: Bool, repeated: Bool, time: Double) -> Bool {
        if !down {
            let mine = lock.withLock { holdCode == code }
            if mine { endHold() }
            // The release of a press that was kept is kept too.
            return mine
        }
        let fresh: Int? = lock.withLock {
            if holdCode == code { return nil }
            holdCode = code
            holdFired = false
            holdSerial += 1
            return holdSerial
        }
        guard let serial = fresh else { return true }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                // Perch's own windows are not guarded: their ⌘W and ⌘Q go to Perch as always.
                let front = NSWorkspace.shared.frontmostApplication
                let name = front?.localizedName ?? "the app"
                HoldHUD.shared.show(quit ? "Hold ⌘Q to quit " + name : "Hold ⌘W to close the window", seconds: time)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + time) { [self] in
            let fire: Bool = lock.withLock {
                guard holdSerial == serial, holdCode == code, !holdFired else { return false }
                holdFired = true
                return true
            }
            guard fire else { return }
            Synthetic.press(CGKeyCode(code), flags: .maskCommand)
            MainActor.assumeIsolated { HoldHUD.shared.hide() }
        }
        return true
    }

    private func endHold() {
        let had: Bool = lock.withLock {
            guard holdCode != nil else { return false }
            holdCode = nil
            holdSerial += 1
            return true
        }
        if had { DispatchQueue.main.async { MainActor.assumeIsolated { HoldHUD.shared.hide() } } }
    }

    /// Gives everything back. Called when Perch quits.
    @MainActor
    func stop() {
        tapSlot.stop()
        scroller.stop()
        CapsLockRemap.apply(false)
    }
}

// MARK: Smooth scrolling

/// Turns the steps of a wheel into a glide: what the wheel asked for is paid out in small
/// pixel moves, most of it at once and the rest more slowly.
private final class SmoothScroller: @unchecked Sendable {
    private let queue = DispatchQueue(label: "perch.scroll", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var leftX = 0.0
    private var leftY = 0.0
    private var flags = CGEventFlags()

    func add(x: Double, y: Double, flags: CGEventFlags) {
        queue.async { [self] in
            // A turn the other way ends what is left of the turn before it.
            if leftY * y < 0 { leftY = 0 }
            if leftX * x < 0 { leftX = 0 }
            leftX += x
            leftY += y
            self.flags = flags
            if timer == nil { start() }
        }
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            leftX = 0
            leftY = 0
        }
    }

    private func start() {
        let made = DispatchSource.makeTimerSource(queue: queue)
        made.schedule(deadline: .now(), repeating: 1.0 / 120.0, leeway: .milliseconds(1))
        made.setEventHandler { [weak self] in self?.tick() }
        timer = made
        made.resume()
    }

    private static func step(_ left: inout Double) -> Int32 {
        guard abs(left) >= 0.5 else {
            left = 0
            return 0
        }
        var move = left * 0.14
        if abs(move) < 1 { move = left < 0 ? -1 : 1 }
        let whole = move.rounded(.towardZero)
        left -= whole
        return Int32(whole)
    }

    private func tick() {
        let y = Self.step(&leftY)
        let x = Self.step(&leftX)
        if x == 0, y == 0 {
            timer?.cancel()
            timer = nil
            return
        }
        guard let event = CGEvent(scrollWheelEvent2Source: Synthetic.source(), units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0) else { return }
        event.flags = flags
        event.post(tap: .cgSessionEventTap)
    }
}

// MARK: Caps Lock as the super key

/// Caps Lock sends no ordinary key press, so while it is the super key the keyboard driver is
/// told to send F18 for it. The change is the system's (hidutil), lasts until it is taken back or
/// the Mac restarts, and is taken back when the switch goes off and when Perch quits. When Perch
/// ends suddenly, the helper of DefaultsKeeper takes it back.
enum CapsLockRemap {
    private static let key = "keys.capsRemapped"
    private static let id = "capsLock"
    /// True once this run of Perch has seen how the keys are mapped.
    @MainActor private static var looked = false
    /// Said in Settings when another tool already remapped keys, which Perch does not overwrite.
    @MainActor static var problem: String?

    @MainActor
    static func apply(_ on: Bool) {
        let done = UserDefaults.standard.bool(forKey: key)
        // The mapping does not outlive a restart of the Mac, and the note that it was made does.
        // So the first time in every run it is looked at.
        guard on != done || (on && !looked) else { return }
        guard on else {
            runProcess("/bin/sh", ["-c", undo])
            note(false)
            return
        }
        let now = found(runProcess("/usr/bin/hidutil", ["property", "--get", "UserKeyMapping"]).output, made: done)
        looked = true
        problem = now == .foreign ? "Another tool has already remapped keys on this Mac, and Perch does not overwrite that. Choose a right modifier key instead of Caps Lock." : nil
        guard now == .nothing else {
            note(now == .ours)
            return
        }
        let map = #"{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x70000006D}]}"#
        note(runProcess("/usr/bin/hidutil", ["property", "--set", map]).status == 0)
    }

    /// Remembers whether the mapping is Perch's to take back.
    @MainActor
    private static func note(_ made: Bool) {
        UserDefaults.standard.set(made, forKey: key)
        DefaultsKeeper.noteUndo(id, made ? undo : nil)
    }

    enum Found { case nothing, ours, foreign }

    /// Reads what hidutil says about the keys. The same mapping made by someone else is theirs.
    static func found(_ answer: String, made: Bool) -> Found {
        guard answer.contains("HIDKeyboardModifierMappingSrc") else { return .nothing }
        return made && answer.filter({ !$0.isWhitespace }).contains(entry) ? .ours : .foreign
    }

    /// Caps Lock to F18, the way hidutil shows it, without the spaces.
    private static let entry = "{HIDKeyboardModifierMappingDst=30064771181;HIDKeyboardModifierMappingSrc=30064771129;}"

    /// Takes this one mapping back and leaves those another tool has made since. hidutil can only
    /// set all of them, so the others are set again as they are.
    static let undo = """
    mine='\(entry)'
    now=$(/usr/bin/hidutil property --get UserKeyMapping | tr -d ' \\t\\n')
    case "$now" in *"$mine"*)
      rest=$(printf '%s' "$now" | sed -e "s/,$mine//" -e "s/$mine,//" -e "s/$mine//" -e 's/^(/[/' -e 's/)$/]/' -e 's/;}/}/g' -e 's/;/,/g' -e 's/\\([A-Za-z]*\\)=/"\\1":/g')
      /usr/bin/hidutil property --set "{\\"UserKeyMapping\\":$rest}" >/dev/null
    esac
    """
}

// MARK: The hold prompt

/// A small sign near the bottom of the screen that fills while ⌘Q or ⌘W is held.
@MainActor
final class HoldHUD: ObservableObject {
    static let shared = HoldHUD()
    @Published fileprivate var text = ""
    @Published fileprivate var seconds = 0.7
    @Published fileprivate var run = 0
    private var panel: NSPanel?

    private init() {}

    func show(_ text: String, seconds: Double) {
        self.text = text
        self.seconds = seconds
        run += 1
        if panel == nil {
            let made = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 64), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            made.isOpaque = false
            made.backgroundColor = .clear
            made.level = .statusBar
            made.ignoresMouseEvents = true
            made.hasShadow = false
            made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            made.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: HoldHUDView())
            host.sizingOptions = []
            made.contentView = host
            panel = made
        }
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.minY + area.height * 0.16))
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

struct HoldHUDView: View {
    @ObservedObject private var hud = HoldHUD.shared
    @State private var filled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Text(hud.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Film.hairline)
                    Rectangle().fill(Film.ink).frame(width: filled ? geometry.size.width : 0)
                }
            }
            .frame(height: 2)
            .clipShape(Capsule())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: 360)
        .filmPane(Film.ground, radius: Film.Radius.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: hud.run) { _, _ in restart() }
        .onAppear(perform: restart)
        .accessibilityElement(children: .combine)
    }

    private func restart() {
        filled = false
        // The bar is a measure of time, so it moves even with Reduce Motion on; only the easing goes.
        DispatchQueue.main.async {
            withAnimation(.linear(duration: reduceMotion ? hud.seconds : hud.seconds)) { filled = true }
        }
    }
}

// MARK: Focus follows the pointer

/// Brings the window under the pointer to the front once the pointer has rested on it.
@MainActor
final class FocusFollows {
    static let shared = FocusFollows()
    private var timer: Timer?
    private var last = CGPoint.zero
    private var movedAt = Date()
    private var settled = true

    private init() {}

    func apply() {
        let wanted = ToolPrefs.shared.focusFollows && Tools.running && AX.trusted
        if wanted, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                MainActor.assumeIsolated { FocusFollows.shared.tick() }
            }
            timer?.tolerance = 0.03
        } else if !wanted {
            timer?.invalidate()
            timer = nil
        }
    }

    private func tick() {
        guard Power.shared.awake else { return }
        let mouse = NSEvent.mouseLocation
        if abs(mouse.x - last.x) > 1 || abs(mouse.y - last.y) > 1 {
            last = mouse
            movedAt = Date()
            settled = false
            return
        }
        guard !settled, Date().timeIntervalSince(movedAt) >= max(0.05, ToolPrefs.shared.focusDelay) else { return }
        settled = true
        // Not in the middle of a drag, and not while a menu or Perch's own panel is open.
        guard NSEvent.pressedMouseButtons == 0, !MenuPanel.shared.isOpen else { return }
        let point = CGPoint(x: mouse.x, y: AXWindow.mainHeight - mouse.y)
        guard let window = AXWindow.at(point) else { return }
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { return }
        if let id = app.bundleIdentifier, ToolPrefs.shared.leaveAloneIDs.contains(id) { return }
        if app.isActive, let focused = AXWindow.focused(), CFEqual(focused, window) { return }
        AX.raise(window)
        AX.bringToFront(pid: pid)
    }
}
