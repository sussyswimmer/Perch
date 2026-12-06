import AppKit
import SwiftUI

// Floating notes: a small window that stays above the other apps, for text to keep at hand.
// The launcher opens it, makes a new note, and finds a note by its text. The notes are one
// file in Perch's folder on this Mac and go nowhere else.

struct FloatingNote: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var text = ""
    var date = Date()

    /// The first line that has something in it.
    var title: String {
        let line = text.split(whereSeparator: \.isNewline).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let clean = line.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespaces)) } ?? ""
        return clean.isEmpty ? "New Note" : String(clean.prefix(60))
    }
}

final class NotesPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // ⌘V and the other editing keys, even while Perch is not the active app (EditMenu).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditMenu.perform(event) || super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class FloatingNotes: ObservableObject {
    static let shared = FloatingNotes()

    @Published private(set) var notes: [FloatingNote]
    /// The note the window shows.
    @Published private(set) var current: String?
    @Published private(set) var isOpen = false
    private var panel: NotesPanel?
    private var pending: DispatchWorkItem?
    private var closeObserver: NSObjectProtocol?

    private static var fileURL: URL { LayoutStore.directory.appendingPathComponent("notes.json") }
    /// The notes belong to the launcher: with it off, or with their own switch off, they are off.
    static var enabled: Bool { SystemPrefs.shared.launcher && LauncherStore.shared.isOn("notes") }
    /// Fixed notes for the snapshot development aid. They are never written to the file.
    private var demo = false

    private init() {
        let url = Self.fileURL
        if FileManager.default.fileExists(atPath: url.path) {
            if let data = try? Data(contentsOf: url), let read = try? JSONDecoder().decode([FloatingNote].self, from: data) {
                notes = read
            } else {
                // A file that cannot be read is put beside the new one, never written over.
                notes = []
                let kept = url.deletingLastPathComponent().appendingPathComponent("notes-unreadable-" + String(Int(Date().timeIntervalSince1970)) + ".json")
                do {
                    try FileManager.default.moveItem(at: url, to: kept)
                    NSLog("Perch: notes.json could not be read. It was kept as %@", kept.lastPathComponent)
                } catch {
                    NSLog("Perch: notes.json could not be read or moved: %@", error.localizedDescription)
                }
            }
        } else {
            notes = []
        }
        current = notes.first?.id
    }

    var shownNote: FloatingNote? { notes.first { $0.id == current } }

    // MARK: Changes

    func setText(_ text: String, of id: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }), notes[index].text != text else { return }
        notes[index].text = String(text.prefix(200_000))
        notes[index].date = Date()
        saveSoon()
    }

    @discardableResult
    func add(_ text: String = "") -> String {
        // An empty note that is already there is used again, so they do not pile up.
        if text.isEmpty, let empty = notes.first(where: { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            current = empty.id
            return empty.id
        }
        let note = FloatingNote(text: text)
        notes.insert(note, at: 0)
        current = note.id
        save()
        return note.id
    }

    func delete(_ id: String) {
        notes.removeAll { $0.id == id }
        if current == id { current = notes.first?.id }
        save()
        // The open window always has a note to write in.
        if isOpen, current == nil { add() }
    }

    func choose(_ id: String) {
        if notes.contains(where: { $0.id == id }) { current = id }
    }

    private func saveSoon() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.save() }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    func save() {
        pending?.cancel()
        pending = nil
        guard !demo else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(notes) else { return }
        let url = Self.fileURL
        try? FileManager.default.createDirectory(at: LayoutStore.directory, withIntermediateDirectories: true)
        // Written under another name, readable by this user only from its first byte, then
        // given the real name in one step: the notes are never half written or open to others.
        let temp = url.deletingLastPathComponent().appendingPathComponent(".notes-" + UUID().uuidString + ".tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            NSLog("Perch: the notes could not be saved.")
            return
        }
        if rename(temp.path, url.path) != 0 {
            NSLog("Perch: the notes could not be saved (%d).", errno)
            try? FileManager.default.removeItem(at: temp)
        }
    }

    // MARK: The window

    func toggle() {
        isOpen ? close() : show()
    }

    func show(_ id: String? = nil) {
        guard Self.enabled else { return }
        if let id { choose(id) }
        if current == nil || shownNote == nil { add() }
        ensurePanel()
        guard let panel else { return }
        panel.makeKeyAndOrderFront(nil)
        isOpen = true
    }

    func showNew() {
        guard Self.enabled else { return }
        add()
        show()
    }

    func close() {
        save()
        panel?.orderOut(nil)
        isOpen = false
    }

    /// Puts the window away when the feature is switched off.
    func apply() {
        if !Self.enabled, isOpen { close() }
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let made = NotesPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 420),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false
        )
        made.titleVisibility = .hidden
        made.titlebarAppearsTransparent = true
        made.standardWindowButton(.miniaturizeButton)?.isHidden = true
        made.standardWindowButton(.zoomButton)?.isHidden = true
        made.isFloatingPanel = true
        made.level = .floating
        made.hidesOnDeactivate = false
        made.isMovableByWindowBackground = true
        made.isReleasedWhenClosed = false
        made.backgroundColor = .clear
        made.isOpaque = false
        made.minSize = NSSize(width: 260, height: 200)
        made.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        made.appearance = NSAppearance(named: .darkAqua)
        made.setAccessibilityTitle("Notes")
        made.contentView = NSHostingView(rootView: FloatingNotesView())
        if !made.setFrameUsingName("PerchNotes") {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
            made.setFrameOrigin(NSPoint(x: screen.maxX - 390, y: screen.maxY - 460))
        }
        made.setFrameAutosaveName("PerchNotes")
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: made, queue: .main) { _ in
            MainActor.assumeIsolated {
                FloatingNotes.shared.save()
                FloatingNotes.shared.isOpen = false
            }
        }
        panel = made
    }

    func showDemo() {
        demo = true
        notes = [
            FloatingNote(id: "n1", text: "Build review\n\n- Swerve module 3 squeaks under load\n- Reorder the 20 A breakers\n- Ask about the relay order, not the lane", date: Date()),
            FloatingNote(id: "n2", text: "Site ideas\n\nCalm hero, no freeze frame. Collections showroom first.", date: Date().addingTimeInterval(-86_400)),
            FloatingNote(id: "n3", text: "Mandarin oral\n\nThree topics, two minutes each.", date: Date().addingTimeInterval(-3 * 86_400)),
        ]
        current = "n1"
    }
}

struct FloatingNotesView: View {
    @ObservedObject private var store = FloatingNotes.shared
    @State private var draft = ""
    @State private var shown: String?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            TextEditor(text: $draft)
                .font(.system(size: 14))
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .foregroundStyle(Color.white.opacity(0.94))
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .focused($typing)
                .accessibilityLabel("Note")
            footer
        }
        .background {
            ZStack {
                VisualEffect(material: .hudWindow)
                Color.black.opacity(0.45)
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            load()
            typing = true
        }
        .onChange(of: store.current) { load() }
        .onChange(of: draft) { _, text in
            if let shown { store.setText(text, of: shown) }
        }
    }

    private func load() {
        shown = store.current
        draft = store.shownNote?.text ?? ""
    }

    private var header: some View {
        HStack(spacing: 6) {
            // Room for the close button of the window.
            Color.clear.frame(width: 22, height: 1)
            Menu {
                ForEach(store.notes) { note in
                    Button(note.title) { store.choose(note.id) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(store.shownNote?.title ?? "Notes").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(Color.white.opacity(0.8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Choose a note")
            Spacer(minLength: 4)
            button("plus", "New Note") { store.add() }
                .keyboardShortcut("n", modifiers: .command)
            button("trash", "Delete This Note") {
                if let shown { store.delete(shown) }
                if store.notes.isEmpty { store.add() }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private var footer: some View {
        let words = draft.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        return HStack {
            Text(String(words) + (words == 1 ? " word" : " words"))
            Spacer()
            if let note = store.shownNote { Text(note.date.formatted(date: .abbreviated, time: .shortened)) }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(Color.white.opacity(0.4))
        .padding(.horizontal, 14)
        .frame(height: 24)
    }
}
