import AppKit
import SwiftUI

// The settings window, laid out the way System Settings is: a sidebar of panes with a search
// field on the left, and one pane of grouped rows on the right.

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, features
    case dock, appearance, layout, widgets, spaces
    case notch, notices, clipboard, music, lyrics, glow, focus
    case windows, launcher, screenshots, finder, wheel, shortcuts, carrier, portal, wallpaper
    case panel, tools, input, sound
    case permissions

    var id: String { rawValue }

    /// The sidebar, top to bottom, with a gap between groups.
    static let groups: [[SettingsPane]] = [
        [.general, .features],
        [.dock, .appearance, .layout, .widgets, .spaces],
        [.notch, .notices, .clipboard, .music, .lyrics, .glow, .focus],
        [.windows, .launcher, .screenshots, .finder, .wheel, .shortcuts, .carrier, .portal, .wallpaper],
        [.panel, .tools, .input, .sound],
        [.permissions],
    ]

    var title: String {
        switch self {
        case .general: return "General"
        case .features: return "Features"
        case .dock: return "Dock"
        case .appearance: return "Appearance"
        case .layout: return "Apps"
        case .widgets: return "Widgets"
        case .spaces: return "Spaces"
        case .notch: return "Notch"
        case .notices: return "Notices"
        case .clipboard: return "Clipboard"
        case .music: return "Music"
        case .lyrics: return "Desktop Lyrics"
        case .glow: return "Screen Glow"
        case .focus: return "Focus"
        case .windows: return "Windows"
        case .launcher: return "Launcher"
        case .screenshots: return "Screenshots"
        case .finder: return "Finder"
        case .wheel: return "Wheel"
        case .shortcuts: return "Shortcuts"
        case .carrier: return "Carrier"
        case .portal: return "Portal"
        case .wallpaper: return "Wallpaper"
        case .panel: return "Menu Bar Panel"
        case .tools: return "Tools"
        case .input: return "Mouse & Keyboard"
        case .sound: return "Sound"
        case .permissions: return "Permissions"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .features: return "switch.2"
        case .dock: return "dock.rectangle"
        case .appearance: return "paintbrush.fill"
        case .layout: return "square.grid.3x3.fill"
        case .widgets: return "square.grid.2x2.fill"
        case .spaces: return "square.stack.3d.up.fill"
        case .notch: return "rectangle.topthird.inset.filled"
        case .notices: return "bell.badge.fill"
        case .clipboard: return "list.clipboard.fill"
        case .music: return "music.note"
        case .lyrics: return "music.mic"
        case .glow: return "light.max"
        case .focus: return "moon.fill"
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
        case .input: return "computermouse.fill"
        case .sound: return "speaker.wave.2.fill"
        case .permissions: return "hand.raised.fill"
        }
    }

    /// The color of the icon in the sidebar.
    var color: Color {
        switch self {
        case .general, .permissions, .shortcuts: return Color(nsColor: .systemGray)
        case .dock, .notch, .launcher: return Color(white: 0.2)
        case .appearance, .windows: return Color(nsColor: .systemBlue)
        case .layout, .screenshots: return Color(nsColor: .systemOrange)
        case .widgets, .carrier, .features: return Color(nsColor: .systemGreen)
        case .spaces, .portal, .lyrics, .glow: return Color(nsColor: .systemPurple)
        case .wheel: return Color(nsColor: .systemOrange)
        case .notices: return Color(nsColor: .systemRed)
        case .clipboard, .finder: return Color(nsColor: .systemTeal)
        case .music: return Color(nsColor: .systemPink)
        case .focus: return Color(nsColor: .systemIndigo)
        case .wallpaper: return Color(nsColor: .systemCyan)
        case .panel: return Color(nsColor: .systemIndigo)
        case .tools: return Color(nsColor: .systemOrange)
        case .input: return Color(nsColor: .systemGray)
        case .sound: return Color(nsColor: .systemPink)
        }
    }

    var summary: String {
        switch self {
        case .general: return "Whether Perch is the dock, and what happens to the system Dock."
        case .features: return "One switch for every part of Perch. Turn off what you do not use."
        case .dock: return "The size of the dock, when it hides, and what it shows for open apps."
        case .appearance: return "The colors of the bar and its tiles."
        case .layout: return "The apps in the dock, their order, and the gaps between them."
        case .widgets: return "The tiles in the dock, the clocks and the weather."
        case .spaces: return "Whole docks you switch between."
        case .notch: return "The panel at the top of the display."
        case .notices: return "The banners that drop out of the notch."
        case .clipboard: return "The history of what you copy."
        case .music: return "The music tile, the cards and the players."
        case .lyrics: return "The words of the song on the desktop, lit as they are sung."
        case .glow: return "Light round the edges of the screen that moves with the music."
        case .focus: return "The apps and sites a focus session keeps away."
        case .windows: return "The window switcher on ⌘ Tab, and halves, quarters and thirds of the screen."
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
        case .input: return "The mouse wheel, the extra buttons and keys that are held back."
        case .sound: return "A volume for each app, the order of outputs and a key for the microphone."
        case .permissions: return "What macOS lets Perch see and control."
        }
    }

    /// The names of the settings in the pane, for the search field.
    var keywords: [String] {
        switch self {
        case .general: return ["Use Perch as the dock", "Hide the system Dock", "Open Perch at login", "Opening animation", "Icon in the menu bar", "Screen time count"]
        case .features: return ["Turn features off", "Switch off parts of Perch", "Customize", "Icon in the menu bar", "Opening animation", "Tabs of the panel", "Search field in the panel", "Camera and microphone dots", "Claude Code sessions", "Screen time count", "Listening log", "Text from the screen", "AI answers", "Keys that switch Spaces"]
        case .dock: return ["Tile and icon size", "Spacing", "Gap from screen edge", "Magnification", "Hide Perch automatically", "Hide after", "Open apps that are not in the dock", "Dots under open apps", "Window previews", "A dock on every display"]
        case .appearance: return ["Palette", "Match the wallpaper", "Tint", "Tint strength", "Picture in the bar", "Blur", "Liquid Glass", "Corner radius", "Border", "Shadow", "Tile color", "Tile strength", "Accent", "Gauge colors", "Tint app icons"]
        case .layout: return ["Add app", "Remove app", "Search apps", "Pinned apps", "Spacer", "Line", "Groups", "Shortcuts tile", "Copy the apps of the system Dock"]
        case .widgets: return ["Tiles", "Add widgets", "Presets", "Edit dock", "Time format", "Second hand", "Weather", "City", "Location", "Units"]
        case .spaces: return ["New Space", "Duplicate Space", "Numbered switcher", "Keys that switch Spaces"]
        case .notch: return ["Show the panel", "Panel on every display", "Open when the pointer rests on it", "Pill width", "Pill height", "Glass or black panel", "Picture in the panel", "Dim the screen", "Tabs", "Search field", "Live activities", "Camera and microphone dots", "Claude Code"]
        case .notices: return ["Power", "Bluetooth headphones", "Finished downloads", "Volume", "Brightness and keyboard light", "Messages"]
        case .clipboard: return ["Clipboard history", "Screenshots", "Link previews", "Apps left out of the history", "Clear history", "Text from the screen"]
        case .music: return ["Music tile", "Hide the tile when nothing is playing", "Card in the panel", "Floating player", "Full-screen player", "Particles", "Song colors", "Listening log", "Spotify queue", "Lyrics"]
        case .lyrics: return ["Lyrics on the desktop", "Style", "Text effects", "Pictures", "Karaoke dot", "Size", "Movement", "Glow", "Opacity", "Colors from the album art", "Show the lyrics", "Displays", "Sync", "Earlier", "Later"]
        case .glow: return ["Screen glow", "Edge light", "Music Sync", "Idle Glow", "Flow", "Pulse", "Thickness", "Brightness", "Corner radius", "Cover the menu bar and Dock", "Presets", "Colors from the album art", "Sensitivity", "Sound level", "Displays", "Frame rate limit", "Pause for full-screen videos and games", "On battery", "Hide the glow from screen recordings", "Show or hide the glow", "System Audio Recording"]
        case .focus: return ["Apps kept away", "Sites kept away"]
        case .windows: return ["Window switcher", "⌘ Tab", "Command Tab", "Tile windows", "Snap a window dragged to an edge", "Gap between tiled windows", "Halves", "Quarters", "Thirds", "Tiling keys"]
        case .launcher: return ["Use the launcher", "Spotlight", "⌘ Space", "AI answers", "API key", "Model", "Web search", "Commands", "Snippets"]
        case .screenshots: return ["Screenshot tool", "Screenshot keys", "Scrolling capture", "Annotate", "Pin a screenshot", "Where screenshots are saved"]
        case .finder: return ["Cut and paste files", "New File in Finder's menu"]
        case .wheel: return ["File wheel", "Convert a file while dragging", "File converter", "Compress", "Remove metadata", "Merge PDFs", "AirDrop", "Copy Path", "Shortcuts wheel", "Settings of the wheel"]
        case .shortcuts: return ["Custom shortcuts", "Record keys", "Import shortcuts", "Export shortcuts", "Shell script"]
        case .carrier: return ["Receive pictures from a phone", "Pairing code", "Arrivals on the Shelf", "Where pictures are saved"]
        case .portal: return ["Arrival animation", "Courier", "Signal", "Comet", "Teletype", "Tunnel", "Balloon", "Rocket", "Warp Jump", "UFO", "Black Hole", "Satellite", "Lightning", "Volcano", "Tornado", "Hologram", "Dragon", "Magic Hat", "Glitch", "A different one each time", "Show each arrival on the whole screen", "Play on Screen"]
        case .wallpaper: return ["Gradients", "Rings", "Ring size", "Definition", "Set as wallpaper", "Wallpaper behind Settings"]
        case .panel: return ["Menu bar panel", "Tabs of the menu bar panel", "Readings in the menu bar", "CPU in the menu bar", "Alerts", "Temperature alert", "Disk full alert"]
        case .tools: return ["Quit on close", "Green button", "Maximize", "Dock click minimizes", "Focus follows mouse", "Apps to leave alone", "Paste as plain text", "Clean links", "Tracking parameters", "Empty the clipboard", "Rename with F2", "Disk images", "Quick panel", "Tool ring", "Radial menu", "Color picker", "Scratchpad", "Camera mirror", "Bluetooth on sleep", "Keep awake"]
        case .input: return ["Reverse scrolling", "Invert scroll", "Smooth scrolling", "Linear scrolling", "Scroll sideways", "Side buttons", "Mouse buttons", "Double click filter", "Key debounce", "Hyper key", "Caps Lock", "Hold to quit", "Hold to close"]
        case .sound: return ["Volume mixer", "Volume for each app", "Output switcher", "Preferred devices", "Device priority", "Mute microphone", "Music app"]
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
    static let sidebar: CGFloat = 236
    /// The space left and right of the rows, the same as a grouped form leaves.
    static let margin: CGFloat = 20
    /// The strip at the top, as tall as the title bar of the window.
    static let header: CGFloat = 52
    /// Width of a pane between its margins.
    static let content: CGFloat = window.width - sidebar - 1 - margin * 2
}

struct SettingsView: View {
    @ObservedObject private var router = SettingsRouter.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var search = SearchHandle()

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
            detail
        }
        .frame(
            minWidth: SettingsMetrics.window.width, maxWidth: .infinity,
            minHeight: SettingsMetrics.minHeight, maxHeight: .infinity
        )
        .background(Color(nsColor: .windowBackgroundColor))
        .background(shortcuts)
        .ignoresSafeArea()
    }

    private var hits: [SettingsHit] { SettingsHit.all(for: router.query) }
    private var searching: Bool { !router.query.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            SearchField(text: $router.query, handle: search) {
                if let first = hits.first { router.pane = first.pane }
            }
            .padding(.horizontal, 10)
            .padding(.top, SettingsMetrics.header)
            .padding(.bottom, 4)
            if searching { resultList } else { paneList }
        }
        .frame(width: SettingsMetrics.sidebar)
        .frame(maxHeight: .infinity)
        .background(VisualEffect(material: .sidebar))
    }

    private var paneList: some View {
        List(selection: Binding<SettingsPane?>(
            get: { router.pane },
            set: { if let pane = $0 { router.pane = pane } }
        )) {
            Section { identity.selectionDisabled() }
            ForEach(SettingsPane.groups, id: \.self) { group in
                Section {
                    ForEach(group) { pane in
                        Label { Text(pane.title) } icon: { PaneBadge(pane: pane) }
                            .tag(pane)
                            .help(pane.summary)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    /// Perch itself at the top of the list, where System Settings shows the account.
    private var identity: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Perch").font(.system(size: 13, weight: .semibold))
                Text("Version " + version)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var resultList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                if hits.isEmpty {
                    Text("No results")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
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

    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    HistoryButton(symbol: "chevron.left", label: "Back", enabled: !router.backStack.isEmpty) { router.goBack() }
                    HistoryButton(symbol: "chevron.right", label: "Forward", enabled: !router.forwardStack.isEmpty) { router.goForward() }
                }
                Text(router.pane.title)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 14)
            .frame(height: SettingsMetrics.header)
            paneBody
                .id(router.pane)
                .environment(\.settingsHero, router.pane)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                if prefs.wallpaperBackdrop {
                    // The desktop picture as a tint: blurred until no shape is left, and veiled so
                    // the rows over it stay as readable as on a plain window.
                    WallpaperFill().blur(radius: 70).opacity(0.4).accessibilityHidden(true)
                    Color(nsColor: .windowBackgroundColor).opacity(0.7)
                }
            }
            .clipped()
        }
    }

    @ViewBuilder
    private var paneBody: some View {
        switch router.pane {
        case .general: GeneralPane()
        case .features: FeaturesPane()
        case .dock: DockPane()
        case .appearance: AppearancePane()
        case .layout: LayoutPane()
        case .widgets: WidgetsPane()
        case .spaces: SpacesPane()
        case .notch: NotchPane()
        case .notices: NoticesPane()
        case .clipboard: ClipboardPane()
        case .music: MusicPane()
        case .lyrics: LyricsPane()
        case .glow: GlowPane()
        case .focus: FocusPane()
        case .windows: TilingPane()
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
        case .input: InputPane()
        case .sound: SoundPane()
        case .permissions: PermissionsPane()
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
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

/// The colored square with a white symbol that marks a pane, as in System Settings.
struct PaneBadge: View {
    let pane: SettingsPane
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(pane.color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: pane.symbol)
                    .font(.system(size: size * 0.56, weight: .medium))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

private struct ResultRow: View {
    let hit: SettingsHit
    let current: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                PaneBadge(pane: hit.pane)
                VStack(alignment: .leading, spacing: 0) {
                    Text(hit.title).font(.system(size: 13)).lineLimit(1)
                    if hit.title != hit.pane.title {
                        Text(hit.pane.title).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.08 : current ? 0.05 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(hit.title == hit.pane.title ? hit.title : hit.title + ", in " + hit.pane.title)
        .accessibilityAddTraits(current ? .isSelected : [])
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

/// The system's own search field. Return opens the first result, Esc empties the field.
private struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let handle: SearchHandle
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Search"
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
        var parent: SearchField
        init(_ parent: SearchField) { self.parent = parent }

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

/// Press feedback for custom buttons: a slight squeeze, or only a dim with Reduce Motion on.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: Pane building blocks

/// The rows of a pane: a grouped form, the kind System Settings is made of.
struct SettingsForm<Content: View>: View {
    @Environment(\.settingsHero) private var hero
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Form {
            if let hero { Section { PaneHero(pane: hero) } }
            content
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        // Rows a little taller than the form's own, closer to System Settings.
        .environment(\.defaultMinListRowHeight, 40)
    }
}

/// The top of a pane, as System Settings has it: the pane's badge and its name. No line about
/// what the pane is for: Maxwell reads explanations under titles as generated UI.
struct PaneHero: View {
    let pane: SettingsPane

    var body: some View {
        VStack(spacing: 6) {
            PaneBadge(pane: pane, size: 54)
                .padding(.bottom, 4)
            Text(pane.title)
                .font(.system(size: 17, weight: .bold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The pane whose header the form shows at its top. SettingsView sets it for the pane on screen;
/// forms anywhere else, and panes that open with the dock preview, show none.
private struct SettingsHeroKey: EnvironmentKey {
    static let defaultValue: SettingsPane? = nil
}

extension EnvironmentValues {
    var settingsHero: SettingsPane? {
        get { self[SettingsHeroKey.self] }
        set { self[SettingsHeroKey.self] = newValue }
    }
}

/// The back and forward arrows of the title bar.
private struct HistoryButton: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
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
            // The live dock stands where other panes have their header.
            SettingsForm { content }
                .environment(\.settingsHero, nil)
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
                    .padding(.horizontal, 10)
            }
        }
    }
}

extension View {
    /// Small secondary text under a control or a group.
    func settingsCaption() -> some View {
        font(.system(size: 11))
            .foregroundStyle(.secondary)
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
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { SettingsLabel(title: title, caption: caption) }
            .toggleStyle(.switch)
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var display: (Double) -> String = { String(format: "%.0f", $0) }

    var body: some View {
        LabeledContent {
            HStack(spacing: 10) {
                Slider(value: $value, in: range) { Text(title) }
                    .labelsHidden()
                    .frame(width: 180)
                    .accessibilityValue(display(value))
                Text(display(value))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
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
        Picker(title, selection: $selection) {
            ForEach(options, id: \.self) { option in
                Text(label(option)).tag(option)
            }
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
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack(alignment: .bottom) {
            WallpaperFill()
            BarPreview(
                tiles: store.visibleTiles(editing: false, playing: media.now != nil),
                look: store.look, pinned: store.space.pinned, h: 44, maxWidth: Self.size.width - 32
            )
            .padding(.bottom, 14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.14)))
        .padding(.horizontal, SettingsMetrics.margin)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the dock with the current settings")
        .onAppear { Wallpaper.shared.load() }
    }
}
