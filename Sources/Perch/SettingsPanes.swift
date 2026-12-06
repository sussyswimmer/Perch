import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// The panes of the settings window that belong to the dock, plus Windows and Permissions. The
// panes of the notch panel are in NotchSettings.swift and the wallpaper pane is in
// WallpaperStudio.swift. Shared rows and the dock preview are in SettingsView.swift.

private func percent(_ value: Double) -> String { String(Int((value * 100).rounded())) + "%" }
private func points(_ value: Double) -> String { String(Int(value.rounded())) + " pt" }

// MARK: General

struct GeneralPane: View {
    @ObservedObject private var prefs = Prefs.shared
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(
                    title: "Use Perch as the dock",
                    isOn: Binding(
                        get: { prefs.dockEnabled },
                        set: { AppDelegate.shared?.setDockEnabled($0) }
                    )
                )
            }
            SettingsSection("System Dock") {
                ToggleRow(
                    title: "Hide the system Dock",
                    isOn: Binding(
                        get: { prefs.hideNativeDock },
                        set: { AppDelegate.shared?.setNativeDockHidden($0) }
                    )
                )
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    let hidden = NativeDock.isHidden
                    SettingsStatus(text: dockStatus(hidden: hidden), symbol: hidden ? "eye.slash" : "eye")
                }
            }
            SettingsSection("Startup") {
                ToggleRow(title: "Open Perch at login", isOn: Binding(
                    get: { loginEnabled },
                    set: { setLogin($0) }
                ))
                FeatureToggle("opening")
                if let loginError {
                    Label(loginError, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            SettingsSection("Menu Bar") {
                FeatureToggle("menuBar")
            }
            SettingsSection("Screen Time") {
                FeatureToggle("screenTime")
            }
            SettingsSection("Features") {
                SettingsRow("Every part of Perch has a switch") {
                    Button("Open Features…") { SettingsRouter.shared.pane = .features }
                }
            }
            UpdatesSection()
            LicenseSection()
        }
    }

    private func dockStatus(hidden: Bool) -> String {
        if hidden { return "The system Dock is hidden now." }
        if !prefs.dockEnabled { return "System Dock showing" }
        if prefs.hideNativeDock { return "Hiding the system Dock…" }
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

// MARK: Dock

struct DockPane: View {
    @ObservedObject private var prefs = Prefs.shared

    var body: some View {
        DockForm {
            SettingsSection("Size") {
                SliderRow(title: "Tile and icon size", value: $prefs.iconSize, range: 36...96, display: points)
                SliderRow(title: "Spacing", value: $prefs.spacing, range: 0...24, display: points)
                SliderRow(title: "Gap from screen edge", value: $prefs.bottomGap, range: 0...40, display: points)
            }
            SettingsSection("Magnification") {
                ToggleRow(title: "Magnify the icon under the pointer", isOn: $prefs.magnify)
                SliderRow(
                    title: "Magnification",
                    value: $prefs.magnifyScale,
                    range: 1.05...1.8,
                    display: { String(format: "%.2f×", $0) }
                )
                .disabled(!prefs.magnify)
            }
            SettingsSection("Hiding") {
                ToggleRow(
                    title: "Hide Perch automatically",
                    isOn: $prefs.autohide
                )
                SliderRow(
                    title: "Hide after",
                    value: $prefs.hideDelay,
                    range: 0...2,
                    display: { String(format: "%.1f s", $0) }
                )
                .disabled(!prefs.autohide)
            }
            SettingsSection("Open apps") {
                ToggleRow(
                    title: "Show open apps that are not pinned in the bar",
                    isOn: $prefs.showRunning
                )
                .onChange(of: prefs.showRunning) { DockModel.shared.rebuild() }
                ToggleRow(title: "Dots under open apps", isOn: $prefs.indicators)
                ToggleRow(
                    title: "Window previews",
                    isOn: $prefs.previews
                )
            }
            SettingsSection("Displays") {
                ToggleRow(
                    title: "A dock on every display",
                    isOn: $prefs.perDisplay
                )
                .onChange(of: prefs.perDisplay) { SecondaryDocks.shared.apply() }
            }
        }
    }
}

// MARK: Appearance

struct AppearancePane: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var wallpaper = Wallpaper.shared

    var body: some View {
        DockForm {
            SettingsSection("Palette") {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(Palette.all) { palette in
                        PaletteSwatch(palette: palette, selected: store.look == palette.look) { store.apply(palette) }
                    }
                }
                .padding(.vertical, 4)
                SettingsRow(
                    "Colors from the wallpaper",
                    caption: wallpaper.image == nil ? "Can’t read this wallpaper" : nil
                ) {
                    Button("Match the Wallpaper") {
                        if let image = wallpaper.image, let look = Palette.matching(image) {
                            store.setLook { $0 = look }
                        }
                    }
                    .disabled(wallpaper.image == nil)
                }
            }
            SettingsSection("Bar") {
                ColorPicker("Tint", selection: Binding(get: { prefs.tint }, set: { prefs.tint = $0 }), supportsOpacity: false)
                SliderRow(title: "Tint strength", value: $prefs.opacity, range: 0...1, display: percent)
                SettingsRow("Picture") {
                    if let name = store.look.barImage {
                        Button("Remove") {
                            store.setLook { $0.barImage = nil }
                            // Another Space may still show the same picture.
                            if !store.spaces.contains(where: { $0.look.barImage == name }) { BarPicture.discard(name) }
                        }
                    }
                    Button("Choose…", action: chooseBarPicture)
                }
                ToggleRow(title: "Blur what is behind the dock", isOn: $prefs.blur)
                if Glass.exists {
                    ToggleRow(
                        title: "Liquid Glass",
                        isOn: $prefs.liquidGlass
                    )
                    .disabled(!prefs.blur)
                }
                SliderRow(title: "Corner radius", value: $prefs.cornerRadius, range: 0...40, display: points)
                SliderRow(title: "Border", value: $prefs.borderOpacity, range: 0...0.6, display: percent)
                ToggleRow(title: "Shadow", isOn: $prefs.shadow)
            }
            SettingsSection("Tiles") {
                ColorPicker("Tile color", selection: Binding(get: { prefs.tileColor }, set: { prefs.tileColor = $0 }), supportsOpacity: false)
                SliderRow(title: "Tile strength", value: $prefs.tileOpacity, range: 0...1, display: percent)
                ColorPicker("Accent", selection: Binding(get: { prefs.accent }, set: { prefs.accent = $0 }), supportsOpacity: false)
                ToggleRow(
                    title: "One color for every gauge",
                    isOn: $prefs.monoGauges
                )
            }
            SettingsSection("App icons") {
                ToggleRow(
                    title: "Tint app icons with the accent color",
                    isOn: $prefs.tintIcons
                )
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

// MARK: Pinned Apps

struct LayoutPane: View {
    @ObservedObject private var model = DockModel.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var selection: String?
    @State private var confirmImport = false
    @State private var shortcuts: [String] = []
    @State private var shortcutsLoaded = false

    var body: some View {
        DockForm {
            SettingsSection("Pinned") {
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
            }
            SettingsSection("Groups") {
                SettingsRow(
                    "Add an empty group"                ) {
                    Button("Add Group") { store.add(.appGroup) }
                }
            }
            if store.has(.shortcuts) {
                SettingsSection("Shortcuts tile") {
                    shortcutChooser
                }
            }
            SettingsSection("Start over") {
                SettingsRow("Copy the system Dock layout") {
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
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 32)
        // As tall as its rows, up to nine of them; past that the list scrolls.
        .frame(height: CGFloat(min(max(model.pinned.count, 2), 9)) * 32 + 4)
        .overlay {
            if model.pinned.isEmpty {
                Text("Nothing pinned")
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
        if !shortcutsLoaded {
            ProgressView().controlSize(.small).accessibilityLabel("Loading shortcuts")
        } else if shortcuts.isEmpty {
            Text("No shortcuts")
                .foregroundStyle(.secondary)
        } else {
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

// MARK: Widgets

struct WidgetsPane: View {
    @ObservedObject private var locator = Locator.shared
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var ui = DockUI.shared

    var body: some View {
        DockForm {
            SettingsSection("Tiles") {
                if store.tiles.isEmpty {
                    Text("No tiles")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.tiles) { tile in
                    TileRow(tile: tile)
                }
                HStack(spacing: 8) {
                    Button("Add Widgets…") { Library.shared.show(section: .all) }
                    Button("Presets…") { Library.shared.show(section: .presets) }
                    Button(ui.editing ? "Done Editing" : "Edit Dock") { ui.editing.toggle() }
                    Spacer(minLength: 0)
                }
            }
            SettingsSection("Clocks") {
                ChoiceRow(title: "Time", selection: $prefs.clockFormat, options: ClockFormat.allCases, label: { $0.title })
                ToggleRow(title: "Second hand on the analog clock", isOn: $prefs.analogSeconds)
            }
            SettingsSection("Weather") {
                ToggleRow(
                    title: "Use this Mac's location",
                    caption: locator.problem,
                    isOn: $prefs.weatherUseLocation
                )
                .onChange(of: prefs.weatherUseLocation) { WeatherService.shared.refresh(force: true) }
                SettingsRow("City") {
                    TextField("City", text: $prefs.weatherCity, prompt: Text(WeatherService.shared.cityQuery))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .frame(width: 180)
                }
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
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(tile.kind == .appGroup ? store.groupName(tile) : tile.kind.title)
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
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Remove " + tile.kind.title + " from the dock")
            .accessibilityLabel("Remove " + tile.kind.title + " from the dock")
        }
    }
}

// MARK: Spaces

struct SpacesPane: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared

    var body: some View {
        DockForm {
            SettingsSection {
                SettingsRow(
                    "Space " + String(store.current + 1) + " of " + String(store.spaces.count)                ) {
                    Button("New") { store.addSpace(duplicate: false) }
                    Button("Duplicate") { store.addSpace(duplicate: true) }
                }
                ToggleRow(title: "Show the numbered switcher above the dock", isOn: $prefs.showSpaces)
            }
            SettingsSection("Keys") {
                Picker("Switch with", selection: $prefs.spaceKeys) {
                    ForEach(SpaceKeys.allCases) { keys in
                        Text(keys.title).tag(keys)
                    }
                }
                .onChange(of: prefs.spaceKeys) { _, keys in Hotkeys.shared.apply(keys) }
            }
        }
    }
}

// MARK: Windows

/// The window switcher, at the top of the Windows pane. The tiling rows under it are in SystemPanes.swift.
struct WindowSwitcherSettings: View {
    @ObservedObject private var prefs = Prefs.shared

    var body: some View {
        Group {
            SettingsSection("Window Switcher") {
                ToggleRow(
                    title: "Show windows on ⌘ Tab",
                    isOn: $prefs.switcher
                )
                .onChange(of: prefs.switcher) { WindowSwitcher.shared.apply() }
                if prefs.switcher {
                    TimelineView(.periodic(from: .now, by: 2)) { _ in switcherStatus }
                }
            }
        }
    }

    /// What stands between the setting and a working switcher, with the button that fixes it.
    @ViewBuilder
    private var switcherStatus: some View {
        if !AX.trusted {
            HStack(alignment: .top, spacing: 12) {
                SettingsStatus(text: "Needs Accessibility", symbol: "exclamationmark.circle")
                Spacer(minLength: 12)
                Button("Allow Accessibility…") { AX.prompt() }
            }
        } else if !CGPreflightScreenCaptureAccess() {
            HStack(alignment: .top, spacing: 12) {
                SettingsStatus(text: "Needs Screen Recording for window pictures", symbol: "exclamationmark.circle")
                Spacer(minLength: 12)
                Button("Allow Screen Recording…") { PreviewController.shared.requestScreenAccess() }
            }
        } else {
            SettingsStatus(text: "On", symbol: "checkmark.circle")
        }
    }
}

// MARK: Permissions

struct PermissionsPane: View {
    @ObservedObject private var calendar = CalendarService.shared
    @State private var automation: [String: MediaController.Automation] = [:]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            SettingsForm {
                SettingsSection("Windows and keys") {
                    PermissionRow(
                        title: "Screen Recording",                        state: CGPreflightScreenCaptureAccess() ? .allowed : .missing,
                        actionTitle: "Allow…",
                        action: { PreviewController.shared.requestScreenAccess() },
                        secondTitle: "Restart Perch",
                        secondAction: { AppDelegate.shared?.relaunch() }
                    )
                    PermissionRow(
                        title: "Accessibility",                        state: AX.trusted ? .allowed : .missing,
                        actionTitle: "Allow…",
                        action: { AX.prompt() }
                    )
                }
                SettingsSection("Music") {
                    ForEach(MediaController.players, id: \.self) { player in
                        automationRow(player)
                    }
                }
                SettingsSection("Folders") {
                    SettingsRow(
                        "Downloads, Desktop and Documents"                    ) {
                        Button("Open Settings…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
                SettingsSection("Calendar") {
                    PermissionRow(
                        title: "Calendar",                        state: calendar.access == .granted ? .allowed : .missing,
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
                    Text("Leaves this Mac only for: weather (Open-Meteo), Spotify artwork, lyrics (LRCLIB), link previews when on, AI answers (your provider, your key), web searches.")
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
        switch automation[player] ?? .notRunning {
        case .allowed:
            PermissionRow(title: "Control " + name, state: .allowed)
        case .denied:
            PermissionRow(title: "Control " + name, state: .missing, actionTitle: "Open Settings…", action: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                    NSWorkspace.shared.open(url)
                }
            })
        case .notAsked:
            PermissionRow(title: "Control " + name, state: .missing, status: "Not asked yet", actionTitle: "Allow…", action: {
                Task.detached { _ = MediaController.automation(for: player, ask: true) }
            })
        case .notRunning:
            PermissionRow(title: "Control " + name, state: .unknown)
        }
    }
}

private struct PermissionRow: View {
    enum State { case allowed, missing, unknown }

    let title: String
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
