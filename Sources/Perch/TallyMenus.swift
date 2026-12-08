import AppKit

// The menu of a sheet: copying it, saving it in another form, and what it is to the other sheets
// and to the Dock.

/// A menu item that runs a closure.
final class TallyMenuItem: NSMenuItem {
    private var run: (() -> Void)?

    convenience init(_ title: String, key: String = "", on: Bool = false, enabled: Bool = true, run: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: key)
        self.run = run
        target = self
        state = on ? .on : .off
        isEnabled = enabled
    }

    @objc private func fire() { run?() }
}

@MainActor
enum TallySheetMenu {
    static func menu(for sheet: TallySheet) -> NSMenu {
        let store = TallyStore.shared
        let id = sheet.id
        // The open sheet copies its selected lines; another sheet is copied whole.
        let editor = TallyEditorView.active.flatMap { $0.sheetID == id ? $0 : nil }
        let menu = NSMenu()
        // A sheet with nothing on it has nothing to copy or to save.
        let filled = !sheet.isBlank
        menu.autoenablesItems = false
        menu.addItem(TallyMenuItem("Copy with Answers", key: editor == nil ? "" : "C", enabled: filled) {
            if let sheet = store.sheet(id) { TallyExport.copyText(sheet, lines: editor?.selectedLines) }
        })
        menu.addItem(TallyMenuItem("Copy as Image", enabled: filled) {
            if let sheet = store.sheet(id) { TallyExport.copyImage(sheet, lines: editor?.selectedLines) }
        })
        menu.addItem(.separator())
        let export = NSMenuItem(title: "Export", action: nil, keyEquivalent: "")
        let kinds = NSMenu()
        for kind in TallyExport.Kind.allCases {
            kinds.addItem(TallyMenuItem(kind.title) {
                if let sheet = store.sheet(id) { TallyExport.save(sheet, as: kind) }
            })
        }
        export.submenu = kinds
        export.isEnabled = filled
        menu.addItem(export)
        menu.addItem(.separator())
        menu.addItem(TallyMenuItem("Shorten Large Numbers", on: sheet.notation) { setNotation(!sheet.notation, of: id) })
        menu.addItem(TallyMenuItem("Definition Sheet", on: sheet.defines) { setDefines(!sheet.defines, of: id) })
        menu.addItem(TallyMenuItem("Show on Dock Tile", on: sheet.pinned) { store.setPinned(!sheet.pinned, of: id) })
        menu.addItem(.separator())
        menu.addItem(TallyMenuItem("Delete Sheet") {
            if let sheet = store.sheet(id) { TallyWindow.shared.confirmDelete(sheet) }
        })
        return menu
    }

    /// Large numbers as 1.2M on a sheet, or in full.
    static func setNotation(_ on: Bool, of id: UUID) {
        TallyStore.shared.setNotation(on, of: id)
        TallyEditorView.active?.evaluate()
    }

    /// Makes a sheet the definition sheet, or no sheet. The open sheet is worked out again: the
    /// names it may use have changed.
    static func setDefines(_ on: Bool, of id: UUID) {
        TallyStore.shared.setDefines(on, of: id)
        TallyEditorView.active?.evaluate()
    }

    /// Opens the menu of a sheet where the pointer is, for a button that was clicked.
    static func popUp(for sheet: TallySheet?) {
        guard let sheet else { return }
        menu(for: sheet).popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

/// The sheets as the Launcher lists them.
@MainActor
enum TallyLauncher {
    struct Hit {
        let id: UUID
        let title: String
        let detail: String
    }

    /// The sheets with something on them that say what was typed, the one edited last first.
    /// Nothing typed lists them all.
    static func sheets(matching text: String) -> [Hit] {
        TallyStore.shared.ordered.filter { sheet in
            guard !sheet.isBlank else { return false }
            return text.isEmpty || sheet.lines.contains { TallyRefs.split($0.text).text.localizedCaseInsensitiveContains(text) }
        }
        .map { sheet in
            let count = sheet.filledLines
            let lines: String = count == 1 ? "1 line" : String(count) + " lines"
            return Hit(id: sheet.id, title: sheet.title, detail: lines + " · " + TallyWhen.text(sheet.edited))
        }
    }
}
