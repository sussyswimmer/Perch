import AppKit
import SwiftUI

// The panes in Settings for the menu bar panel and the tools it holds.

/// A key that can be recorded, for one tool.
struct ToolKeyRow: View {
    let id: String
    let title: String
    var caption: String?
    @State private var tick = 0

    var body: some View {
        SettingsRow(title, caption: caption) {
            ShortcutRecorder(combo: ToolKeys.combo(id)) { combo in
                ToolKeys.set(id, combo)
                tick += 1
            }
            .id(tick)
        }
    }
}

struct PanelPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared

    private static let readings: [(id: String, title: String)] = [
        ("cpu", "Processor"), ("memory", "Memory"), ("temp", "Temperature"), ("network", "Network speed"), ("battery", "Battery"),
    ]

    private func listBinding(_ id: String, in path: ReferenceWritableKeyPath<ToolPrefs, String>, inverted: Bool = false) -> Binding<Bool> {
        Binding(
            get: { ToolPrefs.list(prefs[keyPath: path]).contains(id) != inverted },
            set: { on in
                var list = ToolPrefs.list(prefs[keyPath: path]).filter { $0 != id }
                if on != inverted { list.append(id) }
                prefs[keyPath: path] = list.joined(separator: ",")
                Tools.applyAll()
            }
        )
    }

    var body: some View {
        SettingsForm {
            SettingsSection {
                FeatureToggle("tool.panel")
            }
            SettingsSection("Tabs") {
                ForEach(PanelTab.allCases) { tab in
                    Toggle(isOn: listBinding(tab.rawValue, in: \.panelHidden, inverted: true)) {
                        Label(tab.title, systemImage: tab.symbol)
                    }
                    .toggleStyle(.switch)
                    .disabled(MenuPanel.shared.tabs == [tab])
                }
            }
            SettingsSection("Menu Bar Readings") {
                FeatureToggle("tool.readouts")
                if prefs.readouts {
                    ForEach(Self.readings, id: \.id) { reading in
                        Toggle(reading.title, isOn: listBinding(reading.id, in: \.readoutKinds)).toggleStyle(.switch)
                    }
                }
            }
            SettingsSection("Alerts") {
                FeatureToggle("tool.alerts")
                if prefs.alerts {
                    SliderRow(title: "Processor busy above", value: $prefs.alertCPU, range: 50...100, display: { String(Int($0)) + "%" })
                    SliderRow(title: "Hotter than", value: $prefs.alertTemp, range: 70...105, display: { String(Int($0)) + "°" })
                    SliderRow(title: "Disk room below", value: $prefs.alertDisk, range: 2...50, display: { String(Int($0)) + " GB" })
                }
            }
        }
    }
}

struct InputPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @State private var tick = 0

    var body: some View {
        SettingsForm {
            if InputTweaks.shared.waitingForPermission {
                SettingsSection {
                    SettingsStatus(text: "Needs Accessibility", symbol: "hand.raised.fill")
                }
            }
            SettingsSection("Mouse Wheel") {
                FeatureToggle("tool.scrollInvert")
                FeatureToggle("tool.scrollSmooth")
                FeatureToggle("tool.scrollLinear")
                if prefs.scrollLinear {
                    SliderRow(title: "Lines for each notch", value: $prefs.scrollLines, range: 1...10)
                        .onChange(of: prefs.scrollLines) { _, _ in Tools.applyAll() }
                }
                FeatureToggle("tool.scrollSideways")
                if prefs.scrollSideways {
                    ChoiceRow(title: "Key to hold", selection: Binding(get: { prefs.scrollSidewaysKey }, set: {
                        prefs.scrollSidewaysKey = $0
                        Tools.applyAll()
                    }), options: ["option", "control", "command", "shift"], label: { ["option": "⌥ Option", "control": "⌃ Control", "command": "⌘ Command", "shift": "⇧ Shift"][$0] ?? $0 })
                }
            }
            SettingsSection("Mouse Buttons") {
                FeatureToggle("tool.sideButtons")
                FeatureToggle("tool.buttonKeys")
                if prefs.buttonKeys {
                    ForEach(MouseButtons.slots, id: \.id) { slot in
                        SettingsRow(slot.title) {
                            ShortcutRecorder(combo: MouseButtons.combo(slot.id)) { combo in
                                MouseButtons.set(slot.id, combo)
                                tick += 1
                            }
                            .id(tick)
                        }
                    }
                }
                FeatureToggle("tool.clickFilter")
                if prefs.clickFilter {
                    SliderRow(title: "Drop a second click within", value: $prefs.clickGap, range: 10...120, display: { String(Int($0)) + " ms" })
                        .onChange(of: prefs.clickGap) { _, _ in Tools.applyAll() }
                }
            }
            SettingsSection("Keyboard") {
                FeatureToggle("tool.keyDebounce")
                if prefs.keyDebounce {
                    SliderRow(title: "Drop a repeat within", value: $prefs.keyDebounceGap, range: 10...100, display: { String(Int($0)) + " ms" })
                        .onChange(of: prefs.keyDebounceGap) { _, _ in Tools.applyAll() }
                }
                FeatureToggle("tool.superKey")
                if prefs.superKey {
                    ChoiceRow(title: "The key", selection: Binding(get: { prefs.superKeyChoice }, set: {
                        prefs.superKeyChoice = $0
                        Tools.applyAll()
                    }), options: ["capsLock", "rightCommand", "rightOption", "rightControl"], label: { ["capsLock": "Caps Lock", "rightCommand": "Right ⌘", "rightOption": "Right ⌥", "rightControl": "Right ⌃"][$0] ?? $0 })
                    if let problem = CapsLockRemap.problem {
                        SettingsStatus(text: problem, symbol: "exclamationmark.triangle.fill")
                    }
                }
            }
            SettingsSection("Quit and Close") {
                FeatureToggle("tool.quitHold")
                FeatureToggle("tool.closeHold")
                QuitKeyToggles()
                if prefs.quitHold || prefs.closeHold {
                    SliderRow(title: "Hold for", value: $prefs.holdTime, range: 0.3...2, display: { String(format: "%.1f s", $0) })
                        .onChange(of: prefs.holdTime) { _, _ in Tools.applyAll() }
                }
            }
            InputTweakSettings()
        }
    }
}

struct SoundPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @ObservedObject private var sound = SoundKeys.shared
    @State private var tick = 0

    var body: some View {
        SettingsForm {
            SettingsSection("Volume for Each App") {
                FeatureToggle("tool.mixer")
            }
            SettingsSection("Output") {
                FeatureToggle("tool.outputKey")
                if prefs.outputKey { ToolKeyRow(id: "output", title: "Key for the next output") }
                FeatureToggle("tool.devicePriority")
                if prefs.devicePriority {
                    let known = sound.devices.filter(\.output)
                    ForEach(Array(sound.outputOrder.enumerated()), id: \.element) { index, uid in
                        let name: String = known.first { $0.uid == uid }?.name ?? "A device that is not connected"
                        SettingsRow("\(index + 1).  \(name)") {
                            HStack(spacing: 4) {
                                Button { move(uid, by: -1) } label: { Image(systemName: "chevron.up") }
                                    .disabled(index == 0).accessibilityLabel("Higher")
                                Button { move(uid, by: 1) } label: { Image(systemName: "chevron.down") }
                                    .disabled(index == sound.outputOrder.count - 1).accessibilityLabel("Lower")
                                Button { sound.outputOrder = sound.outputOrder.filter { $0 != uid } } label: { Image(systemName: "minus") }
                                    .accessibilityLabel("Take off the list")
                            }
                        }
                    }
                    let missing = known.filter { !sound.outputOrder.contains($0.uid) }
                    if !missing.isEmpty {
                        SettingsRow("Add a device") {
                            Menu("Add") {
                                ForEach(missing, id: \.id) { device in
                                    Button(device.name) { sound.outputOrder = sound.outputOrder + [device.uid] }
                                }
                            }
                            .fixedSize()
                        }
                    }
                }
            }
            SettingsSection("Microphone") {
                FeatureToggle("tool.micKey")
                if prefs.micKey { ToolKeyRow(id: "mic", title: "Key that mutes the microphone") }
            }
            SettingsSection("Music App") {
                FeatureToggle("tool.musicBlock")
            }
            SoundTweakSettings()
        }
        .onAppear { sound.read() }
    }

    private func move(_ uid: String, by step: Int) {
        var list = sound.outputOrder
        guard let index = list.firstIndex(of: uid), list.indices.contains(index + step) else { return }
        list.swapAt(index, index + step)
        sound.outputOrder = list
    }
}

struct ToolsPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @ObservedObject private var main = Prefs.shared

    var body: some View {
        SettingsForm {
            SettingsSection("Windows") {
                FeatureToggle("tool.quitOnClose")
                FeatureToggle("tool.maximize")
                FeatureToggle("tool.dockMinimize")
                FeatureToggle("tool.dockCycle")
                FeatureToggle("tool.focusFollows")
                if prefs.focusFollows {
                    SliderRow(title: "After the pointer rests for", value: $prefs.focusDelay, range: 0.05...1, display: { String(format: "%.2f s", $0) })
                }
            }
            WindowTweakSettings()
            SettingsSection("Apps to Leave Alone", note: "One bundle ID per line") {
                TextEditor(text: $prefs.leaveAlone)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(SettingsTheme.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(height: 70)
                    .onChange(of: prefs.leaveAlone) { _, _ in Tools.applyAll() }
                    .accessibilityLabel("Apps to leave alone")
            }
            SettingsSection("Places Clean Up Skips", note: "One folder per line") {
                TextEditor(text: $main.cleanupIgnore)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(SettingsTheme.field, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(height: 70)
                    .accessibilityLabel("Places Clean Up skips")
            }
            SettingsSection("Clipboard and Files") {
                FeatureToggle("tool.pastePlain")
                if prefs.pastePlain { ToolKeyRow(id: "pastePlain", title: "Key that pastes plain text") }
                FeatureToggle("tool.cleanURL")
                FeatureToggle("tool.clearClipboard")
                if prefs.clearClipboard {
                    SliderRow(title: "Empty it after", value: $prefs.clearAfter, range: 1...60, display: { String(Int($0)) + " min" })
                    FeatureToggle("tool.clearOnLock")
                }
                FeatureToggle("tool.noUniversalClipboard")
                FeatureToggle("tool.dmgInstall")
                if prefs.dmgInstall { ToggleRow(title: "Move the image to the Trash after installing", isOn: $prefs.dmgTrash) }
            }
            FileTweakSettings()
            SettingsSection("Tools on a Key") {
                FeatureToggle("tool.quickPanel")
                if prefs.quickPanel { ToolKeyRow(id: "quickPanel", title: "Key for the quick panel") }
                FeatureToggle("tool.radial")
                if prefs.radial { ToolKeyRow(id: "radial", title: "Key for the tool ring") }
                FeatureToggle("tool.colorKey")
                if prefs.colorKey { ToolKeyRow(id: "color", title: "Key for the color picker") }
                FeatureToggle("tool.scratchKey")
                if prefs.scratchKey { ToolKeyRow(id: "scratch", title: "Key for the scratchpad") }
                FeatureToggle("tool.cameraKey")
                if prefs.cameraKey { ToolKeyRow(id: "camera", title: "Key for the camera mirror") }
                ScreenKeyRows()
            }
            SettingsSection("In the Quick Panel and the Ring") {
                ForEach(ToolBox.all) { tool in
                    Toggle(isOn: Binding(get: { ToolPrefs.list(prefs.favorites).contains(tool.id) }, set: { ToolBox.setFavorite(tool.id, $0) })) {
                        Label(tool.title, systemImage: tool.symbol)
                    }
                    .toggleStyle(.switch)
                }
            }
            SettingsSection("Energy") {
                FeatureToggle("tool.awakeDisplay")
                FeatureToggle("tool.bluetoothSleep")
                if !BluetoothSleep.possible {
                    SettingsStatus(text: "Not supported on this macOS", symbol: "exclamationmark.triangle.fill")
                }
            }
        }
    }
}
