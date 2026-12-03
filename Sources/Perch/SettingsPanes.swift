import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// The panes of the settings window (the wallpaper pane is in WallpaperStudio.swift). Shared controls and the dock preview are in SettingsView.swift.

private func percent(_ value: Double) -> String { String(Int((value * 100).rounded())) + "%" }
private func points(_ value: Double) -> String { String(Int(value.rounded())) + " pt" }

// MARK: General

struct GeneralPane: View {
    @ObservedObject private var prefs = Prefs.shared
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSection("Perch Dock") {
                ToggleRow(
                    title: "Use Perch as the dock",
                    caption: "Off takes Perch off the screen and puts the system Dock back as it was. Nothing restarts.",
                    isOn: Binding(
                        get: { prefs.dockEnabled },
                        set: { AppDelegate.shared?.setDockEnabled($0) }
                    )
                )
            }
            SettingsSection("Displays", note: "With more than one display.") {
                ToggleRow(
                    title: "A dock on every display",
                    caption: "Each other display shows a Space of its own, with its own tiles, apps and colors. Right-click that dock to add widgets or to show another Space there. A Space is on one display at a time.",
                    isOn: $prefs.perDisplay
                )
                .onChange(of: prefs.perDisplay) { SecondaryDocks.shared.apply() }
            }
            SettingsSection("System Dock") {
                ToggleRow(
                    title: "Hide the system Dock",
                    caption: "Perch takes its place. The Dock is parked out of sight at the right edge, and comes back as it was when you turn this off or quit Perch.",
                    isOn: Binding(
                        get: { prefs.hideNativeDock },
                        set: { AppDelegate.shared?.setNativeDockHidden($0) }
                    )
                )
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    let hidden = NativeDock.isHidden
                    Label(dockStatus(hidden: hidden), systemImage: hidden ? "eye.slash" : "eye")
                        .settingsCaption()
                }
            }
            SettingsSection("Perch") {
                ToggleRow(
                    title: "Hide Perch automatically",
                    caption: "It comes back when the pointer reaches the bottom of the screen.",
                    isOn: $prefs.autohide
                )
                SliderRow(
                    title: "Hide after",
                    value: $prefs.hideDelay,
                    range: 0...2,
                    display: { String(format: "%.1f s", $0) }
                )
                .disabled(!prefs.autohide)
                ToggleRow(
                    title: "Show open apps that are not pinned in the bar",
                    caption: "Only without an Active Apps tile. With that tile, open apps collect there and the bar keeps its width.",
                    isOn: $prefs.showRunning
                )
                .onChange(of: prefs.showRunning) { DockModel.shared.rebuild() }
                ToggleRow(
                    title: "Window previews",
                    caption: "Rest the pointer on an open app to see its windows.",
                    isOn: $prefs.previews
                )
            }
            SettingsSection("Window Switcher", note: "In place of the system's ⌘ Tab.") {
                ToggleRow(
                    title: "Show windows on ⌘ Tab",
                    caption: "Hold ⌘ and press Tab to see a picture of every open window. Tab goes to the next one, and letting go of ⌘ opens the one marked. W closes that window, Q quits its app, Esc leaves things as they are.",
                    isOn: $prefs.switcher
                )
                .onChange(of: prefs.switcher) { WindowSwitcher.shared.apply() }
                if prefs.switcher {
                    TimelineView(.periodic(from: .now, by: 2)) { _ in switcherStatus }
                }
            }
            SettingsSection("Startup") {
                ToggleRow(title: "Open Perch at login", isOn: Binding(
                    get: { loginEnabled },
                    set: { setLogin($0) }
                ))
                if let loginError {
                    Label(loginError, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// What stands between the setting and a working switcher, with the button that fixes it.
    @ViewBuilder
    private var switcherStatus: some View {
        if !AX.trusted {
            HStack(alignment: .top, spacing: 12) {
                Label("Perch cannot see ⌘ Tab without the Accessibility permission. Until then the system's switcher stays.", systemImage: "exclamationmark.circle")
                    .settingsCaption()
                Spacer(minLength: 12)
                Button("Allow Accessibility…") { AX.prompt() }.controlSize(.small)
            }
        } else if !CGPreflightScreenCaptureAccess() {
            HStack(alignment: .top, spacing: 12) {
                Label("Without Screen Recording the cards show app icons, not pictures. Perch sees a new grant only after it restarts.", systemImage: "exclamationmark.circle")
                    .settingsCaption()
                Spacer(minLength: 12)
                Button("Allow Screen Recording…") { PreviewController.shared.requestScreenAccess() }.controlSize(.small)
            }
        } else {
            Label("⌘ Tab shows your windows now.", systemImage: "checkmark.circle").settingsCaption()
        }
    }

    private func dockStatus(hidden: Bool) -> String {
        if hidden { return "The system Dock is hidden now." }
        if !prefs.dockEnabled { return "The system Dock is showing, because Perch's dock is off." }
        if prefs.hideNativeDock { return "The system Dock is not put away yet. Perch does that within a few seconds." }
        return "The system Dock is showing."
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Perch could not change the login item: " + error.localizedDescription
        }
        loginEnabled = SMAppService.mainApp.status == .enabled
    }
}

// MARK: Appearance

struct AppearancePane: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var wallpaper = Wallpaper.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DockStage().padding(.bottom, 24)
            SettingsSection("Palette", note: "A starting point for this Space. Every value below can still change.") {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(Palette.all) { palette in
                        PaletteSwatch(palette: palette, selected: store.look == palette.look) { store.apply(palette) }
                    }
                }
                HStack(spacing: 8) {
                    Button("Match the Wallpaper") {
                        if let image = wallpaper.image, let look = Palette.matching(image) {
                            store.setLook { $0 = look }
                        }
                    }
                    .disabled(wallpaper.image == nil)
                    Text(wallpaper.image == nil
                        ? "Perch cannot read this desktop picture (a moving or dynamic wallpaper)."
                        : "Dark tiles in the picture's color, with its most vivid color as the accent.")
                        .settingsCaption()
                }
            }
            SettingsSection("Bar") {
                colorRow("Tint", Binding(get: { prefs.tint }, set: { prefs.tint = $0 }))
                SliderRow(title: "Tint strength", value: $prefs.opacity, range: 0...1, display: percent)
                HStack(spacing: 8) {
                    Text("Picture").font(.system(size: 13))
                    Spacer(minLength: 12)
                    if let name = store.look.barImage {
                        Button("Remove") {
                            store.setLook { $0.barImage = nil }
                            // Another Space may still show the same picture.
                            if !store.spaces.contains(where: { $0.look.barImage == name }) { BarPicture.discard(name) }
                        }
                    }
                    Button("Choose…", action: chooseBarPicture)
                }
                .controlSize(.small)
                Text("A picture fills the bar, under the tint. Lower the tint strength to see more of it.").settingsCaption()
                ToggleRow(title: "Blur what is behind the dock", isOn: $prefs.blur)
                if Glass.exists {
                    ToggleRow(
                        title: "Liquid Glass",
                        caption: "The blur is drawn as the glass of macOS 26: it bends and catches the light of what is behind it. Lower the tint strength to see more of it. Also used by the notch panel's glass backgrounds, open folders and the player.",
                        isOn: $prefs.liquidGlass
                    )
                    .disabled(!prefs.blur)
                }
                SliderRow(title: "Corner radius", value: $prefs.cornerRadius, range: 0...40, display: points)
                SliderRow(title: "Border", value: $prefs.borderOpacity, range: 0...0.6, display: percent)
                ToggleRow(title: "Shadow", isOn: $prefs.shadow)
            }
            SettingsSection("Tiles", note: "The boxes the widgets sit in. Text turns dark or light to stay readable.") {
                colorRow("Tile color", Binding(get: { prefs.tileColor }, set: { prefs.tileColor = $0 }))
                SliderRow(title: "Tile strength", value: $prefs.tileOpacity, range: 0...1, display: percent)
                colorRow("Accent", Binding(get: { prefs.accent }, set: { prefs.accent = $0 }))
                ToggleRow(
                    title: "One color for every gauge",
                    caption: "Off gives the processor, memory, graphics and network each their own color.",
                    isOn: $prefs.monoGauges
                )
            }
            SettingsSection("Icons") {
                SliderRow(title: "Tile and icon size", value: $prefs.iconSize, range: 36...96, display: points)
                SliderRow(title: "Spacing", value: $prefs.spacing, range: 0...24, display: points)
                ToggleRow(title: "Magnify the icon under the pointer", isOn: $prefs.magnify)
                SliderRow(
                    title: "Magnification",
                    value: $prefs.magnifyScale,
                    range: 1.05...1.8,
                    display: { String(format: "%.2f×", $0) }
                )
                .disabled(!prefs.magnify)
                ToggleRow(title: "Dots under open apps", isOn: $prefs.indicators)
                ToggleRow(
                    title: "Tint app icons with the accent color",
                    caption: "To give one app its own picture instead, right-click it in the dock and choose Choose Icon.",
                    isOn: $prefs.tintIcons
                )
            }
            SettingsSection("Position") {
                SliderRow(title: "Gap from screen edge", value: $prefs.bottomGap, range: 0...40, display: points)
            }
        }
    }

    private func chooseBarPicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use Picture"
        guard panel.runModal() == .OK, let url = panel.url, let name = BarPicture.adopt(url) else { return }
        store.setLook { $0.barImage = name }
    }

    private func colorRow(_ title: String, _ color: Binding<Color>) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13))
            Spacer(minLength: 12)
            ColorPicker(title, selection: color, supportsOpacity: false).labelsHidden()
        }
    }
}

private struct PaletteSwatch: View {
    let palette: Palette
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let style = TileStyle(look: palette.look, preview: true)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                WallpaperFill()
                    .frame(height: 44)
                    .overlay {
                        // A bar with three tiles, one showing the accent.
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { index in
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(style.fill)
                                    .frame(width: index == 0 ? 22 : 13, height: 13)
                                    .overlay {
                                        if index == 0 {
                                            Capsule().fill(style.accent).frame(width: 12, height: 3)
                                        } else {
                                            Circle().fill(style.fg.opacity(0.75)).frame(width: 4, height: 4)
                                        }
                                    }
                            }
                        }
                        .padding(4)
                        .background(BarSurface(look: palette.look, radius: 6, preview: true, shadow: false))
                    }
                    .clipShape(frame)
                    .overlay(frame.strokeBorder(
                        selected ? Color.accentColor : Color.primary.opacity(0.14),
                        lineWidth: selected ? 2 : 1
                    ))
                HStack(spacing: 4) {
                    Text(palette.name)
                        .font(.system(size: 12, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(palette.name + " palette")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Layout

struct LayoutPane: View {
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var selection: String?
    @State private var confirmImport = false
    @State private var shortcuts: [String] = []
    @State private var shortcutsLoaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DockStage().padding(.bottom, 24)
            SettingsSection("Pinned", note: "Drag rows to reorder. A spacer puts room, or a line, between groups of apps.") {
                list
                HStack(spacing: 8) {
                    Button("Add App…") { addApps() }
                    Menu("Add Spacer") {
                        ForEach(SpacerStyle.allCases) { style in
                            Button(style.title) { addSpacer(style) }
                        }
                    } primaryAction: {
                        addSpacer(.medium)
                    }
                    .fixedSize()
                    Spacer(minLength: 0)
                }
                Text(selection == nil
                    ? "A new spacer goes at the end. Select a row first to put it right after that row."
                    : "The new spacer goes right after the selected row.")
                    .settingsCaption()
            }
            SettingsSection("Groups", note: "Up to nine apps behind one tile.") {
                Text("Right-click a pinned app in the dock and choose Move to Group, or drop apps from Finder onto a group tile.")
                    .settingsCaption()
                Button("Add an Empty Group") { store.add(.appGroup) }
            }
            if store.has(.shortcuts) {
                SettingsSection("Shortcuts tile", note: "The shortcuts in its menu.") {
                    shortcutChooser
                }
            }
            SettingsSection("Start over") {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Copy the system Dock layout").font(.system(size: 13))
                        Text("Replaces the pinned apps and removes your spacers.").settingsCaption()
                    }
                    Spacer(minLength: 12)
                    Button("Copy Layout…") { confirmImport = true }
                }
            }
        }
        .confirmationDialog(
            "Replace the pinned apps with the system Dock layout?",
            isPresented: $confirmImport
        ) {
            Button("Replace Layout", role: .destructive) {
                selection = nil
                model.reimportSystemDock()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current order and all spacers are removed.")
        }
        .task(id: store.has(.shortcuts)) {
            guard store.has(.shortcuts), !shortcutsLoaded else { return }
            shortcuts = await Task.detached { ShortcutsRunner.list() }.value
            shortcutsLoaded = true
        }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(model.pinned, id: \.self) { entry in
                LayoutRow(entry: entry, onRestyle: { selection = $0 }, onRemove: { remove(entry) })
                    .contextMenu {
                        Menu("Add Spacer Below") {
                            ForEach(SpacerStyle.allCases) { style in
                                Button(style.title) { selection = model.addSpacer(after: entry, style: style) }
                            }
                        }
                        Button("Remove from Dock") { remove(entry) }
                    }
            }
            .onMove { from, to in
                var copy = model.pinned
                copy.move(fromOffsets: from, toOffset: to)
                model.pinned = copy
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 32)
        .frame(height: 236)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .overlay {
            if model.pinned.isEmpty {
                Text("Nothing is pinned yet. Add an app here, or drag one onto the dock.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .padding(24)
            }
        }
        .onDeleteCommand {
            if let selection { remove(selection) }
        }
    }

    @ViewBuilder
    private var shortcutChooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !shortcutsLoaded {
                ProgressView().controlSize(.small)
            } else if shortcuts.isEmpty {
                Text("The Shortcuts app has no shortcuts yet. Make one there and it shows up here.")
                    .settingsCaption()
            } else {
                Text("In the menu").settingsCaption()
                ForEach(shortcuts, id: \.self) { name in
                    Toggle(name, isOn: Binding(
                        get: { prefs.shortcutNames.contains(name) },
                        set: { on in
                            if on {
                                if !prefs.shortcutNames.contains(name) { prefs.shortcutNames.append(name) }
                            } else {
                                prefs.shortcutNames.removeAll { $0 == name }
                            }
                        }
                    ))
                    .font(.system(size: 13))
                }
            }
        }
    }

    private func remove(_ entry: String) {
        if selection == entry { selection = nil }
        model.unpin(entry)
    }

    private func addSpacer(_ style: SpacerStyle) {
        selection = model.addSpacer(after: selection, style: style)
    }

    private func addApps() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.prompt = "Add to Dock"
        if panel.runModal() == .OK {
            panel.urls.forEach { model.pin($0.path) }
        }
    }
}

private struct LayoutRow: View {
    let entry: String
    let onRestyle: (String) -> Void
    let onRemove: () -> Void
    @ObservedObject private var model = DockModel.shared

    var body: some View {
        HStack(spacing: 10) {
            if let style = DockModel.spacerStyle(of: entry) {
                Image(systemName: style == .line ? "minus" : "arrow.left.and.right")
                    .rotationEffect(.degrees(style == .line ? 90 : 0))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text("Spacer").foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Picker("Spacer size", selection: Binding(
                    get: { style },
                    set: { onRestyle(model.setSpacerStyle(entry, $0)) }
                )) {
                    ForEach(SpacerStyle.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                removeButton(label: "Remove this spacer")
            } else {
                Image(nsImage: model.icon(for: entry))
                    .resizable()
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(model.name(for: entry)).lineLimit(1)
                Spacer(minLength: 8)
                removeButton(label: "Remove " + model.name(for: entry) + " from the dock")
            }
        }
        .font(.system(size: 13))
    }

    private func removeButton(label: String) -> some View {
        Button(action: onRemove) {
            Image(systemName: "minus.circle")
                .font(.system(size: 13))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: Widgets & Spaces

struct WidgetsPane: View {
    @ObservedObject private var locator = Locator.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DockStage().padding(.bottom, 24)
            SettingsSection("Tiles", note: "In this Space, left to right. To reorder, choose Edit Dock and drag them in the dock.") {
                VStack(spacing: 0) {
                    ForEach(store.tiles) { tile in
                        TileRow(tile: tile)
                        if tile.id != store.tiles.last?.id {
                            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                        }
                    }
                    if store.tiles.isEmpty {
                        Text("This Space has no tiles yet. Add some from the library.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(12)
                    }
                }
                .background(Color.primary.opacity(0.04))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
                HStack(spacing: 8) {
                    Button("Add Widgets…") { Library.shared.show(section: .all) }
                    Button("Presets…") { Library.shared.show(section: .presets) }
                    Button(ui.editing ? "Done Editing" : "Edit Dock") { ui.editing.toggle() }
                    Spacer(minLength: 0)
                }
            }
            SettingsSection("Spaces", note: "Each Space is a whole dock: its tiles, pinned apps and colors.") {
                HStack(spacing: 12) {
                    Text("Space " + String(store.current + 1) + " of " + String(store.spaces.count)).font(.system(size: 13))
                    Spacer(minLength: 12)
                    Button("New") { store.addSpace(duplicate: false) }
                    Button("Duplicate") { store.addSpace(duplicate: true) }
                }
                .controlSize(.small)
                ToggleRow(title: "Show the numbered switcher above the dock", isOn: $prefs.showSpaces)
                HStack(spacing: 12) {
                    Text("Switch with").font(.system(size: 13))
                    Spacer(minLength: 12)
                    Picker("Switch with", selection: $prefs.spaceKeys) {
                        ForEach(SpaceKeys.allCases) { keys in
                            Text(keys.title).tag(keys)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .onChange(of: prefs.spaceKeys) { _, keys in Hotkeys.shared.apply(keys) }
                Text(prefs.spaceKeys == .command
                    ? "⌘ ← and ⌘ → now switch Spaces in every app, so they no longer jump to the start and end of a line of text."
                    : "The keys work in every app, once there is a second Space. Right-click a number in the switcher to delete that Space.")
                    .settingsCaption()
            }
            SettingsSection("Clocks") {
                ChoiceRow(title: "Time", selection: $prefs.clockFormat, options: ClockFormat.allCases, label: { $0.title })
                ToggleRow(title: "Second hand on the analog clock", isOn: $prefs.analogSeconds)
            }
            SettingsSection("Music", note: "Works with Spotify and Music.") {
                ToggleRow(
                    title: "Hide the tile when nothing is playing",
                    caption: "Otherwise the tile stays and reads Not playing.",
                    isOn: $prefs.mediaHideIdle
                )
                ChoiceRow(
                    title: "Tile in the dock",
                    selection: Binding(get: { prefs.musicStyle }, set: { prefs.musicStyle = $0 }),
                    options: ["plain", "tint", "dark"],
                    label: { $0 == "plain" ? "Plain" : $0 == "tint" ? "Artwork color" : "Dark" }
                )
                Text("Click the artwork on the tile for the full-screen player. The larger music cards are under Notch & Music.").settingsCaption()
                Button("Check Music Permission…") { SettingsRouter.shared.pane = .permissions }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
            }
            SettingsSection("Weather", note: "From Open-Meteo. Perch sends it the place, nothing else.") {
                ToggleRow(
                    title: "Use this Mac's location",
                    caption: locator.problem ?? "macOS asks once. The place is rounded to about a kilometer before it is sent; Apple names the town. Until the Mac knows where it is, the city below is used.",
                    isOn: $prefs.weatherUseLocation
                )
                .onChange(of: prefs.weatherUseLocation) { WeatherService.shared.refresh(force: true) }
                HStack(spacing: 12) {
                    Text("City").font(.system(size: 13))
                    Spacer(minLength: 12)
                    TextField("City", text: $prefs.weatherCity, prompt: Text(WeatherService.shared.cityQuery))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                Text("Leave it empty to use the city this Mac's time zone is named after.").settingsCaption()
                ChoiceRow(
                    title: "Units", selection: $prefs.weatherUnits, options: ["auto", "metric", "imperial"],
                    label: { $0 == "auto" ? "System" : $0 == "metric" ? "°C, km/h" : "°F, mph" }
                )
            }
        }
    }
}

private struct TileRow: View {
    let tile: TileSpec
    @ObservedObject private var store = LayoutStore.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: tile.kind.category.symbol)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(tile.kind == .appGroup ? store.groupName(tile) : tile.kind.title)
                .font(.system(size: 13))
                .lineLimit(1)
            Spacer(minLength: 8)
            if tile.kind.sizes.count > 1 {
                Picker("Size of " + tile.kind.title, selection: Binding(
                    get: { tile.size },
                    set: { size in store.edit(tile.id) { $0.size = size } }
                )) {
                    ForEach(tile.kind.sizes) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }
            Button { store.remove(tile.id) } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 13))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Remove " + tile.kind.title + " from the dock")
            .accessibilityLabel("Remove " + tile.kind.title + " from the dock")
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
    }
}

// MARK: Permissions

struct PermissionsPane: View {
    @ObservedObject private var calendar = CalendarService.shared
    @State private var automation: [String: MediaController.Automation] = [:]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            VStack(alignment: .leading, spacing: 0) {
                SettingsSection("Window previews") {
                    PermissionRow(
                        title: "Screen Recording",
                        detail: "Draws the window previews. Perch sees a new grant only after it restarts.",
                        state: CGPreflightScreenCaptureAccess() ? .allowed : .missing,
                        actionTitle: "Allow…",
                        action: { PreviewController.shared.requestScreenAccess() },
                        secondTitle: "Restart Perch",
                        secondAction: { AppDelegate.shared?.relaunch() }
                    )
                    PermissionRow(
                        title: "Accessibility",
                        detail: "Lets a click on a preview focus or close that exact window, and lets Perch answer ⌘ Tab with the window switcher. Without it, the click brings the whole app forward and ⌘ Tab stays the system's.",
                        state: AX.trusted ? .allowed : .missing,
                        actionTitle: "Allow…",
                        action: { AX.prompt() }
                    )
                }
                SettingsSection("Music", note: "macOS asks once per player, while that player is open.") {
                    ForEach(MediaController.players, id: \.self) { player in
                        automationRow(player)
                    }
                }
                SettingsSection("Folders", note: "macOS asks by itself, the first time.") {
                    Text("Opening a folder tile, the finished-downloads notice, the shelf actions and screenshots in the clipboard history read files in Downloads, Desktop or Documents. macOS asks once per folder; change the answers under Privacy & Security, Files and Folders.")
                        .settingsCaption()
                }
                SettingsSection("Calendar", note: "For the Next Events tile.") {
                    PermissionRow(
                        title: "Calendar",
                        detail: "Reads the next events to show them in the dock. Perch never changes your calendars.",
                        state: calendar.access == .granted ? .allowed : .missing,
                        status: calendar.access == .notAsked ? "Not asked yet" : nil,
                        actionTitle: calendar.access == .notAsked ? "Allow…" : "Open Settings…",
                        action: {
                            if calendar.access == .notAsked {
                                calendar.request()
                            } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    )
                }
                SettingsSection("Privacy") {
                    Text("Perch keeps everything on this Mac, with these exceptions. The Weather tile sends the place (the city, or with the location setting on, where the Mac is, rounded to about a kilometer) to Open-Meteo, and Apple names the town. Now Playing loads the artwork of a Spotify track from Spotify. Lyrics, only while they are showing, send the title, artist, album and length of the track to LRCLIB. Link previews in the clipboard history, off unless you turn them on, open the copied address. Clipboard history is stored in Application Support, not encrypted.")
                        .font(.system(size: 13))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task {
            while !Task.isCancelled {
                // A closed settings window keeps its views, so check before asking macOS again.
                if AppDelegate.shared?.settingsVisible == true {
                    let players = MediaController.players
                    automation = await Task.detached {
                        Dictionary(uniqueKeysWithValues: players.map { ($0, MediaController.automation(for: $0)) })
                    }.value
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder
    private func automationRow(_ player: String) -> some View {
        let name = MediaController.name(of: player)
        let detail = "Reads the current track from " + name + " and sends play, pause and skip."
        switch automation[player] ?? .notRunning {
        case .allowed:
            PermissionRow(title: "Control " + name, detail: detail, state: .allowed)
        case .denied:
            PermissionRow(title: "Control " + name, detail: detail, state: .missing, actionTitle: "Open Settings…", action: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                    NSWorkspace.shared.open(url)
                }
            })
        case .notAsked:
            PermissionRow(title: "Control " + name, detail: detail, state: .missing, status: "Not asked yet", actionTitle: "Allow…", action: {
                Task.detached { _ = MediaController.automation(for: player, ask: true) }
            })
        case .notRunning:
            PermissionRow(title: "Control " + name, detail: "Open " + name + " to see whether Perch may control it.", state: .unknown)
        }
    }
}

private struct PermissionRow: View {
    enum State { case allowed, missing, unknown }

    let title: String
    let detail: String
    let state: State
    var status: String?
    var actionTitle: String?
    var action: () -> Void = {}
    var secondTitle: String?
    var secondAction: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(state == .allowed ? Color.green : Color.secondary)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title).font(.system(size: 13))
                    Text(status ?? defaultStatus).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Text(detail).settingsCaption()
            }
            Spacer(minLength: 12)
            if state != .allowed, let actionTitle {
                VStack(alignment: .trailing, spacing: 6) {
                    Button(actionTitle, action: action)
                        .accessibilityLabel(actionTitle + " " + title)
                    if let secondTitle {
                        Button(secondTitle, action: secondAction)
                    }
                }
                .controlSize(.small)
            }
        }
    }

    private var symbol: String {
        switch state {
        case .allowed: return "checkmark.circle.fill"
        case .missing: return "exclamationmark.circle"
        case .unknown: return "circle.dashed"
        }
    }

    private var defaultStatus: String {
        switch state {
        case .allowed: return "Allowed"
        case .missing: return "Not allowed"
        case .unknown: return "Not checked"
        }
    }
}
