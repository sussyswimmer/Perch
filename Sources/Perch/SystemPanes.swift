import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The settings panes of the features that stand in for something macOS does itself: window
// tiling, the launcher, the screenshot tool, the Finder additions and the custom shortcuts.
// Each feature has one switch. Off gives its keys back at once.

/// A line of small text with a mark in front, for something the user should know or do.
private struct NoteLine: View {
    let text: String
    var warning = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: warning ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 10.5))
                .foregroundStyle(warning ? Film.ink : Film.secondary)
                .accessibilityHidden(true)
            Text(text).settingsCaption()
        }
        .accessibilityElement(children: .combine)
    }
}

/// One key of a feature: what it does, the keys, and what stands in their way.
private struct KeyRow: View {
    var symbol: String?
    let title: String
    let id: String
    let combo: KeyCombo?
    let onChange: (KeyCombo?) -> Void
    @ObservedObject private var center = HotkeyCenter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12))
                        .foregroundStyle(Film.secondary)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                }
                Text(title).font(.system(size: 13))
                Spacer(minLength: 8)
                ShortcutRecorder(combo: combo, onChange: onChange)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
            }
            if let combo {
                ForEach(KeyConflicts.warnings(id: id, combo: combo), id: \.self) { NoteLine(text: $0, warning: true) }
            }
        }
    }
}

/// Shown only while Accessibility is missing. A row with nothing in it would still take room
/// in the form, so the pane reads the permission again every two seconds and this view has no
/// timer of its own.
private struct AccessibilityLine: View {
    let need: String
    private let trusted = AX.trusted

    var body: some View {
        if !trusted {
            HStack(alignment: .top, spacing: 12) {
                NoteLine(text: need, warning: true)
                Spacer(minLength: 8)
                Button("Allow Accessibility…") { AX.prompt() }
            }
        }
    }
}

/// A form that is read again every two seconds, for rows that follow a permission or a system
/// setting the user changes outside Perch.
private struct LiveForm<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            SettingsForm { content() }
        }
    }
}

// MARK: Windows

struct WindowsPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var keys = RingKeys.shared

    private var trigger: RingTrigger { RingTrigger(rawValue: prefs.ringTrigger) ?? .rightOption }

    var body: some View {
        LiveForm {
            WindowSwitcherSettings()
            SettingsSection("Window Ring") {
                ToggleRow(
                    title: "Move windows with the ring",
                    isOn: $prefs.windowRing
                )
                .onChange(of: prefs.windowRing) { _, on in FeatureEffects.ring(on) }
                if prefs.windowRing {
                    AccessibilityLine(need: "Perch cannot move windows without the Accessibility permission.")
                }
            }
            if prefs.windowRing || SystemPrefs.demo {
                SettingsSection("Ring") {
                    PickerRow("Hold", selection: $prefs.ringTrigger) {
                        ForEach(RingTrigger.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .onChange(of: prefs.ringTrigger) { WindowRing.shared.updateGate() }
                    if trigger == .function, RingTrigger.globeUse != 0 {
                        HStack(alignment: .top, spacing: 12) {
                            NoteLine(text: "Let go of 🌐 alone and macOS also " + RingTrigger.globeWords, warning: true)
                            Spacer(minLength: 8)
                            Button("Keyboard Settings…") { RingTrigger.openKeyboardSettings() }
                        }
                    }
                    SliderRow(title: "Wait before showing", value: $prefs.ringDelay, range: 0...0.5, display: { String(Int(($0 * 1000).rounded())) + " ms" })
                    PickerRow("Middle of the ring", selection: $prefs.ringCenter) {
                        ForEach(WindowAction.middles) { Text($0.title).tag($0.rawValue) }
                        Text("Nothing").tag("")
                    }
                    ToggleRow(title: "Show the ring", isOn: $prefs.ringShow)
                    ToggleRow(title: "Show where the window will land", isOn: $prefs.ringPreview)
                    ToggleRow(title: "Move the window under the pointer", isOn: $prefs.ringUnderPointer)
                    ToggleRow(title: "Go to the display with the pointer", isOn: $prefs.ringPointerDisplay)
                    ToggleRow(title: "Tick on the trackpad", isOn: $prefs.ringHaptics)
                }
                SettingsSection("Keys While " + trigger.short + " Is Held") {
                    ForEach(WindowAction.Group.allCases) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            FilmLabel(group.rawValue)
                            ForEach(WindowAction.allCases.filter { $0.group == group }) { action in
                                HStack(spacing: 10) {
                                    ActionGlyph(action: action, color: Film.secondary)
                                        .frame(width: 20, height: 14)
                                    Text(action.title).font(.system(size: 13))
                                    Spacer(minLength: 8)
                                    RingKeyRecorder(key: keys.key(action)) { keys.set($0, for: action) }
                                        .accessibilityElement(children: .contain)
                                        .accessibilityLabel(action.title)
                                }
                            }
                        }
                    }
                    let typing = keys.typingNames(trigger)
                    if !typing.isEmpty {
                        NoteLine(text: "Right ⌥ types a character with " + typing.joined(separator: ", ") + " on this keyboard, so the app gets it. A key you record here yourself is the ring's")
                    }
                    Button("Restore the Standard Keys") { keys.reset() }
                }
                SettingsSection("Dragging") {
                    ToggleRow(
                        title: "Snap a window dragged to an edge",
                        isOn: $prefs.tilingDrag
                    )
                    .onChange(of: prefs.tilingDrag) { WindowDragSnap.shared.sync() }
                    systemTiling
                    ToggleRow(
                        title: "Back to its own size when dragged away",
                        isOn: $prefs.ringRestoreOnDrag
                    )
                    .onChange(of: prefs.ringRestoreOnDrag) { WindowDragSnap.shared.sync() }
                }
                SettingsSection("Layout") {
                    SliderRow(title: "Gap", value: $prefs.tilingGap, range: 0...20, display: { String(Int($0.rounded())) + " pt" })
                    SliderRow(title: "Corners of the preview", value: $prefs.previewRadius, range: 0...24, display: { String(Int($0.rounded())) + " pt" })
                    SliderRow(title: "Stashed window showing", value: $prefs.stashPeek, range: 6...60, display: { String(Int($0.rounded())) + " pt" })
                    ToggleRow(
                        title: "Stop above Perch's dock",
                        isOn: $prefs.tilingAboveDock
                    )
                    ToggleRow(
                        title: "Glide windows into place",
                        isOn: $prefs.tilingAnimate
                    )
                }
            }
        }
    }

    /// macOS has edge tiling of its own from version 15. Two things pulling at one window is
    /// worse than either, so Perch waits until the system's is off.
    @ViewBuilder
    private var systemTiling: some View {
        if SystemTiling.exists, prefs.tilingDrag {
            if SystemTiling.edgeDragOn {
                VStack(alignment: .leading, spacing: 8) {
                    NoteLine(text: "macOS edge tiling is on, so dragging is left to macOS", warning: true)
                    HStack(spacing: 8) {
                        Button("Turn It Off for Me") {
                            SystemTiling.setEdgeDrag(false)
                            prefs.tilingTurnedOffSystem = true
                            WindowDragSnap.shared.sync()
                        }
                        Button("Show Me Where…") { tilingGuide() }
                    }
                }
            } else if prefs.tilingTurnedOffSystem {
                HStack(alignment: .top, spacing: 12) {
                    Spacer(minLength: 8)
                    Button("Turn It Back On") {
                        SystemTiling.setEdgeDrag(true)
                        prefs.tilingTurnedOffSystem = false
                        WindowDragSnap.shared.sync()
                    }
                }
            }
        }
    }

    private func tilingGuide() {
        let alert = NSAlert()
        alert.messageText = "Turn off the edge tiling of macOS"
        alert.informativeText = "1. Open System Settings, Desktop & Dock.\n2. Scroll to Windows.\n3. Switch off “Drag windows to screen edges to tile” and “Drag windows to menu bar to fill screen”.\n\nPerch starts snapping dragged windows within a few seconds. Switch them back on at any time and Perch steps aside again."
        alert.addButton(withTitle: "Open Desktop & Dock")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn { SystemTiling.openSettings() }
    }
}

// MARK: Launcher

struct LauncherPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var launcher = Launcher.shared
    @ObservedObject private var web = WebShortcuts.shared
    @ObservedObject private var snippets = SnippetStore.shared
    @ObservedObject private var store = LauncherStore.shared
    @State private var hotkeyNote: String?
    @State private var keyDraft = ""
    @State private var keySaved = false
    @State private var keyNote: String?

    private var provider: AIProvider { AIProvider(rawValue: prefs.aiProvider) ?? .claude }

    var body: some View {
        LiveForm {
            SettingsSection {
                ToggleRow(
                    title: "Use the launcher",
                    isOn: $prefs.launcher
                )
                .onChange(of: prefs.launcher) { _, on in FeatureEffects.launcher(on) }
                shortcutStatus
                if prefs.launcher {
                    ToggleRow(
                        title: "Search the clipboard history",
                        isOn: $prefs.launcherClipboard
                    )
                }
            }
            if prefs.launcher || SystemPrefs.demo {
                SettingsSection("AI Answers") {
                    FeatureToggle("launcher.ai")
                    if prefs.aiAnswers || SystemPrefs.demo {
                        ChoiceRow(title: "Ask", selection: $prefs.aiProvider, options: AIProvider.allCases.map(\.rawValue)) {
                            AIProvider(rawValue: $0)?.title ?? $0
                        }
                        .onChange(of: prefs.aiProvider) { refreshKey() }
                        keyRow
                        HStack(spacing: 12) {
                            Text("Model").font(.system(size: 13))
                            Spacer(minLength: 12)
                            TextField("Model name", text: provider == .claude ? $prefs.claudeModel : $prefs.deepseekModel, prompt: Text(provider.defaultModel))
                                .textFieldStyle(PaneFieldStyle())
                                .labelsHidden()
                                .multilineTextAlignment(.leading)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(width: 210)
                        }
                    }
                }
                SettingsSection("Quicklinks") {
                    ForEach($web.items) { $item in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                TextField("Keyword", text: $item.keyword, prompt: Text("key"))
                                    .frame(width: 52)
                                    .font(.system(size: 12, design: .monospaced))
                                    .accessibilityLabel("Keyword")
                                TextField("Name", text: $item.name, prompt: Text("Name"))
                                    .frame(width: 92)
                                    .accessibilityLabel("Name")
                                TextField("Link", text: $item.url, prompt: Text("https://…{query}"))
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .accessibilityLabel("Link")
                                Button { web.items.removeAll { $0.id == item.id } } label: {
                                    Image(systemName: "minus").font(.system(size: 12, weight: .medium))
                                }
                                .buttonStyle(PaneIconStyle())
                                .accessibilityLabel("Remove " + (item.name.isEmpty ? "this quicklink" : item.name))
                            }
                            .textFieldStyle(PaneFieldStyle())
                            .labelsHidden()
                            .multilineTextAlignment(.leading)
                            if let problem = WebShortcuts.problem(with: item) { NoteLine(text: problem, warning: true) }
                        }
                    }
                    HStack(spacing: 8) {
                        Button("Add a Quicklink") { web.items.append(WebShortcut(keyword: "", name: "", url: "https://")) }
                        Button("Restore the Standard Ones") { web.items = WebShortcuts.standard }
                    }
                    Text("{query} = typed words · {clipboard} = last copy").settingsCaption()
                }
                SettingsSection("Commands") {
                    ForEach(LauncherPage.allCases.filter { $0 != .clipboard && $0 != .notes }) { page in
                        FeatureToggle("launcher.page." + page.rawValue)
                    }
                    FeatureToggle("launcher.notes")
                    FeatureToggle("launcher.windows")
                    FeatureToggle("launcher.utilities")
                    FeatureToggle("launcher.ai.commands")
                    FeatureToggle("launcher.ai.control")
                    FeatureToggle("launcher.ai.noask")
                }
                let kept = Set(store.favorites).union(store.aliases.keys).union(store.hotkeys.keys).sorted { launcher.title(for: $0) < launcher.title(for: $1) }
                if !kept.isEmpty {
                    SettingsSection("Favorites, Aliases and Hot Keys") {
                        ForEach(kept, id: \.self) { id in
                            HStack(spacing: 8) {
                                if store.isFavorite(id) {
                                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Film.secondary).accessibilityLabel("Favorite")
                                }
                                Text(launcher.title(for: id)).font(.system(size: 13)).lineLimit(1)
                                if let alias = store.aliases[id] {
                                    Text(alias).font(.system(size: 11, design: .monospaced)).foregroundStyle(Film.secondary).accessibilityLabel("Alias " + alias)
                                }
                                Spacer(minLength: 8)
                                ShortcutRecorder(combo: store.hotkeys[id]) { combo in hotkeyNote = launcher.setHotkey(combo, for: id) }
                                Button {
                                    if store.isFavorite(id) { store.toggleFavorite(id) }
                                    store.setAlias(nil, for: id)
                                    launcher.removeHotkey(id)
                                } label: {
                                    Image(systemName: "minus").font(.system(size: 12, weight: .medium))
                                }
                                .buttonStyle(PaneIconStyle())
                                .accessibilityLabel("Forget the favorite, alias and hot key of " + launcher.title(for: id))
                            }
                        }
                        if let hotkeyNote { Text(hotkeyNote).settingsCaption() }
                    }
                }
                let off = store.disabled.filter { id in ["cmd.", "act.", "link.", "tile.", "feature.", "ai."].contains(where: { id.hasPrefix($0) }) && id != "ai.commands" && id != "ai.control" && id != "ai.asks" && id != "ai.noask" }.sorted()
                if !off.isEmpty {
                    SettingsSection("Switched-Off Commands") {
                        ForEach(off, id: \.self) { id in
                            HStack(spacing: 8) {
                                Text(launcher.title(for: id)).font(.system(size: 13)).lineLimit(1)
                                Spacer(minLength: 8)
                                Button("Turn On") { launcher.setCommand(id, on: true) }
                            }
                        }
                    }
                }
            }
            SettingsSection("Snippets") {
                ToggleRow(
                    title: "Expand snippets as I type",
                    isOn: $prefs.snippets
                )
                .onChange(of: prefs.snippets) { _, on in FeatureEffects.snippets(on) }
                if prefs.snippets {
                    AccessibilityLine(need: "Snippets cannot expand without the Accessibility permission.")
                }
                ForEach($snippets.items) { $item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .top, spacing: 6) {
                            TextField("Trigger", text: $item.trigger, prompt: Text(";trigger"))
                                .frame(width: 84)
                                .font(.system(size: 12, design: .monospaced))
                                .accessibilityLabel("Trigger")
                            TextField("Text it becomes", text: $item.text, prompt: Text("Text it becomes"), axis: .vertical)
                                .lineLimit(1...4)
                                .accessibilityLabel("Text for " + item.trigger)
                            Button { snippets.items.removeAll { $0.id == item.id } } label: {
                                Image(systemName: "minus").font(.system(size: 12, weight: .medium))
                            }
                            .buttonStyle(PaneIconStyle())
                            .padding(.top, 1)
                            .accessibilityLabel("Remove " + (item.trigger.isEmpty ? "this snippet" : item.trigger))
                        }
                        .textFieldStyle(PaneFieldStyle())
                            .labelsHidden()
                            .multilineTextAlignment(.leading)
                        if !item.trigger.isEmpty, let problem = snippets.problem(with: item) { NoteLine(text: problem, warning: true) }
                    }
                }
                HStack(spacing: 8) {
                    Button("Add a Snippet") { snippets.items.append(Snippet(trigger: "", text: "")) }
                    Button("Import…") { snippets.importJSON() }
                    Button("Export…") { snippets.exportJSON() }.disabled(snippets.items.isEmpty)
                }
                if let note = snippets.note { Text(note).settingsCaption() }
            }
        }
        .onAppear(perform: refreshKey)
    }

    /// Which keys open the launcher now, and what to do about Spotlight.
    @ViewBuilder
    private var shortcutStatus: some View {
        let spotlightHolds = SystemShortcuts.holds(SystemShortcuts.spotlight)
        if prefs.launcher {
            if launcher.combo == SystemShortcuts.spotlight {
                NoteLine(text: "Opens with ⌘ Space")
            } else {
                HStack(alignment: .top, spacing: 12) {
                    NoteLine(text: "Spotlight has ⌘ Space, so this opens with ⌥ Space", warning: true)
                    Spacer(minLength: 8)
                    Button("Hand Over ⌘ Space…") { Launcher.shared.showGuideIfNeeded(force: true) }
                }
            }
        } else if !spotlightHolds {
            HStack(alignment: .top, spacing: 12) {
                NoteLine(text: "Spotlight’s ⌘ Space is off in System Settings", warning: true)
                Spacer(minLength: 8)
                Button("Open Keyboard Settings") { SystemShortcuts.openKeyboardSettings() }
            }
        }
    }

    @ViewBuilder
    private var keyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            if keySaved {
                HStack(spacing: 8) {
                    Label("A key for " + provider.title + " is in the Keychain", systemImage: "key.fill").font(.system(size: 12))
                    Spacer(minLength: 8)
                    Button("Remove") {
                        let owner = provider.service
                        // Another service may be chosen by the time it is gone.
                        Task {
                            guard await KeyVault.remove(owner), owner == provider.service else { return }
                            keySaved = false
                            keyNote = nil
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    SecureField(provider.title + " API key", text: $keyDraft)
                        .textFieldStyle(PaneFieldStyle())
                        .multilineTextAlignment(.leading)
                        .onSubmit(saveKey)
                    Button("Save", action: saveKey)
                        .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button("Get a key from " + provider.company + "…") {
                    if let url = URL(string: provider.keyPage) { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(FilmButtonStyle(kind: .quiet, height: 22))
            }
            if let keyNote { Text(keyNote).settingsCaption() }
        }
    }

    private func saveKey() {
        let typed = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = KeyVault.save(keyDraft, for: provider.service)
        // A key that was pasted in does not stay on the clipboard.
        if saved, NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) == typed {
            NSPasteboard.general.clearContents()
            ClipboardService.shared.noteOwnCopy()
        }
        // The field is emptied either way: the key does not stay in the window.
        keyDraft = ""
        keyNote = saved ? "Saved in the Keychain." : "The Keychain did not take the key."
        refreshKey()
    }

    private func refreshKey() {
        keySaved = KeyVault.has(provider.service)
        keyDraft = ""
    }
}

// MARK: Screenshots

struct ScreenshotsPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var shots = Screenshotter.shared
    @ObservedObject private var notch = NotchPrefs.shared

    var body: some View {
        LiveForm {
            SettingsSection("Screenshot Tool") {
                ToggleRow(
                    title: "Use Perch for screenshots",
                    isOn: $prefs.shots
                )
                .onChange(of: prefs.shots) { _, on in FeatureEffects.shots(on) }
                status
            }
            if prefs.shots || SystemPrefs.demo {
                SettingsSection("Keys") {
                    ForEach(ShotKey.allCases) { key in
                        KeyRow(title: key.title, id: key.hotkeyID, combo: shots.combo(key)) { shots.setCombo($0, for: key) }
                    }
                }
                SettingsSection("Take One") {
                    HStack(spacing: 8) {
                        ForEach(ShotMode.allCases) { mode in
                            Button {
                                // The settings window steps aside first, so it is not in the picture.
                                NSApp.keyWindow?.orderOut(nil)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { Screenshotter.shared.start(mode) }
                            } label: {
                                Label(mode.title, systemImage: mode.symbol)
                            }
                        }
                    }
                }
                SettingsSection("Area") {
                    ToggleRow(
                        title: "Freeze the screen while choosing",
                        isOn: $prefs.shotsFreeze
                    )
                }
                SettingsSection("Afterwards") {
                    ToggleRow(
                        title: "Keep every capture in the clipboard history",
                        caption: notch.clipsEnabled ? nil : "Clipboard history is off",
                        isOn: $prefs.shotsHistory
                    )
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Save goes to").font(.system(size: 13))
                            Text(shots.saveFolder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                .settingsCaption()
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                        if !prefs.shotsFolder.isEmpty {
                            Button("Use the macOS Folder") { prefs.shotsFolder = "" }
                        }
                        Button("Choose…", action: chooseFolder)
                    }
                }
                ShotTweakSettings()
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        if prefs.shots {
            if !CGPreflightScreenCaptureAccess() {
                HStack(alignment: .top, spacing: 12) {
                    NoteLine(text: "Needs Screen Recording", warning: true)
                    Spacer(minLength: 8)
                    Button("Allow Screen Recording…") { PreviewController.shared.requestScreenAccess() }
                }
            }
            if shots.systemHoldsAKey {
                HStack(alignment: .top, spacing: 12) {
                    NoteLine(text: "Some of these keys are still taken by macOS", warning: true)
                    Spacer(minLength: 8)
                    Button("Hand the Keys Over…") { Screenshotter.shared.showGuide() }
                }
            }
        } else {
            let held = SystemShortcuts.held()
            if !ShotKey.allCases.allSatisfy({ held.contains($0.defaultCombo) }) {
                HStack(alignment: .top, spacing: 12) {
                    NoteLine(text: "Apple’s screenshot keys are off in System Settings", warning: true)
                    Spacer(minLength: 8)
                    Button("Open Keyboard Settings") { SystemShortcuts.openKeyboardSettings() }
                }
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = shots.saveFolder
        panel.prompt = "Save Here"
        if panel.runModal() == .OK, let url = panel.url { prefs.shotsFolder = url.path }
    }
}

// MARK: Finder

struct FinderPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @State private var state: FinderNewFile.ExtensionState?

    var body: some View {
        LiveForm {
            SettingsSection("Cut and Paste") {
                ToggleRow(
                    title: "⌘X cuts files, ⌘V moves them",
                    isOn: $prefs.finderCut
                )
                .onChange(of: prefs.finderCut) { _, on in FeatureEffects.finderCut(on) }
                if prefs.finderCut {
                    AccessibilityLine(need: "Cut and paste cannot work without the Accessibility permission. Until then ⌘X and ⌘V are Finder's own.")
                }
            }
            SettingsSection("New File") {
                ToggleRow(
                    title: "Add New File to Finder's menu",
                    isOn: $prefs.finderNewFile
                )
                .onChange(of: prefs.finderNewFile) { _, on in
                    FinderNewFile.apply()
                    FinderNewFile.setExtension(on) { state = $0 }
                }
                if prefs.finderNewFile { extensionStatus }
            }
            FinderTweakSettings()
        }
        .onAppear(perform: refresh)
    }

    @ViewBuilder
    private var extensionStatus: some View {
        switch state {
        case .on?:
            NoteLine(text: "Extension on")
        case .off?:
            HStack(alignment: .top, spacing: 12) {
                NoteLine(text: "Extension off in System Settings", warning: true)
                Spacer(minLength: 8)
                Button("Open Extensions…") { FinderNewFile.openExtensionSettings() }
            }
        case .missing?:
            HStack(alignment: .top, spacing: 12) {
                NoteLine(text: "Extension not loaded. Run Perch from Applications.", warning: true)
                Spacer(minLength: 8)
                Button("Try Again") { FinderNewFile.setExtension(true) { state = $0 } }
            }
        case nil:
            EmptyView()
        }
    }

    private func refresh() {
        Task.detached(priority: .utility) {
            let found = FinderNewFile.extensionState()
            await MainActor.run { state = found }
        }
    }
}

// MARK: Shortcuts

struct ShortcutsPane: View {
    @ObservedObject private var prefs = SystemPrefs.shared
    @ObservedObject private var shortcuts = CustomShortcuts.shared
    @ObservedObject private var center = HotkeyCenter.shared
    @ObservedObject private var snippets = SnippetStore.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(
                    title: "Use custom shortcuts",
                    isOn: $prefs.shortcuts
                )
                .onChange(of: prefs.shortcuts) { CustomShortcuts.shared.apply() }
            }
            SettingsSection("Keys") {
                ForEach($shortcuts.bindings) { $binding in
                    row($binding)
                }
                HStack(spacing: 8) {
                    Button("Add a Shortcut") { shortcuts.add() }
                    Button("Import…") { shortcuts.importJSON() }
                    Button("Export…") { shortcuts.exportJSON() }
                }
                if let note = shortcuts.note { Text(note).settingsCaption() }
            }
        }
    }

    private func row(_ binding: Binding<ShortcutBinding>) -> some View {
        let item = binding.wrappedValue
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Picker("What it does", selection: Binding(
                    get: { item.action.kind },
                    set: { binding.wrappedValue.action = ShortcutAction(kind: $0, value: Self.firstValue($0)) }
                )) {
                    ForEach(ShortcutAction.Kind.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .filmMenu()
                Spacer(minLength: 4)
                ShortcutRecorder(combo: item.combo) { shortcuts.setCombo($0, for: item.id) }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(item.action.title)
                Button { shortcuts.remove(item.id) } label: {
                    Image(systemName: "minus").font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(PaneIconStyle())
                .accessibilityLabel("Remove the shortcut " + item.action.title)
            }
            valueEditor(binding)
            ForEach(shortcuts.warnings(for: item), id: \.self) { NoteLine(text: $0, warning: true) }
            if item.action.kind == .feature, !Features.available(item.action.value) {
                NoteLine(text: "Feature off")
            }
        }
    }

    private static func firstValue(_ kind: ShortcutAction.Kind) -> String {
        switch kind {
        case .command: return QuickCommands.all.first?.id ?? ""
        case .feature: return Features.all.first?.id ?? ""
        case .snippet: return SnippetStore.shared.items.first?.trigger ?? ""
        default: return ""
        }
    }

    @ViewBuilder
    private func valueEditor(_ binding: Binding<ShortcutBinding>) -> some View {
        let value = binding.action.value
        switch binding.wrappedValue.action.kind {
        case .app, .file:
            let app = binding.wrappedValue.action.kind == .app
            HStack(spacing: 8) {
                Text(value.wrappedValue.isEmpty ? (app ? "No app chosen" : "No file chosen") : value.wrappedValue.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .font(.system(size: 12))
                    .foregroundStyle(value.wrappedValue.isEmpty ? Film.secondary : Film.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Button("Choose…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = !app
                    panel.canChooseFiles = true
                    panel.allowsMultipleSelection = false
                    if app {
                        panel.allowedContentTypes = [.application]
                        panel.directoryURL = URL(fileURLWithPath: "/Applications")
                    }
                    if panel.runModal() == .OK, let url = panel.url { value.wrappedValue = url.path }
                }
            }
        case .url:
            TextField("Address", text: value, prompt: Text("https://example.com"))
                .textFieldStyle(PaneFieldStyle())
                            .labelsHidden()
                            .multilineTextAlignment(.leading)
                .accessibilityLabel("Address")
        case .command:
            Picker("Command", selection: value) {
                ForEach(QuickCommands.all) { Text($0.title).tag($0.id) }
            }
            .labelsHidden()
            .filmMenu()
        case .feature:
            Picker("Feature", selection: value) {
                ForEach(Features.all, id: \.id) { Text($0.title).tag($0.id) }
            }
            .labelsHidden()
            .filmMenu()
        case .snippet:
            if snippets.items.isEmpty {
                Text("No snippets").settingsCaption()
            } else {
                Picker("Snippet", selection: value) {
                    ForEach(snippets.items) { Text($0.trigger.isEmpty ? "(no trigger)" : $0.trigger).tag($0.trigger) }
                }
                .labelsHidden()
                .filmMenu()
            }
        case .shortcut:
            TextField("Shortcut name", text: value, prompt: Text("Name of the shortcut, as the Shortcuts app shows it"))
                .textFieldStyle(PaneFieldStyle())
                            .labelsHidden()
                            .multilineTextAlignment(.leading)
                .accessibilityLabel("Shortcut name")
        case .script:
            TextField("Shell script", text: value, prompt: Text("say hello"), axis: .vertical)
                .lineLimit(2...6)
                .textFieldStyle(PaneFieldStyle())
                            .labelsHidden()
                            .multilineTextAlignment(.leading)
                .font(.system(size: 11.5, design: .monospaced))
                .accessibilityLabel("Shell script")
        }
    }
}
