import AppKit
import Carbon.HIToolbox
import SwiftUI

// The switches and the keys of the tools that are reached from the menu bar panel: mouse and
// keyboard fixes, window fixes, sound, files, and the utilities. Everything here is off until
// the user turns it on, so none of it takes a key, watches input or asks for a permission by itself.

@MainActor
final class ToolPrefs: ObservableObject {
    static let shared = ToolPrefs()

    // The panel under the menu bar icon
    @AppStorage("panel.enabled") var panel: Bool = true
    @AppStorage("panel.tab") var panelTab: String = "system"
    /// Tabs taken out of the strip, as a list with commas.
    @AppStorage("panel.hidden") var panelHidden: String = ""

    // Keep awake
    @AppStorage("awake.display") var awakeDisplay: Bool = true

    // Windows
    @AppStorage("windows.quitOnClose") var quitOnClose: Bool = false
    @AppStorage("windows.maximize") var maximize: Bool = false
    @AppStorage("windows.dockMinimize") var dockMinimize: Bool = false
    @AppStorage("windows.dockCycle") var dockCycle: Bool = false
    @AppStorage("windows.focusFollows") var focusFollows: Bool = false
    @AppStorage("windows.focusDelay") var focusDelay: Double = 0.2
    /// Bundle identifiers of apps the window fixes never touch, one on a line.
    @AppStorage("windows.leaveAlone") var leaveAlone: String = ""

    // Mouse
    @AppStorage("mouse.invert") var scrollInvert: Bool = false
    @AppStorage("mouse.sideways") var scrollSideways: Bool = false
    /// "option", "control", "command" or "shift".
    @AppStorage("mouse.sidewaysKey") var scrollSidewaysKey: String = "option"
    @AppStorage("mouse.smooth") var scrollSmooth: Bool = false
    @AppStorage("mouse.linear") var scrollLinear: Bool = false
    @AppStorage("mouse.lines") var scrollLines: Double = 3
    @AppStorage("mouse.sideButtons") var sideButtons: Bool = false
    @AppStorage("mouse.buttonKeys") var buttonKeys: Bool = false
    @AppStorage("mouse.clickFilter") var clickFilter: Bool = false
    /// Milliseconds.
    @AppStorage("mouse.clickGap") var clickGap: Double = 40

    // Keyboard
    @AppStorage("keys.debounce") var keyDebounce: Bool = false
    /// Milliseconds.
    @AppStorage("keys.debounceGap") var keyDebounceGap: Double = 30
    @AppStorage("keys.super") var superKey: Bool = false
    /// "capsLock", "rightCommand", "rightOption" or "rightControl".
    @AppStorage("keys.superKey") var superKeyChoice: String = "capsLock"
    /// Carbon modifier bits, as KeyCombo has them.
    @AppStorage("keys.superMods") var superMods: Int = Int(KeyCombo.allModifiers)
    @AppStorage("keys.quitHold") var quitHold: Bool = false
    @AppStorage("keys.closeHold") var closeHold: Bool = false
    @AppStorage("keys.holdTime") var holdTime: Double = 0.7

    // Clipboard and files
    @AppStorage("files.pastePlain") var pastePlain: Bool = false
    @AppStorage("files.cleanURL") var cleanURL: Bool = false
    @AppStorage("files.renameKey") var renameKey: Bool = false
    @AppStorage("files.dmgInstall") var dmgInstall: Bool = false
    @AppStorage("files.dmgTrash") var dmgTrash: Bool = true
    @AppStorage("files.clearClipboard") var clearClipboard: Bool = false
    /// Minutes.
    @AppStorage("files.clearAfter") var clearAfter: Double = 10

    // Sound
    @AppStorage("sound.mixer") var mixer: Bool = false
    @AppStorage("sound.outputKey") var outputKey: Bool = false
    @AppStorage("sound.priority") var devicePriority: Bool = false
    @AppStorage("sound.micKey") var micKey: Bool = false
    @AppStorage("sound.musicBlock") var musicBlock: Bool = false

    // Energy
    @AppStorage("energy.bluetoothSleep") var bluetoothSleep: Bool = false

    // Tools that wait on a key
    @AppStorage("tools.quickPanel") var quickPanel: Bool = false
    @AppStorage("tools.radial") var radial: Bool = false
    @AppStorage("tools.colorKey") var colorKey: Bool = false
    @AppStorage("tools.scratchKey") var scratchKey: Bool = false
    @AppStorage("tools.cameraKey") var cameraKey: Bool = false
    /// Tool ids in the quick panel and on the radial menu, with commas.
    @AppStorage("tools.favorites") var favorites: String = "color,grab,shot,scratch,awake,camera,clean,processes"

    // Monitor
    @AppStorage("monitor.readouts") var readouts: Bool = false
    @AppStorage("monitor.readoutKinds") var readoutKinds: String = "cpu,memory"
    @AppStorage("monitor.alerts") var alerts: Bool = false
    @AppStorage("monitor.alertCPU") var alertCPU: Double = 90
    @AppStorage("monitor.alertTemp") var alertTemp: Double = 95
    @AppStorage("monitor.alertDisk") var alertDisk: Double = 10

    private init() {}

    /// A stored list with one entry on a line, or with commas.
    static func list(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "\n" || $0 == "," }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var leaveAloneIDs: Set<String> { Set(Self.list(leaveAlone)) }
}

// MARK: Keys

/// The key of each tool that has one. A key the user never changed is the one in defaults; a key
/// the user removed stays removed.
@MainActor
enum ToolKeys {
    private struct Saved: Codable {
        var keys: [String: KeyCombo] = [:]
        var cleared: [String] = []
    }

    static let standard: [String: KeyCombo] = [
        "pastePlain": KeyCombo(kVK_ANSI_V, KeyCombo.command | KeyCombo.option | KeyCombo.shift),
        "rename": KeyCombo(kVK_F2, 0),
        "output": KeyCombo(kVK_ANSI_O, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "mic": KeyCombo(kVK_ANSI_M, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "quickPanel": KeyCombo(kVK_ANSI_V, KeyCombo.control | KeyCombo.command),
        "radial": KeyCombo(kVK_ANSI_R, KeyCombo.control | KeyCombo.option),
        "color": KeyCombo(kVK_ANSI_C, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "scratch": KeyCombo(kVK_ANSI_N, KeyCombo.control | KeyCombo.option | KeyCombo.command),
    ]

    private static var saved: Saved = {
        guard let data = UserDefaults.standard.data(forKey: "tools.keys"), let made = try? JSONDecoder().decode(Saved.self, from: data) else { return Saved() }
        return made
    }()

    static func combo(_ id: String) -> KeyCombo? {
        if let own = saved.keys[id] { return own }
        return saved.cleared.contains(id) ? nil : standard[id]
    }

    static func set(_ id: String, _ combo: KeyCombo?) {
        saved.keys[id] = combo
        saved.cleared.removeAll { $0 == id }
        if combo == nil { saved.cleared.append(id) }
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "tools.keys") }
        Tools.applyAll()
    }

    /// The key as text, for a row in the panel. Empty when there is none.
    static func display(_ id: String) -> String { combo(id)?.display ?? "" }
}

/// The keys the extra mouse buttons press. Button 2 is the wheel's own click, 3 and 4 are the
/// side buttons; 100 and 101 are the wheel pushed left and right.
@MainActor
enum MouseButtons {
    static let slots: [(id: Int, title: String)] = [
        (2, "Middle button"), (3, "Button 4 (back)"), (4, "Button 5 (forward)"), (5, "Button 6"), (6, "Button 7"),
        (100, "Wheel pushed left"), (101, "Wheel pushed right"),
    ]

    private static var saved: [String: KeyCombo] = {
        guard let data = UserDefaults.standard.data(forKey: "mouse.buttonMap"), let made = try? JSONDecoder().decode([String: KeyCombo].self, from: data) else { return [:] }
        return made
    }()

    static func combo(_ slot: Int) -> KeyCombo? { saved[String(slot)] }

    static func set(_ slot: Int, _ combo: KeyCombo?) {
        saved[String(slot)] = combo
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: "mouse.buttonMap") }
        InputTweaks.shared.apply()
    }

    static func map() -> [Int: KeyCombo] {
        var out: [Int: KeyCombo] = [:]
        for (key, combo) in saved { if let slot = Int(key) { out[slot] = combo } }
        return out
    }
}
