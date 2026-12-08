import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The drawer: a row that slides up above the dock from the chevron at the left end of the bar.
// It holds what the user chose for it, one section at a time: emoji, controls, apps, shortcuts.

enum DrawerSection: String, CaseIterable, Identifiable {
    case emoji, controls, apps, shortcuts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .emoji: return "Emoji"
        case .controls: return "Controls"
        case .apps: return "Apps"
        case .shortcuts: return "Shortcuts"
        }
    }

    var symbol: String {
        switch self {
        case .emoji: return "face.smiling"
        case .controls: return "switch.2"
        case .apps: return "square.grid.2x2"
        case .shortcuts: return "list.bullet"
        }
    }
}

/// One button of the Controls section.
struct DrawerControl: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let run: @MainActor () -> Void

    @MainActor static let all: [DrawerControl] = [
        DrawerControl(id: "screenshot", title: "Screenshot", symbol: "camera.fill") {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"), configuration: NSWorkspace.OpenConfiguration())
        },
        DrawerControl(id: "desktop", title: "Show Desktop", symbol: "menubar.dock.rectangle") { QuickCommands.run("desktop") },
        DrawerControl(id: "dark", title: "Dark Mode", symbol: "circle.lefthalf.filled") { QuickCommands.run("dark") },
        DrawerControl(id: "awake", title: "Keep Awake", symbol: "cup.and.saucer.fill") { QuickCommands.run("awake") },
        DrawerControl(id: "dimmer", title: "Brightness Down", symbol: "sun.min.fill") { stepBrightness(-1) },
        DrawerControl(id: "brighter", title: "Brightness Up", symbol: "sun.max.fill") { stepBrightness(1) },
        DrawerControl(id: "mute", title: "Mute", symbol: "speaker.slash.fill") { QuickCommands.run("mute") },
        DrawerControl(id: "quieter", title: "Volume Down", symbol: "speaker.wave.1.fill") { QuickCommands.run("volumedown") },
        DrawerControl(id: "louder", title: "Volume Up", symbol: "speaker.wave.3.fill") { QuickCommands.run("volumeup") },
        DrawerControl(id: "lock", title: "Lock Screen", symbol: "lock.fill") { QuickCommands.run("lock") },
        DrawerControl(id: "displaysleep", title: "Sleep Displays", symbol: "display") { QuickCommands.run("displaysleep") },
        DrawerControl(id: "wifi", title: "Wi-Fi", symbol: "wifi") { QuickCommands.run("wifi") },
        DrawerControl(id: "bluetooth", title: "Bluetooth", symbol: "dot.radiowaves.right") { QuickCommands.run("bluetooth") },
        DrawerControl(id: "hidden", title: "Hidden Files", symbol: "eye.fill") { QuickCommands.run("hidden") },
        DrawerControl(id: "screensaver", title: "Screen Saver", symbol: "sparkles.tv") { QuickCommands.run("screensaver") },
    ]

    static let standard = ["screenshot", "desktop", "dark", "awake", "dimmer", "brighter", "mute", "quieter", "louder"]

    /// One sixteenth of the range, as the brightness keys step, on the display with the menu bar.
    @MainActor private static func stepBrightness(_ direction: Double) {
        let id = CGMainDisplayID()
        let now = DisplayControl.brightness(id) ?? 0.5
        DisplayControl.setBrightness(id, ((now * 16).rounded() + direction) / 16)
    }
}

@MainActor
final class DrawerStore: ObservableObject {
    static let shared = DrawerStore()

    static let standardEmoji = "😀😂🥹😍🥰😎🤔😭😅🙃😴🤯🥳👍👏🙏💪👀🔥✨🎉❤️💯✅🚀🌈☕️🍕🎧📌"
    static let standardApps = ["Notes", "Calendar", "Reminders", "Photos", "Music", "Maps", "Calculator", "System Settings"]
        .map { "/System/Applications/" + $0 + ".app" }

    @AppStorage("drawer.enabled") var enabled: Bool = true
    @AppStorage("drawer.section") private var sectionRaw: String = DrawerSection.emoji.rawValue
    /// The sections shown, in their order, with commas between.
    @AppStorage("drawer.sections") private var sectionsRaw: String = "emoji,controls,apps,shortcuts"
    @AppStorage("drawer.emoji") var emoji: String = DrawerStore.standardEmoji
    @AppStorage("drawer.controls") private var controlsRaw: String = DrawerControl.standard.joined(separator: ",")
    /// Open is not saved: the dock starts with the drawer shut.
    @Published var open = false
    @Published private(set) var apps: [String]

    private init() {
        apps = UserDefaults.standard.stringArray(forKey: "drawer.apps")
            ?? Self.standardApps.filter { FileManager.default.fileExists(atPath: $0) }
    }

    var sections: [DrawerSection] {
        let listed = sectionsRaw.split(separator: ",").compactMap { DrawerSection(rawValue: String($0)) }
        return listed.isEmpty ? [.emoji] : listed
    }

    func shows(_ section: DrawerSection) -> Bool { sections.contains(section) }

    /// Puts a section in the drawer or takes it out. The last one stays.
    func setShown(_ section: DrawerSection, _ on: Bool) {
        var now = sections
        if on, !now.contains(section) {
            now = DrawerSection.allCases.filter { now.contains($0) || $0 == section }
        } else if !on, now.count > 1 {
            now.removeAll { $0 == section }
        }
        sectionsRaw = now.map(\.rawValue).joined(separator: ",")
    }

    var section: DrawerSection {
        get {
            let chosen = DrawerSection(rawValue: sectionRaw) ?? .emoji
            return sections.contains(chosen) ? chosen : sections[0]
        }
        set { sectionRaw = newValue.rawValue }
    }

    /// The emoji to show: the ones used lately first, then the chosen ones.
    var emojiList: [String] {
        let chosen = emoji.filter { !$0.isWhitespace }.map(String.init)
        var seen = Set<String>()
        return (LauncherStore.shared.recentEmoji.prefix(6) + chosen).filter { seen.insert($0).inserted }
    }

    var controls: [DrawerControl] {
        let ids = controlsRaw.split(separator: ",").map(String.init)
        return ids.compactMap { id in DrawerControl.all.first { $0.id == id } }
    }

    func shows(control id: String) -> Bool { controlsRaw.split(separator: ",").contains { String($0) == id } }

    func setControl(_ id: String, _ on: Bool) {
        let now = Set(controlsRaw.split(separator: ",").map(String.init))
        let next = on ? now.union([id]) : now.subtracting([id])
        // Kept in the order of the full list, so a control lands where it belongs.
        controlsRaw = DrawerControl.all.map(\.id).filter { next.contains($0) }.joined(separator: ",")
    }

    func toggle() {
        withAnimation(Motion.smooth) { open.toggle() }
    }

    /// Types an emoji where the cursor is in the app in front. Without Accessibility it is copied.
    func insert(_ emoji: String) {
        LauncherStore.shared.usedEmoji(emoji)
        guard AX.trusted else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(emoji, forType: .string)
            ClipboardService.shared.noteOwnCopy()
            NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: emoji + " Copied", detail: "Press ⌘V to paste it"))
            return
        }
        SnippetExpander.shared.insert(emoji)
    }

    func addApps(_ paths: [String]) {
        for path in paths where path.hasSuffix(".app") && !apps.contains(path) { apps.append(path) }
        save()
    }

    func removeApp(_ path: String) {
        apps.removeAll { $0 == path }
        save()
    }

    func resetApps() {
        apps = Self.standardApps.filter { FileManager.default.fileExists(atPath: $0) }
        save()
    }

    private func save() { UserDefaults.standard.set(apps, forKey: "drawer.apps") }
}

/// Lays the drawer out at the width of the bar under it, whatever its content would like.
struct DrawerStack: Layout {
    var gap: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let bar = subviews.last else { return .zero }
        let b = bar.sizeThatFits(.unspecified)
        guard subviews.count > 1 else { return b }
        let d = subviews[0].sizeThatFits(ProposedViewSize(width: b.width, height: nil))
        return CGSize(width: b.width, height: d.height + gap + b.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bar = subviews.last else { return }
        let b = bar.sizeThatFits(.unspecified)
        bar.place(at: CGPoint(x: bounds.minX, y: bounds.maxY - b.height), proposal: ProposedViewSize(b))
        guard subviews.count > 1 else { return }
        let d = subviews[0].sizeThatFits(ProposedViewSize(width: b.width, height: nil))
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - b.height - gap - d.height), proposal: ProposedViewSize(width: b.width, height: d.height))
    }
}

/// The chevron at the left end of the bar.
struct DrawerButton: View {
    let size: CGFloat
    @ObservedObject private var drawer = DrawerStore.shared
    @Environment(\.tile) private var t

    var body: some View {
        Button { drawer.toggle() } label: {
            Image(systemName: "chevron.up")
                .font(.system(size: max(11, size * 0.24), weight: .semibold))
                .rotationEffect(.degrees(drawer.open ? 180 : 0))
                .foregroundStyle(t.fg.opacity(0.8))
                .frame(width: (size * 0.52).rounded(), height: size)
                .filmPane(t.fill, edge: t.edge, radius: min(t.radius, Film.Radius.l))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(drawer.open ? "Close the drawer" : "Open the drawer")
        .accessibilityLabel(drawer.open ? "Close the drawer" : "Open the drawer")
    }
}

/// The row above the bar.
struct DockDrawer: View {
    /// Height of the bar's tiles. The drawer is a little lower.
    let h: CGFloat
    @ObservedObject private var drawer = DrawerStore.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var launcher = LauncherStore.shared
    @Environment(\.tile) private var t
    @State private var targeted = false

    private var row: CGFloat { max(30, (h * 0.62).rounded()) }
    /// The corner of the drawer: the bar's corner, for a row this high.
    private var barRadius: CGFloat { t.barRadius * row / max(t.h, 1) }
    /// The corner of a key: the drawer's corner less the space around the keys.
    private var keyRadius: CGFloat { max(Film.Radius.xs, barRadius - 7) }
    private var key: RoundedRectangle { Film.shape(keyRadius) }

    var body: some View {
        HStack(spacing: 8) {
            if drawer.sections.count > 1 {
                HStack(spacing: 4) {
                    ForEach(drawer.sections) { section in tab(section) }
                }
                Rectangle().fill(t.fg.opacity(0.14)).frame(width: 1, height: row * 0.56)
            }
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(drawer.section)
                .transition(.opacity)
        }
        .frame(height: row)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(BarSurface(look: LayoutStore.shared.look, radius: barRadius))
        .overlay {
            if targeted {
                Film.shape(barRadius).strokeBorder(t.fg.opacity(0.6), lineWidth: 1)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { url in
                guard url.pathExtension == "app" else { return }
                drawer.addApps([url.path])
                drawer.section = .apps
            }
            return true
        }
        .animation(.easeOut(duration: 0.16), value: drawer.section)
    }

    private func tab(_ section: DrawerSection) -> some View {
        let active = drawer.section == section
        return Button { drawer.section = section } label: {
            Image(systemName: section.symbol)
                .font(.system(size: row * 0.36, weight: .semibold))
                .foregroundStyle(active ? (t.isLight ? Color.white : Color.black) : t.fg.opacity(0.75))
                .frame(width: (row * 1.35).rounded(), height: row)
                .filmPane(active ? t.fg : t.fill, edge: active ? t.fg : t.edge, radius: keyRadius)
                .contentShape(key)
        }
        .buttonStyle(PressableStyle())
        .help(section.title)
        .accessibilityLabel(section.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private var content: some View {
        switch drawer.section {
        case .emoji: scrolling { emoji }
        case .controls: scrolling { controls }
        case .apps: scrolling { apps }
        case .shortcuts: scrolling { shortcuts }
        }
    }

    private func scrolling<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) { content() }
        }
        .frame(height: row)
    }

    @ViewBuilder private var emoji: some View {
        ForEach(drawer.emojiList, id: \.self) { char in
            Button { drawer.insert(char) } label: {
                Text(char)
                    .font(.system(size: row * 0.6))
                    .frame(width: row, height: row)
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverKeyStyle(shape: key))
            .help(AX.trusted ? "Type " + char : "Copy " + char)
            .contextMenu {
                if drawer.emoji.contains(char) {
                    Button("Remove from Drawer") { drawer.emoji = drawer.emoji.replacingOccurrences(of: char, with: "") }
                }
                Button("Choose Emoji…") { AppDelegate.shared?.showSettings(pane: .dock) }
            }
        }
    }

    @ViewBuilder private var controls: some View {
        ForEach(drawer.controls) { control in
            Button { control.run() } label: {
                Image(systemName: control.symbol)
                    .font(.system(size: row * 0.38, weight: .semibold))
                    .foregroundStyle(t.fg.opacity(0.9))
                    .frame(width: (row * 1.35).rounded(), height: row)
                    .filmPane(t.fill, edge: t.edge, radius: keyRadius)
                    .contentShape(key)
            }
            .buttonStyle(PressableStyle())
            .help(control.title)
            .accessibilityLabel(control.title)
            .contextMenu {
                Button("Remove from Drawer") { drawer.setControl(control.id, false) }
                Button("Choose Controls…") { AppDelegate.shared?.showSettings(pane: .dock) }
            }
        }
    }

    @ViewBuilder private var apps: some View {
        ForEach(drawer.apps, id: \.self) { path in
            Button { open(path) } label: {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .frame(width: row * 0.9, height: row * 0.9)
                    .frame(width: row, height: row)
                    .contentShape(Rectangle())
            }
            .buttonStyle(HoverKeyStyle(shape: key))
            .help(FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""))
            .contextMenu {
                Button("Remove from Drawer") { drawer.removeApp(path) }
            }
        }
        Button(action: addApps) {
            Image(systemName: "plus")
                .font(.system(size: row * 0.34, weight: .semibold))
                .foregroundStyle(t.fg.opacity(0.6))
                .frame(width: row, height: row)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverKeyStyle(shape: key))
        .help("Add apps to the drawer")
        .accessibilityLabel("Add apps")
    }

    @ViewBuilder private var shortcuts: some View {
        if prefs.shortcutNames.isEmpty {
            Button("Choose Shortcuts…") { AppDelegate.shared?.showSettings(pane: .layout) }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(t.fg.opacity(0.7))
                .padding(.horizontal, 12)
                .frame(height: row)
                .filmPane(t.fill, edge: t.edge, radius: keyRadius)
        }
        ForEach(prefs.shortcutNames, id: \.self) { name in
            Button { ShortcutsRunner.run(name) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill").font(.system(size: row * 0.3, weight: .semibold)).foregroundStyle(t.dim)
                    Text(name).font(.system(size: max(11, row * 0.32), weight: .semibold)).lineLimit(1)
                }
                .foregroundStyle(t.fg)
                .padding(.horizontal, 12)
                .frame(height: row)
                .filmPane(t.fill, edge: t.edge, radius: keyRadius)
                .contentShape(key)
            }
            .buttonStyle(PressableStyle())
            .help("Run " + name)
        }
    }

    private func open(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
    }

    private func addApps() {
        let chosen = TilePrompt.details(for: .app).compactMap(\.path)
        drawer.addApps(chosen)
    }
}

/// A key with no box until the pointer is over it: then a rounded fill, nothing grows.
struct HoverKeyStyle: ButtonStyle {
    let shape: RoundedRectangle
    @Environment(\.tile) private var t

    func makeBody(configuration: Configuration) -> some View {
        HoverKey(configuration: configuration, shape: shape, fill: t.fg.opacity(0.08), pressed: t.fg.opacity(0.14))
    }

    private struct HoverKey: View {
        let configuration: ButtonStyleConfiguration
        let shape: RoundedRectangle
        let fill: Color
        let pressed: Color
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(configuration.isPressed ? pressed : hovering ? fill : Color.clear, in: shape)
                .animation(Film.ease, value: hovering)
                .animation(Film.ease, value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

/// The drawer's settings, in the dock's pane.
struct DrawerSettings: View {
    @ObservedObject private var drawer = DrawerStore.shared

    var body: some View {
        SettingsSection("Drawer") {
            ToggleRow(title: "Drawer above the dock", isOn: $drawer.enabled)
            ForEach(DrawerSection.allCases) { section in
                ToggleRow(title: section.title, isOn: Binding(get: { drawer.shows(section) }, set: { drawer.setShown(section, $0) }))
                    .disabled(!drawer.enabled)
            }
            SettingsRow("Emoji") {
                TextField("", text: $drawer.emoji)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .frame(width: 240, height: 28)
                    .filmPane(Film.well, radius: Film.Radius.m)
                Button("Reset") { drawer.emoji = DrawerStore.standardEmoji }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
            .disabled(!drawer.enabled || !drawer.shows(.emoji))
            SettingsRow("Controls") {
                Menu(String(drawer.controls.count) + " Shown") {
                    ForEach(DrawerControl.all) { control in
                        Toggle(control.title, isOn: Binding(get: { drawer.shows(control: control.id) }, set: { drawer.setControl(control.id, $0) }))
                    }
                }
                .fixedSize()
            }
            .disabled(!drawer.enabled || !drawer.shows(.controls))
            SettingsRow("Apps") {
                Text(String(drawer.apps.count)).foregroundStyle(.secondary)
                Button("Add…") { drawer.addApps(TilePrompt.details(for: .app).compactMap(\.path)) }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
                Button("Reset") { drawer.resetApps() }
                    .buttonStyle(FilmButtonStyle(kind: .secondary))
            }
            .disabled(!drawer.enabled || !drawer.shows(.apps))
        }
    }
}
