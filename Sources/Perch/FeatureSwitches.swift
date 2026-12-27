import AppKit
import SwiftUI

// Every part of Perch that can be switched off, as one list. The Features pane shows all of it.
// The other panes show single switches from the list with FeatureToggle, so what a switch says
// and what it does are written once, here.

/// One part of Perch with an on and an off.
struct FeatureSwitch: Identifiable {
    let id: String
    let title: String
    /// The switch that must be on before this one does anything.
    var needs: String?
    /// What macOS must allow before it does anything (FeaturePermissions.swift).
    var permissions: () -> [FeaturePermission] = { [] }
    /// True while the switch cannot move, such as the last tab left in the panel.
    var locked: () -> Bool = { false }
    let isOn: () -> Bool
    let set: (Bool) -> Void
}

struct FeatureGroup: Identifiable {
    let id: String
    let title: String
    let switches: [FeatureSwitch]
}

/// What has to happen after a switch moves. The panes call these too.
@MainActor
enum FeatureEffects {
    static func notch() {
        NotchController.shared.apply()
        NoticeCenter.shared.apply()
        ClipboardService.shared.apply()
    }

    static func ring(_ on: Bool) {
        if on { PermissionAsk.accessibility("The window ring moves and sizes the windows of other apps, and macOS allows that only with Accessibility.") }
        WindowRing.shared.apply()
    }

    static func launcher(_ on: Bool) {
        Launcher.shared.apply()
        // Switching it off closes it once, then the panel's button can still open it.
        if !on { Launcher.shared.hide() }
        if on { Launcher.shared.showGuideIfNeeded() }
    }

    static func snippets(_ on: Bool) {
        if on { PermissionAsk.accessibility("To replace a trigger as you type it, Perch has to see the keys and type the text, and macOS allows that only with Accessibility.") }
        SnippetExpander.shared.apply()
    }

    static func shots(_ on: Bool) {
        Screenshotter.shared.apply()
        guard on else { return }
        PermissionAsk.screenRecording("A screenshot is a picture of the screen, and macOS lets an app take one only with Screen Recording.")
        if Screenshotter.shared.systemHoldsAKey { Screenshotter.shared.showGuide() }
    }

    static func finderCut(_ on: Bool) {
        if on { PermissionAsk.accessibility("To turn ⌘X and ⌘V into a move, Perch has to see those keys while Finder is in front, and macOS allows that only with Accessibility.") }
        FinderCut.shared.apply()
    }
}

@MainActor
enum FeatureCatalog {
    static let groups: [FeatureGroup] = [dock, notch, daylight, notices, clipboard, music, windows, launcher, dictation, swoop, tally, system, phone, perch] + ToolCatalog.groups

    private static let index: [String: FeatureSwitch] = {
        var out: [String: FeatureSwitch] = [:]
        for feature in groups.flatMap({ $0.switches }) { out[feature.id] = feature }
        return out
    }()

    static func feature(_ id: String) -> FeatureSwitch? { index[id] }

    /// False while a switch this one depends on is off.
    static func reachable(_ feature: FeatureSwitch) -> Bool {
        guard let needs = feature.needs, let parent = index[needs] else { return true }
        return parent.isOn() && reachable(parent)
    }

    static var count: (on: Int, all: Int) {
        let all = groups.flatMap { $0.switches }
        // A switch under a part that is off counts as off: it does nothing until the part is on.
        return (all.filter { $0.isOn() && reachable($0) }.count, all.count)
    }

    // MARK: Dock

    private static let dock = FeatureGroup(id: "dock", title: "Dock", switches: [
        FeatureSwitch(
            id: "dock", title: "Perch dock",
            isOn: { Prefs.shared.dockEnabled },
            set: { AppDelegate.shared?.setDockEnabled($0) }
        ),
        FeatureSwitch(
            id: "dock.hideSystem", title: "Hide the system Dock", needs: "dock",
            isOn: { Prefs.shared.hideNativeDock },
            set: { AppDelegate.shared?.setNativeDockHidden($0) }
        ),
        FeatureSwitch(
            id: "dock.magnify", title: "Magnification", needs: "dock",
            isOn: { Prefs.shared.magnify },
            set: { Prefs.shared.magnify = $0 }
        ),
        FeatureSwitch(
            id: "dock.indicators", title: "Dots under open apps", needs: "dock",
            isOn: { Prefs.shared.indicators },
            set: { Prefs.shared.indicators = $0 }
        ),
        FeatureSwitch(
            id: "dock.running", title: "Open apps that are not in the dock", needs: "dock",
            isOn: { Prefs.shared.showRunning },
            set: {
                Prefs.shared.showRunning = $0
                DockModel.shared.rebuild()
            }
        ),
        FeatureSwitch(
            id: "dock.previews", title: "Window previews", needs: "dock", permissions: { [.screenRecording] },
            isOn: { Prefs.shared.previews },
            set: { Prefs.shared.previews = $0 }
        ),
        FeatureSwitch(
            id: "dock.cards", title: "Widgets that open into cards", needs: "dock",
            isOn: { Prefs.shared.hoverCards },
            set: {
                Prefs.shared.hoverCards = $0
                if !$0 { HoverCards.shared.close() }
            }
        ),
        FeatureSwitch(
            id: "icons", title: "Custom icons",
            isOn: { IconStudio.shared.enabled },
            set: { IconStudio.shared.enabled = $0 }
        ),
        FeatureSwitch(
            id: "icons.motion", title: "Play animated icons under the pointer", needs: "icons",
            isOn: { IconStudio.shared.motion },
            set: { IconStudio.shared.motion = $0 }
        ),
        FeatureSwitch(
            id: "icons.assistants", title: "Let assistants change icons", needs: "icons",
            isOn: { AssistantDoor.shared.isOpen },
            set: { AssistantDoor.shared.isOpen = $0 }
        ),
        FeatureSwitch(
            id: "dock.perDisplay", title: "A dock on every display", needs: "dock",
            isOn: { Prefs.shared.perDisplay },
            set: {
                Prefs.shared.perDisplay = $0
                SecondaryDocks.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "dock.spaces", title: "Space switcher", needs: "dock",
            isOn: { Prefs.shared.showSpaces },
            set: { Prefs.shared.showSpaces = $0 }
        ),
        FeatureSwitch(
            id: "dock.spaceKeys", title: "Keys that switch Spaces",
            isOn: { Prefs.shared.spaceKeys != .off },
            set: { on in
                let prefs = Prefs.shared
                if on {
                    // The keys that were chosen before the switch went off, or the standard ones.
                    let last = UserDefaults.standard.string(forKey: "spaceKeys.last").flatMap { SpaceKeys(rawValue: $0) }
                    prefs.spaceKeys = last == nil || last == .off ? .controlCommand : last!
                } else {
                    UserDefaults.standard.set(prefs.spaceKeys.rawValue, forKey: "spaceKeys.last")
                    prefs.spaceKeys = .off
                }
                Hotkeys.shared.apply(prefs.spaceKeys)
            }
        ),
    ])

    // MARK: Notch panel

    private static func tab(_ tab: NotchTab) -> FeatureSwitch {
        FeatureSwitch(
            id: "notch.tab." + tab.rawValue, title: tab.title + " tab", needs: "notch",
            permissions: { tab == .calendar ? [.calendar] : [] },
            locked: { NotchPrefs.shared.shows(tab) && NotchPrefs.shared.tabs.count == 1 },
            isOn: { NotchPrefs.shared.shows(tab) },
            set: { NotchPrefs.shared.setTab(tab, shown: $0) }
        )
    }

    private static let notch = FeatureGroup(id: "notch", title: "Notch Panel", switches: [
        FeatureSwitch(
            id: "notch", title: "Notch panel",
            isOn: { NotchPrefs.shared.enabled },
            set: {
                NotchPrefs.shared.enabled = $0
                FeatureEffects.notch()
            }
        ),
        tab(.home),
        tab(.live),
        tab(.calendar),
        tab(.shelf),
        tab(.clips),
        tab(.timer),
        FeatureSwitch(
            id: "notch.music", title: "Music beside the pill", needs: "notch", permissions: { [.players] },
            isOn: { NotchPrefs.shared.showMusic },
            set: {
                NotchPrefs.shared.showMusic = $0
                NotchController.shared.rebuild()
            }
        ),
        FeatureSwitch(
            id: "notch.timer", title: "Timers beside the pill", needs: "notch",
            isOn: { NotchPrefs.shared.showTimer },
            set: { NotchPrefs.shared.showTimer = $0 }
        ),
        FeatureSwitch(
            id: "notch.claude", title: "Claude Code sessions", needs: "notch",
            isOn: { NotchPrefs.shared.showClaude },
            set: {
                NotchPrefs.shared.showClaude = $0
                NotchController.shared.rebuild()
            }
        ),
    ])

    // MARK: Daylight

    private static let daylight = FeatureGroup(id: "daylight", title: "Daylight", switches: [
        FeatureSwitch(
            id: "daylight", title: "Daylight",
            isOn: { Daylight.shared.settings.enabled },
            set: { Daylight.shared.settings.enabled = $0 }
        ),
        FeatureSwitch(
            id: "daylight.menuBar", title: "Readout in the menu bar", needs: "daylight",
            isOn: { Daylight.shared.settings.menuBar },
            set: { Daylight.shared.settings.menuBar = $0 }
        ),
        FeatureSwitch(
            id: "daylight.notch", title: "Chip beside the notch", needs: "daylight",
            isOn: { NotchPrefs.shared.showDaylight },
            set: { NotchPrefs.shared.showDaylight = $0 }
        ),
        FeatureSwitch(
            id: "daylight.notice", title: "Notice when a range ends", needs: "daylight",
            isOn: { Daylight.shared.settings.noticeAtEnd },
            set: { Daylight.shared.settings.noticeAtEnd = $0 }
        ),
    ])

    // MARK: Notices

    private static func notice(_ id: String, _ title: String, _ isOn: @escaping () -> Bool, _ set: @escaping (Bool) -> Void) -> FeatureSwitch {
        FeatureSwitch(id: "notice." + id, title: title, needs: "notch", isOn: isOn, set: {
            set($0)
            NoticeCenter.shared.apply()
        })
    }

    private static let notices = FeatureGroup(id: "notices", title: "Notices", switches: [
        notice("power", "Power", { NotchPrefs.shared.noticePower }, { NotchPrefs.shared.noticePower = $0 }),
        notice("audio", "Bluetooth headphones", { NotchPrefs.shared.noticeAudio }, { NotchPrefs.shared.noticeAudio = $0 }),
        notice("downloads", "Finished downloads", { NotchPrefs.shared.noticeDownloads }, { NotchPrefs.shared.noticeDownloads = $0 }),
        // Perch Cleaner's look for app updates once a week.
        FeatureSwitch(
            id: "cleaner.weeklyUpdates", title: "App updates, once a week",
            isOn: { CleanerPrefs.weeklyUpdates },
            set: {
                CleanerPrefs.weeklyUpdates = $0
                AppUpdater.shared.applyWeekly()
            }
        ),
    ])

    // MARK: Clipboard

    private static let clipboard = FeatureGroup(id: "clipboard", title: "Clipboard", switches: [
        FeatureSwitch(
            id: "clips", title: "Clipboard history", needs: "notch",
            isOn: { NotchPrefs.shared.clipsEnabled },
            set: {
                NotchPrefs.shared.clipsEnabled = $0
                ClipboardService.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "clips.screenshots", title: "Collect new screenshots", needs: "clips",
            isOn: { NotchPrefs.shared.clipsScreenshots },
            set: {
                NotchPrefs.shared.clipsScreenshots = $0
                ClipboardService.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "clips.copyScreenshots", title: "Copy new screenshots",
            isOn: { NotchPrefs.shared.copyScreenshots },
            set: {
                NotchPrefs.shared.copyScreenshots = $0
                ClipboardService.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "clips.links", title: "Titles and pictures for copied links", needs: "clips",
            isOn: { NotchPrefs.shared.linkPreviews },
            set: { NotchPrefs.shared.linkPreviews = $0 }
        ),
        FeatureSwitch(
            id: "clips.grabKey", title: "Text from the screen on ⌃⌥⌘T", permissions: { [.screenRecording] },
            isOn: { NotchPrefs.shared.grabKey },
            set: {
                NotchPrefs.shared.grabKey = $0
                TextGrab.shared.apply()
            }
        ),
    ])

    // MARK: Music

    private static let music = FeatureGroup(id: "music", title: "Music", switches: [
        FeatureSwitch(
            id: "music.lockScreen", title: "Music on the lock screen", permissions: { [.players] },
            isOn: { LockScreenMusic.shared.enabled },
            set: { LockScreenMusic.shared.setEnabled($0) }
        ),
        FeatureSwitch(
            id: "music.songTheme", title: "Colors from the album art", permissions: { [.players] },
            isOn: { SongTheme.on },
            set: {
                UserDefaults.standard.set($0, forKey: "music.songTheme")
                SongTheme.shared.update()
            }
        ),
        FeatureSwitch(
            id: "music.log", title: "Listening log", permissions: { [.players] },
            isOn: { NotchPrefs.shared.listeningLog },
            set: { NotchPrefs.shared.listeningLog = $0 }
        ),
    ])

    // MARK: Windows and keys

    private static let windows = FeatureGroup(id: "windows", title: "Windows and Keys", switches: [
        FeatureSwitch(
            id: "switcher", title: "Windows on ⌘ Tab", permissions: { [.accessibility] },
            isOn: { Prefs.shared.switcher },
            set: {
                Prefs.shared.switcher = $0
                WindowSwitcher.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "ring", title: "Window ring", permissions: { [.accessibility] },
            isOn: { SystemPrefs.shared.windowRing },
            set: {
                SystemPrefs.shared.windowRing = $0
                FeatureEffects.ring($0)
            }
        ),
        FeatureSwitch(
            id: "tiling.drag", title: "Snap a window dragged to an edge", needs: "ring",
            isOn: { SystemPrefs.shared.tilingDrag },
            set: {
                SystemPrefs.shared.tilingDrag = $0
                WindowDragSnap.shared.sync()
            }
        ),
        FeatureSwitch(
            id: "tiling.animate", title: "Glide windows into place", needs: "ring",
            isOn: { SystemPrefs.shared.tilingAnimate },
            set: { SystemPrefs.shared.tilingAnimate = $0 }
        ),
        FeatureSwitch(
            id: "shortcuts", title: "Custom shortcuts",
            isOn: { SystemPrefs.shared.shortcuts },
            set: {
                SystemPrefs.shared.shortcuts = $0
                CustomShortcuts.shared.apply()
            }
        ),
    ])

    // MARK: Launcher

    private static let launcher = FeatureGroup(id: "launcher", title: "Launcher", switches: [
        FeatureSwitch(
            id: "launcher", title: "Launcher",
            isOn: { SystemPrefs.shared.launcher },
            set: {
                SystemPrefs.shared.launcher = $0
                FeatureEffects.launcher($0)
            }
        ),
        FeatureSwitch(
            id: "launcher.clipboard", title: "Clipboard history in the launcher", needs: "launcher",
            isOn: { SystemPrefs.shared.launcherClipboard },
            set: { SystemPrefs.shared.launcherClipboard = $0 }
        ),
        FeatureSwitch(
            id: "launcher.ai", title: "AI answers", needs: "launcher",
            isOn: { SystemPrefs.shared.aiAnswers },
            set: { SystemPrefs.shared.aiAnswers = $0 }
        ),
        FeatureSwitch(
            id: "snippets", title: "Snippets", permissions: { [.accessibility] },
            isOn: { SystemPrefs.shared.snippets },
            set: {
                SystemPrefs.shared.snippets = $0
                FeatureEffects.snippets($0)
            }
        ),
    ] + launcherCommands)

    /// The commands of the launcher that have a list or a window of their own.
    private static let launcherCommands: [FeatureSwitch] = LauncherPage.allCases.filter { $0 != .clipboard && $0 != .notes }.map { page in
        FeatureSwitch(
            id: "launcher.page." + page.rawValue, title: page.title, needs: "launcher",
            permissions: { permissions(of: page) },
            isOn: { LauncherStore.shared.isOn(page) },
            set: { Launcher.shared.setCommand("page." + page.rawValue, on: $0) }
        )
    } + [
        FeatureSwitch(
            id: "launcher.notes", title: "Floating notes", needs: "launcher",
            isOn: { LauncherStore.shared.isOn("notes") },
            set: { Launcher.shared.setCommand("notes", on: $0) }
        ),
        FeatureSwitch(
            id: "launcher.windows", title: "Window commands in the launcher", needs: "launcher", permissions: { [.accessibility] },
            isOn: { LauncherStore.shared.isOn("windows.manage") },
            set: { Launcher.shared.setCommand("windows.manage", on: $0) }
        ),
        FeatureSwitch(
            id: "launcher.ai.commands", title: "AI commands on selected text", needs: "launcher.ai", permissions: { [.accessibility] },
            isOn: { LauncherStore.shared.isOn("ai.commands") },
            set: { Launcher.shared.setCommand("ai.commands", on: $0) }
        ),
        FeatureSwitch(
            id: "launcher.utilities", title: "Timer, generators, ports and text tools", needs: "launcher",
            isOn: { LauncherStore.shared.isOn(LauncherUtilities.switchID) },
            set: { Launcher.shared.setCommand(LauncherUtilities.switchID, on: $0) }
        ),
        FeatureSwitch(
            id: "launcher.ai.control", title: "AI can act on this Mac", needs: "launcher.ai",
            isOn: { LauncherStore.shared.isOn("ai.control") },
            set: { Launcher.shared.setCommand("ai.control", on: $0) }
        ),
        FeatureSwitch(
            id: "launcher.ai.noask", title: "Do everything without asking", needs: "launcher.ai.control",
            isOn: { !LauncherStore.shared.isOn("ai.asks") },
            set: { Launcher.shared.setCommand("ai.asks", on: !$0) }
        ),
    ]

    private static func permissions(of page: LauncherPage) -> [FeaturePermission] {
        switch page {
        case .menu: return [.accessibility]
        case .schedule: return [.calendar]
        default: return []
        }
    }

    // MARK: Screenshots and Finder

    private static let system = FeatureGroup(id: "system", title: "Screenshots and Finder", switches: [
        FeatureSwitch(
            id: "shots", title: "Screenshot tool", permissions: { [.screenRecording] },
            isOn: { SystemPrefs.shared.shots },
            set: {
                SystemPrefs.shared.shots = $0
                FeatureEffects.shots($0)
            }
        ),
        FeatureSwitch(
            id: "shots.freeze", title: "Freeze the screen while choosing an area", needs: "shots",
            isOn: { SystemPrefs.shared.shotsFreeze },
            set: { SystemPrefs.shared.shotsFreeze = $0 }
        ),
        FeatureSwitch(
            id: "finder.cut", title: "Cut and paste for files", permissions: { [.accessibility] },
            isOn: { SystemPrefs.shared.finderCut },
            set: {
                SystemPrefs.shared.finderCut = $0
                FeatureEffects.finderCut($0)
            }
        ),
        FeatureSwitch(
            id: "finder.newFile", title: "New File in Finder's menu",
            isOn: { SystemPrefs.shared.finderNewFile },
            set: { on in
                SystemPrefs.shared.finderNewFile = on
                FinderNewFile.apply()
                FinderNewFile.setExtension(on) { _ in }
            }
        ),
        FeatureSwitch(
            id: "wheel", title: "Wheel while you drag a file",
            isOn: { Wheel.shared.enabled },
            set: {
                Wheel.shared.enabled = $0
                Wheel.shared.apply()
            }
        ),
    ])

    // MARK: Phone

    private static let phone = FeatureGroup(id: "phone", title: "Phone", switches: [
        FeatureSwitch(
            id: "carrier", title: "Pictures from a phone",
            isOn: { Carrier.shared.enabled },
            set: {
                Carrier.shared.enabled = $0
                Carrier.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "carrier.effect", title: "Arrival animation on the whole screen", needs: "carrier",
            isOn: { Carrier.shared.effect },
            set: { Carrier.shared.effect = $0 }
        ),
    ])

    // MARK: Perch itself

    private static let perch = FeatureGroup(id: "perch", title: "Perch Itself", switches: [
        FeatureSwitch(
            id: "menuBar", title: "Icon in the menu bar",
            isOn: { Prefs.shared.menuBarIcon },
            set: {
                Prefs.shared.menuBarIcon = $0
                AppDelegate.shared?.applyStatusItem()
            }
        ),
        FeatureSwitch(
            id: "screenTime", title: "Screen time count",
            isOn: { Prefs.shared.screenTime },
            set: {
                Prefs.shared.screenTime = $0
                ScreenTime.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "updates", title: "Check for updates",
            isOn: { Updater.shared.automatic },
            set: {
                Updater.shared.automatic = $0
                Updater.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "whatsNew", title: "What's New after updates",
            isOn: { WhatsNew.shared.automatic },
            set: { WhatsNew.shared.automatic = $0 }
        ),
        FeatureSwitch(
            id: "film", title: "Perch film after updates",
            isOn: { WhatsNew.shared.film },
            set: { WhatsNew.shared.film = $0 }
        ),
    ])
}

// MARK: Views

/// One switch from the list, by its id. It watches every settings object, so it follows a change
/// made anywhere: another pane, the menu bar, a shortcut.
struct FeatureToggle: View {
    let id: String
    @ObservedObject private var launcherStore = LauncherStore.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var notch = NotchPrefs.shared
    @ObservedObject private var system = SystemPrefs.shared
    @ObservedObject private var carrier = Carrier.shared
    @ObservedObject private var wheel = Wheel.shared
    @ObservedObject private var swoop = Swoop.shared
    @ObservedObject private var lockMusic = LockScreenMusic.shared
    @ObservedObject private var tools = ToolPrefs.shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var icons = IconStudio.shared
    @ObservedObject private var assistants = AssistantDoor.shared
    @ObservedObject private var daylight = Daylight.shared
    @AppStorage("music.songTheme") private var songTheme = false

    init(_ id: String) {
        self.id = id
    }

    var body: some View {
        if let feature = FeatureCatalog.feature(id) {
            ToggleRow(
                title: feature.title,
                isOn: Binding(get: { feature.isOn() }, set: { feature.set($0) })
            )
            .disabled(feature.locked() || !FeatureCatalog.reachable(feature))
        }
    }
}

struct FeaturesPane: View {
    @ObservedObject private var launcherStore = LauncherStore.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var notch = NotchPrefs.shared
    @ObservedObject private var system = SystemPrefs.shared
    @ObservedObject private var carrier = Carrier.shared
    @ObservedObject private var wheel = Wheel.shared
    @ObservedObject private var swoop = Swoop.shared
    @ObservedObject private var lockMusic = LockScreenMusic.shared
    @ObservedObject private var tools = ToolPrefs.shared
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var icons = IconStudio.shared
    @ObservedObject private var assistants = AssistantDoor.shared
    @ObservedObject private var daylight = Daylight.shared
    @AppStorage("music.songTheme") private var songTheme = false

    var body: some View {
        let count = FeatureCatalog.count
        SettingsForm {
            SettingsSection {
                SettingsStatus(text: String(count.on) + " of " + String(count.all) + " parts are on.", symbol: "switch.2")
            }
            ForEach(FeatureCatalog.groups) { group in
                SettingsSection(group.title) {
                    ForEach(group.switches) { FeatureToggle($0.id) }
                }
            }
            SettingsSection("Widgets") {
                SettingsRow("Tiles in the dock and the panel") {
                    Button("Open Widgets…") { SettingsRouter.shared.pane = .widgets }
                }
            }
        }
    }
}
