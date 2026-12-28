import AppKit
import Carbon.HIToolbox
import SwiftUI

// The launcher: a window in the middle of the screen, in place of Spotlight. The search bar at
// the top finds apps, commands, quicklinks and files, does sums, and asks an AI model. A row
// has more than one thing that can be done with it: Return does the first, ⌘K lists them all.
// Some commands open a list of their own in the same window: the clipboard history, emoji,
// files, the calendar, the menus of the app in front, the open windows, notes, quicklinks, sheets.
//
// It opens on ⌘ Space when Spotlight has let go of that shortcut in System Settings, and on
// ⌥ Space until then. Perch never takes ⌘ Space away from Spotlight by itself.

final class LauncherPanel: NSPanel {
    var onResign: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // ⌘V and the other editing keys, even while Perch is not the active app (EditMenu).
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        EditMenu.perform(event) || super.performKeyEquivalent(with: event)
    }

    override func resignKey() {
        super.resignKey()
        onResign?()
    }
}

@MainActor
final class Launcher: ObservableObject {
    static let shared = Launcher()

    typealias Item = LauncherItem
    typealias Icon = LauncherIcon
    typealias Target = LauncherTarget

    private struct AppEntry {
        let path: String
        let name: String
        let lower: String
    }

    /// A command, a page, a quicklink: what the search finds that is not an app or a file.
    private struct Entry {
        let id: String
        let title: String
        let kind: String
        let icon: Icon
        let keywords: [String]
        let target: Target
    }

    static let width: CGFloat = 750
    static let height: CGFloat = 480
    static let fieldHeight: CGFloat = 60
    /// The buttons in the bar at the bottom of the window.
    static let pillHeight: CGFloat = 36
    /// The corner of the window: a floating panel's.
    static let radius: CGFloat = Film.Radius.xl
    static let rowHeight: CGFloat = 38
    static let listWidth: CGFloat = 280
    static let gridColumns = 8

    @Published var query = "" {
        didSet { if query != oldValue { changed() } }
    }
    @Published private(set) var items: [Item] = []
    /// The commands ⌘ 1 to ⌘ 6 open when nothing is typed.
    @Published private(set) var quick: [Item] = []
    @Published private(set) var selection = 0
    @Published private(set) var shown = false
    /// True while the window shows a conversation with an AI model instead of results.
    @Published private(set) var chatting = false
    /// The shortcut that opens the launcher now.
    @Published private(set) var combo: KeyCombo?
    /// The command whose list is open, or nil for the search over everything.
    @Published private(set) var page: LauncherPage?
    @Published private(set) var prompt: LauncherPrompt?
    @Published var form: LauncherForm?
    @Published private(set) var actionsShown = false
    @Published private(set) var actionFilter = ""
    @Published private(set) var actionSelection = 0
    /// The id of the row whose hot key is being recorded.
    @Published private(set) var recording: String?
    /// A line of news in the bar at the bottom, for a moment.
    @Published private(set) var toast: String?
    @Published private(set) var clipFilter = ClipFilter.recent
    @Published private(set) var loading = false
    let chat = AIChat()

    /// Extra commands other features add: the screenshot modes, the timers and the rest.
    var featureItems: () -> [(id: String, title: String, symbol: String, keywords: [String])] = { [] }
    var runFeature: (String) -> Void = { _ in }

    weak var field: NSTextField?
    private var panel: LauncherPanel?
    private var monitor: Any?
    private var apps: [AppEntry] = []
    private var appsRead = Date.distantPast
    /// The apps whose icons were drawn ahead.
    private var iconsDrawn: Set<String> = []
    private var running = Set<String>()
    private var entries: [Entry] = []
    private var everyEntry: [Entry] = []
    private var fileHits: [Item] = []
    private var menuEntries: [MenuEntry] = []
    private var windowEntries: [SwitchEntry] = []
    private var spotlight: NSMetadataQuery?
    private var spotlightObserver: NSObjectProtocol?
    private var pending: DispatchWorkItem?
    private var frontApp: NSRunningApplication?
    private var savedQuery = ""
    private var toastToken = 0
    /// It lost the keyboard while the key of the AI answers was read.
    private var left = false
    /// When macOS had its answer about that key. Just after it the launcher takes the keyboard back.
    private var answered = Date.distantPast
    private var demo = false

    private init() {}

    // MARK: On and off

    static let fallback = KeyCombo(kVK_Space, KeyCombo.option)

    /// Takes the shortcut, or gives it back. ⌘ Space only when Spotlight no longer holds it.
    func apply() {
        guard SystemPrefs.shared.launcher else {
            HotkeyCenter.shared.clear("launcher")
            HotkeyCenter.shared.clear(prefix: "launcheritem.")
            if combo != nil { combo = nil }
            // An open launcher stays open: the panel's button opens it with the switch off.
            FloatingNotes.shared.apply()
            return
        }
        let wanted = SystemShortcuts.holds(SystemShortcuts.spotlight) ? Self.fallback : SystemShortcuts.spotlight
        if wanted != HotkeyCenter.shared.combo("launcher") {
            HotkeyCenter.shared.set("launcher", wanted, title: "Launcher") { Launcher.shared.toggle() }
        }
        if combo != wanted { combo = wanted }
        if apps.isEmpty { readApps() }
        applyHotkeys()
        FloatingNotes.shared.apply()
    }

    /// Gives each row that has a hot key of its own that key.
    private func applyHotkeys() {
        let center = HotkeyCenter.shared
        readEntries()
        for (id, combo) in LauncherStore.shared.hotkeys {
            let name = "launcheritem." + id
            // A key is held only for a row that is there and switched on. The key of a row
            // that is gone or off is given back, so it never swallows a press that does nothing.
            guard LauncherStore.shared.isOn(id), item(for: id) != nil else {
                center.clear(name)
                continue
            }
            if center.combo(name) != combo {
                center.set(name, combo, title: title(for: id)) { Launcher.shared.runHotkey(id) }
            }
        }
    }

    private func runHotkey(_ id: String) {
        guard SystemPrefs.shared.launcher else { return }
        // Read again: a switch in Settings may have taken the row away since the key was set.
        readEntries()
        guard let item = item(for: id) else {
            HotkeyCenter.shared.clear("launcheritem." + id)
            return
        }
        perform(item)
    }

    /// Shown once, when the launcher is first turned on while Spotlight still has ⌘ Space.
    func showGuideIfNeeded(force: Bool = false) {
        let prefs = SystemPrefs.shared
        guard force || !prefs.launcherGuideShown, SystemShortcuts.holds(SystemShortcuts.spotlight) || force else { return }
        prefs.launcherGuideShown = true
        let alert = NSAlert()
        alert.messageText = "Give ⌘ Space to the launcher"
        alert.informativeText = "Spotlight has ⌘ Space, and Perch does not take it away. To hand it over:\n\n1. Open System Settings, Keyboard.\n2. Click Keyboard Shortcuts…, then Spotlight.\n3. Switch off “Show Spotlight search”.\n\nUntil then the launcher opens with ⌥ Space. Perch moves to ⌘ Space by itself within a few seconds of the change, and back to ⌥ Space if you give the shortcut to Spotlight again."
        alert.addButton(withTitle: "Open Keyboard Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { SystemShortcuts.openKeyboardSettings() }
    }

    func toggle() {
        shown ? hide() : show()
    }

    func show() {
        guard !shown else { return }
        ensurePanel()
        guard let panel else { return }
        if Date().timeIntervalSince(appsRead) > 120 { readApps() }
        frontApp = NSWorkspace.shared.frontmostApplication
        running = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap { $0.bundleURL?.path })
        readEntries()
        if LauncherStore.shared.isOn(.schedule) { LauncherSchedule.shared.load() }
        chat.reset()
        chatting = false
        page = nil
        prompt = nil
        form = nil
        actionsShown = false
        recording = nil
        toast = nil
        clipFilter = .recent
        loading = false
        left = false
        answered = .distantPast
        fileHits = []
        query = ""
        selection = 0
        rebuildRoot("")
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let size = panel.frame.size
        // A little above the middle, and always in the same place.
        let top = screen.frame.maxY - (screen.frame.height * 0.2).rounded()
        panel.setFrameOrigin(NSPoint(x: (screen.frame.midX - size.width / 2).rounded(), y: max(top - size.height, screen.visibleFrame.minY)))
        hushSay("launcher shows")
        panel.makeKeyAndOrderFront(nil)
        focusField()
        hushSay("launcher shown, key \(panel.isKeyWindow), field \(field?.currentEditor() != nil)")
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                MainActor.assumeIsolated { Launcher.shared.key(event) }
            }
        }
        shown = true
    }

    func hide() {
        guard shown else { return }
        hushSay("launcher hides, query \(query)")
        shown = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        pending?.cancel()
        stopSpotlight()
        // A model that is acting for the user goes on to the end: the app it opened is why the
        // launcher went away.
        if !chat.acting { chat.cancel() }
        endRecording()
        actionsShown = false
        menuEntries = []
        windowEntries = []
        panel?.orderOut(nil)
    }

    /// The key of the AI answers is read. If macOS asked about it, the keys come back to the launcher.
    /// If it did not, a click elsewhere in the meantime puts the launcher away after all.
    func resume(asked: Bool) {
        defer { left = false }
        guard shown, let panel else { return }
        guard asked else {
            if left, !panel.isKeyWindow { hide() }
            return
        }
        // The question goes away a moment later, and macOS then gives the keys to the app in front.
        answered = Date()
        guard !panel.isKeyWindow else { return }
        panel.makeKeyAndOrderFront(nil)
        focusField()
    }

    /// Whether macOS took the keyboard away as its question closed, and not the person with a click.
    private var regains: Bool {
        let since = Date().timeIntervalSince(answered)
        return since < 1 && [CGEventType.leftMouseDown, .rightMouseDown].allSatisfy {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) > since
        }
    }

    func focusField() {
        guard let panel else { return }
        // The first time the window opens, SwiftUI has not made the field yet. Laying the view
        // out now makes it, so the keys go to the field from the first one.
        if field?.window !== panel { panel.contentView?.layoutSubtreeIfNeeded() }
        guard let field, field.window === panel else { return }
        panel.makeFirstResponder(field)
        // The whole text selected would be replaced by the next key; the cursor goes to the end.
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.count, length: 0)
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let size = CGSize(width: Self.width + 120, height: Self.height + 130)
        let made = LauncherPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        made.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.modalPanelWindow)))
        made.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        made.backgroundColor = .clear
        made.isOpaque = false
        // The view draws a rounded graphite pane with a hairline edge and its own soft shadow.
        made.hasShadow = false
        made.hidesOnDeactivate = false
        made.isMovable = false
        made.appearance = NSAppearance(named: .darkAqua)
        made.onResign = {
            // A click anywhere else puts the launcher away. An alert of its own does not, and
            // neither does macOS asking about the key of the AI answers.
            hushSay("launcher lost the keyboard")
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let launcher = Launcher.shared
                    guard launcher.shown, NSApp.modalWindow == nil else { return }
                    if launcher.chat.opening != nil {
                        launcher.left = true
                    } else if launcher.regains {
                        launcher.panel?.makeKeyAndOrderFront(nil)
                        launcher.focusField()
                    } else {
                        launcher.hide()
                    }
                }
            }
        }
        let host = NSHostingView(rootView: LauncherView().frame(width: size.width, height: size.height, alignment: .top))
        host.sizingOptions = []
        made.contentView = host
        panel = made
    }

    // MARK: Keys

    private func key(_ event: NSEvent) -> NSEvent? {
        let measuredEditor: NSText? = field?.currentEditor()
        let measuredFocus: Bool = measuredEditor != nil && panel?.firstResponder === measuredEditor
        let measuredLate: Int = Int((ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000)
        let measuredKey: String = event.characters ?? "?"
        let measuredOurs: Bool = event.window === panel
        hushSay("key \(measuredKey) code \(event.keyCode) shown \(shown) ours \(measuredOurs) field \(measuredFocus) late \(measuredLate) ms, query \(query)")
        guard shown, event.window === panel else { return event }
        let flags = event.modifierFlags.intersection(LauncherKey.all)
        let code = Int(event.keyCode)
        let isReturn = code == kVK_Return || code == kVK_ANSI_KeypadEnter

        if let id = recording {
            if code == kVK_Escape {
                endRecording()
            } else if let combo = KeyCombo(event: event), combo.usable {
                setHotkey(combo, for: id)
            } else {
                NSSound.beep()
            }
            return nil
        }
        // While an input method is composing a character, every key belongs to it.
        if let editor = panel?.firstResponder as? NSTextView, editor.hasMarkedText() { return event }
        if actionsShown { return actionKey(event, code: code, flags: flags, isReturn: isReturn) }
        if form != nil {
            if code == kVK_Escape {
                closeForm()
                return nil
            }
            if isReturn, flags == .command {
                submitForm()
                return nil
            }
            return event
        }
        if chatting {
            if code == kVK_Escape {
                leaveChat()
                return nil
            }
            if isReturn {
                if flags == .command {
                    pasteAnswer()
                } else {
                    send()
                }
                return nil
            }
            return event
        }
        if prompt != nil {
            if code == kVK_Escape {
                endPrompt()
                return nil
            }
            if isReturn {
                submitPrompt()
                return nil
            }
            return event
        }
        if code == kVK_ANSI_K, flags == .command {
            openActions()
            return nil
        }
        if flags == .command, page == nil, query.trimmingCharacters(in: .whitespaces).isEmpty, let number = Self.digitKeys.firstIndex(of: code), quick.indices.contains(number) {
            perform(quick[number])
            return nil
        }
        switch code {
        case kVK_Escape:
            back()
            return nil
        case kVK_DownArrow:
            if page == .emoji { selection = gridStep(from: selection, down: true) } else { move(1) }
            return nil
        case kVK_UpArrow:
            if page == .emoji { selection = gridStep(from: selection, down: false) } else { move(-1) }
            return nil
        case kVK_LeftArrow where page == .emoji && flags.isEmpty:
            move(-1)
            return nil
        case kVK_RightArrow where page == .emoji && flags.isEmpty:
            move(1)
            return nil
        case kVK_Delete where flags.isEmpty && query.isEmpty && page != nil:
            popPage()
            return nil
        case kVK_Tab where flags.isEmpty:
            tab()
            return nil
        default:
            break
        }
        if let action = currentActions.first(where: { $0.key?.matches(event) == true }) {
            run(action)
            return nil
        }
        if isReturn { return nil }
        return event
    }

    private func actionKey(_ event: NSEvent, code: Int, flags: NSEvent.ModifierFlags, isReturn: Bool) -> NSEvent? {
        let list = filteredActions
        if isReturn {
            if flags.isEmpty {
                if list.indices.contains(actionSelection) { run(list[actionSelection]) }
            } else if let action = currentActions.first(where: { $0.key?.matches(event) == true }) {
                // Return with ⌘ or ⇧ is the key of an action of its own, not of the chosen one.
                run(action)
            }
            return nil
        }
        switch code {
        case kVK_Escape:
            closeActions()
        case kVK_ANSI_K where flags == .command:
            closeActions()
        case kVK_DownArrow:
            if !list.isEmpty { actionSelection = (actionSelection + 1) % list.count }
        case kVK_UpArrow:
            if !list.isEmpty { actionSelection = (actionSelection + list.count - 1) % list.count }
        case kVK_Delete:
            if !actionFilter.isEmpty {
                actionFilter.removeLast()
                actionSelection = 0
            }
        default:
            if !flags.subtracting(.shift).isEmpty {
                if let action = currentActions.first(where: { $0.key?.matches(event) == true }) { run(action) }
            } else if let typed = event.characters, !typed.isEmpty, typed.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) {
                actionFilter += typed
                actionSelection = 0
            }
        }
        return nil
    }

    private func move(_ by: Int) {
        guard !items.isEmpty else { return }
        if page == .emoji {
            let next = selection + by
            if items.indices.contains(next) { selection = next }
        } else {
            selection = (selection + by + items.count) % items.count
        }
    }

    func select(_ index: Int) {
        if items.indices.contains(index), index != selection { selection = index }
    }

    /// Where a step up or down lands in the emoji grid. Each group starts a row of its own, so
    /// the step keeps the column and crosses into the next or last group at its edge.
    private func gridStep(from index: Int, down: Bool) -> Int {
        guard items.indices.contains(index) else { return index }
        let columns = Self.gridColumns
        let starts = items.indices.filter { $0 == 0 || items[$0 - 1].section != items[$0].section }
        guard let group = starts.lastIndex(where: { $0 <= index }) else { return index }
        let start = starts[group]
        let end = group + 1 < starts.count ? starts[group + 1] : items.count
        let offset = index - start
        let column = offset % columns
        if down {
            if offset + columns < end - start { return index + columns }
            // A shorter last row under this one: its last square.
            if offset / columns < (end - start - 1) / columns { return end - 1 }
            guard group + 1 < starts.count else { return index }
            let after = group + 2 < starts.count ? starts[group + 2] : items.count
            return min(end + column, after - 1)
        }
        if offset >= columns { return index - columns }
        guard group > 0 else { return index }
        let before = starts[group - 1]
        let lastRow = (start - before - 1) / columns
        return min(before + lastRow * columns + column, start - 1)
    }

    /// Esc: one step back each time, and out at the end.
    private func back() {
        if !query.isEmpty {
            query = ""
        } else if page != nil {
            popPage()
        } else {
            hide()
        }
    }

    /// Tab asks for the words of a quicklink, or sends what is typed to the AI model.
    private func tab() {
        if let item = selected, case .quicklink(let link, nil) = item.target, link.url.contains("{query}") {
            askWords(for: link)
            return
        }
        guard page == nil, SystemPrefs.shared.aiAnswers else { return }
        let text = query.trimmingCharacters(in: .whitespaces)
        // Nothing typed: Tab opens the chat, the way the hint beside the field says.
        if text.isEmpty { builtin("chat") } else { ask(text.hasPrefix("?") ? String(text.dropFirst()) : text) }
    }

    var selected: Item? { items.indices.contains(selection) ? items[selection] : nil }

    // MARK: Pages

    func open(_ page: LauncherPage) {
        pending?.cancel()
        stopSpotlight()
        self.page = page
        prompt = nil
        fileHits = []
        loading = false
        selection = 0
        if query.isEmpty { refresh() } else { query = "" }
        switch page {
        case .schedule:
            LauncherSchedule.shared.load(force: true)
            refresh()
        case .menu:
            loadMenus()
        case .windows:
            if !demo { windowEntries = WindowSwitcher.scan(recent: []).entries }
            refresh()
        case .files:
            if !demo { searchFiles("", limit: 40, recent: true) }
        default:
            break
        }
        focusField()
    }

    private func popPage() {
        pending?.cancel()
        stopSpotlight()
        page = nil
        menuEntries = []
        windowEntries = []
        fileHits = []
        loading = false
        selection = 0
        if query.isEmpty { refresh() } else { query = "" }
    }

    func goBack() {
        if form != nil {
            closeForm()
        } else if chatting {
            leaveChat()
        } else if prompt != nil {
            endPrompt()
        } else {
            popPage()
        }
        focusField()
    }

    private func loadMenus() {
        guard !demo else { return }
        guard AX.trusted, let app = frontApp else {
            menuEntries = []
            refresh()
            return
        }
        let pid = app.processIdentifier
        loading = true
        Task.detached(priority: .userInitiated) {
            let found = MenuScanner.scan(pid: pid)
            await MainActor.run {
                let launcher = Launcher.shared
                // Only for the app the launcher is over now: an older scan may still come in.
                guard launcher.page == .menu, launcher.frontApp?.processIdentifier == pid else { return }
                launcher.menuEntries = found
                launcher.loading = false
                launcher.refresh()
            }
        }
    }

    /// What the page says when its list is empty.
    var emptyNote: (symbol: String, title: String, detail: String) {
        if loading { return ("hourglass", "Reading…", "") }
        switch page {
        case .clipboard where !NotchPrefs.shared.clipsEnabled:
            return ("doc.on.clipboard", "The clipboard history is off", "Press Return to turn it on")
        case .schedule where LauncherSchedule.shared.access == .notAsked:
            return ("calendar", "Perch has not asked for your calendars yet", "Press Return to let macOS ask.")
        case .schedule where LauncherSchedule.shared.access == .denied:
            return ("calendar", "Perch may not read your calendars", "Press Return to open Privacy & Security, Calendars.")
        case .menu where !AX.trusted:
            return ("filemenu.and.selection", "Menus need the Accessibility permission", "Press Return to allow it.")
        case .notes where FloatingNotes.shared.notes.isEmpty:
            return ("note.text", "No notes yet", "Press ⌘N to start one.")
        case .sheets where TallyLauncher.sheets(matching: "").isEmpty:
            return ("plus.forwardslash.minus", "No sheets yet", "Press ⌘N to start one.")
        case .schedule:
            return ("calendar", "Nothing in the next two weeks", "")
        default:
            return ("magnifyingglass", "No Results", "")
        }
    }

    func cycleClipFilter() {
        let order: [ClipFilter] = [.recent, .text, .code, .links, .images, .screenshots, .files, .colors]
        let index = order.firstIndex(of: clipFilter) ?? 0
        clipFilter = order[(index + 1) % order.count]
        selection = 0
        refresh()
    }

    // MARK: Results

    private func changed() {
        guard !demo, !chatting, prompt == nil, form == nil else { return }
        pending?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        selection = 0
        if actionsShown { closeActions() }
        if let page {
            rebuildPage(page, text)
            if page == .files {
                fileHits = text.isEmpty ? [] : fileHits.filter { $0.title.localizedStandardContains(text) }
                later { $0.searchFiles(text, limit: 40, recent: text.isEmpty) }
            }
            return
        }
        guard !text.isEmpty else {
            fileHits = []
            stopSpotlight()
            rebuildRoot("")
            return
        }
        // Files found for the letters before stay while they still match, so the list does not jump.
        let files = LauncherStore.shared.isOn(.files)
        fileHits = files ? fileHits.filter { $0.title.localizedStandardContains(text) } : []
        rebuildRoot(text)
        guard files, text.count >= 2, !text.hasPrefix("?"), !text.hasPrefix(":") else {
            stopSpotlight()
            return
        }
        later { $0.searchFiles(text, limit: 4, recent: false) }
    }

    private func later(_ work: @escaping @MainActor (Launcher) -> Void) {
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                if let self { work(self) }
            }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
    }

    /// Makes the list again for what is typed now, and keeps the selection where it can.
    func refresh() {
        guard !demo else { return }
        let text = query.trimmingCharacters(in: .whitespaces)
        // Results that arrive late (files, say) rebuild the list: the row picked stays picked.
        let picked = selection > 0 && items.indices.contains(selection) ? items[selection].id : nil
        if let page { rebuildPage(page, text) } else { rebuildRoot(text) }
        if let picked, let index = items.firstIndex(where: { $0.id == picked }) { selection = index }
        if selection >= items.count { selection = max(items.count - 1, 0) }
    }

    /// The commands, pages and quicklinks the search can find, read again each time it opens.
    private func readEntries() {
        let store = LauncherStore.shared
        let prefs = SystemPrefs.shared
        let quiet = Color(hex: "#6E6E78")
        var out: [Entry] = []
        for page in LauncherPage.allCases {
            if page == .clipboard, !prefs.launcherClipboard { continue }
            if page == .notes, !FloatingNotes.enabled { continue }
            if page == .sheets, !TallyWindow.enabled { continue }
            out.append(Entry(id: "page." + page.rawValue, title: page.title, kind: "Command", icon: .tile(page.symbol, page.tint), keywords: page.keywords, target: .page(page)))
        }
        if FloatingNotes.enabled {
            out.append(Entry(id: "act.notes.toggle", title: "Floating Notes", kind: "Command", icon: .tile("note.text", Color(hex: "#F5A524")), keywords: ["notes", "note", "floating", "write"], target: .action("notes.toggle")))
            out.append(Entry(id: "act.notes.new", title: "Create Note", kind: "Command", icon: .tile("square.and.pencil", Color(hex: "#F5A524")), keywords: ["new", "note", "notes", "write"], target: .action("notes.new")))
        }
        if TallyWindow.enabled {
            out.append(Entry(id: "act.tally.open", title: "Calculator", kind: "Command", icon: .tile("plus.forwardslash.minus", Color(hex: "#12A594")), keywords: ["tally", "calculator", "sheet", "sheets", "sums"], target: .action("tally.open")))
            out.append(Entry(id: "act.tally.new", title: "New Sheet", kind: "Command", icon: .tile("square.and.pencil", Color(hex: "#12A594")), keywords: ["new", "sheet", "tally", "calculator"], target: .action("tally.new")))
        }
        out.append(Entry(id: "act.quicklink.new", title: "Create Quicklink", kind: "Command", icon: .tile("link.badge.plus", Color(hex: "#0090FF")), keywords: ["new", "quicklink", "link", "bookmark"], target: .action("quicklink.new")))
        out.append(Entry(id: "act.settings", title: "Launcher Settings", kind: "Command", icon: .tile("gearshape.fill", quiet), keywords: ["settings", "preferences", "perch"], target: .action("settings")))
        if IntroFilm.shared.available {
            out.append(Entry(id: "act.film", title: "Play Perch Film", kind: "Command", icon: .tile("play.rectangle.fill", quiet), keywords: ["perch", "film", "intro", "video", "opening"], target: .action("film")))
        }
        if AIControl.canUndo {
            out.append(Entry(id: "act.ai.undo", title: "Undo AI File Changes", kind: "Command", icon: .tile("arrow.uturn.backward", Color(hex: "#8E4EC6")), keywords: ["undo", "ai", "files", "restore", "put", "back"], target: .action("ai.undo")))
        }
        if prefs.aiAnswers {
            out.append(Entry(id: "act.chat", title: "AI Chat", kind: "Command", icon: .tile("sparkles", Color(hex: "#8E4EC6")), keywords: ["ai", "chat", "ask", AIProvider.chosen.title.lowercased()], target: .action("chat")))
            for command in AICommand.all {
                out.append(Entry(id: "ai." + command.id, title: command.title, kind: "AI Command", icon: .tile(command.symbol, Color(hex: "#8E4EC6")), keywords: ["ai", "selected", "text", "writing"], target: .aiCommand(command)))
            }
        }
        if Swoop.shared.enabled {
            out.append(Entry(id: "act.swoop.ask", title: "Ask Swoop", kind: "Command", icon: .tile("cursorarrow.motionlines", Color(hex: "#F76B15")), keywords: ["swoop", "agent", "computer", "do"], target: .action("swoop.ask")))
            out.append(Entry(id: "act.swoop.stop", title: "Stop Swoop", kind: "Command", icon: .tile("stop.fill", Color(hex: "#F76B15")), keywords: ["swoop", "agent"], target: .action("swoop.stop")))
        }
        for link in WebShortcuts.shared.items where WebShortcuts.problem(with: link) == nil {
            let search = link.url.contains("{query}")
            out.append(Entry(id: "link." + link.id, title: search ? "Search " + link.name : link.name, kind: "Quicklink", icon: .tile(search ? "magnifyingglass" : "link", Color(hex: "#0090FF")), keywords: [link.keyword.lowercased(), link.name.lowercased()].filter { !$0.isEmpty }, target: .quicklink(link, nil)))
        }
        for command in QuickCommands.all {
            out.append(Entry(id: "cmd." + command.id, title: command.title, kind: "System", icon: .tile(command.symbol, quiet), keywords: command.keywords, target: .command(command.id)))
        }
        if store.isOn(LauncherUtilities.switchID) {
            for tool in LauncherUtilities.tools {
                out.append(Entry(id: "act.util." + tool.id, title: tool.title, kind: "Tool", icon: .tile(tool.symbol, Color(hex: "#12A594")), keywords: tool.keywords, target: .action("util." + tool.id)))
            }
        }
        for action in WindowAction.allCases {
            out.append(Entry(id: "tile." + action.rawValue, title: action.title, kind: "Window", icon: .tile(action.symbol, Color(hex: "#30A46C")), keywords: ["window", "tile", "resize", "move"], target: .tile(action)))
        }
        for feature in featureItems() {
            out.append(Entry(id: "feature." + feature.id, title: feature.title, kind: "Perch", icon: .tile(feature.symbol, Color(hex: "#3E63DD")), keywords: feature.keywords, target: .feature(feature.id)))
        }
        everyEntry = out
        entries = out.filter { entry in
            if !store.isOn(entry.id) { return false }
            if case .page(let page) = entry.target { return store.isOn(page) }
            if case .tile = entry.target { return store.isOn("windows.manage") }
            if case .aiCommand = entry.target { return store.isOn("ai.commands") }
            return true
        }
    }

    /// The name of a row by its id, for Settings and for the list of hot keys.
    func title(for id: String) -> String {
        if id.hasPrefix("app.") { return appName(String(id.dropFirst(4))) }
        if everyEntry.isEmpty { readEntries() }
        return everyEntry.first { $0.id == id }?.title ?? id
    }

    private func appName(_ path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func item(_ entry: Entry, section: String = "Results") -> Item {
        Item(id: entry.id, section: section, title: entry.title, detail: Self.source(entry.id), kind: entry.kind, icon: entry.icon, target: entry.target)
    }

    /// The part of Perch a command belongs to, shown grey after its name.
    private static func source(_ id: String) -> String {
        if id.hasPrefix("tile.") { return "Window Management" }
        if id.hasPrefix("act.util.") { return "Utilities" }
        if id.hasPrefix("ai.") || id == "act.chat" || id == "act.ai.undo" { return "AI" }
        if id.hasPrefix("act.notes") || id == "page.notes" { return "Floating Notes" }
        if id.hasPrefix("act.swoop") { return "Swoop" }
        // The Calculator row says Perch, so it reads apart from the Mac's own Calculator app.
        if id == "act.tally.open" { return "Perch" }
        if id.hasPrefix("act.tally") || id == "page.sheets" { return "Calculator" }
        if id.hasPrefix("link.") || id == "act.quicklink.new" || id == "page.quicklinks" { return "Quicklinks" }
        if id.hasPrefix("cmd.") { return "System" }
        switch id {
        case "page.clipboard": return "Clipboard History"
        case "page.files": return "File Search"
        case "page.emoji": return "Emoji Picker"
        case "page.schedule": return "Calendar"
        case "page.menu": return "Menu Items"
        case "page.windows": return "Window Switcher"
        default: return "Perch"
        }
    }

    private func item(app path: String, name: String, section: String = "Results") -> Item {
        Item(id: "app." + path, section: section, title: name, kind: "Application", icon: .file(path), target: .open(path), running: running.contains(path))
    }

    /// The row for an id that was kept: a favorite, a hot key, a thing used often.
    private func item(for id: String, section: String = "Results") -> Item? {
        if id.hasPrefix("app.") {
            let path = String(id.dropFirst(4))
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            return item(app: path, name: appName(path), section: section)
        }
        return entries.first { $0.id == id }.map { item($0, section: section) }
    }

    private func rebuildRoot(_ text: String) {
        let store = LauncherStore.shared
        guard !text.isEmpty else {
            items = home()
            return
        }
        if text.hasPrefix("?"), SystemPrefs.shared.aiAnswers {
            // A question mark in front: the rest goes to the AI model.
            let question = text.dropFirst().trimmingCharacters(in: .whitespaces)
            items = question.isEmpty ? [] : [Item(id: "ask", section: "Ask", title: "Ask " + AIProvider.chosen.title, detail: question, kind: "AI", icon: .tile("sparkles", Color(hex: "#8E4EC6")), target: .ask(question))]
            return
        }
        if text.hasPrefix(":"), text.count >= 2, store.isOn(.emoji) {
            // A colon in front finds an emoji.
            items = EmojiData.matching(String(text.dropFirst()), limit: 9).map {
                Item(id: "emoji." + $0.char, section: "Emoji", title: $0.name.capitalized, kind: "Emoji", icon: .glyph($0.char), target: .emoji($0.char, $0.name))
            }
            return
        }
        var out: [Item] = []
        if let answer = LauncherMath.answer(for: text) {
            out.append(Item(id: "answer", section: "Calculator", title: answer.text, detail: answer.detail, icon: .symbol("equal"), target: .answer(answer)))
        }
        if store.isOn(LauncherUtilities.switchID) {
            if let seconds = LauncherUtilities.timerLength(text) {
                out.append(Item(id: "timer", section: "Timer", title: "Start " + LauncherUtilities.spoken(seconds) + " Timer", detail: "Chimes when it is done", kind: "Timer", icon: .tile("timer", Color(hex: "#F5A524")), target: .action("timer." + String(Int(seconds)))))
            }
            if let port = LauncherUtilities.port(in: text) { out += portItems(port) }
        }
        let lower = text.lowercased()
        var hits: [(item: Item, score: Int)] = []
        if let (link, words) = WebShortcuts.shared.match(text), store.isOn("link." + link.id) {
            // A keyword in front is a clear wish, so the search comes first.
            hits.append((Item(id: "web." + link.id, section: "Results", title: "Search " + link.name + " for “" + words + "”", kind: "Quicklink", icon: .tile("magnifyingglass", Color(hex: "#0090FF")), target: .quicklink(link, words)), 1000))
        }
        // An answer, a timer or the keyword of a quicklink is what was meant as it stands.
        var best = out.isEmpty && hits.isEmpty ? 0 : 100
        for entry in entries {
            guard let score = LauncherMatch.score(lower, title: entry.title, keywords: entry.keywords, alias: store.aliases[entry.id]) else { continue }
            best = max(best, score)
            hits.append((item(entry), score + store.weight(entry.id)))
        }
        for app in apps {
            let id = "app." + app.path
            guard let score = LauncherMatch.score(lower, title: app.name, alias: store.aliases[id]) else { continue }
            best = max(best, score)
            // An app comes before a command of the same worth.
            hits.append((item(app: app.path, name: app.name), score + 6 + store.weight(id)))
        }
        hits.sort { $0.score != $1.score ? $0.score > $1.score : $0.item.title.lowercased() < $1.item.title.lowercased() }
        out += once(hits.map(\.item)).prefix(9)
        out += fileHits.prefix(4)
        // No name holds what was typed. What comes close goes after all that was found, and a command
        // after the searches too: it runs at once, and Return must not lock the screen for "luck".
        let close = best < 50 ? mistyped(lower, except: Set(hits.map(\.item.id))) : []
        var opens = false
        switch close.first?.target {
        case .open, .page: opens = true
        default: break
        }
        if opens { out += close }
        if SystemPrefs.shared.launcherClipboard, NotchPrefs.shared.clipsEnabled, lower.count >= 2 {
            var clips = 0
            for clip in ClipboardService.shared.clips where clips < 2 {
                guard [.text, .code, .link, .color].contains(clip.kind), let body = clip.text, body.localizedCaseInsensitiveContains(text) else { continue }
                var row = item(clip, section: "Clipboard")
                row.kind = clip.kind.rawValue.capitalized
                out.append(row)
                clips += 1
            }
        }
        // What else the words can be used for.
        if text.count >= 2 {
            let section = "Use “" + String(text.prefix(32)) + "” with…"
            var more: [Item] = []
            for link in WebShortcuts.shared.items where more.count < 3 && link.url.contains("{query}") && WebShortcuts.problem(with: link) == nil && store.isOn("link." + link.id) {
                if out.contains(where: { $0.id == "web." + link.id }) { continue }
                more.append(Item(id: "use." + link.id, section: section, title: "Search " + link.name, kind: "Quicklink", icon: .tile("magnifyingglass", Color(hex: "#0090FF")), target: .quicklink(link, text)))
            }
            if store.isOn(.files) {
                more.append(Item(id: "use.files", section: section, title: "Search Files", kind: "Command", icon: .tile(LauncherPage.files.symbol, LauncherPage.files.tint), target: .action("files.query")))
            }
            if SystemPrefs.shared.aiAnswers {
                more.append(Item(id: "use.ask", section: section, title: "Ask " + AIProvider.chosen.title, kind: "AI", icon: .tile("sparkles", Color(hex: "#8E4EC6")), target: .ask(text)))
            }
            if Swoop.shared.enabled, store.isOn("act.swoop.ask") {
                more.append(Item(id: "use.swoop", section: section, title: "Ask Swoop", kind: "Command", icon: .tile("cursorarrow.motionlines", Color(hex: "#F76B15")), target: .action("swoop.query")))
            }
            out += more
        }
        if !opens { out += close }
        items = out
    }

    /// The apps and commands whose name is a slip or two away from what was typed.
    private func mistyped(_ text: String, except found: Set<String>) -> [Item] {
        guard let typed = MistypedName(text) else { return [] }
        let store = LauncherStore.shared
        var close: [(slips: Int, weight: Int, make: () -> Item)] = []
        for app in apps where !found.contains("app." + app.path) {
            guard let slips = typed.slips(in: app.name) else { continue }
            close.append((slips, 6 + store.weight("app." + app.path), { self.item(app: app.path, name: app.name, section: "Did You Mean") }))
        }
        for entry in entries where !found.contains(entry.id) {
            guard let slips = typed.slips(in: entry.title) else { continue }
            close.append((slips, store.weight(entry.id), { self.item(entry, section: "Did You Mean") }))
        }
        // Of the closest only.
        let least = close.map(\.slips).min()
        let best = close.filter { $0.slips == least }.sorted { $0.weight > $1.weight }.prefix(9)
        return Array(once(best.map { $0.make() }).prefix(3))
    }

    /// The same command can come from more than one part of Perch, as Clipboard History does from
    /// three. The first in the list, which is the one used most, stands for all.
    private func once(_ found: [Item]) -> [Item] {
        var titles: Set<String> = []
        return found.filter { item in
            guard ["page.", "act.", "cmd.", "feature."].contains(where: { item.id.hasPrefix($0) }) else { return true }
            return titles.insert(item.title).inserted
        }
    }

    /// What shows before anything is typed: the favorites, a call about to start, the things
    /// used most, then the core commands.
    /// The commands ⌘ 1 to ⌘ 6 open, in this order, as far as each is switched on.
    private static let quickIDs = ["page.clipboard", "page.files", "page.emoji", "act.chat", "page.schedule", "act.notes.toggle", "page.windows", "page.quicklinks"]
    private static let digitKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6]

    /// The digit after ⌘ that opens this row, while nothing is typed.
    func quickNumber(_ item: Item) -> Int? {
        guard page == nil, query.trimmingCharacters(in: .whitespaces).isEmpty,
              let index = quick.firstIndex(where: { $0.id == item.id }) else { return nil }
        return index + 1
    }

    private func home() -> [Item] {
        let store = LauncherStore.shared
        var out: [Item] = []
        var seen = Set<String>()
        var tiles: [Item] = []
        for id in Self.quickIDs where tiles.count < Self.digitKeys.count {
            guard let row = item(for: id, section: "Commands") else { continue }
            tiles.append(row)
        }
        quick = tiles
        for id in store.favorites where !seen.contains(id) {
            guard let row = item(for: id, section: "Favorites") else { continue }
            out.append(row)
            seen.insert(id)
        }
        if store.isOn(.schedule), let next = LauncherSchedule.shared.upNext {
            out.append(Item(id: "next." + next.id, section: "Up Next", title: next.title, detail: LauncherSchedule.when(next), kind: "Join", icon: .tile("video.fill", Color(hex: "#30A46C")), target: .event(next)))
        }
        var suggestions: [Item] = []
        for id in store.mostUsed(14) where !seen.contains(id) && suggestions.count < 6 {
            guard let row = item(for: id, section: "Suggestions") else { continue }
            suggestions.append(row)
            seen.insert(id)
        }
        var commands: [Item] = []
        let standard = ["page.menu", "page.quicklinks", "page.windows", "feature.tool.color", "act.util.password", "act.quicklink.new", "act.notes.new"]
        for id in Self.quickIDs + standard where !seen.contains(id) {
            guard let row = item(for: id, section: "Commands") else { continue }
            commands.append(row)
            seen.insert(id)
        }
        return out + suggestions + commands
    }

    // MARK: The lists of the pages

    private func rebuildPage(_ page: LauncherPage, _ text: String) {
        switch page {
        case .clipboard:
            items = clipItems(text)
        case .emoji:
            var out: [Item] = []
            if text.isEmpty {
                let known = Dictionary(EmojiData.all.map { ($0.char, $0.name) }, uniquingKeysWith: { first, _ in first })
                out += LauncherStore.shared.recentEmoji.map { Item(id: "recent." + $0, section: "Recent", title: (known[$0] ?? "").capitalized, icon: .glyph($0), target: .emoji($0, known[$0] ?? "")) }
            }
            out += EmojiData.matching(text, limit: 2400).map { Item(id: "emoji." + $0.char, section: "All", title: $0.name.capitalized, icon: .glyph($0.char), target: .emoji($0.char, $0.name)) }
            items = out
        case .files:
            items = fileHits
        case .schedule:
            items = LauncherSchedule.shared.events.filter { text.isEmpty || $0.title.localizedCaseInsensitiveContains(text) }.map { event in
                Item(id: "event." + event.id, section: LauncherSchedule.day(event.start), title: event.title, detail: event.allDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened), kind: event.link == nil ? "" : "Call", icon: .tile("calendar", event.color), target: .event(event))
            }
        case .menu:
            let icon: Icon = frontApp?.bundleURL.map { .file($0.path) } ?? .symbol("filemenu.and.selection")
            let lower = text.lowercased()
            var hits: [(entry: MenuEntry, score: Int)] = []
            for entry in menuEntries {
                if lower.isEmpty {
                    hits.append((entry, 0))
                } else if let score = LauncherMatch.score(lower, title: entry.title) {
                    hits.append((entry, score))
                } else if lower.count >= 2, entry.path.lowercased().contains(lower) {
                    hits.append((entry, 20))
                }
            }
            if !lower.isEmpty { hits.sort { $0.score > $1.score } }
            items = hits.prefix(lower.isEmpty ? 400 : 60).map { hit in
                Item(id: "menu." + hit.entry.id, section: lower.isEmpty ? (hit.entry.path.components(separatedBy: " › ").first ?? "Menus") : "Results", title: hit.entry.title, detail: hit.entry.path, kind: hit.entry.keys, icon: icon, target: .menu(hit.entry))
            }
        case .windows:
            items = windowEntries.filter { text.isEmpty || $0.label.localizedStandardContains(text) || $0.appName.localizedStandardContains(text) }.map { entry in
                Item(id: "window." + entry.id, section: entry.isWindow ? "Windows" : "Open Apps Without a Window", title: entry.label, detail: entry.title.isEmpty ? "" : entry.appName, kind: entry.isWindow ? "Window" : "Application", icon: .image(entry.icon), target: .window(entry))
            }
        case .notes:
            items = FloatingNotes.shared.notes.filter { text.isEmpty || $0.text.localizedStandardContains(text) }.map { note in
                Item(id: "note." + note.id, section: "Notes", title: note.title, detail: note.date.formatted(date: .abbreviated, time: .omitted), icon: .tile("note.text", Color(hex: "#F5A524")), target: .note(note.id))
            }
        case .sheets:
            items = TallyLauncher.sheets(matching: text).map { sheet in
                Item(id: "sheet." + sheet.id.uuidString, section: "Sheets", title: sheet.title, detail: sheet.detail, icon: .tile("plus.forwardslash.minus", Color(hex: "#12A594")), target: .action("tally.sheet." + sheet.id.uuidString))
            }
        case .quicklinks:
            items = WebShortcuts.shared.items.filter { text.isEmpty || $0.name.localizedCaseInsensitiveContains(text) || $0.url.localizedCaseInsensitiveContains(text) || $0.keyword.localizedCaseInsensitiveContains(text) }.map { link in
                Item(id: "link." + link.id, section: "Quicklinks", title: link.name.isEmpty ? link.url : link.name, detail: link.url, kind: link.keyword, icon: .tile(link.url.contains("{query}") ? "magnifyingglass" : "link", Color(hex: "#0090FF")), target: .quicklink(link, nil))
            }
        }
    }

    private func clipItems(_ text: String) -> [Item] {
        guard NotchPrefs.shared.clipsEnabled || demo else { return [] }
        let calendar = Calendar.current
        var pinned: [Item] = []
        var rest: [Item] = []
        for clip in ClipboardService.shared.clips where clipFilter.matches(clip) {
            if !text.isEmpty {
                let body = (clip.text ?? "") + " " + (clip.title ?? "") + " " + (clip.paths ?? []).joined(separator: " ")
                guard body.localizedCaseInsensitiveContains(text) else { continue }
            }
            if clip.pinned {
                pinned.append(item(clip, section: "Pinned"))
            } else {
                let day = calendar.isDateInToday(clip.date) ? "Today" : calendar.isDateInYesterday(clip.date) ? "Yesterday" : "Earlier"
                rest.append(item(clip, section: day))
            }
            if pinned.count + rest.count >= 300 { break }
        }
        return pinned + rest
    }

    private func item(_ clip: Clip, section: String) -> Item {
        let body = (clip.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var title = String((body.split(separator: "\n").first.map(String.init) ?? body).prefix(90))
        var icon = Icon.symbol("text.alignleft")
        switch clip.kind {
        case .text:
            break
        case .code:
            icon = .symbol("chevron.left.forwardslash.chevron.right")
        case .link:
            icon = .symbol("link")
            if let name = clip.title, !name.isEmpty { title = name }
        case .color:
            icon = .swatch(Color(hex: body))
        case .image, .screenshot:
            title = clip.kind == .screenshot ? "Screenshot" : "Image"
            if let picture = ClipboardService.shared.picture(clip.image) {
                icon = .image(picture)
            } else if let path = clip.paths?.first {
                title = (path as NSString).lastPathComponent
                icon = .file(path)
            } else {
                icon = .symbol("photo")
            }
        case .file:
            let paths = clip.paths ?? []
            title = paths.count == 1 ? (paths[0] as NSString).lastPathComponent : String(paths.count) + " files"
            icon = paths.first.map { .file($0) } ?? .symbol("doc")
        }
        return Item(id: "clip." + clip.id, section: section, title: title.isEmpty ? "Empty" : title, icon: icon, target: .clip(clip))
    }

    /// The folder a result is in, with the home folder shortened.
    static func place(_ path: String) -> String {
        let folder = (path as NSString).deletingLastPathComponent
        let home = NSHomeDirectory()
        return folder.hasPrefix(home) ? "~" + folder.dropFirst(home.count) : folder
    }

    private func readApps() {
        appsRead = Date()
        Task.detached(priority: .userInitiated) {
            let found = Self.scanApps()
            await MainActor.run {
                Launcher.shared.apps = found
                Launcher.shared.drawIcons(of: found.map(\.path))
            }
        }
    }

    /// The first time an icon is drawn at a size, macOS has to make its picture. That takes up to a tenth of a
    /// second for an app, and the list needs several right after the first letter: the letters typed next had
    /// to wait. So each app's icon is drawn once ahead, away from the main thread.
    private func drawIcons(of paths: [String]) {
        let new = paths.filter { iconsDrawn.insert($0).inserted }
        let scales = Set(NSScreen.screens.map(\.backingScaleFactor))
        guard !new.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async {
            let began = Date()
            hushSay("icons of \(new.count) apps, scales \(scales)")
            for scale in scales { Self.drawIcons(new, scale: scale) }
            hushSay(String(format: "icons drawn after %.2f s", Date().timeIntervalSince(began)))
        }
    }

    nonisolated private static func drawIcons(_ paths: [String], scale: CGFloat) {
        // As macOS hands an icon out, and as a row shows it.
        for side in [CGFloat(32), LauncherIconView.rowSize] {
            let pixels = Int(side * scale)
            guard let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            context.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            for path in paths {
                autoreleasepool { NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side)) }
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    nonisolated private static func scanApps() -> [AppEntry] {
        let manager = FileManager.default
        var folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", NSHomeDirectory() + "/Applications", "/System/Library/CoreServices/Applications"]
        // One level down, for the folders some apps install into.
        for name in (try? manager.contentsOfDirectory(atPath: "/Applications")) ?? [] where !name.hasSuffix(".app") && !name.hasPrefix(".") {
            folders.append("/Applications/" + name)
        }
        var out: [AppEntry] = []
        var seen = Set<String>()
        func add(_ path: String) {
            guard seen.insert(path).inserted else { return }
            let name = manager.displayName(atPath: path)
            let clean = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
            out.append(AppEntry(path: path, name: clean, lower: clean.lowercased()))
        }
        for folder in folders {
            for name in (try? manager.contentsOfDirectory(atPath: folder)) ?? [] where name.hasSuffix(".app") { add(folder + "/" + name) }
        }
        add("/System/Library/CoreServices/Finder.app")
        return out
    }

    private func stopSpotlight() {
        spotlight?.stop()
        spotlight = nil
        if let spotlightObserver { NotificationCenter.default.removeObserver(spotlightObserver) }
        spotlightObserver = nil
    }

    /// Asks Spotlight for files by name, or for the files used in the last week.
    private func searchFiles(_ text: String, limit: Int, recent: Bool) {
        stopSpotlight()
        let search = NSMetadataQuery()
        if recent {
            let since = Date().addingTimeInterval(-7 * 86_400) as NSDate
            search.predicate = NSPredicate(format: "kMDItemLastUsedDate >= %@ AND kMDItemContentTypeTree != 'com.apple.application-bundle' AND kMDItemContentTypeTree != 'public.folder'", since)
            search.sortDescriptors = [NSSortDescriptor(key: "kMDItemLastUsedDate", ascending: false)]
        } else {
            search.predicate = NSPredicate(format: "kMDItemDisplayName CONTAINS[cd] %@ AND kMDItemContentTypeTree != 'com.apple.application-bundle'", text)
            search.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemFSContentChangeDateKey, ascending: false)]
        }
        search.searchScopes = [NSMetadataQueryUserHomeScope]
        let onPage = page == .files
        if onPage, fileHits.isEmpty { loading = true }
        spotlightObserver = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: search, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.spotlight === search else { return }
                search.disableUpdates()
                var found: [Item] = []
                for index in 0..<min(search.resultCount, limit * 4) where found.count < limit {
                    guard let item = search.result(at: index) as? NSMetadataItem,
                          let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                          !path.contains("/Library/"), !(path as NSString).lastPathComponent.hasPrefix(".")
                    else { continue }
                    found.append(Item(id: "file." + path, section: recent ? "Used This Week" : "Files", title: (path as NSString).lastPathComponent, detail: Self.place(path), kind: onPage ? "" : "File", icon: .file(path), target: .open(path)))
                }
                self.stopSpotlight()
                self.loading = false
                let now = self.query.trimmingCharacters(in: .whitespaces)
                // The files are kept only if they are still the answer to what is typed.
                guard now == text, !self.chatting, (self.page == .files) == onPage else { return }
                self.fileHits = found
                self.refresh()
            }
        }
        spotlight = search
        search.start()
    }

    // MARK: What can be done with a row

    private func act(_ id: String, _ title: String, _ symbol: String, _ key: LauncherKey? = nil, destructive: Bool = false, run: @escaping @MainActor () -> Void) -> LauncherAction {
        LauncherAction(id: id, title: title, symbol: symbol, key: key, destructive: destructive, run: run)
    }

    /// Everything that can be done now: with the chosen row, with the page, with the launcher.
    var currentActions: [LauncherAction] {
        var out: [LauncherAction] = []
        if let item = selected { out += actions(for: item) + manage(item) }
        out += pageActions()
        out.append(act("settings", "Launcher Settings", "gearshape", LauncherKey(kVK_ANSI_Comma, .command)) { self.openSettings() })
        return out
    }

    var filteredActions: [LauncherAction] {
        let all = currentActions
        return actionFilter.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(actionFilter) }
    }

    /// What Return does now, for the bar at the bottom.
    var primaryTitle: String? { currentActions.first { $0.key == .enter }?.title }

    func actions(for item: Item) -> [LauncherAction] {
        let enter = LauncherKey.enter
        let second = LauncherKey.commandEnter
        let copyKey = LauncherKey(kVK_ANSI_C, [.command, .shift])
        let removeKey = LauncherKey(kVK_ANSI_X, .control)
        let editKey = LauncherKey(kVK_ANSI_E, .command)
        switch item.target {
        case .open(let path):
            let isApp = path.hasSuffix(".app")
            let url = URL(fileURLWithPath: path)
            var out = [act("open", isApp ? "Open Application" : "Open", "arrow.up.forward.app", enter) { self.perform(item) }]
            out.append(act("reveal", "Show in Finder", "folder", second) {
                self.hide()
                NSWorkspace.shared.activateFileViewerSelecting([url])
            })
            if !isApp {
                out.append(act("peek", "Quick Look", "eye", LauncherKey(kVK_ANSI_Y, .command)) {
                    self.hide()
                    QuickLook.shared.show(url)
                })
            }
            out.append(act("path", "Copy Path", "doc.on.doc", copyKey) { self.copyOut(path, "Path copied") })
            out.append(act("name", "Copy Name", "textformat", LauncherKey(kVK_ANSI_Period, [.command, .shift])) { self.copyOut(item.title, "Name copied") })
            if isApp, running.contains(path) {
                out.append(act("quit", "Quit Application", "xmark.circle") {
                    for app in NSWorkspace.shared.runningApplications where app.bundleURL?.path == path { app.terminate() }
                    self.running.remove(path)
                    self.refresh()
                    self.say("Asked " + item.title + " to quit")
                })
            }
            if !isApp {
                out.append(act("trash", "Move to Trash", "trash", removeKey, destructive: true) {
                    NSWorkspace.shared.recycle([url]) { _, error in
                        DispatchQueue.main.async {
                            MainActor.assumeIsolated {
                                if error == nil {
                                    self.fileHits.removeAll { $0.id == item.id }
                                    self.refresh()
                                    self.say("Moved to the Trash")
                                } else {
                                    self.say("Could not move it to the Trash")
                                }
                            }
                        }
                    }
                })
            }
            return out
        case .command, .tile, .feature, .action:
            return [act("run", "Run Command", "play.fill", enter) { self.perform(item) }]
        case .page:
            return [act("run", "Open Command", "arrow.right.circle", enter) { self.perform(item) }]
        case .quicklink(let link, let words):
            let needsWords = link.url.contains("{query}") && words == nil
            return [
                act("open", needsWords ? "Type the Words" : "Open Quicklink", needsWords ? "character.cursor.ibeam" : "arrow.up.forward.app", enter) { self.perform(item) },
                act("copy", "Copy Link", "doc.on.doc", copyKey) { self.copyOut(link.url, "Link copied") },
                act("edit", "Edit Quicklink", "pencil", editKey) { self.showQuicklinkForm(link) },
                act("remove", "Delete Quicklink", "trash", removeKey, destructive: true) {
                    WebShortcuts.shared.items.removeAll { $0.id == link.id }
                    // Its hot key, alias and star go with it.
                    let kept = "link." + link.id
                    self.removeHotkey(kept)
                    LauncherStore.shared.setAlias(nil, for: kept)
                    if LauncherStore.shared.isFavorite(kept) { LauncherStore.shared.toggleFavorite(kept) }
                    self.readEntries()
                    self.refresh()
                    self.say("Quicklink deleted")
                },
            ]
        case .web(let url):
            return [
                act("open", "Open in Browser", "safari", enter) { self.perform(item) },
                act("copy", "Copy Link", "doc.on.doc", copyKey) { self.copyOut(url.absoluteString, "Link copied") },
            ]
        case .clip(let clip):
            let service = ClipboardService.shared
            var out = [
                act("paste", "Paste to " + (frontApp?.localizedName ?? "the App in Front"), "arrow.down.doc", enter) { self.perform(item) },
                act("copy", "Copy to Clipboard", "doc.on.doc", second) {
                    let copied = service.copy(clip)
                    self.hide()
                    guard copied else { return }
                    NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: "Copied", detail: ""))
                },
            ]
            if clip.kind == .link, let text = clip.text, let url = URL(string: text), url.scheme == "https" || url.scheme == "http" {
                out.append(act("browse", "Open in Browser", "safari", LauncherKey(kVK_ANSI_O, .command)) {
                    self.hide()
                    NSWorkspace.shared.open(url)
                })
            }
            if page == .clipboard {
                out.append(act("pin", clip.pinned ? "Unpin" : "Pin", clip.pinned ? "pin.slash" : "pin", LauncherKey(kVK_ANSI_P, [.command, .shift])) {
                    service.togglePin(clip)
                    self.refresh()
                })
                out.append(act("remove", "Delete Entry", "trash", removeKey, destructive: true) {
                    service.delete(clip)
                    self.refresh()
                })
                out.append(act("clear", "Delete All Entries…", "trash.slash", LauncherKey(kVK_ANSI_X, [.control, .shift]), destructive: true) { self.clearClips() })
            }
            return out
        case .emoji(let char, _):
            return [
                act("paste", "Paste to " + (frontApp?.localizedName ?? "the App in Front"), "arrow.down.doc", enter) { self.perform(item) },
                act("copy", "Copy to Clipboard", "doc.on.doc", second) {
                    LauncherStore.shared.usedEmoji(char)
                    self.copyOut(char, char + " copied")
                },
            ]
        case .answer(let answer):
            return [
                act("copy", "Copy Answer", "doc.on.doc", enter) { self.perform(item) },
                act("keep", "Put Answer in Search Bar", "arrow.up.left", second) { if !answer.copy.isEmpty { self.query = answer.copy } },
            ]
        case .ask:
            return [act("ask", "Ask " + AIProvider.chosen.title, "sparkles", enter) { self.perform(item) }]
        case .aiCommand:
            return [act("run", "Run on Selected Text", "sparkles", enter) { self.perform(item) }]
        case .event(let event):
            var out: [LauncherAction] = []
            let join = act("join", "Join Call", "video.fill", item.id.hasPrefix("next.") ? enter : second) {
                guard let link = event.link else { return }
                self.hide()
                NSWorkspace.shared.open(link)
            }
            let show = act("open", "Open in Calendar", "calendar", item.id.hasPrefix("next.") ? second : enter) { self.showInCalendar(event) }
            if event.link != nil, item.id.hasPrefix("next.") { out += [join, show] } else if event.link != nil { out += [show, join] } else { out.append(show) }
            out.append(act("copy", "Copy Title", "doc.on.doc", copyKey) { self.copyOut(event.title, "Title copied") })
            return out
        case .menu:
            return [act("run", "Choose Menu Command", "filemenu.and.selection", enter) { self.perform(item) }]
        case .window(let entry):
            var out = [act("switch", entry.isWindow ? "Switch to Window" : "Switch to App", "macwindow", enter) { self.perform(item) }]
            out.append(act("quit", "Quit " + entry.appName, "xmark.circle") {
                NSRunningApplication(processIdentifier: entry.pid)?.terminate()
                self.windowEntries.removeAll { $0.pid == entry.pid }
                self.refresh()
            })
            return out
        case .note(let id):
            return [
                act("open", "Open Note", "note.text", enter) { self.perform(item) },
                act("copy", "Copy Text", "doc.on.doc", copyKey) { self.copyOut(FloatingNotes.shared.notes.first { $0.id == id }?.text ?? "", "Note copied") },
                act("remove", "Delete Note", "trash", removeKey, destructive: true) {
                    guard FloatingNotes.shared.confirmDelete(id) else { return }
                    self.refresh()
                    self.say("Note deleted")
                },
            ]
        }
    }

    /// Favorite, alias, hot key and the off switch, for the rows the search over everything finds.
    private func manage(_ item: Item) -> [LauncherAction] {
        let isApp = item.id.hasPrefix("app.")
        guard page == nil, isApp || entries.contains(where: { $0.id == item.id }) else { return [] }
        let store = LauncherStore.shared
        let id = item.id
        var out = [
            act("favorite", store.isFavorite(id) ? "Remove from Favorites" : "Add to Favorites", store.isFavorite(id) ? "star.slash" : "star", LauncherKey(kVK_ANSI_F, [.command, .shift])) {
                store.toggleFavorite(id)
                self.refresh()
                self.say(store.isFavorite(id) ? "Added to Favorites" : "Removed from Favorites")
            },
            act("alias", store.aliases[id] == nil ? "Add Alias…" : "Change Alias…", "character.cursor.ibeam") {
                self.startPrompt(LauncherPrompt(title: "Alias for " + item.title, symbol: "character.cursor.ibeam", placeholder: store.aliases[id] ?? "A short word. Leave empty to remove it.") { text in
                    store.setAlias(text, for: id)
                    self.say(text.isEmpty ? "Alias removed" : "Alias “" + text.lowercased() + "” set")
                })
            },
            act("hotkey", store.hotkeys[id] == nil ? "Record Hot Key…" : "Change Hot Key…", "keyboard") { self.startRecording(id) },
        ]
        if store.hotkeys[id] != nil {
            out.append(act("hotkey.remove", "Remove Hot Key", "keyboard.badge.ellipsis") { self.setHotkey(nil, for: id) })
        }
        if !isApp, id != "act.settings" {
            out.append(act("disable", "Disable Command", "nosign") {
                store.setOn(false, id)
                HotkeyCenter.shared.clear("launcheritem." + id)
                self.readEntries()
                self.refresh()
                self.say("Disabled")
            })
        }
        return out
    }

    private func pageActions() -> [LauncherAction] {
        let whenEmpty: LauncherKey? = items.isEmpty ? .enter : nil
        let newKey = LauncherKey(kVK_ANSI_N, .command)
        switch page {
        case .clipboard:
            if !NotchPrefs.shared.clipsEnabled {
                return [act("clips.on", "Turn On Clipboard History", "power", whenEmpty) {
                    NotchPrefs.shared.clipsEnabled = true
                    FeatureEffects.notch()
                    self.refresh()
                    self.say("The clipboard history is on")
                }]
            }
            return [act("filter", "Show Another Kind", "line.3.horizontal.decrease.circle", LauncherKey(kVK_ANSI_P, .command)) { self.cycleClipFilter() }]
        case .quicklinks:
            return [act("new", "Create Quicklink", "plus", newKey) { self.showQuicklinkForm() }]
        case .notes:
            return [act("new", "Create Note", "plus", newKey) {
                self.hide()
                FloatingNotes.shared.showNew()
            }]
        case .sheets:
            return [act("new", "New Sheet", "plus", newKey) {
                self.hide()
                TallyWindow.shared.newSheet()
            }]
        case .schedule:
            switch LauncherSchedule.shared.access {
            case .notAsked:
                return [act("allow", "Allow Calendar Access", "calendar.badge.plus", whenEmpty) {
                    // The question of macOS takes the keys, and the launcher would close under it.
                    self.hide()
                    LauncherSchedule.shared.ask {
                        Launcher.shared.show()
                        Launcher.shared.open(.schedule)
                    }
                }]
            case .denied:
                return [act("privacy", "Open Privacy Settings", "hand.raised", whenEmpty) {
                    self.hide()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
                }]
            case .granted:
                return [act("reload", "Read the Calendars Again", "arrow.clockwise", LauncherKey(kVK_ANSI_R, .command)) {
                    LauncherSchedule.shared.load(force: true)
                    self.refresh()
                }]
            }
        case .menu where !AX.trusted:
            return [act("allow", "Allow Accessibility", "accessibility", whenEmpty) {
                self.hide()
                PermissionAsk.accessibility("To list the menus of the app in front and choose from them, Perch asks the app through Accessibility.")
            }]
        default:
            return []
        }
    }

    func openActions() {
        guard !chatting, form == nil, prompt == nil, !currentActions.isEmpty else { return }
        actionFilter = ""
        actionSelection = 0
        actionsShown = true
    }

    func closeActions() {
        actionsShown = false
        actionFilter = ""
        actionSelection = 0
    }

    func run(_ action: LauncherAction) {
        closeActions()
        action.run()
    }

    /// Return, or a click: the first action of the row.
    func activate(_ index: Int? = nil) {
        if let index { select(index) }
        if let action = currentActions.first(where: { $0.key == .enter }) { run(action) }
    }

    // MARK: Acting on a row

    func perform(_ item: Item) {
        let store = LauncherStore.shared
        if item.id.hasPrefix("app.") || entries.contains(where: { $0.id == item.id }) { store.used(item.id) }
        switch item.target {
        case .open(let path):
            hide()
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .command(let id):
            hide()
            QuickCommands.run(id)
        case .tile(let action):
            hide()
            // A moment for the window that was in use to be the one in front again.
            after(0.12) {
                if PermissionAsk.accessibility("To move and size the window in front, Perch asks its app through Accessibility.") { WindowMover.shared.perform(action) }
            }
        case .feature(let id):
            hide()
            after(0.12) { Launcher.shared.runFeature(id) }
        case .page(let page):
            if !shown { show() }
            open(page)
        case .quicklink(let link, let words):
            if link.url.contains("{query}"), words == nil {
                if !shown { show() }
                askWords(for: link)
            } else {
                openLink(link, words ?? "")
            }
        case .web(let url):
            hide()
            NSWorkspace.shared.open(url)
        case .clip(let clip):
            guard ClipboardService.shared.copy(clip) else { return hide() }
            pasteBoard()
        case .emoji(let char, _):
            store.usedEmoji(char)
            typeOut(char)
        case .answer(let answer):
            hide()
            guard !answer.copy.isEmpty else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(answer.copy, forType: .string)
            NoticeCenter.shared.post(.info(symbol: "equal.circle.fill", title: answer.text, detail: "Copied"))
        case .ask(let question):
            ask(question)
        case .aiCommand(let command):
            runAI(command)
        case .event(let event):
            showInCalendar(event)
        case .menu(let entry):
            hide()
            after(0.1) { MenuScanner.press(entry) }
        case .window(let entry):
            hide()
            WindowSwitcher.activate(entry)
        case .note(let id):
            hide()
            FloatingNotes.shared.show(id)
        case .action(let id):
            builtin(id)
        }
    }

    private func builtin(_ id: String) {
        if id.hasPrefix("util.") {
            let result = LauncherUtilities.run(String(id.dropFirst(5)))
            let said = Notice.lines(result.note)
            hide()
            NoticeCenter.shared.post(.info(symbol: result.failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill", title: said.title, detail: said.detail), hold: 2.5)
            return
        }
        if id.hasPrefix("timer."), let seconds = Double(id.dropFirst(6)) {
            startTimer(seconds)
            return
        }
        if id.hasPrefix("port.") {
            stopPort(String(id.dropFirst(5)))
            return
        }
        if id.hasPrefix("tally.sheet."), let sheet = UUID(uuidString: String(id.dropFirst(12))) {
            hide()
            TallyWindow.shared.open(sheet)
            return
        }
        switch id {
        case "tally.open":
            hide()
            TallyWindow.shared.show(compact: false)
        case "tally.new":
            hide()
            TallyWindow.shared.newSheet()
        case "notes.toggle":
            hide()
            FloatingNotes.shared.toggle()
        case "notes.new":
            hide()
            FloatingNotes.shared.showNew()
        case "film":
            hide()
            after(0.2) { IntroFilm.shared.play() }
        case "quicklink.new":
            if !shown { show() }
            showQuicklinkForm()
        case "ai.undo":
            let said = Notice.lines(AIControl.undoFileChanges())
            hide()
            NoticeCenter.shared.post(.info(symbol: "arrow.uturn.backward.circle.fill", title: said.title, detail: said.detail), hold: 3)
        case "settings":
            openSettings()
        case "chat":
            guard SystemPrefs.shared.aiAnswers else { return }
            if !shown { show() }
            pending?.cancel()
            stopSpotlight()
            chat.reset()
            chatting = true
            query = ""
        case "swoop.ask":
            hide()
            // A moment for the app that was in use to be the one in front again.
            after(0.12) { Swoop.shared.open() }
        case "swoop.query":
            let words = query
            hide()
            Swoop.shared.ask(words)
        case "swoop.stop":
            hide()
            Swoop.shared.stop()
        case "files.query":
            let text = query
            open(.files)
            query = text
        default:
            break
        }
    }

    /// Starts the shared countdown, the one the notch shows, with a new length.
    private func startTimer(_ seconds: Double) {
        hide()
        let note: String
        let running = FocusSession.shared.active
        if running {
            note = "A focus session is running"
        } else {
            Countdown.shared.start(for: seconds)
            note = "Timer started"
        }
        NoticeCenter.shared.post(.info(symbol: "timer", title: note, detail: running ? "" : LauncherUtilities.spoken(seconds) + " timer"), hold: 2)
    }

    private var portsRead = Date.distantPast

    /// What listens on a port, one row each. The list is read again at most every few seconds.
    private func portItems(_ port: Int) -> [Item] {
        let tools = ProcessTools.shared
        if Date().timeIntervalSince(portsRead) > 4 {
            portsRead = Date()
            tools.refresh()
            after(0.9) { if self.shown, self.page == nil { self.refresh() } }
        }
        return tools.ports.filter { $0.port == port }.map { entry in
            Item(id: "port." + String(entry.pid) + "." + String(port), section: "Port " + String(port), title: "Quit " + entry.command, detail: "Process " + String(entry.pid) + " on " + entry.address, kind: "Port", icon: .tile("bolt.horizontal.circle.fill", Color(hex: "#E5484D")), target: .action("port." + String(port) + "." + String(entry.pid)))
        }
    }

    /// Asks first, then asks the process to quit, the way Quit does.
    private func stopPort(_ value: String) {
        let parts = value.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 2, let entry = ProcessTools.shared.ports.first(where: { $0.port == parts[0] && Int($0.pid) == parts[1] }) else {
            say("Nothing listens there now")
            return
        }
        hide()
        let alert = NSAlert()
        alert.messageText = "Quit " + entry.command + " on port " + String(entry.port) + "?"
        alert.informativeText = "Perch asks process " + String(entry.pid) + " to quit, as Quit does. Unsaved work in it may be lost."
        alert.addButton(withTitle: "Quit " + entry.command)
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        ProcessTools.shared.free(entry)
        let said = Notice.lines(ProcessTools.shared.note ?? ("Asked " + entry.command + " to quit"))
        NoticeCenter.shared.post(.info(symbol: "bolt.horizontal.circle.fill", title: said.title, detail: said.detail), hold: 3)
    }

    private func copyOut(_ text: String, _ note: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        ClipboardService.shared.noteOwnCopy()
        hide()
        NoticeCenter.shared.post(.info(symbol: "doc.on.doc.fill", title: note, detail: ""), hold: 2)
    }

    /// Pastes what is on the clipboard into the app that was in use.
    private func pasteBoard() {
        hide()
        if AX.trusted {
            after(0.15) {
                let key = KeyNames.code(for: "v").map { CGKeyCode($0) } ?? CGKeyCode(kVK_ANSI_V)
                Synthetic.press(key, flags: .maskCommand)
            }
        } else {
            NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: "Copied", detail: "Press ⌘V to paste it"))
        }
    }

    /// Types a text where the cursor is, as a snippet is typed, so the clipboard is left alone.
    private func typeOut(_ text: String) {
        hide()
        guard AX.trusted else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(SnippetStore.expand(text), forType: .string)
            ClipboardService.shared.noteOwnCopy()
            NoticeCenter.shared.post(.info(symbol: "doc.on.clipboard", title: "Copied", detail: "Press ⌘V to paste it"))
            return
        }
        after(0.12) { SnippetExpander.shared.insert(text) }
    }

    private func openLink(_ link: WebShortcut, _ words: String) {
        guard let url = WebShortcuts.address(link, query: words) else {
            say("That link cannot be opened")
            return
        }
        LauncherStore.shared.used("link." + link.id)
        hide()
        NSWorkspace.shared.open(url)
    }

    private func askWords(for link: WebShortcut) {
        startPrompt(LauncherPrompt(title: link.name, symbol: "magnifyingglass", placeholder: "Words to search for", verb: "Search") { words in
            if !words.isEmpty { Launcher.shared.openLink(link, words) }
        })
    }

    private func showInCalendar(_ event: ScheduleEvent) {
        hide()
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        if let key = event.eventID.addingPercentEncoding(withAllowedCharacters: allowed), let url = URL(string: "ical://ekevent/" + key + "?method=show&options=more") {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        }
    }

    private func clearClips() {
        let alert = NSAlert()
        alert.messageText = "Delete the whole clipboard history?"
        alert.informativeText = "Pinned clips and the clips in folders stay."
        alert.alertStyle = .warning
        let go = alert.addButton(withTitle: "Delete All")
        go.keyEquivalent = ""
        go.hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        ClipboardService.shared.clear()
        refresh()
    }

    func say(_ text: String, for seconds: Double = 2.6) {
        toast = text
        toastToken += 1
        let mine = toastToken
        after(seconds) {
            if Launcher.shared.toastToken == mine { Launcher.shared.toast = nil }
        }
    }

    // MARK: One line typed for something else

    private func startPrompt(_ made: LauncherPrompt) {
        closeActions()
        savedQuery = query
        prompt = made
        query = ""
        focusField()
    }

    private func endPrompt() {
        prompt = nil
        query = savedQuery
        refresh()
    }

    private func submitPrompt() {
        guard let made = prompt else { return }
        let text = query.trimmingCharacters(in: .whitespaces)
        prompt = nil
        query = savedQuery
        made.submit(text)
        if shown { refresh() }
    }

    // MARK: Hot keys of rows

    private func startRecording(_ id: String) {
        closeActions()
        recording = id
        HotkeyCenter.shared.paused = true
    }

    private func endRecording() {
        guard recording != nil else { return }
        recording = nil
        HotkeyCenter.shared.paused = false
    }

    /// Gives a row a hot key, unless macOS or another part of Perch has the combination.
    /// Returns what happened, in words, and shows the same in the bar at the bottom.
    @discardableResult
    func setHotkey(_ combo: KeyCombo?, for id: String) -> String {
        endRecording()
        var note = changeHotkey(combo, for: id)
        // The keys are taken all the same, as in Settings, Shortcuts, but not without a word.
        if let combo, LauncherStore.shared.hotkeys[id] == combo, let meaning = CommonShortcuts.meaning(combo) {
            note += ". In other apps it is no longer " + meaning
        }
        say(note, for: note.count > 40 ? 6 : 2.6)
        return note
    }

    private func changeHotkey(_ combo: KeyCombo?, for id: String) -> String {
        let store = LauncherStore.shared
        let center = HotkeyCenter.shared
        let name = "launcheritem." + id
        guard let combo else {
            store.setHotkey(nil, for: id)
            center.clear(name)
            return "Hot key removed"
        }
        guard combo.usable else { return "A hot key needs ⌘, ⌥ or ⌃" }
        if SystemShortcuts.holds(combo) { return "macOS uses " + combo.display + ". Choose another." }
        if let owner = center.owner(of: combo, except: name) { return combo.display + " is the key of " + owner }
        // While the launcher is switched off its rows have no keys; the choice is kept for later.
        if SystemPrefs.shared.launcher {
            guard center.set(name, combo, title: title(for: id), action: { Launcher.shared.runHotkey(id) }) else {
                center.clear(name)
                if let old = store.hotkeys[id] { center.set(name, old, title: title(for: id)) { Launcher.shared.runHotkey(id) } }
                return combo.display + " cannot be taken"
            }
        }
        store.setHotkey(combo, for: id)
        return "Hot key " + combo.display + " set"
    }

    /// Removes a hot key from Settings.
    func removeHotkey(_ id: String) {
        LauncherStore.shared.setHotkey(nil, for: id)
        HotkeyCenter.shared.clear("launcheritem." + id)
    }

    /// Switches a command on or off from Settings.
    func setCommand(_ id: String, on: Bool) {
        LauncherStore.shared.setOn(on, id)
        if !on { HotkeyCenter.shared.clear("launcheritem." + id) }
        if SystemPrefs.shared.launcher { applyHotkeys() } else { readEntries() }
        FloatingNotes.shared.apply()
    }

    // MARK: Forms

    func showQuicklinkForm(_ editing: WebShortcut? = nil) {
        closeActions()
        var start = editing?.url ?? ""
        if editing == nil, let copied = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           copied.count < 500, !copied.contains(where: \.isWhitespace), copied.hasPrefix("https://") || copied.hasPrefix("http://") {
            // A link that was just copied is most likely the one to keep.
            start = copied
        }
        form = LauncherForm(title: editing == nil ? "Create Quicklink" : "Edit Quicklink", symbol: "link", fields: [
            .init(id: "name", label: "Name", placeholder: "Google", value: editing?.name ?? ""),
            .init(id: "url", label: "Link", placeholder: "https://www.google.com/search?q={query}", value: start),
            .init(id: "keyword", label: "Keyword", placeholder: "Optional", value: editing?.keyword ?? ""),
        ], submitTitle: editing == nil ? "Create Quicklink" : "Save Quicklink") { values in
            var link = editing ?? WebShortcut(keyword: "", name: "", url: "")
            link.name = (values["name"] ?? "").trimmingCharacters(in: .whitespaces)
            link.url = (values["url"] ?? "").trimmingCharacters(in: .whitespaces)
            link.keyword = (values["keyword"] ?? "").trimmingCharacters(in: .whitespaces)
            if link.name.isEmpty { return "Give it a name." }
            if let problem = WebShortcuts.problem(with: link) { return problem }
            let web = WebShortcuts.shared
            if !link.keyword.isEmpty, web.items.contains(where: { $0.id != link.id && $0.keyword.lowercased() == link.keyword.lowercased() }) { return "Another quicklink has this keyword." }
            if let index = web.items.firstIndex(where: { $0.id == link.id }) { web.items[index] = link } else { web.items.append(link) }
            return nil
        }
    }

    func submitForm() {
        guard var made = form else { return }
        var values: [String: String] = [:]
        for field in made.fields { values[field.id] = field.value }
        if let error = made.submit(values) {
            made.error = error
            form = made
            return
        }
        closeForm()
        say("Saved")
    }

    func closeForm() {
        form = nil
        readEntries()
        refresh()
        // After the fields are gone, the keys go to the search bar again.
        DispatchQueue.main.async {
            MainActor.assumeIsolated { Launcher.shared.focusField() }
        }
    }

    // MARK: AI

    private func ask(_ question: String) {
        let text = question.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, SystemPrefs.shared.aiAnswers else { return }
        pending?.cancel()
        stopSpotlight()
        closeActions()
        chat.reset()
        chatting = true
        items = []
        query = ""
        chat.ask(text)
    }

    /// Sends the text selected in the app in front to the model, with what to do with it.
    private func runAI(_ command: AICommand) {
        guard SystemPrefs.shared.aiAnswers else { return }
        if !shown { show() }
        guard AX.trusted else {
            hide()
            PermissionAsk.accessibility("To read the text you selected in another app, Perch asks that app through Accessibility.")
            return
        }
        guard let pid = frontApp?.processIdentifier, let text = SelectedText.read(pid: pid) else {
            say("Select some text in an app first")
            return
        }
        pending?.cancel()
        stopSpotlight()
        closeActions()
        chat.reset()
        chatting = true
        items = []
        query = ""
        // Text from another app: the model answers about it and can do nothing on this Mac.
        chat.ask(command.instruction + "\n\n" + String(text.prefix(24_000)), foreign: true)
    }

    /// Return in a conversation: the next question, in this conversation or a fresh one.
    func send() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !chat.busy, SystemPrefs.shared.aiAnswers else { return }
        if !chat.continuing { chat.reset() }
        query = ""
        chat.ask(text)
    }

    /// ⌘ Return in a conversation: the answer goes into the app that was in use.
    func pasteAnswer() {
        let answer = chat.lastAnswer
        guard !answer.isEmpty, !chat.busy else {
            NSSound.beep()
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(answer, forType: .string)
        ClipboardService.shared.noteOwnCopy()
        pasteBoard()
    }

    private func leaveChat() {
        chat.reset()
        chatting = false
        query = ""
        refresh()
    }

    func openSettings() {
        hide()
        AppDelegate.shared?.showSettings(pane: .launcher)
    }

    /// The calendar was read again, away from the main thread: the rows that show it follow.
    func scheduleChanged() {
        guard shown, !chatting, form == nil, prompt == nil, !actionsShown else { return }
        refresh()
    }

    // MARK: What the AI model may do

    /// The rows a model may run by name: the ones that are switched on, act at once and need
    /// nothing typed. Swoop is left out on purpose. It can do anything a person can on this Mac,
    /// so only a person asks it.
    private func controlEntries() -> [Entry] {
        if entries.isEmpty { readEntries() }
        return entries.filter { entry in
            switch entry.target {
            case .command, .tile, .feature: return true
            case .action(let id): return ["notes.toggle", "notes.new", "tally.open", "tally.new", "settings"].contains(id)
            case .quicklink(let link, _): return !link.url.contains("{")
            default: return false
            }
        }
    }

    func controlTitles() -> [String] {
        controlEntries().map(\.title)
    }

    /// Runs the command a model named. One that cannot be undone asks first, unless the
    /// "Do everything without asking" switch is on.
    func controlRun(_ name: String) -> AIControl.Outcome {
        let wanted = name.lowercased().trimmingCharacters(in: .whitespaces)
        let pool = controlEntries()
        var chosen = pool.first { $0.title.lowercased() == wanted }
        if chosen == nil {
            var ranked: [(entry: Entry, score: Int)] = []
            for entry in pool {
                if let score = LauncherMatch.score(wanted, title: entry.title, keywords: entry.keywords) { ranked.append((entry, score)) }
            }
            ranked.sort { $0.score > $1.score }
            // A name that is not exact still counts when one command clearly is the one meant.
            if let top = ranked.first, top.score >= 100, ranked.count == 1 || ranked[1].score < top.score { chosen = top.entry }
            if chosen == nil {
                let close = ranked.prefix(5).map(\.entry.title).joined(separator: "; ")
                return AIControl.Outcome(text: "No launcher command is named “" + name + "”." + (close.isEmpty ? "" : " The closest are: " + close + "."), failed: true)
            }
        }
        guard let entry = chosen else { return AIControl.Outcome(text: "No launcher command is named “" + name + "”.", failed: true) }
        switch entry.target {
        case .command(let id):
            guard QuickCommands.run(id, asking: AIControl.asks) else {
                return AIControl.Outcome(text: "The user was asked to confirm “" + entry.title + "” and said no. Nothing was done.", failed: true)
            }
        case .tile(let action):
            guard PermissionAsk.accessibility("To move and size the window in front, Perch asks its app through Accessibility.") else {
                return AIControl.Outcome(text: "Perch does not have the Accessibility permission yet, so no window was moved. The user was asked for it.", failed: true)
            }
            hide()
            // A moment for the window that was in use to be the one in front again.
            after(0.12) { WindowMover.shared.perform(action) }
        case .feature(let id):
            runFeature(id)
        case .action(let id):
            builtin(id)
        case .quicklink(let link, _):
            guard let url = WebShortcuts.address(link, query: "") else {
                return AIControl.Outcome(text: "“" + entry.title + "” cannot be opened.", failed: true)
            }
            NSWorkspace.shared.open(url)
        default:
            return AIControl.Outcome(text: "“" + entry.title + "” cannot be run this way.", failed: true)
        }
        LauncherStore.shared.used(entry.id)
        return AIControl.Outcome(text: "Done: " + entry.title + ".", step: entry.title)
    }

    /// Opens the app a model named, or brings it to the front.
    func controlOpenApp(_ name: String) -> AIControl.Outcome {
        var wanted = name.lowercased().trimmingCharacters(in: .whitespaces)
        if wanted.hasSuffix(".app") { wanted = String(wanted.dropLast(4)) }
        guard !apps.isEmpty else {
            readApps()
            return AIControl.Outcome(text: "The list of apps is still being read. Try again in a moment.", failed: true)
        }
        var best: (app: AppEntry, score: Int)?
        var close: [(name: String, score: Int)] = []
        for app in apps {
            guard let score = LauncherMatch.score(wanted, title: app.name) else { continue }
            close.append((app.name, score))
            if let held = best, held.score > score || (held.score == score && held.app.name.count <= app.name.count) { continue }
            best = (app, score)
        }
        guard let found = best, found.score >= 80 else {
            close.sort { $0.score > $1.score }
            let names = close.prefix(5).map(\.name).joined(separator: ", ")
            return AIControl.Outcome(text: "No app named “" + name + "” is installed." + (names.isEmpty ? "" : " The closest are: " + names + "."), failed: true)
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: found.app.path))
        LauncherStore.shared.used("app." + found.app.path)
        return AIControl.Outcome(text: "Opened " + found.app.name + ".", step: "Opened " + found.app.name)
    }

    // MARK: Demo

    /// Fixed results, or a fixed conversation, for the snapshot development aid.
    func showDemo(chat conversation: Bool) {
        showDemo(view: conversation ? "chat" : "results")
    }

    /// One fixed state of the window for the snapshot development aid: "home", "results",
    /// "actions", "clipboard", "emoji", "schedule", "form" or "chat".
    func showDemo(view: String) {
        demo = true
        shown = true
        chatting = false
        page = nil
        prompt = nil
        form = nil
        actionsShown = false
        recording = nil
        toast = nil
        loading = false
        clipFilter = .recent
        selection = 0
        query = ""
        frontApp = nil
        running = ["/System/Applications/Notes.app", "/System/Applications/Music.app"]
        readEntries()
        func app(_ name: String, _ section: String) -> Item {
            item(app: "/System/Applications/" + name + ".app", name: name, section: section)
        }
        func entry(_ id: String, _ section: String) -> Item? {
            everyEntry.first { $0.id == id }.map { item($0, section: section) }
        }
        switch view {
        case "chat":
            chat.showDemo()
            chatting = true
        case "home":
            quick = ["page.clipboard", "page.files", "page.emoji", "act.chat", "page.schedule", "act.notes.toggle"].compactMap { entry($0, "Commands") }
            items = [app("Notes", "Favorites"), app("Calendar", "Favorites")]
                + [Item(id: "next.demo", section: "Up Next", title: "Robotics build review", detail: "10:00 AM to 11:00 AM", kind: "Join", icon: .tile("video.fill", Color(hex: "#30A46C")), target: .action("none"))]
                + [app("Music", "Suggestions"), app("Maps", "Suggestions")]
                + quick
                + ["page.windows", "act.util.password", "act.quicklink.new"].compactMap { entry($0, "Commands") }
        case "clipboard":
            ClipboardService.shared.showDemo()
            page = .clipboard
            items = clipItems("")
            selection = min(1, max(items.count - 1, 0))
        case "emoji":
            page = .emoji
            rebuildPage(.emoji, "")
            selection = 10
        case "schedule":
            LauncherSchedule.shared.showDemo()
            page = .schedule
            rebuildPage(.schedule, "")
        case "notes":
            FloatingNotes.shared.showDemo()
            page = .notes
            rebuildPage(.notes, "")
        case "form":
            showQuicklinkForm()
            form?.fields[0].value = "Wikipedia"
            form?.fields[1].value = "https://en.wikipedia.org/w/index.php?search={query}"
            form?.fields[2].value = "w"
        default:
            query = "no"
            items = [
                app("Notes", "Results"),
                Item(id: "act.notes.toggle", section: "Results", title: "Floating Notes", kind: "Command", icon: .tile("note.text", Color(hex: "#F5A524")), target: .action("none")),
                Item(id: "act.notes.new", section: "Results", title: "Create Note", kind: "Command", icon: .tile("square.and.pencil", Color(hex: "#F5A524")), target: .action("none")),
                Item(id: "page.notes", section: "Results", title: "Search Notes", kind: "Command", icon: .tile("note.text", Color(hex: "#F5A524")), target: .action("none")),
                Item(id: "f1", section: "Files", title: "Notes on the build.txt", detail: "~/Documents", kind: "File", icon: .file("/System/Applications/TextEdit.app"), target: .open("/tmp")),
                Item(id: "f2", section: "Files", title: "Robotics notebook.pdf", detail: "~/Documents/School", kind: "File", icon: .file("/System/Applications/Preview.app"), target: .open("/tmp")),
                Item(id: "use.g", section: "Use “no” with…", title: "Search Google", kind: "Quicklink", icon: .tile("magnifyingglass", Color(hex: "#0090FF")), target: .action("none")),
                Item(id: "use.files", section: "Use “no” with…", title: "Search Files", kind: "Command", icon: .tile(LauncherPage.files.symbol, LauncherPage.files.tint), target: .action("none")),
            ]
            selection = 0
            if view == "actions" {
                actionsShown = true
                actionSelection = 0
                actionFilter = ""
            }
        }
    }
}
