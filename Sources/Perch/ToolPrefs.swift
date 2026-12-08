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

    // Finder
    @AppStorage("finder.returnOpens") var finderReturnOpens: Bool = false
    @AppStorage("finder.deleteTrash") var finderDeleteTrash: Bool = false
    @AppStorage("finder.deleteBack") var finderDeleteBack: Bool = false
    @AppStorage("finder.escUp") var finderEscUp: Bool = false
    @AppStorage("finder.pasteAsFile") var finderPasteAsFile: Bool = false
    @AppStorage("finder.reopenTab") var finderReopenTab: Bool = false
    @AppStorage("finder.middleClick") var finderMiddleClick: Bool = false
    @AppStorage("finder.fitColumns") var finderFitColumns: Bool = false
    /// Columns are fitted each time a folder opens in column view, not only on the key.
    @AppStorage("finder.fitAuto") var finderFitAuto: Bool = false
    @AppStorage("finder.newWindow") var finderNewWindow: Bool = false
    @AppStorage("finder.quitCloses") var finderQuitCloses: Bool = false
    @AppStorage("finder.visor") var finderVisor: Bool = false
    @AppStorage("finder.terminalVisor") var terminalVisor: Bool = false
    /// The bundle ID of the terminal app the terminal key shows and hides.
    @AppStorage("finder.terminalApp") var terminalApp: String = "com.apple.Terminal"
    @AppStorage("finder.invert") var finderInvert: Bool = false
    @AppStorage("finder.moveCopy") var finderMoveCopy: Bool = false
    @AppStorage("finder.sidebarSpacers") var finderSidebarSpacers: Bool = false
    @AppStorage("finder.spacerCount") var finderSpacerCount: Double = 2

    // More for windows
    @AppStorage("windows.unminimize") var unminimizeOnActivate: Bool = false
    /// True brings back every minimized window of the app, false only the one minimized last.
    @AppStorage("windows.unminimizeAll") var unminimizeAll: Bool = true
    @AppStorage("windows.yellowHides") var yellowHides: Bool = false
    @AppStorage("windows.redHides") var redHides: Bool = false
    /// Bundle IDs whose red button hides the app when it closes the last window, one on a line.
    @AppStorage("windows.redHidesApps") var redHidesApps: String = ""
    @AppStorage("windows.redBlocked") var redBlocked: Bool = false
    /// Bundle IDs whose red button does nothing without ⌥, one on a line.
    @AppStorage("windows.redBlockedApps") var redBlockedApps: String = ""
    @AppStorage("windows.poof") var poof: Bool = false
    @AppStorage("windows.modifierDrag") var modifierDrag: Bool = false
    /// Carbon modifier bits, as KeyCombo has them.
    @AppStorage("windows.dragMods") var dragMods: Int = Int(KeyCombo.control | KeyCombo.option)
    @AppStorage("windows.dragRaise") var dragRaise: Bool = true
    @AppStorage("windows.missionControlKeys") var missionControlKeys: Bool = false

    // Perch's dock
    @AppStorage("windows.dockMiddle") var dockMiddle: Bool = false
    /// "minimize", "cycle" or "quit".
    @AppStorage("windows.dockMiddleAction") var dockMiddleAction: String = "quit"
    @AppStorage("windows.dockShiftNew") var dockShiftNew: Bool = false
    @AppStorage("windows.dockFolderReveal") var dockFolderReveal: Bool = false
    @AppStorage("windows.dockFinderAlt") var dockFinderAlt: Bool = false
    /// The path of the file manager that a click on Finder's tile opens instead.
    @AppStorage("windows.dockFinderApp") var dockFinderApp: String = ""

    // Apps
    @AppStorage("apps.autoQuit") var autoQuit: Bool = false
    /// The rules, as JSON: AutoQuitRule.
    @AppStorage("apps.autoQuitRules") var autoQuitRules: String = ""
    /// Bundle IDs that Quit All leaves open, one on a line.
    @AppStorage("apps.quitExclude") var quitExclude: String = ""
    @AppStorage("apps.dmgLicense") var dmgLicense: Bool = false

    // More for the keyboard
    @AppStorage("keys.doubleTap") var quitDoubleTap: Bool = false
    @AppStorage("keys.shiftGuard") var quitShift: Bool = false
    @AppStorage("keys.capsNoDelay") var capsNoDelay: Bool = false
    @AppStorage("keys.sounds") var shortcutSounds: Bool = false
    @AppStorage("keys.soundName") var shortcutSoundName: String = "Tink"
    @AppStorage("keys.fineSteps") var fineSteps: Bool = false
    /// 0.25 or 0.5 of a step.
    @AppStorage("keys.fineStep") var fineStep: Double = 0.25
    @AppStorage("keys.keyboardLight") var keyboardLightKeys: Bool = false

    // Screen
    @AppStorage("screen.translateKey") var translateKey: Bool = false
    @AppStorage("screen.qrKey") var qrKey: Bool = false

    // More for sound
    @AppStorage("sound.mediaTarget") var mediaKeysTarget: Bool = false
    /// "music", "spotify" or "podcasts".
    @AppStorage("sound.mediaApp") var mediaApp: String = "music"
    @AppStorage("sound.muteTyping") var muteWhileTyping: Bool = false
    /// Seconds after the last key before the microphone comes back.
    @AppStorage("sound.muteTypingDelay") var muteTypingDelay: Double = 0.8
    @AppStorage("sound.volumeCap") var volumeCapOnWake: Bool = false
    @AppStorage("sound.volumeCapLevel") var volumeCapLevel: Double = 40
    @AppStorage("sound.inputKey") var inputKey: Bool = false
    @AppStorage("sound.muteQuickLook") var muteQuickLook: Bool = false

    // Screenshots
    @AppStorage("shots.autoEdit") var shotsAutoEdit: Bool = false
    @AppStorage("shots.pointer") var shotsPointer: Bool = false
    @AppStorage("shots.archive") var shotsArchive: Bool = false
    @AppStorage("shots.archiveDays") var shotsArchiveDays: Double = 14
    /// "editor", "quicklook" or "app".
    @AppStorage("shots.openLatest") var shotsOpenLatest: String = "editor"

    // More for the clipboard
    @AppStorage("files.clearOnLock") var clearOnLock: Bool = false
    @AppStorage("files.noUniversalClipboard") var noUniversalClipboard: Bool = false

    // More for the mouse and trackpad
    @AppStorage("mouse.centerOnWake") var centerOnWake: Bool = false
    @AppStorage("mouse.autoHide") var autoHidePointer: Bool = false
    /// Seconds without a move before the pointer hides.
    @AppStorage("mouse.autoHideAfter") var autoHideAfter: Double = 3
    @AppStorage("mouse.trackpadMiddle") var trackpadMiddle: Bool = false
    @AppStorage("mouse.middleFingers") var middleFingers: Double = 3
    @AppStorage("mouse.trackpadEdges") var trackpadEdges: Bool = false

    // Notifications
    @AppStorage("notify.hideShortcutsBanners") var hideShortcutsBanners: Bool = false

    // AirDrop and Downloads
    @AppStorage("files.airdropMove") var airdropMove: Bool = false
    /// Empty means a folder named AirDrop in the home folder.
    @AppStorage("files.airdropFolder") var airdropFolder: String = ""
    @AppStorage("files.airdropNoFinder") var airdropNoFinder: Bool = false
    @AppStorage("files.airdropTarget") var airdropTarget: Bool = false
    @AppStorage("files.airdropDevice") var airdropDevice: String = ""
    @AppStorage("files.downloadsArchive") var downloadsArchive: Bool = false
    @AppStorage("files.downloadsDays") var downloadsDays: Double = 30
    @AppStorage("files.downloadsLowercase") var downloadsLowercase: Bool = false
    @AppStorage("files.icsOpen") var icsAutoOpen: Bool = false
    @AppStorage("files.icsStripAlarms") var icsStripAlarms: Bool = false

    // System
    @AppStorage("system.accentColors") var accentColors: Bool = false
    /// The enclosure color the hidden accent set follows, as macOS numbers them.
    @AppStorage("system.accentSet") var accentSet: Int = 3
    @AppStorage("system.noTextClippings") var noTextClippings: Bool = false

    // Apple apps
    @AppStorage("apps.safariDeleteNav") var safariDeleteNav: Bool = false
    @AppStorage("apps.textEditBlank") var textEditBlank: Bool = false
    @AppStorage("apps.mapsLanguage") var mapsLanguage: Bool = false
    @AppStorage("apps.mapsLanguageCode") var mapsLanguageCode: String = "en"

    // Tools that wait on a key
    @AppStorage("tools.quickPanel") var quickPanel: Bool = false
    @AppStorage("tools.radial") var radial: Bool = false
    @AppStorage("tools.colorKey") var colorKey: Bool = false
    @AppStorage("tools.scratchKey") var scratchKey: Bool = false
    @AppStorage("tools.cameraKey") var cameraKey: Bool = false
    @AppStorage("tools.tallyKey") var tallyKey: Bool = false

    // Tally
    @AppStorage("tally.enabled") var tally: Bool = true
    @AppStorage("tally.floating") var tallyFloating: Bool = false
    @AppStorage("tally.total") var tallyTotal: Bool = true
    @AppStorage("tally.dividers") var tallyDividers: Bool = true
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
        "tally": KeyCombo(kVK_ANSI_K, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "finderVisor": KeyCombo(kVK_ANSI_F, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "terminalVisor": KeyCombo(kVK_ANSI_Grave, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "invert": KeyCombo(kVK_ANSI_A, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "moveTo": KeyCombo(kVK_ANSI_M, KeyCombo.control | KeyCombo.option | KeyCombo.shift),
        "copyTo": KeyCombo(kVK_ANSI_C, KeyCombo.control | KeyCombo.option | KeyCombo.shift),
        "fitColumns": KeyCombo(kVK_ANSI_Equal, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "translate": KeyCombo(kVK_ANSI_L, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "qr": KeyCombo(kVK_ANSI_B, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "input": KeyCombo(kVK_ANSI_I, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "lightUp": KeyCombo(kVK_ANSI_RightBracket, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "lightDown": KeyCombo(kVK_ANSI_LeftBracket, KeyCombo.control | KeyCombo.option | KeyCombo.command),
        "hidePointer": KeyCombo(kVK_ANSI_P, KeyCombo.control | KeyCombo.option | KeyCombo.command),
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
