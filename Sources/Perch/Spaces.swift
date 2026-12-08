import AppKit
import Carbon.HIToolbox
import SwiftUI

// Dock Spaces: the numbered switcher above the bar (shown while the pointer is on the dock), and
// the global keys that step through them.

struct SpaceSwitcher: View {
    @ObservedObject private var store = LayoutStore.shared

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(store.spaces.enumerated()), id: \.element.id) { index, _ in
                let active = index == store.current
                Button { store.select(index) } label: {
                    chip(active: active) {
                        Text(String(index + 1)).font(.system(size: 11, weight: .semibold).monospacedDigit())
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Space " + String(index + 1))
                .accessibilityAddTraits(active ? .isSelected : [])
                .help("Space " + String(index + 1))
                .contextMenu {
                    Button("Duplicate Space") {
                        store.select(index)
                        store.addSpace(duplicate: true)
                    }
                    if store.spaces.count > 1 {
                        Button("Delete Space " + String(index + 1) + "…") { confirmDelete(index) }
                    }
                }
            }
            Button(action: showAddMenu) {
                chip(active: false) {
                    Image(systemName: "plus").font(.system(size: 9, weight: .heavy))
                }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Add a Space")
            .help("Add a Space")
        }
    }

    /// A small rounded key on the graphite ground, so it reads over any wallpaper. The current Space has the
    /// selected fill, white type and a stronger edge.
    private func chip<Label: View>(active: Bool, @ViewBuilder label: () -> Label) -> some View {
        label()
            .foregroundStyle(active ? Film.ink : Film.secondary)
            .frame(width: 21, height: 21)
            .background(active ? Film.selected : Color.clear)
            .filmPane(Film.ground, edge: active ? Film.strong : Film.hairline, radius: Film.Radius.s)
            .contentShape(Rectangle())
    }

    private func showAddMenu() {
        let menu = NSMenu()
        menu.addItem(ActionItem("New Space") { store.addSpace(duplicate: false) })
        menu.addItem(ActionItem("Duplicate This Space") { store.addSpace(duplicate: true) })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func confirmDelete(_ index: Int) {
        let alert = NSAlert()
        alert.messageText = "Delete Space " + String(index + 1) + "?"
        alert.informativeText = "Its tiles, apps and colors are removed. This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete Space")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { store.removeSpace(index) }
    }
}

/// The modifier keys that, held with the left and right arrows, step through the Spaces.
enum SpaceKeys: String, CaseIterable, Identifiable {
    case controlOption, controlCommand, optionCommand, command, off
    var id: String { rawValue }

    var title: String {
        switch self {
        case .controlOption: return "⌃⌥ ← →"
        case .controlCommand: return "⌃⌘ ← →"
        case .optionCommand: return "⌥⌘ ← →"
        case .command: return "⌘ ← →"
        case .off: return "Off"
        }
    }

    fileprivate var modifiers: UInt32? {
        switch self {
        case .controlOption: return UInt32(controlKey | optionKey)
        case .controlCommand: return UInt32(controlKey | cmdKey)
        case .optionCommand: return UInt32(optionKey | cmdKey)
        case .command: return UInt32(cmdKey)
        case .off: return nil
        }
    }
}

/// System-wide hot keys, registered through the Carbon hot key service (no permission needed).
@MainActor
final class Hotkeys {
    static let shared = Hotkeys()
    private var keys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    /// Off in the development modes, which must not take keys from the running system.
    var enabled = false

    private init() {}

    /// Registers the keys, but only while there is more than one Space: with a single Space
    /// they would do nothing and still be taken away from every other app.
    func apply(_ choice: SpaceKeys) {
        for key in keys { UnregisterEventHotKey(key) }
        keys = []
        guard enabled, LayoutStore.shared.spaces.count > 1, let modifiers = choice.modifiers else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &id)
                // Only the keys registered here ('PRCH' 1 to 3). The others belong to HotkeyCenter.
                guard id.signature == 0x5052_4348, (1...3).contains(id.id) else { return OSStatus(eventNotHandledErr) }
                let key = id.id
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        // Key 3 picks text off the screen; 1 and 2 step through the Spaces.
                        if key == 3 { TextGrab.shared.begin() } else { LayoutStore.shared.cycle(by: key == 1 ? -1 : 1) }
                    }
                }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        for (code, id) in [(kVK_LeftArrow, UInt32(1)), (kVK_RightArrow, UInt32(2))] {
            var key: EventHotKeyRef?
            // Signature 'PRCH'.
            RegisterEventHotKey(UInt32(code), modifiers, EventHotKeyID(signature: 0x5052_4348, id: id), GetApplicationEventTarget(), 0, &key)
            if let key { keys.append(key) }
        }
    }
}
