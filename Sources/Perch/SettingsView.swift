import AppKit
import SwiftUI

// The settings window: a sidebar of panes with a search field on the left, and one pane of
// grouped rows on the right. One look throughout, the film's: white type on a graphite ground,
// rounded cards a step lighter, no hue. Icons are white symbols on rounded tiles, switches are
// grey and white, and the only color left is Perch's own mark.

/// One group of the sidebar, with the name above it.
struct SidebarSection: Hashable {
    let title: String?
    let panes: [SettingsPane]
}

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, features
    case dock, appearance, layout, icons, widgets, spaces
    case notch, notices, clipboard, music, focus, daylight
    case windows, launcher, dictation, swoop, screenshots, finder, wheel, shortcuts, carrier, portal
    case panel, tools, tally, input, sound, appsSystem
    case permissions
    case cleaner

    var id: String { rawValue }

    /// The sidebar, top to bottom: groups of panes, each under its name.
    static let sections: [SidebarSection] = [
        SidebarSection(title: nil, panes: [.general, .features, .cleaner]),
        SidebarSection(title: "Dock", panes: [.dock, .appearance, .layout, .icons, .widgets, .spaces]),
        SidebarSection(title: "Notch", panes: [.notch, .notices, .clipboard, .music, .focus, .daylight]),
        SidebarSection(title: "System", panes: [.windows, .launcher, .dictation, .swoop, .screenshots, .finder, .shortcuts, .input, .sound, .appsSystem]),
        SidebarSection(title: "Extras", panes: [.panel, .tools, .tally, .wheel, .carrier, .portal]),
        SidebarSection(title: "Privacy", panes: [.permissions]),
    ]

    /// Every pane in the order of the sidebar, for the arrow keys.
    static let sidebarOrder: [SettingsPane] = sections.flatMap(\.panes)

    var title: String {
        switch self {
        case .general: return "General"
        case .features: return "Features"
        case .cleaner: return "Cleaner"
        case .dock: return "Behavior"
        case .appearance: return "Appearance"
        case .layout: return "Apps"
        case .icons: return "Icons"
        case .widgets: return "Widgets"
        case .spaces: return "Spaces"
        case .notch: return "Panel"
        case .notices: return "Notices"
        case .clipboard: return "Clipboard"
        case .music: return "Now Playing"
        case .focus: return "Focus"
        case .daylight: return "Daylight"
        case .windows: return "Windows"
        case .launcher: return "Launcher"
        case .dictation: return "Dictation"
        case .swoop: return "Swoop"
        case .screenshots: return "Screenshots"
        case .finder: return "Finder"
        case .wheel: return "Wheel"
        case .shortcuts: return "Shortcuts"
        case .carrier: return "Carrier"
        case .portal: return "Portal"
        case .panel: return "Menu Bar"
        case .tools: return "Tools"
        case .tally: return "Calculator"
        case .input: return "Mouse & Keyboard"
        case .sound: return "Sound"
        case .appsSystem: return "Apps & System"
        case .permissions: return "Permissions"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .features: return "switch.2"
        case .cleaner: return "internaldrive.fill"
        case .dock: return "dock.rectangle"
        case .appearance: return "paintbrush.fill"
        case .layout: return "square.grid.3x3.fill"
        case .icons: return "app.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .spaces: return "square.stack.3d.up.fill"
        case .notch: return "rectangle.topthird.inset.filled"
        case .notices: return "bell.badge.fill"
        case .clipboard: return "list.clipboard.fill"
        case .music: return "music.note"
        case .focus: return "moon.fill"
        case .daylight: return "sun.horizon.fill"
        case .windows: return "macwindow.on.rectangle"
        case .launcher: return "magnifyingglass"
        case .dictation: return "mic.fill"
        case .swoop: return "cursorarrow.motionlines"
        case .screenshots: return "camera.viewfinder"
        case .finder: return "folder.fill"
        case .wheel: return "circle.grid.cross.fill"
        case .shortcuts: return "command"
        case .carrier: return "iphone"
        case .portal: return "dot.radiowaves.left.and.right"
        case .panel: return "menubar.arrow.down.rectangle"
        case .tools: return "wrench.and.screwdriver.fill"
        case .tally: return "plus.forwardslash.minus"
        case .input: return "computermouse.fill"
        case .sound: return "speaker.wave.2.fill"
        case .appsSystem: return "macwindow.badge.plus"
        case .permissions: return "hand.raised.fill"
        }
    }

    /// The symbol without its fill, for the title of the pane.
    var outlineSymbol: String {
        symbol.hasSuffix(".fill") ? String(symbol.dropLast(5)) : symbol
    }

    var summary: String {
        switch self {
        case .general: return "Whether Perch is the dock, and what happens to the system Dock."
        case .features: return "One switch for every part of Perch. Turn off what you do not use."
        case .cleaner: return "Perch Cleaner: caches, logs and leftovers, and every app with its updates."
        case .dock: return "The size of the dock, when it hides, and what it shows for open apps."
        case .appearance: return "The colors of the bar and its tiles."
        case .layout: return "The apps in the dock, their order, and the gaps between them."
        case .icons: return "New icons for apps and folders in the dock, still or animated."
        case .widgets: return "The tiles in the dock, the clocks and the weather."
        case .spaces: return "Whole docks you switch between."
        case .notch: return "The panel at the top of the display."
        case .notices: return "The banners that drop out of the notch."
        case .clipboard: return "The history of what you copy."
        case .music: return "The music tile, the cards and the players."
        case .focus: return "The apps and sites a focus session keeps away."
        case .daylight: return "How much of your day or workday is done or left."
        case .windows: return "The window switcher on ⌘ Tab, and the ring that moves windows to halves, quarters and thirds."
        case .launcher: return "Search, commands, snippets and AI answers on ⌘ Space, in place of Spotlight."
        case .dictation: return "Hold a key, speak, and the words are typed where you write."
        case .swoop: return "Say or type what you want, and it is done on the screen in front of you."
        case .screenshots: return "Capture, annotate, pin and read the screen, in place of ⌘⇧3, 4 and 5."
        case .finder: return "Cut and paste for files, and New File in the right-click menu."
        case .wheel: return "A wheel at the pointer that converts the file you are dragging."
        case .shortcuts: return "Your own keys for apps, files, commands, scripts and Perch's features."
        case .carrier: return "Pictures from your phone to this Mac, over the wifi both are on."
        case .portal: return "The animation that plays when a picture arrives from your phone."
        case .panel: return "What opens under Perch's icon in the menu bar, the readings beside it and the alerts."
        case .tools: return "Window fixes, clipboard and file tools, and the keys of the tools in the panel."
        case .tally: return "A notepad that works out each line as you type it."
        case .input: return "The mouse wheel, the extra buttons and keys that are held back."
        case .sound: return "A volume for each app, the order of outputs and a key for the microphone."
        case .appsSystem: return "Apps that quit when left alone, notifications, hidden system settings and Apple's apps."
        case .permissions: return "What macOS lets Perch see and control."
        }
    }

    /// Where the switches of FeatureCatalog stand beside what belongs to them, by group or by
    /// switch. A switch that is not here is only in Features.
    private static let homes: [String: SettingsPane] = [
        "icons": .icons, "icons.motion": .icons, "icons.assistants": .icons,
        "menuBar": .general, "screenTime": .general, "updates": .general,
        "notch.claude": .notch, "clips.grabKey": .clipboard, "music.log": .music, "music.lockScreen": .music,
        "launcher": .launcher, "dictation": .dictation, "swoop": .swoop, "wheel": .wheel, "tally": .tally,
        "tool.panel": .panel, "tool.windows": .tools, "tool.files": .tools, "tool.energy": .tools, "tool.keys": .tools,
        "tool.dockMiddle": .dock, "tool.dockShiftNew": .dock, "tool.dockFolderReveal": .dock, "tool.dockFinderAlt": .dock,
        "tool.tallyKey": .tally, "tool.finder": .finder, "tool.shots": .screenshots,
        "tool.mouse": .input, "tool.keyboard": .input, "tool.sound": .sound,
        "tool.apps": .appsSystem, "tool.notify": .appsSystem, "tool.system": .appsSystem, "tool.appleApps": .appsSystem,
    ]

    static func home(of id: String, in group: String) -> SettingsPane {
        id.hasPrefix("notch.tab.") ? .notch : homes[id] ?? homes[group] ?? .features
    }

    /// The names of the settings in the pane, for the search field. The switches of FeatureCatalog
    /// are not here: the search takes their names from the catalogue. For every other row
    /// Scripts/check-settings-search.py says when its name is missing.
    var keywords: [String] {
        switch self {
        case .general: return [
            "Use Perch as the dock", "Hide the system Dock", "Startup", "Open Perch at login", "Start at login", "Launch at login", "Features", "Updates",
            "Check for updates", "Check Now", "Install the new version", "Version", "What's New", "License", "Key", "Deactivate on This Mac",
        ]
        case .features: return ["Turn features off", "Switch off parts of Perch", "Customize", "Tabs of the panel", "Tiles in the dock and the panel"]
        case .cleaner: return [
            "Perch Cleaner", "Cleaner", "Clean Up", "Caches", "Logs", "Leftovers", "Trash", "Empty Trash", "Purgeable space", "Homebrew", "Xcode",
            "Applications", "Uninstall", "Reset an app", "App updates", "Full Disk Access", "Places Perch Cleaner skips",
        ]
        case .dock: return [
            "Dock", "Tile and icon size", "Spacing", "Gap from screen edge", "Magnification", "Hide Perch automatically", "Hide after",
            "Open apps that are not in the dock", "Dots under open apps", "Window previews", "Widgets open into a card under the pointer",
            "A dock on every display", "Magnify the icon under the pointer", "Autohide", "Auto-hide", "Auto hide",
            "Show open apps that are not in the dock", "Middle click", "Opens",
        ]
        case .appearance: return ["Palette", "Match the wallpaper", "Border", "Tile strength", "Gauge colors", "Bright colors", "One color for every gauge", "Theme"]
        case .icons: return [
            "Custom icons", "App icons", "Folder icons", "Customize Icon", "Folder color", "Reset icon", "Animated icons", "GIF", "Assistants",
            "ChatGPT", "Codex", "Claude Code", "MCP", "Another folder", "Another assistant",
        ]
        case .layout: return [
            "Add app", "Remove app", "Search apps", "Pinned apps", "Spacer", "Line", "Groups", "Shortcuts tile", "Copy the apps of the system Dock",
            "Add an empty group", "Add Spacer", "Add Line",
        ]
        case .widgets: return [
            "Tiles", "Add widgets", "Presets", "Edit dock", "Time format", "Second hand", "Weather", "City", "Location", "Units",
            "Second hand on Numerals", "Use this Mac's location",
        ]
        case .spaces: return ["New Space", "Duplicate Space", "Numbered switcher", "Keys that switch Spaces", "Show the numbered switcher above the dock", "Switch with"]
        case .notch: return [
            "Notch", "Show the panel", "Panel on every display", "Open when the pointer rests on it", "Delay before the panel opens", "Pill width",
            "Pill height", "Dim the screen", "Tabs", "Live activities", "Claude Code", "On every display", "After the pointer rests for",
            "Dim the screen behind the open panel", "Music beside the notch", "Timer and Pomodoro beside the notch", "Daylight beside the notch",
            "Open and close with the keyboard", "Sessions beside the notch",
        ]
        case .notices: return ["Power", "Bluetooth headphones", "Finished downloads"]
        case .clipboard: return [
            "Clipboard history", "Screenshots", "Link previews", "Apps left out of the history", "Clear history", "Text from the screen",
            "Keep clipboard history", "Collect new screenshots", "Copy new screenshots", "Load a title and picture for copied links",
        ]
        case .music: return [
            "Music", "Music tile", "Hide the tile when nothing is playing", "Card in the panel", "Floating player", "Full-screen player",
            "Particles", "Song colors", "Listening log", "Spotify queue", "Lyrics", "Lock screen", "Style", "Shape", "Place", "Preview",
            "Particles follow the real sound", "Take the colors from the album art", "Control of Spotify and Music", "Up Next", "Client ID",
        ]
        case .focus: return ["Apps kept away", "Sites kept away", "Block apps", "Block sites", "Websites"]
        case .daylight: return [
            "Ranges", "Workday", "Remaining", "Elapsed", "Menu bar", "Shortcut", "Automation", "Show remaining or elapsed",
            "Readout in the menu bar", "Style", "Graphic", "Text in the menu bar", "Show while idle", "Notice when a range ends",
            "Same time every day", "Hours", "When it ends, run shortcut",
        ]
        case .windows: return [
            "Window switcher", "⌘ Tab", "Command Tab", "Window ring", "Radial menu", "Move windows with the ring", "Trigger key", "Hold",
            "Right Option", "Globe", "Hyper", "Tiling", "Tile windows", "Snap a window dragged to an edge", "Back to its own size when dragged away", "Stash",
            "Cycle", "Gap", "Halves", "Quarters", "Thirds", "Maximize", "Center", "Next display", "Undo", "Window keys", "Preview",
            "Show windows on ⌘ Tab", "Wait before showing", "Middle of the ring", "Show the ring", "Show where the window will land",
            "Move the window under the pointer", "Go to the display with the pointer", "Tick on the trackpad", "Corners of the preview",
            "Stashed window showing", "Stop above Perch's dock", "Glide windows into place",
        ]
        case .launcher: return [
            "Use the launcher", "Spotlight", "⌘ Space", "AI answers", "API key", "Model", "Web search", "Commands", "Snippets",
            "Search the clipboard history", "Ask", "Quicklinks", "Favorites, Aliases and Hot Keys", "Switched-Off Commands",
            "Expand snippets as I type",
        ]
        case .dictation: return [
            "Dictation", "Speech to text", "Voice typing", "Speak", "Microphone", "Hold to speak", "Speech model", "Parakeet", "Download the model",
            "Remove the model", "Credits", "Parakeet Ultra", "FluidAudio", "Permissions", "Accessibility",
        ]
        case .swoop: return [
            "Ask Swoop", "Stop Swoop", "Computer use", "Agent", "Click and type for me", "Hold a key and speak", "Ask before it sends",
            "Claude, ChatGPT or DeepSeek", "API key", "Model", "What leaves this Mac", "Write a request", "Ask before it sends, deletes or quits",
            "Last Request", "Permissions", "Screen Recording", "Accessibility", "Microphone",
        ]
        case .screenshots: return [
            "Screenshot tool", "Screenshot keys", "Freeze the screen", "Scrolling capture", "Annotate", "Pin a screenshot",
            "Where screenshots are saved", "Open editor after capture", "Pointer in screenshots", "Old screenshots", "Open latest screenshot",
            "Use Perch for screenshots", "Full screen", "Area", "Choose a mode", "Freeze the screen while choosing",
            "Keep every capture in the clipboard history", "Save goes to", "Older than", "Open Latest Screenshot opens it in",
        ]
        case .finder: return [
            "Cut and paste files", "New File in Finder's menu", "Return opens", "Delete moves to Trash", "Esc goes up", "Paste as file",
            "Reopen closed window", "Middle click sidebar", "Fit columns", "Finder on a key", "Terminal on a key", "Invert selection",
            "Move to folder", "Copy to folder", "⌘X cuts files, ⌘V moves them", "Add New File to Finder's menu", "Key that renames",
            "Fit them whenever a folder opens", "Key that fits the columns", "Key for Finder", "Key for the terminal", "Key that moves to a folder",
            "Key that copies to a folder", "Key that inverts the selection",
        ]
        case .wheel: return [
            "File wheel", "Convert a file while dragging", "File converter", "Compress", "Remove metadata", "Merge PDFs", "AirDrop", "Copy Path",
            "Shortcuts wheel", "Settings of the wheel", "Wheel settings",
        ]
        case .shortcuts: return ["Custom shortcuts", "Record keys", "Import shortcuts", "Export shortcuts", "Shell script", "Use custom shortcuts", "Hot keys"]
        case .carrier: return [
            "Receive pictures from a phone", "Pairing code", "Arrivals on the Shelf", "Where pictures are saved", "Save to", "Put arrivals on the Shelf",
            "Use this Mac's address in the code", "Wifi", "iPhone", "Copy Link", "New Code",
        ]
        case .portal: return [
            "Arrival animation", "Courier", "Signal", "Comet", "Clay", "Glass", "A different one each time", "Show each arrival on the whole screen",
            "Play on Screen", "Try it on this screen",
        ]
        case .panel: return [
            "Menu Bar Panel", "Menu bar panel", "Tabs of the menu bar panel", "Readings in the menu bar", "CPU in the menu bar", "Alerts",
            "Temperature alert", "Disk full alert", "Keep Awake", "Volume Mixer", "System", "Network", "Disks", "Power", "Controls", "Tools tab", "Processor",
            "Memory", "Temperature", "Network speed", "Battery", "Processor busy above", "Hotter than", "Disk room below",
        ]
        case .tools: return [
            "Quit on close", "Green button", "Maximize", "Dock click minimizes", "Focus follows mouse", "Apps to leave alone", "Paste as plain text",
            "Clean links", "Tracking parameters", "Empty the clipboard", "Rename with F2", "Disk images", "Color picker", "Camera mirror",
            "Bluetooth on sleep", "Keep awake", "Yellow button hides", "Red button hides", "Red button blocked", "Move windows with keys",
            "Resize windows with keys", "Unminimize", "Universal Clipboard", "Clear on lock", "AirDrop", "Old downloads", "Calendar invites",
            "Capture and Translate", "QR code", "After the pointer rests for", "Key that pastes plain text", "Empty it after",
            "Move the image to the Trash after installing", "Keys to hold", "Bring the window forward", "Bring back", "Move to", "Device name",
            "Older than", "Without their alarms", "Key for scanning a code", "Key for the camera mirror", "Key for the color picker",
            "Key for Capture and Translate", "Apps that hide", "Apps that stay open",
        ]
        case .tally: return [
            "Tally", "How to Use", "Tutorial", "Examples", "Open This Sheet in Calculator", "Sheets", "Keep the calculator above other windows",
            "Key for the calculator", "Open Calculator", "Show in Finder", "Show the total", "Dividers reset variables", "Definition sheet",
            "Sheet on the Dock tile", "Subtotal", "Variables", "Scratchpad",
        ]
        case .input: return [
            "Reverse scrolling", "Invert scroll", "Smooth scrolling", "Linear scrolling", "Scroll sideways", "Side buttons", "Mouse buttons",
            "Double click filter", "Key debounce", "Hyper key", "Caps Lock", "Hold to quit", "Hold to close", "Press twice to quit", "Shift to quit",
            "Caps Lock delay", "Keyboard light", "Center pointer", "Hide pointer", "Three finger middle click", "Lines for each notch",
            "Key to hold", "Drop a second click within", "Drop a repeat within", "The key", "Hold for", "Key for a brighter light",
            "Key for a dimmer light", "Hide after", "Key that hides it now", "Fingers",
        ]
        case .sound: return [
            "Volume mixer", "Volume for each app", "System Audio Recording", "Output switcher", "Preferred devices", "Device priority",
            "Mute microphone", "Music app", "Add a device", "Back on after", "Highest volume", "Player", "Media keys",
        ]
        case .appsSystem: return [
            "Quit apps left unused", "Hide apps left unused", "Quit all apps", "Disk image licenses", "Shortcuts banners", "Text clippings",
            "Safari Delete key", "TextEdit blank document", "Add an app", "Apps that stay open",
        ]
        case .permissions: return [
            "Screen Recording", "Accessibility", "Automation", "Calendar", "Files and Folders", "Privacy", "Restart Perch", "Full Disk Access",
            "Downloads, Desktop and Documents", "Microphone", "Control Spotify", "Control Music",
        ]
        }
    }
}

/// One line of the search results: a pane, or a setting inside one.
struct SettingsHit: Identifiable {
    let pane: SettingsPane
    let title: String
    var id: String { pane.rawValue + "/" + title }

    /// Everything the search field can find, each name once for its pane.
    @MainActor private static let everything: [SettingsHit] = {
        var names: [SettingsPane: [String]] = [:]
        for group in FeatureCatalog.groups {
            for feature in group.switches { names[SettingsPane.home(of: feature.id, in: group.id), default: []].append(feature.title) }
        }
        names[.appearance, default: []] += Palette.all.map(\.name)
        names[.windows, default: []] += WindowAction.allCases.map(\.title)
        // Panes first, so Return on the name of a pane opens that pane and not a setting that
        // happens to hold the same word.
        let panes = SettingsPane.sidebarOrder.map { SettingsHit(pane: $0, title: $0.title) }
        let settings = SettingsPane.sidebarOrder.flatMap { pane in
            (pane.keywords + names[pane, default: []]).map { SettingsHit(pane: pane, title: $0) }
        }
        var seen = Set<String>()
        return (panes + settings).filter { seen.insert($0.id.lowercased()).inserted }
    }()

    @MainActor
    static func all(for query: String) -> [SettingsHit] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? [] : everything.filter { $0.title.localizedStandardContains(text) }
    }
}

@MainActor
final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()
    @Published var pane: SettingsPane = .general {
        didSet {
            // Every change of pane is a step the back button can undo, as in System Settings.
            guard pane != oldValue, !travelling else { return }
            backStack.append(oldValue)
            forwardStack.removeAll()
        }
    }
    @Published private(set) var backStack: [SettingsPane] = []
    @Published private(set) var forwardStack: [SettingsPane] = []
    private var travelling = false

    func goBack() {
        guard let last = backStack.popLast() else { return }
        travel(to: last) { forwardStack.append(pane) }
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        travel(to: next) { backStack.append(pane) }
    }

    private func travel(to target: SettingsPane, remember: () -> Void) {
        remember()
        travelling = true
        pane = target
        travelling = false
    }
    /// What is typed in the search field of the sidebar.
    @Published var query = ""
    private init() {}
}

enum SettingsMetrics {
    static let window = CGSize(width: 840, height: 800)
    static let minHeight: CGFloat = 460
    static let sidebar: CGFloat = 240
    /// The space left and right of the cards.
    static let margin: CGFloat = 28
    /// The band at the top that holds the window's buttons.
    static let titleBar: CGFloat = 52
    /// Width of a pane between its margins.
    static let content: CGFloat = window.width - sidebar - 1 - margin * 2
    /// Corner of a card of rows.
    static let card: CGFloat = Film.Radius.l
    /// Space between the edge of a card and the text in it.
    static let inset: CGFloat = 16
    /// The least height of a row.
    static let row: CGFloat = 50
}

/// The fills of the settings window: cards a step lighter than the graphite ground, fields a step
/// darker, white in steps of opacity, no hue.
enum SettingsTheme {
    static let card = Film.raised
    static let cardEdge = Film.hairline
    static let rule = Color.white.opacity(0.09)
    static let selection = Film.selected
    static let hover = Film.hover
    static let tileEdge = Film.hairline
    static let field = Film.well
}

struct SettingsView: View {
    @ObservedObject private var router = SettingsRouter.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var search = SearchHandle()
    /// True once something was typed in the search field.
    @State private var searched = false
    @FocusState private var listFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Film.hairline)
                .frame(width: 1)
            SettingsDetail(pane: router.pane)
        }
        .frame(
            minWidth: SettingsMetrics.window.width, maxWidth: .infinity,
            minHeight: SettingsMetrics.minHeight, maxHeight: .infinity
        )
        .background { SettingsBackdrop() }
        .background(shortcuts)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .tint(.white)
    }

    private var hits: [SettingsHit] { SettingsHit.all(for: router.query) }
    private var searching: Bool { !router.query.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchField(text: $router.query, handle: search) {
                if let first = hits.first { router.pane = first.pane }
            }
            .padding(.horizontal, 12)
            .padding(.top, SettingsMetrics.titleBar)
            .padding(.bottom, 8)
            if searching { resultList } else { paneList }
        }
        .frame(width: SettingsMetrics.sidebar)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var paneList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(SettingsPane.sections, id: \.self) { section in
                        if let title = section.title {
                            FilmLabel(title)
                                .padding(.leading, 10)
                                .padding(.top, 18)
                                .padding(.bottom, 6)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(section.panes) { pane in
                            SidebarRow(pane: pane, selected: pane == router.pane) {
                                router.pane = pane
                                listFocused = true
                            }
                            .id(pane)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 18)
            }
            .onChange(of: router.pane) { _, pane in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(pane) }
            }
        }
        // The arrow keys walk the list, as in System Settings.
        .focusable()
        .focused($listFocused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) { step(-1); return .handled }
        .onKeyPress(.downArrow) { step(1); return .handled }
        // Not when the list comes back because the search field was emptied: whoever did that is
        // still typing there, and the next letters would go to the list.
        .onAppear { if !searched || search.field?.currentEditor() == nil { listFocused = true } }
    }

    private func step(_ offset: Int) {
        let order = SettingsPane.sidebarOrder
        guard let index = order.firstIndex(of: router.pane) else { return }
        router.pane = order[min(max(index + offset, 0), order.count - 1)]
    }

    private var resultList: some View {
        // Looked up once: each look goes through every name there is.
        let hits = hits
        return ScrollView {
            // Only the rows in view are made: one letter alone finds hundreds.
            LazyVStack(alignment: .leading, spacing: 2) {
                if hits.isEmpty {
                    Text("No results")
                        .font(.system(size: 13))
                        .foregroundStyle(Film.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.top, 8)
                } else {
                    ForEach(hits) { hit in
                        ResultRow(hit: hit, current: hit.pane == router.pane) { router.pane = hit.pane }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { searched = true }
    }

    /// Perch has no menu bar of its own, so the window's key commands need a home: Command-W,
    /// Command-F for the search field, and Command-1 to 9 for the first nine panes of the sidebar.
    private var shortcuts: some View {
        Group {
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
            Button("Search Settings") { search.focus() }
                .keyboardShortcut("f", modifiers: .command)
            Button("Back") { router.goBack() }
                .keyboardShortcut("[", modifiers: .command)
            Button("Forward") { router.goForward() }
                .keyboardShortcut("]", modifiers: .command)
            ForEach(Array(SettingsPane.sidebarOrder.prefix(9).enumerated()), id: \.element) { index, pane in
                Button(pane.title) { router.pane = pane }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

/// The right side of the window. It is a view of its own so that a letter typed in the search field
/// does not make the pane anew: some panes ask macOS something each time, and that can take half a second.
private struct SettingsDetail: View {
    let pane: SettingsPane

    /// The pane's name under the film's lines: they come level from the left edge, over the
    /// title, and fall away off the bottom at the right. The light follows the pointer.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LineField(shape: .rise, size: 0.62, x: 0.72, y: 0.34, lines: 6, light: .pointer, rest: 0.13, mirror: true)
                PaneTitle(pane: pane)
                    .padding(.horizontal, SettingsMetrics.margin)
                    .padding(.bottom, 18)
            }
            .frame(height: SettingsMetrics.titleBar + 66)
            PermissionLines(pane: pane)
            paneBody
                .id(pane)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var paneBody: some View {
        switch pane {
        case .general: GeneralPane()
        case .features: FeaturesPane()
        case .cleaner: CleanerPane()
        case .dock: DockPane()
        case .appearance: AppearancePane()
        case .layout: LayoutPane()
        case .icons: IconsPane()
        case .widgets: WidgetsPane()
        case .spaces: SpacesPane()
        case .notch: NotchPane()
        case .notices: NoticesPane()
        case .clipboard: ClipboardPane()
        case .music: MusicPane()
        case .focus: FocusPane()
        case .daylight: DaylightPane()
        case .windows: WindowsPane()
        case .launcher: LauncherPane()
        case .dictation: DictationPane()
        case .swoop: SwoopPane()
        case .screenshots: ScreenshotsPane()
        case .finder: FinderPane()
        case .wheel: WheelPane()
        case .shortcuts: ShortcutsPane()
        case .carrier: CarrierPane()
        case .portal: PortalPane()
        case .panel: PanelPane()
        case .tools: ToolsPane()
        case .tally: TallyPane()
        case .input: InputPane()
        case .sound: SoundPane()
        case .appsSystem: AppsSystemPane()
        case .permissions: PermissionsPane()
        }
    }
}

/// The tile that marks a pane: a white symbol in a quiet rounded tile.
struct PaneBadge: View {
    let pane: SettingsPane
    var size: CGFloat = 26

    var body: some View {
        Film.shape(Film.corner(size))
            .strokeBorder(SettingsTheme.tileEdge, lineWidth: 1)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: pane.symbol)
                    .font(.system(size: size * 0.46, weight: .regular))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// One pane in the sidebar.
private struct SidebarRow: View {
    let pane: SettingsPane
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PaneBadge(pane: pane)
                Text(pane.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(selected ? Film.ink : Film.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(height: 38)
            .background(selected ? SettingsTheme.selection : hovering ? SettingsTheme.hover : .clear, in: Film.shape(Film.Radius.m))
            .contentShape(Film.shape(Film.Radius.m))
            .animation(Film.ease, value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(pane.summary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ResultRow: View {
    let hit: SettingsHit
    let current: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PaneBadge(pane: hit.pane)
                VStack(alignment: .leading, spacing: 1) {
                    Text(hit.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                    if hit.title != hit.pane.title {
                        Text(hit.pane.title).font(.system(size: 11.5)).foregroundStyle(Film.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(minHeight: 40)
            .background(current ? SettingsTheme.selection : hovering ? SettingsTheme.hover : .clear, in: Film.shape(Film.Radius.m))
            .contentShape(Film.shape(Film.Radius.m))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(hit.title == hit.pane.title ? hit.title : hit.title + ", in " + hit.pane.title)
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}

/// The name of the pane on screen, large, with its symbol.
struct PaneTitle: View {
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: pane.outlineSymbol)
                .font(.system(size: 22, weight: .regular))
                .frame(width: 30, height: 30)
            Text(pane.title)
                .filmHeading(26, .semibold)
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Behind the whole window: the film's graphite ground. No glass and no desktop picture.
private struct SettingsBackdrop: View {
    var body: some View {
        Film.ground
    }
}

/// Perch at the top of General, where System Settings shows the account: the icon, the name, and
/// whose license this is.
struct PerchIdentity: View {
    @ObservedObject private var license = License.shared
    /// Pictures made with --snapshot may be published, so they never carry the name on the key.
    private var demo: Bool { CommandLine.arguments.contains("--snapshot") }

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .padding(.bottom, 4)
            Text("Perch")
                .filmHeading(22, .semibold)
            Text(line)
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Film.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
    }

    private var line: String {
        let version = "Version " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0")
        if demo { return "Licensed · " + version }
        guard let receipt = license.receipt else { return "Not licensed · " + version }
        return "Licensed to " + receipt.name + " · " + version
    }
}

/// Lets Command-F reach the search field.
final class SearchHandle {
    weak var field: NSSearchField?

    @MainActor
    func focus() {
        guard let field else { return }
        field.window?.makeFirstResponder(field)
    }
}

/// The search field of the sidebar: the system's own field, without its frame, in a rounded well.
/// The symbol is drawn here. The field keeps no room for its own one while there is no frame, and
/// what was typed stood on top of it.
/// Return opens the first result, Esc empties the field.
private struct SearchField: View {
    @Binding var text: String
    let handle: SearchHandle
    let onSubmit: () -> Void
    @State private var editing = false

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13.5))
                .padding(.leading, 4)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
                .onTapGesture { handle.focus() }
                .accessibilityHidden(true)
            SearchBox(text: $text, editing: $editing, handle: handle, onSubmit: onSubmit)
                .padding(.trailing, 6)
        }
        .frame(height: 32)
        .background(SettingsTheme.field, in: Film.shape(Film.Radius.m))
        .overlay { Film.shape(Film.Radius.m).strokeBorder(editing ? Film.secondary : Film.hairline, lineWidth: 1) }
        .animation(Film.ease, value: editing)
    }
}

private struct SearchBox: NSViewRepresentable {
    @Binding var text: String
    @Binding var editing: Bool
    let handle: SearchHandle
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Search"
        (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13.5)
        field.delegate = context.coordinator
        // The clear button empties the field without a text-change notice; the action covers it.
        field.target = context.coordinator
        field.action = #selector(Coordinator.changed(_:))
        field.setAccessibilityLabel("Search settings")
        handle.field = field
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: SearchBox
        init(_ parent: SearchBox) { self.parent = parent }

        func controlTextDidBeginEditing(_ notification: Notification) {
            parent.editing = true
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.editing = false
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        @objc func changed(_ field: NSSearchField) {
            if parent.text != field.stringValue { parent.text = field.stringValue }
        }

        func searchFieldDidEndSearching(_ sender: NSSearchField) {
            if !parent.text.isEmpty { parent.text = "" }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            parent.onSubmit()
            return true
        }
    }
}

extension NSView {
    /// The first view of a kind below this one, looking into each branch in turn.
    func firstDescendant<T: NSView>(_ kind: T.Type) -> T? {
        for view in subviews {
            if let hit = view as? T { return hit }
            if let hit = view.firstDescendant(kind) { return hit }
        }
        return nil
    }
}

/// Press feedback for custom buttons: a dim while held, with no squeeze.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Film.ease, value: configuration.isPressed)
    }
}

// MARK: Pane building blocks

/// The rows of a pane. On macOS 15 and later each group is a card of its own, drawn here; on
/// macOS 14 the system's grouped form stands in.
struct SettingsForm<Content: View>: View {
    private let top: AnyView?
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        top = nil
        self.content = content()
    }

    /// `top` stands above the first card, on no card of its own.
    init<Top: View>(@ViewBuilder top: () -> Top, @ViewBuilder content: () -> Content) {
        self.top = AnyView(top())
        self.content = content()
    }

    var body: some View {
        Group {
            if #available(macOS 15, *) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        if let top { top }
                        ForEach(sections: content) { section in
                            SettingsCard(header: section.header, rows: section.content, footer: section.footer)
                        }
                    }
                    .padding(.horizontal, SettingsMetrics.margin)
                    .padding(.top, 2)
                    .padding(.bottom, 36)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Form {
                    if let top { Section { top } }
                    content
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
        }
        .toggleStyle(PerchSwitchStyle())
        .labeledContentStyle(PerchRowStyle())
        .buttonStyle(FilmButtonStyle())
        .tint(.white)
    }
}

/// One group of rows: its name above, the rows on a card with fine rules between them, its note
/// below.
@available(macOS 15, *)
private struct SettingsCard: View {
    let header: SubviewsCollection
    let rows: SubviewsCollection
    let footer: SubviewsCollection
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !header.isEmpty {
                header
                    .font(Film.labelFont)
                    .tracking(Film.labelTracking)
                    .textCase(.uppercase)
                    .foregroundStyle(Film.label)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle()
                                .fill(SettingsTheme.rule)
                                .frame(height: 1 / scale)
                                .padding(.horizontal, SettingsMetrics.inset)
                        }
                        row
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.row, alignment: .leading)
                            .padding(.horizontal, SettingsMetrics.inset)
                    }
                }
                .font(.system(size: 13.5))
                .filmPane(SettingsTheme.card, edge: SettingsTheme.cardEdge, radius: SettingsMetrics.card)
            }
            if !footer.isEmpty {
                footer.padding(.horizontal, SettingsMetrics.inset)
            }
        }
    }
}

/// A switch in the look of the window: the film's switch, a round knob on a capsule track that
/// turns to the ink when on.
struct PerchSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        if #available(macOS 15, *) {
            PerchSwitchLabels(configuration: configuration)
        } else {
            PerchSwitchLine(configuration: configuration, showsLabel: true)
        }
    }
}

/// Leaves the name out where the toggle was asked to hide it.
@available(macOS 15, *)
private struct PerchSwitchLabels: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.labelsVisibility) private var labels

    var body: some View {
        PerchSwitchLine(configuration: configuration, showsLabel: labels != .hidden)
    }
}

private struct PerchSwitchLine: View {
    let configuration: ToggleStyleConfiguration
    let showsLabel: Bool

    var body: some View {
        HStack(spacing: 16) {
            if showsLabel {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PerchSwitch(isOn: configuration.$isOn)
        }
        // A button that is a toggle, as in the panel. The system's own switch is not in the window here,
        // so macOS 15 puts it in the corner, two points large, and VoiceOver points there.
        .accessibilityRepresentation {
            Button { configuration.isOn.toggle() } label: { configuration.label }
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(configuration.isOn ? "On" : "Off")
        }
    }
}

struct PerchSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FilmSwitch(isOn: $isOn)
    }
}

/// A row with its name on the left and its value or controls on the right.
struct PerchRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 16) {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            configuration.content
        }
    }
}

/// A pane that keeps the live copy of the dock in view above its rows.
struct DockForm<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            DockStage()
                .padding(.bottom, 16)
            SettingsForm { content }
        }
    }
}

/// One group of rows, with its name above and a note below.
struct SettingsSection<Content: View>: View {
    let title: String
    let note: String?
    let content: Content

    init(_ title: String = "", note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            if !title.isEmpty { Text(title) }
        } footer: {
            if let note {
                // Lined up with the text of the rows above, and never set flush right.
                Text(note)
                    .settingsCaption()
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

extension View {
    /// Small secondary text under a control or a group.
    func settingsCaption() -> some View {
        font(.system(size: 11.5))
            .foregroundStyle(Film.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The name of a row, with a line of explanation under it.
struct SettingsLabel: View {
    let title: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let caption, !caption.isEmpty { Text(caption).settingsCaption() }
        }
    }
}

/// A row with its name on the left and buttons or a field on the right.
struct SettingsRow<Trailing: View>: View {
    let title: String
    let caption: String?
    let trailing: Trailing

    init(_ title: String, caption: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.caption = caption
        self.trailing = trailing()
    }

    var body: some View {
        LabeledContent {
            // As wide as its buttons need: the row would give them half of itself and cut their
            // words. A long name wraps instead.
            HStack(spacing: 8) { trailing }
                .fixedSize(horizontal: true, vertical: false)
        } label: {
            SettingsLabel(title: title, caption: caption)
        }
    }
}

/// A line that says how things are right now.
struct SettingsStatus: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 12.5))
            .foregroundStyle(Film.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { SettingsLabel(title: title, caption: caption) }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var display: (Double) -> String = { String(format: "%.0f", $0) }

    var body: some View {
        LabeledContent {
            HStack(spacing: 12) {
                Slider(value: $value, in: range) { Text(title) }
                    .labelsHidden()
                    .frame(width: 180)
                    .accessibilityValue(display(value))
                Text(display(value))
                    .monospacedDigit()
                    .foregroundStyle(Film.secondary)
                    .frame(width: 52, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        } label: {
            Text(title)
        }
    }
}

/// A short list of choices, in a pop-up button.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        PickerRow(title, selection: $selection) {
            ForEach(options, id: \.self) { option in
                Text(label(option)).tag(option)
            }
        }
    }
}

/// A picker with its name on the left of the row and its menu on the right.
struct PickerRow<Value: Hashable, Options: View>: View {
    let title: String
    @Binding var selection: Value
    let options: Options

    init(_ title: String, selection: Binding<Value>, @ViewBuilder content: () -> Options) {
        self.title = title
        _selection = selection
        options = content()
    }

    var body: some View {
        LabeledContent {
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .filmMenu()
        } label: {
            Text(title)
        }
    }
}

// MARK: Dock preview

/// The desktop picture, so the preview shows the dock over what is really behind it.
@MainActor
final class Wallpaper: ObservableObject {
    static let shared = Wallpaper()
    @Published private(set) var image: NSImage?
    private var loading = false
    private var loadedURL: URL?
    private init() {}

    /// Reads the picture again only when the desktop picture has changed.
    func load() {
        guard !loading,
              let screen = NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen),
              url != loadedURL
        else { return }
        loading = true
        loadedURL = url
        Task.detached(priority: .utility) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1400,
            ]
            var thumbnail: CGImage?
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }
            let result = thumbnail
            await MainActor.run {
                self.loading = false
                self.image = result.map { NSImage(cgImage: $0, size: .zero) }
            }
        }
    }
}

/// Fills its frame with the desktop picture, or a plain backdrop when the picture cannot be read
/// (a dynamic or video wallpaper).
struct WallpaperFill: View {
    @ObservedObject private var wallpaper = Wallpaper.shared

    var body: some View {
        Color(white: 0.32)
            .overlay(alignment: .bottom) {
                if let image = wallpaper.image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
            }
            .clipped()
    }
}

/// A small live copy of the dock with the current settings.
struct DockStage: View {
    static let size = CGSize(width: SettingsMetrics.content, height: 124)
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var media = MediaController.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            WallpaperFill()
            BarPreview(
                tiles: store.visibleTiles(editing: false, playing: media.now != nil),
                look: store.look, pinned: store.space.pinned, h: 44, maxWidth: Self.size.width - 32
            )
            .padding(.bottom, 14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(Film.shape(SettingsMetrics.card))
        .overlay(Film.shape(SettingsMetrics.card).strokeBorder(Film.hairline, lineWidth: 1))
        .padding(.horizontal, SettingsMetrics.margin)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the dock with the current settings")
        .onAppear { Wallpaper.shared.load() }
    }
}
