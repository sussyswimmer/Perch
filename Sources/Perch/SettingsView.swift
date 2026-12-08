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
    case notch, notices, clipboard, music, lyrics, glow, focus, daylight
    case windows, launcher, screenshots, finder, wheel, shortcuts, carrier, portal, wallpaper
    case panel, tools, tally, input, sound, appsSystem
    case permissions
    case cleaner

    var id: String { rawValue }

    /// The sidebar, top to bottom: groups of panes, each under its name.
    static let sections: [SidebarSection] = [
        SidebarSection(title: nil, panes: [.general, .features, .cleaner]),
        SidebarSection(title: "Dock", panes: [.dock, .appearance, .layout, .icons, .widgets, .spaces]),
        SidebarSection(title: "Notch", panes: [.notch, .notices, .clipboard, .focus, .daylight]),
        SidebarSection(title: "Music", panes: [.music, .lyrics, .glow]),
        SidebarSection(title: "System", panes: [.windows, .launcher, .screenshots, .finder, .shortcuts, .input, .sound, .appsSystem]),
        SidebarSection(title: "Extras", panes: [.panel, .tools, .tally, .wheel, .carrier, .portal, .wallpaper]),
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
        case .lyrics: return "Desktop Lyrics"
        case .glow: return "Screen Glow"
        case .focus: return "Focus"
        case .daylight: return "Daylight"
        case .windows: return "Windows"
        case .launcher: return "Launcher"
        case .screenshots: return "Screenshots"
        case .finder: return "Finder"
        case .wheel: return "Wheel"
        case .shortcuts: return "Shortcuts"
        case .carrier: return "Carrier"
        case .portal: return "Portal"
        case .wallpaper: return "Wallpaper"
        case .panel: return "Menu Bar"
        case .tools: return "Tools"
        case .tally: return "Tally"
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
        case .lyrics: return "music.mic"
        case .glow: return "light.max"
        case .focus: return "moon.fill"
        case .daylight: return "sun.horizon.fill"
        case .windows: return "macwindow.on.rectangle"
        case .launcher: return "magnifyingglass"
        case .screenshots: return "camera.viewfinder"
        case .finder: return "folder.fill"
        case .wheel: return "circle.grid.cross.fill"
        case .shortcuts: return "command"
        case .carrier: return "iphone"
        case .portal: return "dot.radiowaves.left.and.right"
        case .wallpaper: return "photo.fill"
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
        case .cleaner: return "Perch Cleaner: one scan of everything, caches and leftovers, a map of the disk, apps and their updates, and what starts on its own."
        case .dock: return "The size of the dock, when it hides, and what it shows for open apps."
        case .appearance: return "The colors of the bar and its tiles."
        case .layout: return "The apps in the dock, their order, and the gaps between them."
        case .icons: return "New icons for apps and folders, in the dock and in Finder."
        case .widgets: return "The tiles in the dock, the clocks and the weather."
        case .spaces: return "Whole docks you switch between."
        case .notch: return "The panel at the top of the display."
        case .notices: return "The banners that drop out of the notch."
        case .clipboard: return "The history of what you copy."
        case .music: return "The music tile, the cards and the players."
        case .lyrics: return "The words of the song on the desktop, lit as they are sung."
        case .glow: return "Light round the edges of the screen that moves with the music."
        case .focus: return "The apps and sites a focus session keeps away."
        case .daylight: return "How much of your day or workday is done or left."
        case .windows: return "The window switcher on ⌘ Tab, and the ring that moves windows to halves, quarters and thirds."
        case .launcher: return "Search, commands, snippets and AI answers on ⌘ Space, in place of Spotlight."
        case .screenshots: return "Capture, annotate, pin and read the screen, in place of ⌘⇧3, 4 and 5."
        case .finder: return "Cut and paste for files, and New File in the right-click menu."
        case .wheel: return "A wheel at the pointer that converts the file you are dragging."
        case .shortcuts: return "Your own keys for apps, files, commands, scripts and Perch's features."
        case .carrier: return "Pictures from your phone to this Mac, over the wifi both are on."
        case .portal: return "The animation that plays when a picture arrives from your phone."
        case .wallpaper: return "Desktop pictures Perch draws: gradients, and any picture as rings."
        case .panel: return "What opens under Perch's icon in the menu bar, the readings beside it and the alerts."
        case .tools: return "Window fixes, clipboard and file tools, and the keys of the tools in the panel."
        case .tally: return "A notepad that works out each line as you type it."
        case .input: return "The mouse wheel, the extra buttons and keys that are held back."
        case .sound: return "A volume for each app, the order of outputs and a key for the microphone."
        case .appsSystem: return "Apps that quit when left alone, notifications, hidden system settings and Apple's apps."
        case .permissions: return "What macOS lets Perch see and control."
        }
    }

    /// The names of the settings in the pane, for the search field.
    var keywords: [String] {
        switch self {
        case .general: return ["Use Perch as the dock", "Hide the system Dock", "Open Perch at login", "Opening animation", "Icon in the menu bar", "Screen time count"]
        case .features: return ["Turn features off", "Switch off parts of Perch", "Customize", "Icon in the menu bar", "Opening animation", "Tabs of the panel", "Search field in the panel", "Camera and microphone dots", "Claude Code sessions", "Screen time count", "Listening log", "Text from the screen", "AI answers", "Keys that switch Spaces"]
        case .cleaner: return ["Perch Cleaner", "Cleaner", "Clean Up", "Scan Everything", "Caches", "Logs", "Leftovers", "Trash", "Empty Trash", "Purgeable space", "Homebrew", "Xcode", "Space Lens", "Disk map", "Largest files", "Applications", "Uninstall", "Reset an app", "App updates", "Startup items", "Login items", "Launch agents", "Browser extensions", "Plug-ins", "Full Disk Access", "Places Perch Cleaner skips"]
        case .dock: return ["Dock", "Tile and icon size", "Spacing", "Gap from screen edge", "Magnification", "Hide Perch automatically", "Hide after", "Open apps that are not in the dock", "Dots under open apps", "Window previews", "A dock on every display"]
        case .appearance: return ["Palette", "Match the wallpaper", "Tint", "Tint strength", "Picture in the bar", "Blur", "Liquid Glass", "Corner radius", "Border", "Shadow", "Tile color", "Tile strength", "Accent", "Gauge colors", "Tint app icons"]
        case .icons: return ["Custom icons", "App icons", "Folder icons", "Customize Icon", "Fur", "Clay", "Packs", "macOSicons.com", "Change icons in Finder too", "Folder color", "Reset icon"]
        case .layout: return ["Add app", "Remove app", "Search apps", "Pinned apps", "Spacer", "Line", "Groups", "Shortcuts tile", "Copy the apps of the system Dock"]
        case .widgets: return ["Tiles", "Add widgets", "Presets", "Edit dock", "Time format", "Second hand", "Weather", "City", "Location", "Units"]
        case .spaces: return ["New Space", "Duplicate Space", "Numbered switcher", "Keys that switch Spaces"]
        case .notch: return ["Notch", "Show the panel", "Panel on every display", "Open when the pointer rests on it", "Pill width", "Pill height", "Glass or black panel", "Picture in the panel", "Dim the screen", "Tabs", "Search field", "Live activities", "Camera and microphone dots", "Claude Code"]
        case .notices: return ["Power", "Bluetooth headphones", "Finished downloads", "Volume", "Brightness and keyboard light", "Messages"]
        case .clipboard: return ["Clipboard history", "Screenshots", "Link previews", "Apps left out of the history", "Clear history", "Text from the screen"]
        case .music: return ["Music", "Music tile", "Hide the tile when nothing is playing", "Card in the panel", "Floating player", "Full-screen player", "Particles", "Song colors", "Listening log", "Spotify queue", "Lyrics"]
        case .lyrics: return ["Lyrics on the desktop", "Style", "Text effects", "Pictures", "Karaoke dot", "Size", "Movement", "Glow", "Opacity", "Colors from the album art", "Show the lyrics", "Displays", "Sync", "Earlier", "Later"]
        case .glow: return ["Screen glow", "Edge light", "Music Sync", "Idle Glow", "Flow", "Pulse", "Thickness", "Brightness", "Corner radius", "Cover the menu bar and Dock", "Presets", "Colors from the album art", "Sensitivity", "Sound level", "Displays", "Frame rate limit", "Pause for full-screen videos and games", "On battery", "Hide the glow from screen recordings", "Show or hide the glow", "System Audio Recording"]
        case .focus: return ["Apps kept away", "Sites kept away"]
        case .daylight: return ["Ranges", "Workday", "Remaining", "Elapsed", "Menu bar", "Shortcut", "Automation"]
        case .windows: return ["Window switcher", "⌘ Tab", "Command Tab", "Window ring", "Radial menu", "Move windows with the ring", "Trigger key", "Hold", "Right Option", "Globe", "Hyper", "Tile windows", "Snap a window dragged to an edge", "Back to its own size when dragged away", "Stash", "Cycle", "Gap", "Halves", "Quarters", "Thirds", "Maximize", "Center", "Next display", "Undo", "Window keys", "Preview"]
        case .launcher: return ["Use the launcher", "Spotlight", "⌘ Space", "AI answers", "API key", "Model", "Web search", "Commands", "Snippets"]
        case .screenshots: return ["Screenshot tool", "Screenshot keys", "Scrolling capture", "Annotate", "Pin a screenshot", "Where screenshots are saved", "Open editor after capture", "Pointer in screenshots", "Old screenshots", "Open latest screenshot"]
        case .finder: return ["Cut and paste files", "New File in Finder's menu", "Return opens", "Delete moves to Trash", "Esc goes up", "Paste as file", "Reopen closed window", "Middle click sidebar", "Fit columns", "Finder on a key", "Terminal on a key", "Invert selection", "Move to folder", "Copy to folder", "Sidebar gaps"]
        case .wheel: return ["File wheel", "Convert a file while dragging", "File converter", "Compress", "Remove metadata", "Merge PDFs", "AirDrop", "Copy Path", "Shortcuts wheel", "Settings of the wheel"]
        case .shortcuts: return ["Custom shortcuts", "Record keys", "Import shortcuts", "Export shortcuts", "Shell script"]
        case .carrier: return ["Receive pictures from a phone", "Pairing code", "Arrivals on the Shelf", "Where pictures are saved"]
        case .portal: return ["Arrival animation", "Courier", "Signal", "Comet", "Teletype", "Tunnel", "Balloon", "Rocket", "Warp Jump", "UFO", "Black Hole", "Satellite", "Lightning", "Volcano", "Tornado", "Hologram", "Dragon", "Magic Hat", "Glitch", "A different one each time", "Show each arrival on the whole screen", "Play on Screen"]
        case .wallpaper: return ["Gradients", "Rings", "Ring size", "Definition", "Set as wallpaper", "Wallpaper behind Settings"]
        case .panel: return ["Menu Bar Panel", "Menu bar panel", "Tabs of the menu bar panel", "Readings in the menu bar", "CPU in the menu bar", "Alerts", "Temperature alert", "Disk full alert"]
        case .tools: return ["Quit on close", "Green button", "Maximize", "Dock click minimizes", "Focus follows mouse", "Apps to leave alone", "Paste as plain text", "Clean links", "Tracking parameters", "Empty the clipboard", "Rename with F2", "Disk images", "Quick panel", "Tool ring", "Radial menu", "Color picker", "Scratchpad", "Camera mirror", "Bluetooth on sleep", "Keep awake", "Yellow button hides", "Red button hides", "Red button blocked", "Puff of smoke", "Move windows with keys", "Resize windows with keys", "Unminimize", "Mission Control keys", "Universal Clipboard", "Clear on lock", "AirDrop", "Old downloads", "Lowercase endings", "Calendar invites", "Capture and Translate", "QR code"]
        case .tally: return ["Tally", "Calculator", "Sheets", "Keep Tally above other windows", "Key for Tally", "Open Tally", "Show in Finder", "Show the total", "Dividers reset variables", "Definition sheet", "Sheet on the Dock tile", "Subtotal", "Variables", "Scratchpad", "Key for the scratchpad"]
        case .input: return ["Reverse scrolling", "Invert scroll", "Smooth scrolling", "Linear scrolling", "Scroll sideways", "Side buttons", "Mouse buttons", "Double click filter", "Key debounce", "Hyper key", "Caps Lock", "Hold to quit", "Hold to close", "Press twice to quit", "Shift to quit", "Caps Lock delay", "Key sounds", "Fine volume steps", "Keyboard light", "Center pointer", "Hide pointer", "Three finger middle click", "Trackpad edges"]
        case .sound: return ["Volume mixer", "Volume for each app", "Output switcher", "Preferred devices", "Device priority", "Mute microphone", "Music app"]
        case .appsSystem: return ["Quit apps left unused", "Hide apps left unused", "Quit all apps", "Disk image licenses", "Shortcuts banners", "Hidden accent colors", "Text clippings", "Safari Delete key", "TextEdit blank document", "Maps language"]
        case .permissions: return ["Screen Recording", "Accessibility", "Automation", "Calendar", "Files and Folders", "Privacy"]
        }
    }
}

/// One line of the search results: a pane, or a setting inside one.
struct SettingsHit: Identifiable {
    let pane: SettingsPane
    let title: String
    var id: String { pane.rawValue + "/" + title }

    static func all(for query: String) -> [SettingsHit] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        var panes: [SettingsHit] = []
        var settings: [SettingsHit] = []
        for pane in SettingsPane.allCases {
            if pane.title.localizedStandardContains(text) { panes.append(SettingsHit(pane: pane, title: pane.title)) }
            for word in pane.keywords where word.localizedStandardContains(text) {
                settings.append(SettingsHit(pane: pane, title: word))
            }
        }
        // Panes first, so Return on the name of a pane opens that pane and not a setting that
        // happens to hold the same word.
        return panes + settings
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
    static let tileTop = Color.clear
    static let tileBottom = Color.clear
    static let tileEdge = Film.hairline
    static let switchOn = Film.ink
    static let switchOff = Film.strong
    static let field = Film.well
}

struct SettingsView: View {
    @ObservedObject private var router = SettingsRouter.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var search = SearchHandle()
    @FocusState private var listFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Film.hairline)
                .frame(width: 1)
            detail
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
        .onAppear { listFocused = true }
    }

    private func step(_ offset: Int) {
        let order = SettingsPane.sidebarOrder
        guard let index = order.firstIndex(of: router.pane) else { return }
        router.pane = order[min(max(index + offset, 0), order.count - 1)]
    }

    private var resultList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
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
    }

    // MARK: Pane

    /// The pane's name under the film's lines: they come level from the left edge, over the
    /// title, and fall away off the bottom at the right. The light follows the pointer.
    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LineField(shape: .rise, size: 0.62, x: 0.72, y: 0.34, lines: 6, light: .pointer, rest: 0.13, mirror: true)
                PaneTitle(pane: router.pane)
                    .padding(.horizontal, SettingsMetrics.margin)
                    .padding(.bottom, 18)
            }
            .frame(height: SettingsMetrics.titleBar + 66)
            paneBody
                .id(router.pane)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var paneBody: some View {
        switch router.pane {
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
        case .lyrics: LyricsPane()
        case .glow: GlowPane()
        case .focus: FocusPane()
        case .daylight: DaylightPane()
        case .windows: WindowsPane()
        case .launcher: LauncherPane()
        case .screenshots: ScreenshotsPane()
        case .finder: FinderPane()
        case .wheel: WheelPane()
        case .shortcuts: ShortcutsPane()
        case .carrier: CarrierPane()
        case .portal: PortalPane()
        case .wallpaper: WallpaperPane()
        case .panel: PanelPane()
        case .tools: ToolsPane()
        case .tally: TallyPane()
        case .input: InputPane()
        case .sound: SoundPane()
        case .appsSystem: AppsSystemPane()
        case .permissions: PermissionsPane()
        }
    }

    /// Perch has no menu bar of its own, so the window's key commands need a home: Command-W,
    /// Command-F for the search field, and Command-1 to 9 for the first nine panes.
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
            ForEach(Array(SettingsPane.allCases.prefix(9).enumerated()), id: \.element) { index, pane in
                Button(pane.title) { router.pane = pane }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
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
                .frame(width: SettingsLanding.iconSide, height: SettingsLanding.iconSide)
                .background { SettingsLanding.Reporter() }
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

/// Where the icon at the top of General is in its window, so the opening animation can set the
/// bird down exactly on it.
@MainActor
final class SettingsLanding {
    static let shared = SettingsLanding()
    static let iconSide: CGFloat = 96
    /// In the window's content view, y down.
    var iconFrame: CGRect?
    private init() {}

    /// The icon on the screen, y up, or nil while General is not showing.
    func iconOnScreen(in window: NSWindow) -> CGRect? {
        guard SettingsRouter.shared.pane == .general, let frame = iconFrame, let view = window.contentView else { return nil }
        let local = view.isFlipped ? frame : CGRect(x: frame.minX, y: view.bounds.height - frame.maxY, width: frame.width, height: frame.height)
        return window.convertToScreen(view.convert(local, to: nil))
    }

    struct Reporter: View {
        var body: some View {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { SettingsLanding.shared.iconFrame = proxy.frame(in: .global) }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in SettingsLanding.shared.iconFrame = frame }
                    .onDisappear { SettingsLanding.shared.iconFrame = nil }
            }
        }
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
/// Return opens the first result, Esc empties the field.
private struct SearchField: View {
    @Binding var text: String
    let handle: SearchHandle
    let onSubmit: () -> Void
    @State private var editing = false

    var body: some View {
        SearchBox(text: $text, editing: $editing, handle: handle, onSubmit: onSubmit)
            .padding(.horizontal, 6)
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
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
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
            HStack(spacing: 8) { trailing }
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

/// Two to four choices side by side, as segments in one rounded track on the right of the row.
struct SegmentRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    init(_ title: String, selection: Binding<Value>, options: [Value], label: @escaping (Value) -> String) {
        self.title = title
        _selection = selection
        self.options = options
        self.label = label
    }

    var body: some View {
        LabeledContent {
            FilmSegments(title, selection: $selection, options: options, label: label)
                .fixedSize()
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
