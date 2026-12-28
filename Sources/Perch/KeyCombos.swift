import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SwiftUI

// Shared ground for the features that stand in for something macOS does itself: their switches,
// a key combination that can be saved and shown, the registry of global hot keys, the list of
// the system's own shortcuts, a key tap that can be reused, and the one line of explanation
// that comes before a permission prompt.

/// One switch per feature. All of them are off until the user turns them on, so nothing takes a
/// key or asks for a permission by itself.
@MainActor
final class SystemPrefs: ObservableObject {
    static let shared = SystemPrefs()
    /// Set by the snapshot development aid: the panes show all their sections, switches off or not.
    static var demo = false

    // Windows: the ring and its keys, dragging to an edge, stashing
    @AppStorage("ring.enabled") var windowRing: Bool = true
    /// A RingTrigger: the key held for the ring.
    @AppStorage("ring.trigger") var ringTrigger: String = "rightOption"
    /// Seconds the trigger is held before the ring shows. A quick press is let through untouched.
    @AppStorage("ring.delay") var ringDelay: Double = 0.15
    @AppStorage("ring.show") var ringShow: Bool = true
    @AppStorage("ring.preview") var ringPreview: Bool = true
    /// The WindowAction of the middle of the ring; empty for nothing.
    @AppStorage("ring.center") var ringCenter: String = "maximize"
    @AppStorage("ring.underPointer") var ringUnderPointer: Bool = false
    @AppStorage("ring.pointerDisplay") var ringPointerDisplay: Bool = true
    @AppStorage("ring.haptics") var ringHaptics: Bool = true
    /// A window Perch placed takes its own size back when it is dragged away.
    @AppStorage("ring.restoreOnDrag") var ringRestoreOnDrag: Bool = true
    /// Points of a stashed window left showing at the edge.
    @AppStorage("ring.stashPeek") var stashPeek: Double = 18
    /// The corner of the pane that shows where a window will land: a pane's, unless another is set.
    @AppStorage("ring.previewRadius") var previewRadius: Double = 12
    @AppStorage("tiling.drag") var tilingDrag: Bool = true
    @AppStorage("tiling.gap") var tilingGap: Double = 0
    /// Tiled windows stop above Perch's dock instead of running under it.
    @AppStorage("tiling.aboveDock") var tilingAboveDock: Bool = true
    /// A tiled window glides to its place instead of jumping there.
    @AppStorage("tiling.animate") var tilingAnimate: Bool = true
    /// True when Perch switched the system's own edge tiling off, so it knows to put it back.
    @AppStorage("tiling.turnedOffSystem") var tilingTurnedOffSystem: Bool = false

    // Launcher
    @AppStorage("launcher.enabled") var launcher: Bool = false
    @AppStorage("launcher.guideShown") var launcherGuideShown: Bool = false
    @AppStorage("launcher.clipboard") var launcherClipboard: Bool = true
    @AppStorage("snippets.enabled") var snippets: Bool = false
    /// "claude" or "deepseek". The keys themselves are in the Keychain, never here.
    @AppStorage("ai.provider") var aiProvider: String = "claude"
    @AppStorage("ai.claudeModel") var claudeModel: String = "claude-opus-5-5"
    @AppStorage("ai.deepseekModel") var deepseekModel: String = "deepseek-flash"
    /// Tab and a question mark in the launcher send the words to the model.
    @AppStorage("ai.enabled") var aiAnswers: Bool = true

    // Screenshots
    @AppStorage("shots.enabled") var shots: Bool = false
    /// Empty means the folder macOS saves its own screenshots to.
    @AppStorage("shots.folder") var shotsFolder: String = ""
    @AppStorage("shots.history") var shotsHistory: Bool = true
    /// The screen stands still while an area is chosen.
    @AppStorage("shots.freeze") var shotsFreeze: Bool = true

    // Finder
    @AppStorage("finder.cut") var finderCut: Bool = false
    @AppStorage("finder.newFile") var finderNewFile: Bool = false

    // Custom shortcuts
    @AppStorage("shortcuts.enabled") var shortcuts: Bool = false

    // Dictation
    @AppStorage("dictation.enabled") var dictation: Bool = false
    /// A RingTrigger: the key held while speaking.
    @AppStorage("dictation.key") var dictationKey: String = "rightCommand"

    private init() {}
}

// MARK: Key combinations

/// A key with its modifiers, as the hot key service wants them.
struct KeyCombo: Codable, Hashable {
    var code: UInt32
    /// Carbon modifier bits: cmdKey, optionKey, controlKey, shiftKey.
    var mods: UInt32

    static let command = UInt32(cmdKey)
    static let option = UInt32(optionKey)
    static let control = UInt32(controlKey)
    static let shift = UInt32(shiftKey)
    static let allModifiers = command | option | control | shift

    init(_ code: Int, _ mods: UInt32) {
        self.code = UInt32(code)
        self.mods = mods & Self.allModifiers
    }

    /// From a file. Bits that are not modifiers are dropped, as in the other initializers.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        code = try box.decode(UInt32.self, forKey: .code)
        mods = try box.decode(UInt32.self, forKey: .mods) & Self.allModifiers
    }

    /// True for a combination a hot key may take: a key with ⌘, ⌥ or ⌃, or a function key. A
    /// bare letter, or Shift and a letter, is typing, and a hot key on it would take it from
    /// every app. A file can hold anything, so this is asked before a key is registered.
    var usable: Bool {
        code < 0x80 && (mods & (Self.command | Self.option | Self.control) != 0 || KeyNames.functionKeys.contains(Int(code)))
    }

    /// The combination of a key press, or nil for one no hot key can be made of (a bare letter).
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= Self.command }
        if flags.contains(.option) { mods |= Self.option }
        if flags.contains(.control) { mods |= Self.control }
        if flags.contains(.shift) { mods |= Self.shift }
        let functionKey = KeyNames.functionKeys.contains(Int(event.keyCode))
        // Shift alone types a capital; it is not a shortcut.
        guard mods & (Self.command | Self.option | Self.control) != 0 || functionKey else { return nil }
        self.code = UInt32(event.keyCode)
        self.mods = mods
    }

    var flags: CGEventFlags {
        var out: CGEventFlags = []
        if mods & Self.command != 0 { out.insert(.maskCommand) }
        if mods & Self.option != 0 { out.insert(.maskAlternate) }
        if mods & Self.control != 0 { out.insert(.maskControl) }
        if mods & Self.shift != 0 { out.insert(.maskShift) }
        return out
    }

    @MainActor
    var display: String {
        var text = ""
        if mods & Self.control != 0 { text += "⌃" }
        if mods & Self.option != 0 { text += "⌥" }
        if mods & Self.shift != 0 { text += "⇧" }
        if mods & Self.command != 0 { text += "⌘" }
        return text + KeyNames.name(code)
    }
}

/// The combo saved under `key`, or `fallback`; nil when it was switched off under `offKey`.
extension KeyCombo {
    static func saved(key: String, offKey: String, fallback: KeyCombo) -> KeyCombo? {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: offKey) { return nil }
        return defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? fallback
    }
}

/// Names of keys, read from the keyboard layout in use, and what else hangs on that layout.
@MainActor
enum KeyNames {
    nonisolated static let functionKeys: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private static let special: [UInt32: String] = [
        36: "↩", 76: "⌅", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
    private static var cache: [UInt32: String] = [:]

    static func name(_ code: UInt32) -> String {
        if let known = special[code] { return known }
        if let cached = cache[code] { return cached }
        let found = character(code)?.uppercased() ?? "Key " + String(code)
        cache[code] = found
        return found
    }

    /// The character a key types by itself in the current layout.
    static func character(_ code: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(), let layout = layout(source) else { return nil }
        var dead: UInt32 = 0
        let text = read(layout, UInt16(code), 0, &dead, action: kUCKeyActionDisplay, options: kUCKeyTranslateNoDeadKeysBit)
        return text.trimmingCharacters(in: .controlCharacters).isEmpty ? nil : text
    }

    /// The key that types this character in the current layout.
    static func code(for wanted: String) -> UInt32? {
        (0..<UInt32(51)).first { character($0)?.lowercased() == wanted.lowercased() }
    }

    /// The key that with ⌘ stands for this letter in the menus of every app. A layout without Latin letters
    /// has them under ⌘, and a Dvorak one that keeps QWERTY for the shortcuts has that there. Nil where the
    /// layout has no such letter: then it has no such shortcut either.
    static func commandCode(for letter: String) -> UInt32? {
        follow()
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(), let layout = layout(source) else { return code(for: letter) }
        return KeySigns.codes.first { code in
            var dead: UInt32 = 0
            return read(layout, code, KeySigns.command, &dead).lowercased() == letter
        }.map { UInt32($0) }
    }

    private static func layout(_ source: TISInputSource) -> Data? {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
    }

    /// What one press types on a layout. A dead key types nothing and leaves its number in `dead`.
    private static func read(_ data: Data, _ code: UInt16, _ mods: UInt32, _ dead: inout UInt32, action: Int = kUCKeyActionDown, options: Int = 0) -> String {
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        let status: OSStatus = data.withUnsafeBytes { buffer in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(-1) }
            return UCKeyTranslate(
                layout, code, UInt16(action), mods, UInt32(LMGetKbdType()),
                OptionBits(options), &dead, 4, &length, &chars
            )
        }
        guard status == noErr, length > 0 else { return "" }
        return String(utf16CodeUnits: chars, count: length)
    }

    // MARK: The layout in use

    /// The keys with a sign or letter that this keyboard has only with ⌥. It is worked out when the layout
    /// changes, so it is ready before a key comes.
    private(set) static var onlyWithOption: Set<TypedKey> = []
    /// The layout and the kind of keyboard all this was read from.
    private static var seen = ""
    private static var following = false

    /// Reads the layout in use again when it is another one.
    static func look() {
        follow()
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return }
        let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? "?"
        let now = id + " " + String(LMGetKbdType())
        guard now != seen else { return }
        seen = now
        cache = [:]
        guard let layout = layout(source) else {
            onlyWithOption = []
            return
        }
        onlyWithOption = KeySigns.onlyWithOption(languages: letters(source)) { code, mods, dead in
            read(layout, code, mods, &dead)
        }
    }

    /// The letters of the language the layout is made for, which macOS names first, and of the Mac's own.
    private static func letters(_ source: TISInputSource) -> [CharacterSet] {
        let languages = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages).map { Unmanaged<CFArray>.fromOpaque($0).takeUnretainedValue() as? [String] ?? [] } ?? []
        return [languages.first, Locale.preferredLanguages.first].compactMap { $0.flatMap { Locale(identifier: $0).exemplarCharacterSet } }
    }

    /// Hears of a change of the layout from now on. At once: Perch is rarely the app in front, and
    /// macOS would keep the word for it until it is.
    private static func follow() {
        guard !following else { return }
        following = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDistributedCenter(), nil,
            { _, _, _, _, _ in DispatchQueue.main.async { MainActor.assumeIsolated { KeyNames.changed() } } },
            kTISNotifySelectedKeyboardInputSourceChanged, nil, .deliverImmediately
        )
    }

    private static func changed() {
        WindowRing.shared.updateGate()
        // The names of the keys in Settings are other ones now.
        RingKeys.shared.objectWillChange.send()
        InputTweaks.shared.followLayout()
        SwitcherTap.shared.followLayout()
    }
}

// MARK: The system's own shortcuts

enum SystemShortcuts {
    /// Every key combination a shortcut of macOS itself holds now (Spotlight, screenshots,
    /// Mission Control and the rest), as System Settings has them.
    static func held() -> Set<KeyCombo> {
        var raw: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&raw) == noErr, let list = raw?.takeRetainedValue() as? [[String: Any]] else { return [] }
        var out = Set<KeyCombo>()
        for item in list {
            guard (item["kHISymbolicHotKeyEnabled"] as? Bool) == true,
                  let code = item["kHISymbolicHotKeyCode"] as? Int,
                  let mods = item["kHISymbolicHotKeyModifiers"] as? Int,
                  code >= 0, code < 0xFFFF
            else { continue }
            // On a letter, digit or mark the 0x20000 bit is the Globe key (Globe F, Globe C).
            // A hot key cannot have that bit, so such a shortcut is no rival of one. Arrows
            // and function keys always carry the bit, and there it says nothing.
            if mods & 0x20000 != 0, code <= 50 { continue }
            out.insert(KeyCombo(code, UInt32(truncatingIfNeeded: mods)))
        }
        return out
    }

    static func holds(_ combo: KeyCombo) -> Bool { held().contains(combo) }

    static let spotlight = KeyCombo(kVK_Space, KeyCombo.command)

    /// Opens the Keyboard pane of System Settings, where the Keyboard Shortcuts button is.
    static func openKeyboardSettings() {
        for address in ["x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts", "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"] {
            if let url = URL(string: address), NSWorkspace.shared.open(url) { return }
        }
    }
}

/// What a key combination already means in most apps. A hot key on it takes it away from them.
@MainActor
enum CommonShortcuts {
    private static let plain: [String: String] = [
        "c": "Copy", "v": "Paste", "x": "Cut", "z": "Undo", "a": "Select All", "s": "Save", "q": "Quit",
        "w": "Close Window", "n": "New", "o": "Open", "p": "Print", "f": "Find", "t": "New Tab",
        "h": "Hide", "m": "Minimize", ",": "Settings", "r": "Reload", "l": "the address field in browsers",
    ]
    private static let shifted: [String: String] = [
        "z": "Redo", "v": "Paste and Match Style", "p": "the command palette or Page Setup", "f": "Find in Files or full screen",
        "n": "New Folder or a private window", "t": "Reopen Closed Tab", "s": "Save As", "a": "the Applications folder in Finder",
    ]

    static func meaning(_ combo: KeyCombo) -> String? {
        guard let key = KeyNames.character(combo.code)?.lowercased() else { return nil }
        if combo.mods == KeyCombo.command { return plain[key] }
        if combo.mods == KeyCombo.command | KeyCombo.shift { return shifted[key] }
        return nil
    }
}

/// Looks through the menus of the open apps for a menu item on the same keys.
enum MenuScan {
    /// "App: Menu Item" for each app that uses the combination, a few at most. It asks every
    /// open app in turn, so it runs off the main thread and gives up after a few seconds.
    nonisolated static func users(of combo: KeyCombo, character: String?, limit: Int = 4) -> [String] {
        guard AX.trusted else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        let deadline = Date().addingTimeInterval(4)
        var found: [String] = []
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != me && !$0.isTerminated }
        for app in apps {
            guard found.count < limit, Date() < deadline else { break }
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.3)
            var bar: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXMenuBarAttribute as CFString, &bar) == .success,
                  let value = bar, CFGetTypeID(value) == AXUIElementGetTypeID()
            else { continue }
            if let title = search(value as! AXUIElement, combo: combo, character: character, depth: 0, deadline: deadline) {
                found.append((app.localizedName ?? "An app") + ": " + title)
            }
        }
        return found
    }

    nonisolated private static func search(_ element: AXUIElement, combo: KeyCombo, character: String?, depth: Int, deadline: Date) -> String? {
        guard depth < 5, Date() < deadline else { return nil }
        let names = [kAXChildrenAttribute, kAXTitleAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdModifiersAttribute, kAXMenuItemCmdVirtualKeyAttribute] as CFArray
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names, [], &values) == .success, let list = values as? [Any], list.count == 5 else { return nil }
        let key = (list[2] as? String)?.lowercased()
        let virtual = (list[4] as? NSNumber)?.uint32Value
        if let modifiers = (list[3] as? NSNumber)?.intValue, key != nil || virtual != nil {
            var mods: UInt32 = 0
            if modifiers & 1 != 0 { mods |= KeyCombo.shift }
            if modifiers & 2 != 0 { mods |= KeyCombo.option }
            if modifiers & 4 != 0 { mods |= KeyCombo.control }
            if modifiers & 8 == 0 { mods |= KeyCombo.command }
            let sameKey = (key != nil && key == character?.lowercased()) || (key == nil && virtual == combo.code)
            if sameKey, mods == combo.mods { return list[1] as? String ?? "a menu item" }
        }
        for child in list[0] as? [AXUIElement] ?? [] {
            if let hit = search(child, combo: combo, character: character, depth: depth + 1, deadline: deadline) { return hit }
        }
        return nil
    }
}

// MARK: Global hot keys

/// Signature 'PRK3', so the older handlers for the Space keys can tell these keys from theirs.
let perchHotkeySignature: OSType = 0x5052_4B33

/// Every global hot key of the features in this group. A combination that macOS holds for a
/// shortcut of its own is never registered: the system's shortcut keeps working, and the
/// feature says in Settings that its key is taken.
@MainActor
final class HotkeyCenter: ObservableObject {
    static let shared = HotkeyCenter()

    private struct Entry {
        var combo: KeyCombo
        var title: String
        var action: () -> Void
        var ref: EventHotKeyRef?
        var number: UInt32
    }

    /// Ids of the keys macOS holds for itself, and of the keys the hot key service refused.
    @Published private(set) var blocked = Set<String>()
    @Published private(set) var refused = Set<String>()
    private var entries: [String: Entry] = [:]
    private var ids: [UInt32: String] = [:]
    private var next: UInt32 = 100
    private var handler: EventHandlerRef?
    /// Off in the development modes, which must not take keys from the running system.
    var enabled = false
    /// True while a shortcut is being recorded: the keys go to the recorder, not to their actions.
    var paused = false {
        didSet { if paused != oldValue { refresh() } }
    }

    private init() {}

    /// Gives a key to an action, or takes it away with a nil combination. False when macOS or
    /// another hot key has the combination.
    @discardableResult
    func set(_ id: String, _ combo: KeyCombo?, title: String, action: @escaping () -> Void) -> Bool {
        clear(id)
        guard let combo else { return true }
        guard combo.usable else { return false }
        next += 1
        entries[id] = Entry(combo: combo, title: title, action: action, ref: nil, number: next)
        ids[next] = id
        return register(id)
    }

    func clear(_ id: String) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        if let ref = entry.ref { UnregisterEventHotKey(ref) }
        ids[entry.number] = nil
        blocked.remove(id)
        refused.remove(id)
    }

    func clear(prefix: String) {
        for id in entries.keys where id.hasPrefix(prefix) { clear(id) }
    }

    /// The name of the action that has this combination, other than the one asking.
    func owner(of combo: KeyCombo, except id: String? = nil) -> String? {
        entries.first { $0.key != id && $0.value.combo == combo }?.value.title
    }

    func combo(_ id: String) -> KeyCombo? { entries[id]?.combo }

    /// True when the key is registered and will fire.
    func active(_ id: String) -> Bool { entries[id]?.ref != nil }

    /// Looks at the system's shortcuts again: a key that macOS has let go is taken, and one it
    /// has taken back is let go.
    func refresh() {
        guard !entries.isEmpty else { return }
        // One look at the system's list for all the keys.
        let held = SystemShortcuts.held()
        for id in entries.keys { register(id, held: held) }
    }

    @discardableResult
    private func register(_ id: String, held known: Set<KeyCombo>? = nil) -> Bool {
        guard var entry = entries[id] else { return false }
        let taken = (known ?? SystemShortcuts.held()).contains(entry.combo)
        let wanted = enabled && !paused && !taken
        if !wanted {
            if let ref = entry.ref { UnregisterEventHotKey(ref) }
            entry.ref = nil
            entries[id] = entry
            let held = enabled && !paused && taken
            if held != blocked.contains(id) { if held { blocked.insert(id) } else { blocked.remove(id) } }
            return !held
        }
        if blocked.contains(id) { blocked.remove(id) }
        guard entry.ref == nil else { return true }
        installHandler()
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(entry.combo.code, entry.combo.mods, EventHotKeyID(signature: perchHotkeySignature, id: entry.number), GetApplicationEventTarget(), 0, &ref)
        entry.ref = status == noErr ? ref : nil
        entries[id] = entry
        let failed = entry.ref == nil
        if failed != refused.contains(id) { if failed { refused.insert(id) } else { refused.remove(id) } }
        return !failed
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.signature == perchHotkeySignature else { return OSStatus(eventNotHandledErr) }
            let number = id.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated { HotkeyCenter.shared.fire(number) }
            }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    private func fire(_ number: UInt32) {
        guard !paused, let id = ids[number], let entry = entries[id] else { return }
        entry.action()
    }
}

/// A button that shows a key combination and takes a new one when clicked.
struct ShortcutRecorder: View {
    let combo: KeyCombo?
    var width: CGFloat = 104
    let onChange: (KeyCombo?) -> Void
    @ObservedObject private var keys = KeyRecording.shared
    @State private var id = UUID()
    private var recording: Bool { keys.owner == id }

    var body: some View {
        HStack(spacing: 4) {
            Button { recording ? keys.stop(id) : keys.start(id, onChange) } label: {
                Text(recording ? "Type the keys" : combo?.display ?? "Record")
                    .font(.system(size: 12, weight: combo == nil || recording ? .regular : .semibold))
                    .foregroundStyle(recording ? Film.ink : combo == nil ? Film.secondary : Film.ink)
                    .lineLimit(1)
                    .frame(width: width, height: 22)
                    .background(recording ? Film.selected : Film.control, in: Film.shape(Film.Radius.s))
                    .overlay(Film.shape(Film.Radius.s).strokeBorder(recording ? Film.ink : Film.hairline, lineWidth: 1))
                    .animation(Film.ease, value: recording)
                    .contentShape(Film.shape(Film.Radius.s))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(combo.map { "Shortcut " + $0.display } ?? "No shortcut")
            .accessibilityHint("Press to record new keys")
            .help(recording ? "Esc cancels. Delete removes the shortcut." : "Click, then type the new keys")
            if combo != nil, !recording {
                Button { onChange(nil) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(Film.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove the shortcut")
                .help("Remove the shortcut")
            }
        }
        .onDisappear { keys.stop(id) }
    }
}

/// The recording of a key combination under way, one at most: a second recorder ends the first.
/// It also ends when its window is closed or another one is used. A closed window of Perch keeps
/// its views, which hear nothing of it, and no hot key works while a recording goes on.
@MainActor
final class KeyRecording: ObservableObject {
    static let shared = KeyRecording()
    /// The recorder that waits for keys.
    @Published private(set) var owner: UUID?
    private var onChange: ((KeyCombo?) -> Void)?
    private var monitor: Any?
    private var watches: [NSObjectProtocol] = []

    private init() {}

    func start(_ id: UUID, _ onChange: @escaping (KeyCombo?) -> Void) {
        stop()
        owner = id
        self.onChange = onChange
        // The keys that are hot keys now must reach this window while one is being recorded.
        HotkeyCenter.shared.paused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { KeyRecording.shared.take(event) }
            return nil
        }
        let window = NSApp.keyWindow
        watches = [NSWindow.willCloseNotification, NSWindow.didResignKeyNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { KeyRecording.shared.stop() }
            }
        }
    }

    /// Ends the recording, or with an id only the one of that recorder.
    func stop(_ id: UUID? = nil) {
        guard owner != nil, id == nil || id == owner else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        watches.forEach { NotificationCenter.default.removeObserver($0) }
        watches = []
        onChange = nil
        owner = nil
        HotkeyCenter.shared.paused = false
    }

    private func take(_ event: NSEvent) {
        let bare = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        let tell = onChange
        if event.keyCode == 53, bare {
            stop()
        } else if event.keyCode == 51 || event.keyCode == 117, bare {
            stop()
            tell?(nil)
        } else if let made = KeyCombo(event: event) {
            stop()
            tell?(made)
        } else {
            NSSound.beep()
        }
    }
}

// MARK: Key tap

/// Marks the key presses Perch makes itself, so its own taps let them pass untouched.
enum Synthetic {
    static let mark: Int64 = 0x5045_5243

    static func source() -> CGEventSource? {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.userData = mark
        return source
    }

    static func isOurs(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == mark
    }

    /// Presses and lets go of one key.
    static func press(_ code: CGKeyCode, flags: CGEventFlags = [], source: CGEventSource? = Synthetic.source()) {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
            event.flags = flags
            event.post(tap: .cgSessionEventTap)
        }
    }
}

// MARK: Event taps

/// An event tap on a thread of its own. The handler says whether an event is kept from the app
/// in front; it may also change the event before it goes on. Needs the Accessibility permission.
/// Every event tap of Perch is one of these, so the rule in TapGuard holds for all of them.
final class KeyTap: @unchecked Sendable {
    typealias Handler = (CGEventType, CGEvent) -> Bool

    private let lock = NSLock()
    private var port: CFMachPort?
    private var loop: CFRunLoop?
    /// Closed by TapGuard while the feature behind it still counts on it.
    private var suspended = false
    /// Closed by TapGuard only to be made again: the new tap tells the feature that keys went by.
    private var behind = false
    /// True from the start until macOS has told that the tap was off for a moment then.
    private var fresh = false
    private let name: String
    /// Which tap has a key before the others: the one with the higher number. macOS shows it to the tap made
    /// last first, and that would change with every switch that is moved. Esc stops Swoop, whatever else is
    /// on. One key for ⌃⌥⇧⌘ changes keys for all the others. The keys to speak count on every key pressed
    /// with them, and the switcher keeps them all.
    fileprivate let rank: Int
    private let mask: CGEventMask
    private let onMain: Bool
    private let handler: Handler
    /// Called when macOS switched the tap off for a moment, and when TapGuard closed it. Keys went
    /// by unseen, so what the handler remembers about keys that are down is out of date.
    var reset: (() -> Void)?
    /// Called with the key when another tap kept its press, for a handler that counts on every one of them.
    /// It may have been shown that press itself, before the other one had it.
    var unseen: ((UInt16) -> Void)?

    /// - Parameter onMain: serves the tap on the main run loop, for a handler that needs the main
    ///   thread. Such a tap is not told through `reset` that it was closed.
    init(name: String, mask: CGEventMask, onMain: Bool = false, handler: @escaping Handler) {
        self.name = name
        switch name {
        case "perch.swoop": rank = 4
        case "perch.input": rank = 3
        case "perch.dictation", "perch.swoop.talk": rank = 2
        case "perch.switcher": rank = 0
        default: rank = 1
        }
        self.mask = mask
        self.onMain = onMain
        self.handler = handler
    }

    convenience init(name: String, events: [CGEventType], handler: @escaping Handler) {
        self.init(name: name, mask: events.reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1.rawValue }, handler: handler)
    }

    var running: Bool { lock.withLock { port != nil } }

    /// Called on the main thread, like stop().
    @discardableResult
    func start() -> Bool {
        guard !running else { return true }
        guard TapGuard.shared.admits(self), let made = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: keyTapEvent, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        // Off until its thread is ready, so no key press waits on a tap nobody serves yet.
        CGEvent.tapEnable(tap: made, enable: false)
        lock.withLock {
            port = made
            suspended = false
            fresh = true
        }
        guard TapGuard.shared.join(self) else {
            // The permission was taken away in this very moment.
            close()
            return false
        }
        if onMain { return serve(made, on: CFRunLoopGetMain()) }
        let missed: Bool = lock.withLock {
            defer { behind = false }
            return behind
        }
        let thread = Thread { [self] in
            if missed { reset?() }
            guard serve(made, on: CFRunLoopGetCurrent()) else { return }
            CFRunLoopRun()
            // The tap is closed. When its feature did not do that itself, it is told here.
            if lock.withLock({ suspended }) { reset?() }
        }
        thread.name = name
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    /// Puts the tap on its run loop and switches it on. False when it was closed before that.
    private func serve(_ made: CFMachPort, on current: CFRunLoop) -> Bool {
        let wanted: Bool = lock.withLock {
            guard port === made else { return false }
            // The main run loop is not one to stop.
            if !onMain { loop = current }
            return true
        }
        // A port that is already closed gives no source.
        let source: CFRunLoopSource? = CFMachPortCreateRunLoopSource(nil, made, 0)
        guard wanted, let source else { return false }
        CFRunLoopAddSource(current, source, .commonModes)
        CGEvent.tapEnable(tap: made, enable: true)
        return true
    }

    func stop() {
        TapGuard.shared.leave(self)
        lock.withLock {
            suspended = false
            behind = false
        }
        close()
    }

    /// Closes the tap for TapGuard, which starts it again: later, or at once when it is only to be
    /// made anew. On any thread.
    fileprivate func suspend(anew: Bool = false) {
        lock.withLock { if anew { behind = true } else { suspended = true } }
        close()
    }

    /// Switches the tap off and closes its port. Only then does macOS stop waiting for it.
    private func close() {
        let (made, current): (CFMachPort?, CFRunLoop?) = lock.withLock {
            let pair = (port, loop)
            port = nil
            loop = nil
            return pair
        }
        guard let made else { return }
        CGEvent.tapEnable(tap: made, enable: false)
        CFMachPortInvalidate(made)
        if let current { CFRunLoopStop(current) }
    }

    fileprivate func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // The same message comes when Perch switched the tap off itself, to close it or while it started. That
            // is no fall: a tap made anew a few times in a minute would have to rest, and nothing would hold ⌘Q.
            let (ours, first): (Bool, Bool) = lock.withLock {
                // The thread of a tap that is closed has a last look at what came for it.
                guard port != nil, onMain || loop === CFRunLoopGetCurrent() else { return (false, false) }
                guard type == .tapDisabledByUserInput, fresh else { return (true, false) }
                fresh = false
                return (true, true)
            }
            guard ours else { return false }
            // macOS switched the tap off. It goes back on when the rule allows it, and while this
            // object still has it.
            if first || TapGuard.shared.mayWake(self) {
                if let made = lock.withLock({ port }) { CGEvent.tapEnable(tap: made, enable: true) }
                reset?()
            }
            return false
        }
        let kept = handler(type, event)
        if kept, type == .keyDown { TapGuard.shared.kept(UInt16(event.getIntegerValueField(.keyboardEventKeycode)), by: self) }
        return kept
    }
}

private func keyTapEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let info else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<KeyTap>.fromOpaque(info).takeUnretainedValue()
    return tap.receive(type, event) ? nil : Unmanaged.passUnretained(event)
}

/// How often in a row a tap goes back on after macOS switched it off. A slow moment costs it
/// nothing. A tap that falls again and again would hold up every key each time, so it rests, and
/// longer each time. A minute without a fall and all is forgotten.
struct TapPatience {
    static let limit = 5
    static let calm: TimeInterval = 60
    private var falls = 0
    private var rests = 0
    private var last: TimeInterval?

    /// It fell. Nil when it goes on again at once, otherwise the seconds it stays off first.
    mutating func fell(at now: TimeInterval) -> TimeInterval? {
        if let last, now - last > Self.calm {
            falls = 0
            rests = 0
        }
        last = now
        falls += 1
        guard falls > Self.limit else { return nil }
        let rest = min(15 * pow(2, Double(rests)), 240)
        falls = 0
        rests += 1
        // The rest itself is no calm.
        last = now + rest
        return rest
    }
}

/// The one rule for every event tap. A tap stands before the whole Mac: when the Accessibility
/// permission is taken away while one is on, macOS goes on waiting for it with every key, click
/// and move, and throws away what it hands back. No event tells the tap so. That is why the
/// permission itself is watched here for as long as there are taps. Once it is gone all of them
/// are closed at once, and those still wanted are made again when it is back. A tap that macOS
/// switched off goes back on only through here: with the permission, and not without end.
final class TapGuard: @unchecked Sendable {
    static let shared = TapGuard()

    private struct Held {
        let tap: KeyTap
        var patience = TapPatience()
        /// When a tap closed here may start again. Nil while it is not closed.
        var back: TimeInterval?
        /// Counts the taps made: macOS shows a key to the one with the highest number first.
        var turn = 0
    }

    /// Not the main thread, which may itself be waiting for an app that does not answer.
    private let queue = DispatchQueue(label: "perch.taps", qos: .userInteractive)
    private let lock = NSLock()
    private var taps: [ObjectIdentifier: Held] = [:]
    private var turns = 0
    private var gone = false
    /// Until then AXIsProcessTrusted is not asked: a change was announced and may not count yet.
    private var unsettled: TimeInterval = 0
    /// What it said last.
    private var said = false

    // These are used on the queue only.
    private var timer: DispatchSourceTimer?
    private var beat = 0
    /// Looks to come that have to be close ones.
    private var alert = 0
    /// The taps may be from before the permission went and came back.
    private var stale = false

    private init() { queue.async { self.listen() } }

    /// True from the moment the permission was found gone until it is back.
    var revoked: Bool { lock.withLock { gone } }

    /// Whether Perch has the permission. Nobody asks macOS past this: just after a change was
    /// announced it gives the last answer again, see `changed`.
    var allowed: Bool {
        let known: Bool? = lock.withLock { gone ? false : Self.clock < unsettled ? said : nil }
        if let known { return known }
        let now = AXIsProcessTrusted()
        lock.withLock { said = now }
        return now
    }

    private var settled: Bool { lock.withLock { Self.clock >= unsettled } }

    // MARK: What the taps ask

    /// False while a tap may not start: the permission is gone, or the tap has to rest.
    func admits(_ tap: KeyTap) -> Bool {
        lock.withLock { !gone && taps[ObjectIdentifier(tap)]?.back == nil }
    }

    /// A tap was made. False when it has to be closed again.
    func join(_ tap: KeyTap) -> Bool {
        let welcome: Bool = lock.withLock {
            guard !gone else { return false }
            turns += 1
            taps[ObjectIdentifier(tap), default: Held(tap: tap)].turn = turns
            return true
        }
        queue.async { self.tend() }
        // Once all those are there that start together.
        DispatchQueue.main.async { self.lineUp() }
        return welcome
    }

    /// A tap that was just made stands before all others. Those that belong ahead of it are made anew. On the
    /// main thread, each closed and made at once, so hardly a key gets past it.
    private func lineUp() {
        let late: [KeyTap] = lock.withLock {
            let open = taps.values.filter { $0.back == nil }
            let late = open.filter { one in open.contains { $0.tap.rank < one.tap.rank && $0.turn > one.turn } }
            for held in late { taps[ObjectIdentifier(held.tap)]?.back = 0 }
            return Self.inOrder(late)
        }
        for tap in late {
            tap.suspend(anew: true)
            wake(tap)
        }
    }

    /// In the order they are to be made in: the last one has every key first.
    private static func inOrder(_ held: [Held]) -> [KeyTap] {
        held.sorted { ($0.tap.rank, $0.turn) < ($1.tap.rank, $1.turn) }.map(\.tap)
    }

    /// The feature behind a tap has no more use for it.
    func leave(_ tap: KeyTap) {
        let known = lock.withLock { taps.removeValue(forKey: ObjectIdentifier(tap)) != nil }
        if known { queue.async { self.tend() } }
    }

    /// A tap kept a key press, on that tap's thread. The others may never see it.
    func kept(_ code: UInt16, by tap: KeyTap) {
        let others = lock.withLock { taps.values.filter { $0.tap !== tap }.compactMap(\.tap.unseen) }
        for tell in others { tell(code) }
    }

    /// macOS switched a tap off. True when it goes back on at once.
    func mayWake(_ tap: KeyTap) -> Bool {
        guard permitted() else {
            revoke()
            return false
        }
        let now = Self.clock
        let rests: Bool = lock.withLock {
            guard let rest = taps[ObjectIdentifier(tap)]?.patience.fell(at: now) else { return false }
            taps[ObjectIdentifier(tap)]?.back = now + rest
            return true
        }
        if rests { tap.suspend() }
        return !rests && !revoked
    }

    /// Seconds that go on while the Mac sleeps, so a tap that rests then is back in the morning.
    private static var clock: TimeInterval { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000 }

    // MARK: The permission

    /// Whether macOS lets Perch have a tap right now. AXIsProcessTrusted answers from memory, and
    /// after Perch was taken off the list it goes on saying yes. So a tap is asked for and closed
    /// again at once: without the permission macOS gives none. The tap comes first, see `look`.
    private func permitted() -> Bool {
        guard let test = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil
        ) else { return false }
        CGEvent.tapEnable(tap: test, enable: false)
        CFMachPortInvalidate(test)
        return !settled || AXIsProcessTrusted()
    }

    /// The watch runs while there is a tap, or while one may have to come back.
    private func tend() {
        let needed = lock.withLock { gone || !taps.isEmpty }
        guard needed != (timer != nil) else { return }
        guard needed else {
            timer?.cancel()
            timer = nil
            return
        }
        // What was heard before is about taps that are gone, unless it was just now.
        alert = settled ? 0 : 6
        stale = false
        let made = DispatchSource.makeTimerSource(queue: queue)
        made.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        made.setEventHandler { [weak self] in self?.look() }
        timer = made
        made.resume()
    }

    /// The quick look costs next to nothing. A close one asks macOS for a tap, so it comes only
    /// when there is a reason, and now and then in case nobody gave one.
    ///
    /// While the permission is gone there are only close ones, and AXIsProcessTrusted is not asked
    /// before macOS gives a tap again: a no would stay, however long the change takes to count.
    private func look() {
        guard settled else {
            if !revoked, !permitted() { revoke() }
            return
        }
        beat += 1
        let close = alert > 0 || beat % (revoked ? 5 : 15) == 0
        alert = max(alert - 1, 0)
        if revoked {
            if close, permitted() { restore() }
        } else if !AXIsProcessTrusted() || close && !permitted() {
            revoke()
        } else if stale, alert == 0 {
            renew()
        }
        wakeRested()
    }

    /// macOS tells every program that some permission of some app has changed, a little before or
    /// after it counts. So the next looks are close ones too.
    ///
    /// The first answer AXIsProcessTrusted gives after the notice is the one it goes on giving,
    /// until the next notice. Asked before the change counts, it would say no for as long as Perch
    /// runs, with the permission long back. So for a second only a tap is asked for, and only
    /// while there are taps to close: a few times soon, because macOS loses every key until then.
    private func changed(accessibility: Bool) {
        // Also for a tap that starts only now.
        for wait in [0.05, 0.15, 0.4] {
            queue.asyncAfter(deadline: .now() + wait) { if self.timer != nil { self.look() } }
        }
        guard timer != nil else { return }
        alert = 6
        // Off and on again may both fall between two looks.
        if accessibility, !revoked { stale = true }
        look()
    }

    /// At once, so that nobody asks before the queue gets to it.
    private func heard(accessibility: Bool) {
        lock.withLock { unsettled = Self.clock + 1 }
        queue.async { self.changed(accessibility: accessibility) }
    }

    private typealias Register = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<Int32>, DispatchQueue, @escaping @convention(block) (Int32) -> Void) -> UInt32

    /// Two notices: one for a change of Accessibility, one for a change of any permission. Neither
    /// is promised by macOS. Without them the looks of the timer remain.
    private func listen() {
        DispatchQueue.main.async {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: nil) { _ in
                TapGuard.shared.heard(accessibility: true)
            }
        }
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "notify_register_dispatch") else { return }
        var token: Int32 = 0
        _ = unsafeBitCast(symbol, to: Register.self)("com.apple.tcc.access.changed", &token, queue) { [weak self] _ in self?.heard(accessibility: false) }
    }

    /// The permission is gone. Every tap is closed before anything else is done.
    private func revoke() {
        let closing: [KeyTap] = lock.withLock {
            guard !gone else { return [] }
            gone = true
            for id in Array(taps.keys) { taps[id]?.back = 0 }
            return taps.values.map(\.tap)
        }
        for tap in closing { tap.suspend() }
        queue.async { self.tend() }
    }

    private func restore() {
        let back: Bool = lock.withLock {
            defer { gone = false }
            return gone
        }
        // Every tap starts anew now, so none is left from before.
        if back { stale = false }
        tend()
    }

    /// A tap that was on while the permission was gone never works again, not even with the
    /// permission back, and goes on holding everything up. So each open one is made anew.
    private func renew() {
        stale = false
        let open: [KeyTap] = lock.withLock {
            let held = taps.filter { $0.value.back == nil }
            for id in held.keys { taps[id]?.back = 0 }
            return held.values.map(\.tap)
        }
        for tap in open { tap.suspend(anew: true) }
    }

    /// Starts the closed taps whose time has come. The features start and stop theirs on the main
    /// thread, so this does too.
    private func wakeRested() {
        let now = Self.clock
        let due: [KeyTap] = lock.withLock {
            guard !gone else { return [] }
            return Self.inOrder(taps.values.filter { held in held.back.map { $0 <= now } ?? false })
        }
        guard !due.isEmpty else { return }
        DispatchQueue.main.async {
            for tap in due { self.wake(tap) }
        }
    }

    private func wake(_ tap: KeyTap) {
        let id = ObjectIdentifier(tap)
        let wanted: Bool = lock.withLock {
            // Its feature may have let go of it since.
            guard !gone, taps[id]?.back != nil else { return false }
            taps[id]?.back = nil
            return true
        }
        guard wanted, !tap.start() else { return }
        lock.withLock { taps[id]?.back = Self.clock + 15 }
    }
}

/// Keeps the one event tap a feature runs. The tap is made again only when the events it asks
/// for change; `reset` runs when macOS switched it off for a moment and keys went by unseen, and
/// `unseen` when another tap kept a key press.
final class KeyTapSlot {
    private var tap: KeyTap?
    private var events: [CGEventType] = []

    var running: Bool { tap?.running ?? false }

    func apply(wanted: Bool, events wantedEvents: [CGEventType], name: String,
               handle: @escaping KeyTap.Handler, reset: @escaping () -> Void, unseen: ((UInt16) -> Void)? = nil) {
        guard wanted else { stop(); return }
        if tap == nil || events != wantedEvents {
            tap?.stop()
            events = wantedEvents
            let made = KeyTap(name: name, events: wantedEvents, handler: handle)
            made.reset = reset
            made.unseen = unseen
            tap = made
        }
        tap?.start()
    }

    func stop() {
        tap?.stop()
        tap = nil
        events = []
    }
}

// MARK: Permissions

/// Says in one line why a permission is needed, and only then lets macOS ask for it.
@MainActor
enum PermissionAsk {
    /// True when Perch already has Accessibility. Otherwise explains, asks, and returns false:
    /// the grant arrives later, and the feature starts by itself once it is there.
    @discardableResult
    static func accessibility(_ why: String) -> Bool {
        if AX.trusted { return true }
        if explain("Accessibility", why) { AX.prompt() }
        return false
    }

    @discardableResult
    static func screenRecording(_ why: String) -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        if explain("Screen Recording", why + " Perch sees the grant after it restarts.") { PreviewController.shared.requestScreenAccess() }
        return false
    }

    /// System Audio Recording has no way to ask macOS whether it is granted, so this one only
    /// explains. True when the user chose to go on; macOS then asks by itself, the first time
    /// Perch listens.
    @discardableResult
    static func systemAudio(_ why: String) -> Bool {
        explain("System Audio Recording", why)
    }

    /// Full Disk Access can only be switched on by the user in System Settings. True when Perch
    /// has it. Otherwise explains, opens that page when the user goes on, and returns false.
    @discardableResult
    static func fullDiskAccess(_ why: String) -> Bool {
        if FullDiskAccess.granted(home: FileManager.default.homeDirectoryForCurrentUser) { return true }
        if explain("Full Disk Access", why), let url = URL(string: FullDiskAccess.settingsURL) {
            NSWorkspace.shared.open(url)
        }
        return false
    }

    private static func explain(_ permission: String, _ why: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Perch needs " + permission + " for this"
        alert.informativeText = why
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
