import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ScreenCaptureKit
import SwiftUI

// The window switcher. ⌘ Tab shows a picture of every open window, in place of the row of app
// icons macOS shows. Tab steps through them, and letting go of ⌘ goes to the one marked.
//
// The keys come from an event tap, which needs the Accessibility permission. The pictures come
// from ScreenCaptureKit, which needs Screen Recording. Without the first, ⌘ Tab stays the
// system's own. Without the second, the cards show app icons.

/// One card of the switcher: a window, or an open app that has no window to show.
struct SwitchEntry: Identifiable {
    let id: String
    let windowID: CGWindowID?
    let pid: pid_t
    let appName: String
    let icon: NSImage
    let title: String
    /// Where the window is, in the top-left coordinates of the window server.
    let frame: CGRect
    var image: CGImage?

    var isWindow: Bool { windowID != nil }
    var label: String { title.isEmpty ? appName : title }
}

/// Where each card sits in the panel. Worked out ahead of the pictures, so nothing moves when
/// they arrive.
struct SwitchLayout {
    /// The whole card, picture and name, in the top-left coordinates of the panel.
    var cards: [CGRect] = []
    var rows: [[Int]] = []
    var size = CGSize.zero
    /// Height of the pictures.
    var picture: CGFloat = 0

    static let pad: CGFloat = 22
    static let gap: CGFloat = 14
    /// The name under a picture, with the space above it.
    static let label: CGFloat = 26
    static let footer: CGFloat = 30

    static func pictureWidth(_ entry: SwitchEntry, height: CGFloat) -> CGFloat {
        guard entry.isWindow, entry.frame.height > 0 else { return height }
        let natural = height * entry.frame.width / entry.frame.height
        return min(max(natural, height * 0.8), height * 1.9).rounded()
    }

    /// Rows of cards at the largest picture height that fits the screen.
    static func make(_ entries: [SwitchEntry], screen: CGSize) -> SwitchLayout {
        let maxWidth = max(screen.width * 0.9 - pad * 2, 320)
        let maxHeight = max(screen.height * 0.76 - pad * 2 - footer, 200)
        var result = SwitchLayout()
        for height in [176, 150, 128, 108, 92, 78] as [CGFloat] {
            var rows: [[Int]] = [[]]
            var widths: [CGFloat] = [0]
            var sizes: [CGFloat] = []
            for (index, entry) in entries.enumerated() {
                let width = pictureWidth(entry, height: height)
                sizes.append(width)
                let last = rows.count - 1
                let grown = widths[last] + (rows[last].isEmpty ? 0 : gap) + width
                if grown > maxWidth, !rows[last].isEmpty {
                    rows.append([index])
                    widths.append(width)
                } else {
                    rows[last].append(index)
                    widths[last] = grown
                }
            }
            let rowHeight = height + label
            let total = CGFloat(rows.count) * rowHeight + CGFloat(rows.count - 1) * gap
            // Never narrower than the line of key names at the bottom.
            let inner = max(widths.max() ?? 0, 540)
            var cards = [CGRect](repeating: .zero, count: entries.count)
            for (number, row) in rows.enumerated() {
                var x = pad + ((inner - widths[number]) / 2).rounded()
                let y = pad + CGFloat(number) * (rowHeight + gap)
                for index in row {
                    cards[index] = CGRect(x: x, y: y, width: sizes[index], height: rowHeight)
                    x += sizes[index] + gap
                }
            }
            result = SwitchLayout(
                cards: cards, rows: rows,
                size: CGSize(width: inner + pad * 2, height: total + pad * 2 + footer),
                picture: height
            )
            if total <= maxHeight { break }
        }
        return result
    }

    /// The layout, and the cards it holds. On a small screen with many windows the last rows
    /// are left out, so the panel never grows past the screen.
    static func fitting(_ entries: [SwitchEntry], screen: CGSize) -> ([SwitchEntry], SwitchLayout) {
        var kept = entries
        var layout = make(kept, screen: screen)
        while layout.size.height > screen.height * 0.92, layout.rows.count > 1, let last = layout.rows.last {
            kept.removeLast(min(last.count, kept.count))
            layout = make(kept, screen: screen)
        }
        return (kept, layout)
    }
}

/// Which Spaces of macOS a window is on. A window that an app closed but kept in memory is on
/// none, which is how the switcher tells it from one that is minimized or on another Space.
/// The two functions are looked up by name, because no kit declares them.
private enum MacSpaces {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Copy = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?

    private static let connection: Connection? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSMainConnectionID")
        .map { unsafeBitCast($0, to: Connection.self) }
    private static let copy: Copy? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSCopySpacesForWindows")
        .map { unsafeBitCast($0, to: Copy.self) }

    static var known: Bool { connection != nil && copy != nil }

    /// How many Spaces the window is on. Nil when this macOS does not say.
    static func count(_ id: CGWindowID) -> Int? {
        guard let connection, let copy else { return nil }
        // 7 asks about every Space: this one and all the others.
        guard let spaces = copy(connection(), 7, [NSNumber(value: id)] as CFArray)?.takeRetainedValue() else { return 0 }
        return CFArrayGetCount(spaces)
    }
}

/// The Window menu of an app. macOS keeps an entry there for every window, on any desktop and in full
/// screen, and choosing one goes to its window, wherever that is. Accessibility reaches the menu of any app.
enum WindowMenu {
    struct Entry {
        var title: String
        /// The name of what the entry does, the same in every language.
        var does = window
        /// What stands before the title: ✓ for the main window, ◆ for one in the Dock.
        var mark = ""
        var item: AXUIElement?
    }

    static let window = "makeKeyAndOrderFront:"
    /// Entries that only the Window menu has.
    private static let marks: Set = [window, "arrangeInFront:", "performMiniaturize:", "performZoom:"]

    /// The entries that can be a window which is not among the ones Accessibility lists. Nil when
    /// nothing says that it is a window. It waits on the app, so it is called off the main thread.
    static func entries(for id: CGWindowID, of pid: pid_t, title: String) -> [Entry]? {
        let listed = AX.windows(pid: pid)
        let numbers = Set(listed.compactMap(AX.number(of:)))
        let rows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let elsewhere = rows.filter { row in
            guard (row[kCGWindowOwnerPID as String] as? pid_t) == pid, (row[kCGWindowLayer as String] as? Int) == 0,
                  let number = row[kCGWindowNumber as String] as? CGWindowID, !numbers.contains(number),
                  let bounds = row[kCGWindowBounds as String] as? [String: CGFloat]
            else { return false }
            return (bounds["Width"] ?? 0) >= 120 && (bounds["Height"] ?? 0) >= 80 && (MacSpaces.count(number) ?? 0) > 0
        }
        let found = pick(all(pid), title: title, here: listed.compactMap { axString($0, kAXTitleAttribute as String) }, elsewhere: elsewhere.count)
        guard MacSpaces.count(id) == 0 else { return found }
        // On no Space it is a tab behind a window, and that has an entry of its name, or a window that its
        // app closed and kept.
        let tab = found?.filter { same($0.title, title) } ?? []
        return tab.isEmpty ? nil : tab
    }

    /// The likeliest first, and three at most. By title, a main window comes last: it is mostly the one in
    /// view. One in the Dock is listed, so it is never the one looked for. Without a title to go by, which
    /// takes Screen Recording, it is an entry that names no listed window. The tabs behind a window have such
    /// entries too, and choosing one would change the tab, so then the count has to fit. When every entry
    /// names a listed window, what was asked for is a helper of the app and no window: nil.
    static func pick(_ entries: [Entry], title: String, here: [String], elsewhere: Int) -> [Entry]? {
        let open = entries.filter { $0.mark != "◆" }
        func ordered(_ some: [Entry]) -> [Entry] {
            Array((some.filter { $0.mark.isEmpty } + some.filter { !$0.mark.isEmpty }).prefix(3))
        }
        let named = open.filter { same($0.title, title) }
        if !named.isEmpty {
            let windows = named.filter { $0.does == window }
            return ordered(windows.isEmpty ? named : windows)
        }
        let rest = open.filter { entry in
            // A browser gives Accessibility the title with its own name after it.
            entry.does == window && !here.contains { same(entry.title, $0) || $0.hasPrefix(entry.title + " ") }
        }
        if title.isEmpty, rest.isEmpty { return nil }
        return rest.count == 1 || rest.count == elsewhere ? ordered(rest) : []
    }

    /// A long title can be cut in the menu, with an ellipsis in place of what is missing.
    static func same(_ entry: String, _ title: String) -> Bool {
        let entry = entry.trimmingCharacters(in: .whitespaces)
        let title = title.trimmingCharacters(in: .whitespaces)
        if entry == title { return !entry.isEmpty }
        guard let cut = entry.range(of: "…") else { return false }
        let head = entry[..<cut.lowerBound]
        let tail = entry[cut.upperBound...]
        let kept = head.count + tail.count
        return kept >= 8 && title.count > kept && title.hasPrefix(head) && title.hasSuffix(tail)
    }

    private static func all(_ pid: pid_t) -> [Entry] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let bar = AppWindows.element(app, kAXMenuBarAttribute) else { return [] }
        let deadline = Date().addingTimeInterval(2)
        // It stands near the end, with Help after it.
        for top in children(bar).suffix(4).reversed() {
            guard Date() < deadline else { break }
            guard let menu = children(top).first else { continue }
            let entries = children(menu).compactMap { Date() < deadline ? read($0) : nil }
            guard entries.contains(where: { marks.contains($0.does) }) else { continue }
            return entries.filter { !$0.title.isEmpty && ($0.does == window || !marks.contains($0.does)) }
        }
        return []
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &ref) == .success else { return [] }
        return ref as? [AXUIElement] ?? []
    }

    private static func read(_ item: AXUIElement) -> Entry? {
        let names = [kAXTitleAttribute, kAXIdentifierAttribute, kAXMenuItemMarkCharAttribute, kAXEnabledAttribute] as CFArray
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(item, names, [], &values) == .success, let list = values as? [Any], list.count == 4,
              list[3] as? Bool ?? true
        else { return nil }
        return Entry(title: list[0] as? String ?? "", does: list[1] as? String ?? "", mark: list[2] as? String ?? "", item: item)
    }

    /// Chooses an entry, while it still has the name it was found by: the app can build its menu anew.
    static func choose(_ entry: Entry) {
        guard let item = entry.item, axString(item, kAXTitleAttribute as String) == entry.title else { return }
        AXUIElementPerformAction(item, kAXPressAction as CFString)
    }
}

@MainActor
final class WindowSwitcher: ObservableObject {
    static let shared = WindowSwitcher()

    enum Action {
        case begin(backwards: Bool, session: Int)
        case step(Int)
        case row(Int)
        case commit
        case cancel
        case closeWindow
        case quitApp
        /// A letter typed while ⌘ is held: it narrows the cards to the ones that match.
        case type(String)
        case erase
    }

    @Published private(set) var entries: [SwitchEntry] = []
    @Published private(set) var selection = 0
    @Published private(set) var layout = SwitchLayout()
    /// True once the panel is on screen. The view fades in on it.
    @Published private(set) var shown = false
    /// True when Screen Recording is missing, so the cards show icons.
    @Published private(set) var picturesOff = false
    /// What was typed while ⌘ is held. Only the windows whose app or title has it are shown.
    @Published private(set) var filter = ""

    /// Every card of this hold of ⌘, before the filter.
    private var all: [SwitchEntry] = []
    private var panel: NSPanel?
    /// True from ⌘ Tab until ⌘ is let go.
    private var open = false
    /// The tap's number for this hold of ⌘, so an old ending cannot end a newer hold.
    private var session = 0
    private var generation = 0
    private var area = CGRect.zero
    private var pointerAtShow = CGPoint.zero
    private var showTask: Task<Void, Never>?
    private var captureTask: Task<Void, Never>?
    private var purgeTask: Task<Void, Never>?
    private var holdTimer: Timer?
    private var watch: Timer?
    private var observer: NSObjectProtocol?
    /// The last pictures, so the cards are not empty while new ones are taken.
    private var cache: [CGWindowID: CGImage] = [:]
    /// Apps in the order they were last in front.
    private var recent: [pid_t] = []

    private init() {}

    /// True while Perch is the one that answers ⌘ Tab.
    var listening: Bool { SwitcherTap.shared.running }

    // MARK: On and off

    /// Starts or stops answering ⌘ Tab, after the setting and the Accessibility permission.
    func apply() {
        if Prefs.shared.switcher {
            if observer == nil {
                observer = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
                ) { note in
                    guard let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier else { return }
                    MainActor.assumeIsolated { WindowSwitcher.shared.noteFront(pid) }
                }
            }
            if watch == nil {
                // The permission can come or go while Perch runs. TapGuard closes the tap at once
                // when it goes. This starts the switcher that waited for it, and ends one that is open.
                watch = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in
                    MainActor.assumeIsolated { WindowSwitcher.shared.syncTap() }
                }
            }
        } else {
            watch?.invalidate()
            watch = nil
            if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
            observer = nil
            cache = [:]
        }
        syncTap()
    }

    private func syncTap() {
        let wanted = Prefs.shared.switcher && AX.trusted
        if wanted {
            SwitcherTap.shared.start()
        } else {
            // Also when it is closed already: TapGuard would open it again with the permission.
            SwitcherTap.shared.stop()
            if open { end() }
        }
    }

    private func noteFront(_ pid: pid_t) {
        recent.removeAll { $0 == pid }
        recent.insert(pid, at: 0)
        if recent.count > 64 { recent.removeLast() }
    }

    // MARK: Keys

    func receive(_ action: Action) {
        switch action {
        case .begin(let backwards, let session): begin(backwards: backwards, session: session)
        case .step(let by): step(by)
        case .row(let by): stepRow(by)
        case .commit: commit()
        case .cancel: if open { end() }
        // With no filter W closes and Q quits. Once a filter is typed they are letters of it,
        // so the name of an app with a W or a Q in it cannot close or quit anything.
        case .closeWindow: if filter.isEmpty { closeSelected() } else { type("w") }
        case .quitApp: if filter.isEmpty { quitSelected() } else { type("q") }
        case .type(let text): type(text)
        case .erase: erase()
        }
    }

    private func begin(backwards: Bool, session number: Int) {
        session = number
        if open {
            step(backwards ? -1 : 1)
            return
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            SwitcherTap.shared.finish(number)
            return
        }
        let scanned = Self.scan(recent: recent).entries
        let (found, fitted) = SwitchLayout.fitting(scanned, screen: screen.visibleFrame.size)
        guard !found.isEmpty else {
            SwitcherTap.shared.finish(number)
            return
        }
        purgeTask?.cancel()
        generation += 1
        open = true
        area = screen.visibleFrame
        let ids = Set(scanned.compactMap(\.windowID))
        cache = cache.filter { ids.contains($0.key) }
        func pictured(_ entry: SwitchEntry) -> SwitchEntry {
            var entry = entry
            if let id = entry.windowID { entry.image = cache[id] }
            return entry
        }
        entries = found.map(pictured)
        all = scanned.map(pictured)
        filter = ""
        // The first card is the window in use, so the mark starts on the one before it.
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let next = entries.count > 1 && entries[0].pid == front ? 1 : 0
        selection = backwards ? entries.count - 1 : next
        layout = fitted
        picturesOff = !CGPreflightScreenCaptureAccess()

        // A quick ⌘ Tab goes straight to the last window; the panel comes only when ⌘ stays down.
        showTask?.cancel()
        showTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled, let self, self.open else { return }
            self.present()
        }
        // If the tap misses the moment ⌘ is let go, this notices it.
        let timer = Timer(timeInterval: 0.2, repeats: true) { _ in
            MainActor.assumeIsolated { WindowSwitcher.shared.checkHold() }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func checkHold() {
        guard open, !CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand) else { return }
        commit()
    }

    private func step(_ by: Int) {
        guard open, !entries.isEmpty else { return }
        select((selection + by + entries.count) % entries.count)
    }

    /// Up or down one row, to the card nearest the one marked.
    private func stepRow(_ by: Int) {
        guard open, layout.cards.indices.contains(selection),
              let row = layout.rows.firstIndex(where: { $0.contains(selection) }),
              layout.rows.indices.contains(row + by)
        else { return }
        let x = layout.cards[selection].midX
        let nearest = layout.rows[row + by].min { abs(layout.cards[$0].midX - x) < abs(layout.cards[$1].midX - x) }
        if let nearest { select(nearest) }
    }

    private func select(_ index: Int) {
        guard entries.indices.contains(index), index != selection else { return }
        selection = index
        announce()
    }

    // MARK: Filter

    private static func matches(_ entry: SwitchEntry, _ text: String) -> Bool {
        (entry.appName + " " + entry.title).range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Adds a letter to the filter. A letter that would leave no window is not taken, so the
    /// panel never goes empty.
    private func type(_ text: String) {
        guard open, !(text == " " && filter.isEmpty) else { return }
        let wanted = filter + text
        let found = all.filter { Self.matches($0, wanted) }
        guard !found.isEmpty else { return }
        filter = wanted
        show(found)
    }

    private func erase() {
        guard open, !filter.isEmpty else { return }
        filter.removeLast()
        show(filter.isEmpty ? all : all.filter { Self.matches($0, filter) })
    }

    /// Shows these cards. The mark stays on its window when that window is still there.
    private func show(_ cards: [SwitchEntry]) {
        let marked = entries.indices.contains(selection) ? entries[selection].id : nil
        let (kept, fitted) = SwitchLayout.fitting(cards, screen: area.size)
        entries = kept
        layout = fitted
        selection = marked.flatMap { id in kept.firstIndex { $0.id == id } } ?? 0
        // The cards moved under a pointer that did not. That is not a choice.
        pointerAtShow = NSEvent.mouseLocation
        if shown {
            place()
            loadPictures()
            announce()
        } else {
            // Typing means ⌘ stays down: the panel comes at once.
            showTask?.cancel()
            present()
        }
    }

    /// The pointer marks a card only once it has moved, so a pointer that happens to rest
    /// where the panel opens does not take the mark.
    func hover(_ index: Int) {
        guard open, shown else { return }
        let pointer = NSEvent.mouseLocation
        guard abs(pointer.x - pointerAtShow.x) > 3 || abs(pointer.y - pointerAtShow.y) > 3 else { return }
        select(index)
    }

    func click(_ index: Int) {
        guard open, entries.indices.contains(index) else { return }
        selection = index
        commit()
    }

    private func commit() {
        guard open else { return }
        let entry = entries.indices.contains(selection) ? entries[selection] : nil
        end()
        if let entry { Self.activate(entry) }
    }

    private func end() {
        open = false
        SwitcherTap.shared.finish(session)
        generation += 1
        showTask?.cancel()
        captureTask?.cancel()
        holdTimer?.invalidate()
        holdTimer = nil
        shown = false
        panel?.orderOut(nil)
        entries = []
        all = []
        filter = ""
        // The pictures are kept for a quick return, then let go.
        purgeTask?.cancel()
        purgeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000_000)
            guard !Task.isCancelled else { return }
            self?.cache = [:]
        }
    }

    // MARK: Window actions

    /// Brings the window forward. Accessibility calls wait on the other app, so they run off
    /// the main thread and a slow app cannot hold Perch up.
    static func activate(_ entry: SwitchEntry) {
        go(to: entry.windowID, pid: entry.pid, title: entry.title, frame: entry.frame)
    }

    /// The same for a window that is no card here, such as one in the previews over the dock.
    static func go(to id: CGWindowID?, pid: pid_t, title: String, frame: CGRect) {
        asked += 1
        let turn = asked
        Task.detached(priority: .userInitiated) {
            guard let app = NSRunningApplication(processIdentifier: pid) else { return }
            if app.isHidden { app.unhide() }
            if let id {
                guard await bring(id, of: app, title: title, frame: frame, turn: turn) == .missed else { return }
                await MainActor.run {
                    NoticeCenter.shared.post(.info(symbol: "macwindow.on.rectangle", title: "Could not go to that window", detail: "On another desktop or in full screen"), hold: 4)
                }
            } else if let url = app.bundleURL {
                // An app with no window: Launch Services brings it forward and lets it open one.
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
            } else {
                AX.bringToFront(pid: pid)
                app.activate(options: [])
            }
        }
    }

    /// Counts the windows asked for. One that still waits for macOS to reach its Space gives
    /// way when the next is asked for.
    private static var asked = 0

    /// How a window was brought forward, for --switcher-go.
    enum Brought: String {
        /// Accessibility had the window and raised it.
        case raised = "raised on this Space"
        /// macOS went to the window's Space, and there the window was raised.
        case fetched = "raised after macOS went to its Space"
        /// Only the app came forward.
        case app = "the app alone"
        /// The app has another window in view, and there was no way from there to this one.
        case missed = "not reached, it is on another Space"
    }

    /// Brings this one window forward, and no other window of its app. The window is found by
    /// its number: an app can have two windows in the same place with the same title, such as
    /// two profiles of a browser, and only the number tells them apart.
    @discardableResult
    nonisolated private static func bring(_ id: CGWindowID, of app: NSRunningApplication, title: String, frame: CGRect, turn: Int) async -> Brought {
        let pid = app.processIdentifier
        let start = Date()
        if let window = AX.window(pid: pid, id: id, title: title, frame: frame) {
            AX.raise(window)
            AX.bringToFront(pid: pid)
            app.activate(options: [])
            return .raised
        }
        let row = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first
        let name = [row?[kCGWindowName as String] as? String, title].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        // Accessibility lists only the windows of the Space in view, so a window on another
        // Space cannot be raised yet. macOS has to go there first. When the app comes forward
        // and has no window here, macOS does that by itself (about half a second). When it has
        // one, macOS stays and that other window comes up, so the window's entry in the app's
        // Window menu takes macOS there. Without such an entry nothing is brought forward that
        // was not asked for, unless the window is listed by now: its app was only hidden.
        let here = row != nil && !AppWindows.open(pid).isEmpty
        let ways = here ? WindowMenu.entries(for: id, of: pid, title: name) : nil
        if let ways, ways.isEmpty, AX.window(pid: pid, id: id, title: title, frame: frame) == nil { return .missed }
        var entries = ways
        AX.bringToFront(pid: pid)
        app.activate(options: [])
        // Once the window is listed it is raised over the app's other windows. An app with
        // windows on two other Spaces can bring macOS to the wrong one. So the menu is tried
        // there too, after the time macOS takes.
        var found: AXUIElement?
        var look = 0
        var next = here ? 1 : 13
        var last = 25
        while found == nil, look < last {
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard await MainActor.run(body: { asked == turn }), !clicked(since: start) else { return .app }
            look += 1
            found = AX.window(pid: pid, id: id, title: title, frame: frame)
            guard found == nil, row != nil, look >= next, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { continue }
            if entries == nil { entries = WindowMenu.entries(for: id, of: pid, title: name) ?? [] }
            guard let entry = entries?.first else { continue }
            entries?.removeFirst()
            WindowMenu.choose(entry)
            // A second for this one before the next is tried.
            next = look + 17
            last = look + 25
        }
        guard let found else { return ways == nil ? .app : .missed }
        AX.raise(found)
        // The change of Space can still be under way, and macOS can end it with another window
        // or another app in front. So the window is looked at every tenth of a second, for a
        // second at most: while it is listed and not in front it is raised again, five times at
        // most, and two looks in a row with it in front end the watch. A window no longer
        // listed means the Space was left, and that is not undone.
        var held = 0
        var raises = 0
        for _ in 0..<10 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard await MainActor.run(body: { asked == turn }), !clicked(since: start) else { break }
            if inFront(id, pid: pid) {
                held += 1
                if held == 2 { break }
                continue
            }
            held = 0
            let there = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            guard raises < 5, let again = AX.window(pid: pid, id: id, title: title, frame: frame), !clicked(since: start) else { break }
            AX.raise(again)
            // An app that is in front is not called there again: a click into another app can come right now.
            if !there {
                AX.bringToFront(pid: pid)
                app.activate(options: [])
            }
            raises += 1
        }
        return .fetched
    }

    /// True when the person has clicked since. They may be typing into another app by then, and the window they
    /// chose before no longer comes over it. The second half of a double click on the choice is no such click.
    nonisolated private static func clicked(since start: Date) -> Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) < Date().timeIntervalSince(start) - 0.3
    }

    /// True when the app is the one in front and this window lies over every other window.
    nonisolated private static func inFront(_ id: CGWindowID, pid: pid_t) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
        let me = Int(ProcessInfo.processInfo.processIdentifier)
        let top = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [])
            .first { ($0[kCGWindowLayer as String] as? Int) == 0 && ($0[kCGWindowOwnerPID as String] as? Int) != me }
        return (top?[kCGWindowNumber as String] as? Int) == Int(id)
    }

    private func closeSelected() {
        guard open, shown, entries.indices.contains(selection) else { return }
        let entry = entries[selection]
        guard entry.isWindow else { return }
        let pid = entry.pid
        let id = entry.windowID
        let card = entry.id
        let title = entry.title
        let frame = entry.frame
        Task.detached(priority: .userInitiated) {
            // A window on another Space is not listed and cannot be closed from here. Its card
            // stays, so the panel never shows a window as gone that is still open.
            guard let window = AX.window(pid: pid, id: id, title: title, frame: frame) else { return }
            AX.close(window)
            // A window with unsaved changes asks about them first, and its card stays as long as it does.
            var looks = 1
            while Self.isOpen(window, id: id, pid: pid) {
                guard looks < 20 else { return }
                looks += 1
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            await MainActor.run {
                let switcher = WindowSwitcher.shared
                if switcher.open { switcher.remove { $0.id == card } }
            }
        }
    }

    /// True while the app lists the window. An app that is closing down or does not answer lists none, and
    /// then it counts whether the window is on screen.
    nonisolated private static func isOpen(_ window: AXUIElement, id: CGWindowID?, pid: pid_t) -> Bool {
        let listed = AX.windows(pid: pid)
        if !listed.isEmpty { return listed.contains { CFEqual($0, window) } }
        guard let id else { return false }
        let row = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first
        return (row?[kCGWindowIsOnscreen as String] as? Bool) == true
    }

    private func quitSelected() {
        guard open, shown, entries.indices.contains(selection) else { return }
        let pid = entries[selection].pid
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier != "com.apple.finder" else { return }
        app.terminate()
        remove { $0.pid == pid }
    }

    private func remove(_ gone: (SwitchEntry) -> Bool) {
        // The mark stays on the card that followed the ones taken away.
        let before = entries.prefix(selection).filter(gone).count
        entries.removeAll(where: gone)
        all.removeAll(where: gone)
        guard !entries.isEmpty else {
            end()
            return
        }
        selection = min(max(selection - before, 0), entries.count - 1)
        layout = SwitchLayout.make(entries, screen: area.size)
        if panel?.isVisible == true { place() }
        // The cards moved under a pointer that did not. That is not a choice.
        pointerAtShow = NSEvent.mouseLocation
        announce()
    }

    // MARK: The list

    struct Scan {
        var entries: [SwitchEntry] = []
        var onScreen = 0
        var offScreen = 0
        var kept = 0
        var bare = 0
    }

    /// Every window worth a card: the ones on this Space from front to back, then the ones that
    /// are minimized, hidden or on another Space, then the open apps that have no window.
    static func scan(recent: [pid_t]) -> Scan {
        let me = ProcessInfo.processInfo.processIdentifier
        var apps: [pid_t: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isTerminated && app.processIdentifier != me {
            apps[app.processIdentifier] = app
        }
        func rank(_ pid: pid_t) -> Int { recent.firstIndex(of: pid) ?? Int.max }

        struct Row {
            let id: CGWindowID
            let pid: pid_t
            let frame: CGRect
            let title: String
            var key: String { "\(pid):\(Int(frame.minX)):\(Int(frame.minY)):\(Int(frame.width)):\(Int(frame.height))" }
        }
        func rows(_ options: CGWindowListOption) -> [Row] {
            let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
            return raw.compactMap { info in
                guard (info[kCGWindowLayer as String] as? Int) == 0,
                      (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                      let number = info[kCGWindowNumber as String] as? Int,
                      let owner = info[kCGWindowOwnerPID as String] as? Int,
                      apps[pid_t(owner)] != nil,
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                      frame.width >= 120, frame.height >= 80
                else { return nil }
                return Row(id: CGWindowID(number), pid: pid_t(owner), frame: frame, title: info[kCGWindowName as String] as? String ?? "")
            }
        }

        var scan = Scan()
        let front = rows([.optionOnScreenOnly, .excludeDesktopElements])
        scan.onScreen = front.count
        let frontIDs = Set(front.map(\.id))
        // The tabs of a window are windows of their own with the same frame. One card is enough.
        // The tabs not in view are on no Space, which is how they are left out below. Two real
        // windows can fill the same frame too, such as two profiles of a browser, so the frame
        // decides only when macOS does not say which Spaces a window is on.
        var seen = Set(front.map(\.key))
        var back: [Row] = []
        // Titles can be read only with Screen Recording. With it, a window that is not on
        // screen and has no title is a helper of its app (a menu, a bubble), not a real window.
        let titlesReadable = CGPreflightScreenCaptureAccess()
        for row in rows([.optionAll, .excludeDesktopElements]) where !frontIDs.contains(row.id) {
            scan.offScreen += 1
            if titlesReadable, row.title.isEmpty { continue }
            // A window an app closed but kept in memory is on no Space. Without the Spaces
            // lookup, a title is the best sign that a window is a real one.
            let spaces = MacSpaces.count(row.id)
            // Without titles the helpers of an app cannot be told from its windows either, so
            // there the frame still decides.
            if spaces == nil || !titlesReadable, seen.contains(row.key) { continue }
            let real = spaces.map { $0 > 0 } ?? !row.title.isEmpty
            guard real else { continue }
            seen.insert(row.key)
            back.append(row)
        }
        scan.kept = back.count
        let ordered = back.enumerated()
            .sorted { (rank($0.element.pid), $0.offset) < (rank($1.element.pid), $1.offset) }
            .map(\.element)

        let fallback = NSWorkspace.shared.icon(for: .application)
        func entry(_ app: NSRunningApplication, _ row: Row?) -> SwitchEntry {
            let calendar = app.bundleURL.flatMap { CalendarIcon.isCalendar($0.path) ? PerchIcon.image(for: $0.path) : nil }
            return SwitchEntry(
                id: row.map { "w" + String($0.id) } ?? "a" + String(app.processIdentifier),
                windowID: row?.id,
                pid: app.processIdentifier,
                appName: app.localizedName ?? "App",
                icon: calendar ?? app.icon ?? fallback,
                title: row?.title ?? "",
                frame: row?.frame ?? .zero
            )
        }
        for row in (front + ordered).prefix(40) {
            if let app = apps[row.pid] { scan.entries.append(entry(app, row)) }
        }
        let withWindows = Set(scan.entries.map(\.pid))
        let bare = apps.values
            .filter { !withWindows.contains($0.processIdentifier) }
            .sorted { (rank($0.processIdentifier), $0.localizedName ?? "") < (rank($1.processIdentifier), $1.localizedName ?? "") }
        scan.bare = bare.count
        for app in bare.prefix(max(0, 48 - scan.entries.count)) { scan.entries.append(entry(app, nil)) }
        return scan
    }

    /// What the switcher would show now, for the --switcher-list check. Titles are counted,
    /// not printed.
    static func describe() -> String {
        let scan = scan(recent: [])
        var lines = [
            "accessibility " + (AX.trusted ? "allowed" : "not allowed") + ", screen recording " + (CGPreflightScreenCaptureAccess() ? "allowed" : "not allowed"),
            "spaces lookup " + (MacSpaces.known ? "found" : "not found"),
            "on screen \(scan.onScreen), off screen kept \(scan.kept) of \(scan.offScreen), apps without a window \(scan.bare)",
        ]
        // The windows Accessibility lists, by number: the ones a card can raise at once. The rest
        // are on another Space and are raised once macOS has gone there.
        var listed: [pid_t: Set<CGWindowID>] = [:]
        for entry in scan.entries {
            guard let id = entry.windowID else {
                lines.append("\(entry.id) \(entry.appName), no window")
                continue
            }
            if listed[entry.pid] == nil { listed[entry.pid] = Set(AX.windows(pid: entry.pid).compactMap(AX.number(of:))) }
            let reach = listed[entry.pid]?.contains(id) == true ? "on this Space" : "on another Space"
            let frame = entry.frame
            lines.append("\(entry.id) \(entry.appName) pid \(entry.pid) at \(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height)) title \(entry.title.count) chars, \(reach)")
        }
        let layout = SwitchLayout.make(scan.entries, screen: NSScreen.main?.visibleFrame.size ?? CGSize(width: 1440, height: 900))
        lines.append("panel \(Int(layout.size.width))x\(Int(layout.size.height)), \(layout.rows.count) rows, pictures \(Int(layout.picture)) pt high")
        return lines.joined(separator: "\n")
    }

    /// "Perch --switcher-go <window number> [--back]" goes to one window the way a chosen card
    /// does, then says which app and which window ended in front. With --back it then returns
    /// to the app that was in front. The numbers are the ones --switcher-list prints after "w".
    /// It changes what is in front, so it is for a window where a stray key does no harm.
    static func goCheck(_ text: String, back: Bool) {
        guard let id = CGWindowID(text),
              let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first,
              let owner = info[kCGWindowOwnerPID as String] as? Int,
              let app = NSRunningApplication(processIdentifier: pid_t(owner)),
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
        else {
            print("no window \(text)")
            exit(2)
        }
        let title = info[kCGWindowName as String] as? String ?? ""
        let before = NSWorkspace.shared.frontmostApplication
        asked += 1
        let turn = asked
        Task.detached(priority: .userInitiated) {
            let pid = app.processIdentifier
            let brought = await bring(id, of: app, title: title, frame: frame, turn: turn)
            try? await Task.sleep(nanoseconds: 900_000_000)
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            var ref: CFTypeRef?
            AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute as CFString, &ref)
            let focused = ref.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? AX.number(of: $0 as! AXUIElement) : nil }
            // The window on top of all the others, as the window server orders them.
            let top = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [])
                .first { ($0[kCGWindowLayer as String] as? Int) == 0 && ($0[kCGWindowOwnerPID as String] as? Int) != Int(ProcessInfo.processInfo.processIdentifier) }
                .flatMap { $0[kCGWindowNumber as String] as? Int }
            let listed = AX.window(pid: pid, id: id, title: title, frame: frame).map { axString($0, kAXTitleAttribute as String) }
            print("window \(id) of pid \(pid): \(brought.rawValue)")
            print("app in front: " + (front == pid ? "the one asked for" : "another (pid \(front.map(String.init) ?? "none"))"))
            print("its window with the keys: " + (focused == id ? "the one asked for" : "another (\(focused.map(String.init) ?? "none"))"))
            print("window on top: " + (top == Int(id) ? "the one asked for" : "another (\(top.map(String.init) ?? "none"))"))
            print("title the same in both lists: " + (listed.map { $0 == title ? "yes" : "no" } ?? "not listed"))
            if back, let before, before.processIdentifier != pid {
                AX.bringToFront(pid: before.processIdentifier)
                before.activate(options: [])
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
            exit(front == pid && focused == id && top == Int(id) ? 0 : 1)
        }
    }

    // MARK: Pictures

    private func loadPictures() {
        guard !picturesOff else { return }
        let gen = generation
        // The marked card first, then its neighbors.
        let ids = entries.enumerated()
            .sorted { abs($0.offset - selection) < abs($1.offset - selection) }
            .compactMap(\.element.windowID)
        let height = layout.picture * 2
        captureTask?.cancel()
        captureTask = Task { [weak self] in
            await Self.captureAll(ids, height: height) { id, image in
                self?.store(image, for: id, generation: gen)
            }
        }
    }

    private func store(_ image: CGImage, for id: CGWindowID, generation gen: Int) {
        guard gen == generation else { return }
        cache[id] = image
        if let index = all.firstIndex(where: { $0.windowID == id }) { all[index].image = image }
        if let index = entries.firstIndex(where: { $0.windowID == id }) { entries[index].image = image }
    }

    /// Takes the pictures four at a time and hands each one over as it is ready.
    nonisolated private static func captureAll(
        _ ids: [CGWindowID], height: CGFloat, deliver: @escaping @MainActor @Sendable (CGWindowID, CGImage) -> Void
    ) async {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
        let windows = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        await withTaskGroup(of: (CGWindowID, CGImage?).self) { group in
            var next = 0
            var pending = 0
            while !Task.isCancelled {
                while pending < 4, next < ids.count {
                    let id = ids[next]
                    next += 1
                    guard let window = windows[id] else { continue }
                    pending += 1
                    group.addTask { (id, await capture(window, height: height)) }
                }
                guard pending > 0, let (id, image) = await group.next() else { break }
                pending -= 1
                if let image, !Task.isCancelled { await deliver(id, image) }
            }
            group.cancelAll()
        }
    }

    nonisolated private static func capture(_ window: SCWindow, height: CGFloat) async -> CGImage? {
        guard window.frame.width > 1, window.frame.height > 1 else { return nil }
        let config = SCStreamConfiguration()
        let scale = min(height / window.frame.height, height * 1.9 / window.frame.width, 2)
        config.width = max(Int(window.frame.width * scale), 16)
        config.height = max(Int(window.frame.height * scale), 16)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        return await WindowPictures.take(window, config)
    }

    // MARK: Panel

    private func present() {
        ensurePanel()
        place()
        pointerAtShow = NSEvent.mouseLocation
        panel?.orderFrontRegardless()
        shown = true
        loadPictures()
        announce()
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let made = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        // Over everything Perch and the apps draw, full-screen apps included.
        made.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)))
        made.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        made.backgroundColor = .clear
        made.isOpaque = false
        // The system's shadow follows the rounded pane the view draws.
        made.hasShadow = true
        made.hidesOnDeactivate = false
        made.isMovable = false
        let host = SizingHostingView(rootView: SwitcherView())
        host.sizingOptions = []
        made.contentView = host
        panel = made
    }

    private func place() {
        guard let panel else { return }
        let size = layout.size
        panel.setFrame(
            NSRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(), width: size.width, height: size.height),
            display: true
        )
        panel.invalidateShadow()
    }

    /// The panel is never the key window, so VoiceOver is told which card is marked.
    private func announce() {
        guard NSWorkspace.shared.isVoiceOverEnabled, entries.indices.contains(selection), let app = NSApp else { return }
        let entry = entries[selection]
        NSAccessibility.post(element: app, notification: .announcementRequested, userInfo: [
            .announcement: entry.title.isEmpty ? entry.appName : entry.appName + ", " + entry.title,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    // MARK: Demo

    /// Fills the switcher with drawn windows, for the snapshot check.
    func showDemo(pictures: Bool = true, twins: Bool = false) {
        var windows: [(app: String, title: String, size: CGSize)] = [
            ("Notes", "Shopping list", CGSize(width: 1100, height: 760)),
            ("Maps", "Directions", CGSize(width: 1440, height: 900)),
            ("Calendar", "December", CGSize(width: 900, height: 900)),
            ("Mail", "Inbox", CGSize(width: 1280, height: 800)),
            ("Music", "Listen Now", CGSize(width: 1000, height: 640)),
            ("Reminders", "Today", CGSize(width: 560, height: 860)),
            ("Photos", "Library", CGSize(width: 1500, height: 880)),
        ]
        // Two windows of one app with the same title, size and look, the second one marked:
        // the pair that only a window's number tells apart.
        if twins {
            windows = [
                ("Notes", "Shopping list", CGSize(width: 1100, height: 760)),
                ("Safari", "Timetable", CGSize(width: 1440, height: 900)),
                ("Safari", "Timetable", CGSize(width: 1440, height: 900)),
                ("Music", "Listen Now", CGSize(width: 1000, height: 640)),
            ]
        }
        var made: [SwitchEntry] = []
        for (index, window) in windows.enumerated() {
            // Safari is in /Applications as a link, and a link's icon carries an arrow.
            let path = ["/System/Applications/", "/Applications/"].map { $0 + window.app + ".app" }
                .first { FileManager.default.fileExists(atPath: $0) } ?? ""
            let icon = NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path)
            let look = twins && index == 2 ? 1 : index
            made.append(SwitchEntry(
                id: "w" + String(index), windowID: CGWindowID(index + 1), pid: pid_t(index + 1), appName: window.app,
                icon: icon, title: window.title, frame: CGRect(origin: .zero, size: window.size),
                image: pictures ? Self.demoPicture(window.size, hue: CGFloat(look) / CGFloat(windows.count), light: look % 3 != 1) : nil
            ))
        }
        made.append(SwitchEntry(
            id: "a99", windowID: nil, pid: 99, appName: "Finder",
            icon: NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app"), title: "", frame: .zero
        ))
        entries = made
        selection = twins ? 2 : 1
        area = CGRect(x: 0, y: 0, width: 1280, height: 800)
        layout = SwitchLayout.make(made, screen: area.size)
        picturesOff = !pictures
        shown = true
    }

    private static func demoPicture(_ size: CGSize, hue: CGFloat, light: Bool) -> CGImage? {
        let small = CGSize(width: size.width / 3, height: size.height / 3)
        let image = NSImage(size: small, flipped: true) { rect in
            (light ? NSColor(white: 0.97, alpha: 1) : NSColor(hue: hue, saturation: 0.3, brightness: 0.17, alpha: 1)).setFill()
            rect.fill()
            NSColor(hue: hue, saturation: light ? 0.16 : 0.4, brightness: light ? 0.9 : 0.26, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: rect.width * 0.26, height: rect.height).fill()
            NSColor(hue: hue, saturation: 0.62, brightness: 0.82, alpha: 1).setFill()
            NSRect(x: rect.width * 0.32, y: 26, width: rect.width * 0.36, height: 12).fill()
            (light ? NSColor(white: 0, alpha: 0.16) : NSColor(white: 1, alpha: 0.2)).setFill()
            var y: CGFloat = 54
            var line = 0
            while y < rect.height - 16 {
                NSRect(x: rect.width * 0.32, y: y, width: rect.width * (line % 3 == 2 ? 0.34 : 0.58), height: 6).fill()
                y += 18
                line += 1
            }
            return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}

// MARK: The key tap

/// Listens for ⌘ Tab ahead of the system. It runs on a thread of its own and decides with one
/// flag, so a key press never waits on Perch's main thread.
final class SwitcherTap: @unchecked Sendable {
    static let shared = SwitcherTap()

    private let lock = NSLock()
    private let tap = KeyTap(name: "perch.switcher", events: [.keyDown, .keyUp, .flagsChanged]) { type, event in
        SwitcherTap.shared.handle(type, event)
    }
    private var session = false
    /// Counts the sessions, so the controller can end the one it means and no other.
    private var number = 0
    /// Keys whose press was kept. Their release is kept too, and no other.
    private var swallowed = Set<Int64>()
    /// Where Q and W are on the keyboard in use.
    private var quitKey = Int64(kVK_ANSI_Q)
    private var closeKey = Int64(kVK_ANSI_W)

    private init() {
        tap.reset = { [unowned self] in self.closed() }
    }

    var running: Bool { tap.running }

    /// True from ⌘ Tab until ⌘ is let go. While it is, the tap keeps every key press.
    var active: Bool { lock.withLock { session } }

    /// Ends the session with that number, unless a newer one has begun since.
    func finish(_ id: Int) {
        lock.withLock {
            if number == id { session = false }
        }
    }

    @MainActor @discardableResult
    func start() -> Bool {
        guard !running else { return true }
        forget()
        followLayout()
        return tap.start()
    }

    /// Finds Q and W again. The keyboard layout is another one, or was never looked at.
    @MainActor
    func followLayout() {
        let quit = Int64(KeyNames.commandCode(for: "q") ?? UInt32(kVK_ANSI_Q))
        let close = Int64(KeyNames.commandCode(for: "w") ?? UInt32(kVK_ANSI_W))
        lock.withLock {
            quitKey = quit
            closeKey = close
        }
    }

    func stop() {
        tap.stop()
        forget()
    }

    private func forget() {
        lock.withLock {
            session = false
            swallowed = []
        }
    }

    /// The tap was closed under an open switcher: nobody would see ⌘ let go. A tap that only fell
    /// for a moment goes on where it was.
    private func closed() {
        guard !running else { return }
        if endSession() { send(.cancel) }
        forget()
    }

    /// Ends the session. True when there was one.
    private func endSession() -> Bool {
        lock.withLock {
            let was = session
            session = false
            return was
        }
    }

    private func send(_ action: WindowSwitcher.Action) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { WindowSwitcher.shared.receive(action) }
        }
    }

    /// True when the key press is the switcher's and must not reach the app in front.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .flagsChanged:
            if !event.flags.contains(.maskCommand), endSession() { send(.commit) }
            return false
        case .keyUp:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            return lock.withLock { swallowed.remove(code) != nil }
        case .keyDown:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            // A key held down comes again and again.
            let again = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            guard active else {
                // Return or Esc held a little too long after it ended the switcher is not for the app
                // that came to the front, where ⌘ Return may send something.
                if again, lock.withLock({ swallowed.contains(code) }) { return true }
                // A new press is no part of that. macOS keeps the release from Perch while a password
                // field has the keyboard, so the key may still be on the list.
                if !again { lock.withLock { _ = swallowed.remove(code) } }
                // Tab with ⌘, with or without Shift, and nothing else.
                guard code == 48, flags.contains(.maskCommand), !flags.contains(.maskControl), !flags.contains(.maskAlternate) else { return false }
                let id: Int = lock.withLock {
                    session = true
                    number += 1
                    swallowed = [code]
                    return number
                }
                send(.begin(backwards: flags.contains(.maskShift), session: id))
                return true
            }
            guard flags.contains(.maskCommand) else {
                // ⌘ went up without a word. Hand the keyboard back at once.
                if endSession() { send(.commit) }
                return false
            }
            let (quit, close) = lock.withLock {
                swallowed.insert(code)
                return (quitKey, closeKey)
            }
            // The selection may run along with a key that is held, but one press of Q or W ends one app
            // or window, not every one that slides into its place.
            if again, code == quit || code == close { return true }
            switch code {
            // First: on a Turkish keyboard W is the key that is ` in the US.
            case close: send(.closeWindow)
            case quit: send(.quitApp)
            case 48: send(.step(flags.contains(.maskShift) ? -1 : 1))
            case 50, 123: send(.step(-1))
            case 124: send(.step(1))
            case 125: send(.row(1))
            case 126: send(.row(-1))
            case 36, 76: if endSession() { send(.commit) }
            case 53: if endSession() { send(.cancel) }
            case 51: send(.erase)
            default:
                // Any other letter or digit narrows the list. W and Q stay Close and Quit.
                if let typed = Self.letter(event) { send(.type(typed)) }
            }
            return true
        default:
            return false
        }
    }
}

extension SwitcherTap {
    /// The letter, digit or space a key press types, or nil for any other key.
    fileprivate static func letter(_ event: CGEvent) -> String? {
        var length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
        guard length > 0 else { return nil }
        let text = String(utf16CodeUnits: chars, count: length)
        guard text.count == 1, let character = text.first, character.isLetter || character.isNumber || character == " " else { return nil }
        return text
    }
}

// MARK: Views

struct SwitcherView: View {
    @ObservedObject private var switcher = WindowSwitcher.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The mark is white: the film has no accent colour.
    private var mark: Color { Film.ink }

    var body: some View {
        let layout = switcher.layout
        let shape = Film.shape(Film.Radius.xl)
        ZStack(alignment: .topLeading) {
            // A rounded graphite pane with a hairline edge: no glass.
            shape
                .fill(Film.ground)
                .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1))

            if layout.cards.indices.contains(switcher.selection) {
                let card = layout.cards[switcher.selection]
                // The chosen card: a rounded plate with a 2 px white edge.
                let plate = Film.shape(Film.Radius.l)
                plate
                    .fill(Film.selected)
                    .overlay(plate.strokeBorder(mark, lineWidth: 2))
                    .frame(width: card.width + 16, height: card.height + 16)
                    .offset(x: card.minX - 8, y: card.minY - 8)
                    .animation(reduceMotion ? nil : Motion.snappy, value: switcher.selection)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            ForEach(Array(switcher.entries.enumerated()), id: \.element.id) { index, entry in
                if layout.cards.indices.contains(index) {
                    let card = layout.cards[index]
                    SwitcherCard(entry: entry, selected: index == switcher.selection, picture: layout.picture)
                        .frame(width: card.width, height: card.height)
                        .contentShape(Rectangle())
                        .onHoverAlways { if $0 { switcher.hover(index) } }
                        .onTapGesture { switcher.click(index) }
                        .offset(x: card.minX, y: card.minY)
                }
            }

            footer
                .frame(width: max(layout.size.width - SwitchLayout.pad * 2, 0), height: 12)
                .offset(x: SwitchLayout.pad, y: layout.size.height - SwitchLayout.pad - 12)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .opacity(switcher.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : Film.ease, value: switcher.shown)
        .environment(\.colorScheme, .dark)
    }

    private var footer: some View {
        HStack(spacing: 16) {
            if switcher.entries.indices.contains(switcher.selection) {
                Text(switcher.entries[switcher.selection].appName.uppercased())
                    .foregroundStyle(Film.ink)
                Text(String(switcher.selection + 1) + "/" + String(switcher.entries.count))
            }
            Spacer(minLength: 12)
            if !switcher.filter.isEmpty {
                HStack(spacing: 5) {
                    Text("FILTER")
                    Text(switcher.filter.uppercased()).foregroundStyle(mark)
                }
                hint("⌫", "ERASE")
            } else if switcher.picturesOff {
                Text("PICTURES NEED SCREEN RECORDING")
            } else {
                hint("TAB", "NEXT")
                hint("\u{60}", "BACK")
                hint("W", "CLOSE")
                hint("Q", "QUIT")
                hint("A–Z", "FILTER")
            }
        }
        .font(Film.labelFont)
        .tracking(Film.labelTracking)
        .foregroundStyle(Film.label)
        .lineLimit(1)
        .accessibilityHidden(true)
    }

    private func hint(_ key: String, _ verb: String) -> some View {
        HStack(spacing: 5) {
            Text(key).foregroundStyle(Film.ink)
            Text(verb)
        }
    }
}

private struct SwitcherCard: View {
    let entry: SwitchEntry
    let selected: Bool
    let picture: CGFloat

    var body: some View {
        // The picture of a window: a thumbnail's corner, inside the plate of the chosen card.
        let corner = Film.shape(Film.Radius.s)
        VStack(spacing: 8) {
            ZStack {
                if let image = entry.image {
                    Image(decorative: image, scale: 2)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(corner)
                        .overlay(corner.strokeBorder(Film.hairline, lineWidth: 1))
                } else {
                    if entry.isWindow {
                        corner.fill(Film.raised)
                        corner.strokeBorder(Film.hairline, lineWidth: 1)
                    }
                    Image(nsImage: entry.icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: (picture * 0.56).rounded(), height: (picture * 0.56).rounded())
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: picture)
            .overlay(alignment: .bottomTrailing) {
                // Whose window it is, once the picture has taken the place of the icon.
                if entry.image != nil {
                    let side: CGFloat = picture >= 128 ? 28 : 22
                    Image(nsImage: entry.icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: side, height: side)
                        .offset(x: 5, y: 5)
                }
            }
            Text(entry.label)
                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Film.ink : Film.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity)
                .frame(height: 18)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.title.isEmpty ? entry.appName : entry.appName + ", " + entry.title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}
