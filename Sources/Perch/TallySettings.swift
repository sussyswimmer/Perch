import AppKit
import SwiftUI

// Tally in Settings: its switch, How to Use, the window, and its keys: its own, and Scratchpad's,
// which opens Tally's compact window.

extension FeatureCatalog {
    static let tally = FeatureGroup(id: "tally", title: "Tally", switches: [
        FeatureSwitch(
            id: "tally", title: "Tally",
            isOn: { ToolPrefs.shared.tally },
            set: {
                ToolPrefs.shared.tally = $0
                TallyWindow.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "tally.floating", title: "Keep Tally above other windows", needs: "tally",
            isOn: { ToolPrefs.shared.tallyFloating },
            set: {
                ToolPrefs.shared.tallyFloating = $0
                TallyWindow.shared.apply()
            }
        ),
        FeatureSwitch(
            id: "tally.total", title: "Show the total", needs: "tally",
            isOn: { ToolPrefs.shared.tallyTotal },
            set: {
                ToolPrefs.shared.tallyTotal = $0
                TallyEditorView.active?.refreshFoot()
            }
        ),
        FeatureSwitch(
            id: "tally.dividers", title: "Dividers reset variables", needs: "tally",
            isOn: { ToolPrefs.shared.tallyDividers },
            set: {
                ToolPrefs.shared.tallyDividers = $0
                TallyEditorView.active?.evaluate()
            }
        ),
    ])
}

struct TallyPane: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @ObservedObject private var store = TallyStore.shared

    var body: some View {
        SettingsForm {
            SettingsSection {
                FeatureToggle("tally")
                if prefs.tally {
                    SettingsRow(store.sheets.count == 1 ? "1 sheet" : String(store.sheets.count) + " sheets") {
                        Button("Show in Finder") { reveal() }
                        Button("Open Tally") { TallyWindow.shared.show(compact: false) }
                    }
                }
            }
            if prefs.tally {
                SettingsSection("How to Use") {
                    TallyHowToSheet()
                    TallyHowToActions()
                    Button("Open This Sheet in Tally") { TallyHowTo.open() }
                }
                SettingsSection("Window") {
                    FeatureToggle("tally.floating")
                }
                SettingsSection("Sheets") {
                    FeatureToggle("tally.total")
                    FeatureToggle("tally.dividers")
                    PickerRow("Definition sheet", selection: Binding(
                        get: { store.sheets.first(where: \.defines)?.id },
                        set: { id in
                            if let id {
                                TallySheetMenu.setDefines(true, of: id)
                            } else if let now = store.sheets.first(where: \.defines) {
                                TallySheetMenu.setDefines(false, of: now.id)
                            }
                        }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(store.ordered.filter { !$0.isBlank || $0.defines }) { sheet in Text(sheet.title).tag(UUID?.some(sheet.id)) }
                    }
                    PickerRow("Sheet on the Dock tile", selection: Binding(
                        get: { store.sheets.first(where: \.pinned)?.id },
                        set: { id in
                            if let id {
                                store.setPinned(true, of: id)
                            } else if let now = store.sheets.first(where: \.pinned) {
                                store.setPinned(false, of: now.id)
                            }
                        }
                    )) {
                        Text("Edited last").tag(UUID?.none)
                        ForEach(store.ordered.filter { !$0.isBlank || $0.pinned }) { sheet in Text(sheet.title).tag(UUID?.some(sheet.id)) }
                    }
                }
                SettingsSection("Keys") {
                    FeatureToggle("tool.tallyKey")
                    if prefs.tallyKey { ToolKeyRow(id: "tally", title: "Key for Tally") }
                    FeatureToggle("tool.scratchKey")
                    if prefs.scratchKey { ToolKeyRow(id: "scratch", title: "Key for the scratchpad") }
                }
            }
        }
    }

    private func reveal() {
        let file = TallyStore.folder.appendingPathComponent("sheets.json")
        if FileManager.default.fileExists(atPath: file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([LayoutStore.directory])
        }
    }
}
