import AppKit
import ApplicationServices
import Carbon.HIToolbox

// Finder, closer to what people expect of it. Every key change lives on one key tap that acts
// only while Finder is in front: cut and paste (FinderCut), Return opens, Delete moves to the
// Trash or goes back, Esc goes up a folder, ⌘V with a picture or text makes a file, ⇧⌘T reopens
// a closed window and ⌘Q closes the windows. The same tap sees a middle click on the sidebar.
// Before a key is changed, the focus is checked: in a text field (a rename, the search field),
// in a Quick Look panel or a sheet, and during a drag, every key stays Finder's own.

final class FinderKeys: @unchecked Sendable {
    static let shared = FinderKeys()
    static let finder = "com.apple.finder"

    struct Config: Equatable {
        var cut = false
        var returnOpens = false
        var deleteTrash = false
        var deleteBack = false
        var escUp = false
        var pasteAsFile = false
        var reopenTab = false
        var quitCloses = false
        var middleClick = false
        var keyV = Int64(kVK_ANSI_V)
        var keyT = Int64(kVK_ANSI_T)
        var keyQ = Int64(kVK_ANSI_Q)
        var keyBack = Int64(kVK_ANSI_LeftBracket)

        var keys: Bool { cut || returnOpens || deleteTrash || deleteBack || escUp || pasteAsFile || reopenTab || quitCloses }
        var any: Bool { keys || middleClick }

        var events: [CGEventType] {
            var list: [CGEventType] = []
            if keys { list += [.keyDown, .keyUp] }
            if middleClick { list += [.otherMouseDown, .otherMouseUp] }
            return list
        }
    }

    private let lock = NSLock()
    private var config = Config()
    private var covered = false
    private let tapSlot = KeyTapSlot()
    /// Keys whose press was kept from Finder, so their release is kept too. Tap thread only.
    private var kept = Set<Int64>()
    private var keptButton = false

    private init() {}

    var running: Bool { tapSlot.running }

    /// True while the notch panel is open over Finder. Esc closes that, and goes up a folder after it.
    var panelOpen: Bool {
        get { lock.withLock { covered } }
        set { lock.withLock { covered = newValue } }
    }

    @MainActor
    func apply() {
        let prefs = ToolPrefs.shared
        var made = Config()
        made.cut = FinderCut.shared.active
        if Tools.running {
            made.returnOpens = prefs.finderReturnOpens
            made.deleteTrash = prefs.finderDeleteTrash
            made.deleteBack = prefs.finderDeleteBack && !prefs.finderDeleteTrash
            made.escUp = prefs.finderEscUp
            made.pasteAsFile = prefs.finderPasteAsFile
            made.reopenTab = prefs.finderReopenTab
            made.quitCloses = prefs.finderQuitCloses
            made.middleClick = prefs.finderMiddleClick
        }
        made.keyV = KeyNames.code(for: "v").map { Int64($0) } ?? Int64(kVK_ANSI_V)
        made.keyT = KeyNames.code(for: "t").map { Int64($0) } ?? Int64(kVK_ANSI_T)
        made.keyQ = KeyNames.code(for: "q").map { Int64($0) } ?? Int64(kVK_ANSI_Q)
        made.keyBack = KeyNames.code(for: "[").map { Int64($0) } ?? Int64(kVK_ANSI_LeftBracket)
        let wanted = made.any && AX.trusted
        lock.withLock { config = wanted ? made : Config() }
        tapSlot.apply(wanted: wanted, events: made.events, name: "perch.finder",
                      handle: { [unowned self] type, event in self.handle(type, event) },
                      reset: { [unowned self] in
                          self.kept.removeAll()
                          self.keptButton = false
                          FinderCut.shared.forgetKeys()
                      })
    }

    // MARK: The handler (on the tap's thread). True keeps the event from Finder.

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if Synthetic.isOurs(event) { return false }
        let now = lock.withLock { config }
        if type == .otherMouseDown || type == .otherMouseUp { return middle(type == .otherMouseDown, event, now) }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyUp {
            if kept.remove(code) != nil { return true }
            if now.cut { FinderCut.shared.handle(type, event) }
            return false
        }
        guard type == .keyDown else { return false }
        // The open switcher takes every key: Q there quits the marked app, and Finder keeps its windows.
        if SwitcherTap.shared.active { return false }
        if FrontApp.shared.is_(Self.finder), let keep = remap(code, event, now) { return keep }
        if now.cut { FinderCut.shared.handle(type, event) }
        return false
    }

    /// Nil when the key is not one of the changed ones, or Finder should have it as it is.
    private func remap(_ code: Int64, _ event: CGEvent, _ now: Config) -> Bool? {
        let held = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let enter = code == Int64(kVK_Return) || code == Int64(kVK_ANSI_KeypadEnter)

        if now.returnOpens, enter {
            if held == .maskShift {
                guard ordinary() else { return nil }
                // ⇧Return is the Return of before: rename.
                event.flags.remove(.maskShift)
                return false
            }
            guard held.isEmpty, ordinary() else { return nil }
            return take(code, repeated) { Synthetic.press(CGKeyCode(kVK_DownArrow), flags: .maskCommand) }
        }
        if code == Int64(kVK_Delete), held.isEmpty, now.deleteTrash || now.deleteBack {
            guard ordinary() else { return nil }
            let back = CGKeyCode(now.keyBack)
            return take(code, repeated) {
                if now.deleteTrash {
                    Synthetic.press(CGKeyCode(kVK_Delete), flags: .maskCommand)
                } else {
                    Synthetic.press(back, flags: .maskCommand)
                }
            }
        }
        if now.escUp, code == Int64(kVK_Escape), held.isEmpty {
            guard !panelOpen, ordinary() else { return nil }
            return take(code, repeated) { Synthetic.press(CGKeyCode(kVK_UpArrow), flags: .maskCommand) }
        }
        if now.pasteAsFile, code == now.keyV, held == .maskCommand {
            guard !FocusCheck.typing(), let kind = PastedFile.kind() else { return nil }
            return take(code, repeated) {
                DispatchQueue.main.async { MainActor.assumeIsolated { FinderExtras.pasteAsFile(kind) } }
            }
        }
        if now.reopenTab, code == now.keyT, held == [.maskCommand, .maskShift] {
            guard !FocusCheck.typing() else { return nil }
            return take(code, repeated) {
                DispatchQueue.main.async { MainActor.assumeIsolated { FinderWindows.shared.reopen() } }
            }
        }
        if now.quitCloses, code == now.keyQ, held == .maskCommand {
            return take(code, repeated) {
                DispatchQueue.main.async { MainActor.assumeIsolated { FinderExtras.closeAll() } }
            }
        }
        return nil
    }

    /// True when Finder shows plain files with nothing else taking the keys.
    private func ordinary() -> Bool {
        !FocusCheck.dragging && !FocusCheck.typing() && !FocusCheck.panelInFront(FrontApp.shared.pid)
    }

    /// Keeps a press and its release from Finder, and does the action once, after the tap returns.
    private func take(_ code: Int64, _ repeated: Bool, _ action: @escaping @Sendable () -> Void) -> Bool {
        kept.insert(code)
        if !repeated { DispatchQueue.global(qos: .userInteractive).async(execute: action) }
        return true
    }

    // MARK: Middle click on the sidebar

    private func middle(_ down: Bool, _ event: CGEvent, _ now: Config) -> Bool {
        guard event.getIntegerValueField(.mouseEventButtonNumber) == 2 else { return false }
        if !down {
            let was = keptButton
            keptButton = false
            return was
        }
        guard now.middleClick, Self.sidebarItem(at: event.location) else { return false }
        keptButton = true
        let point = event.location
        // A ⌘-click on a sidebar item opens it in a new tab.
        DispatchQueue.global(qos: .userInteractive).async {
            let source = Synthetic.source()
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                guard let click = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { continue }
                click.flags = .maskCommand
                click.post(tap: .cgSessionEventTap)
            }
        }
        return true
    }

    /// True when the point is on an item of the sidebar of a Finder window.
    private static func sidebarItem(at point: CGPoint) -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, var element = hit else { return false }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == finder else { return false }
        var sawRow = false
        for _ in 0..<8 {
            let role = AppWindows.text(element, kAXRoleAttribute)
            if role == kAXRowRole { sawRow = true }
            if role == kAXOutlineRole {
                guard sawRow else { return false }
                if (AppWindows.text(element, kAXDescriptionAttribute) ?? "").lowercased().contains("sidebar") { return true }
                // In other languages the name differs: the sidebar is the narrow list at the left of the window.
                guard let frame = AXWindow.frame(element), let window = AppWindows.element(element, kAXWindowAttribute), let whole = AXWindow.frame(window) else { return false }
                return frame.width < 320 && frame.minX - whole.minX < 40
            }
            guard let parent = AppWindows.element(element, kAXParentAttribute) else { return false }
            element = parent
        }
        return false
    }
}

/// What ⌘V in Finder can turn into a file.
enum PastedFile {
    enum Kind: Sendable { case image, text }

    /// Nil while there are files on the clipboard, which ⌘V pastes the usual way.
    static func kind() -> Kind? {
        let board = NSPasteboard.general
        let types = board.types ?? []
        guard !types.contains(.fileURL) else { return nil }
        if types.contains(.png) || types.contains(.tiff) { return .image }
        if types.contains(.string) { return .text }
        return nil
    }
}

// MARK: Commands and keys

@MainActor
enum FinderExtras {
    static func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("finderVisor", title: "Show or Hide Finder", on: prefs.finderVisor) { toggleApp(FinderKeys.finder) }
        Tools.bind("terminalVisor", title: "Show or Hide Terminal", on: prefs.terminalVisor) { toggleApp(ToolPrefs.shared.terminalApp) }
        Tools.bind("invert", title: "Invert Selection in Finder", on: prefs.finderInvert) { invertSelection() }
        Tools.bind("moveTo", title: "Move Finder Selection To…", on: prefs.finderMoveCopy) { moveOrCopy(copy: false) }
        Tools.bind("copyTo", title: "Copy Finder Selection To…", on: prefs.finderMoveCopy) { moveOrCopy(copy: true) }
        Tools.bind("fitColumns", title: "Fit Finder Columns", on: prefs.finderFitColumns) { ColumnFitter.fit() }
        FrontApp.shared.watch("finderNewWindow", prefs.finderNewWindow && Tools.running) { app, _ in
            guard app.bundleIdentifier == FinderKeys.finder else { return }
            // A click on the desktop or on a dock icon also brings Finder forward. The dock opens
            // a window by itself, and a click on the desktop should not, so clicks are left alone.
            let state = CGEventSourceStateID.combinedSessionState
            guard CGEventSource.secondsSinceLastEventType(state, eventType: .leftMouseDown) > 0.6 else { return }
            ensureWindow()
        }
        FinderWindows.shared.apply()
    }

    static let commands: [QuickCommand] = [
        QuickCommand(id: "finderInvert", title: "Invert Selection in Finder", symbol: "checklist", keywords: ["invert", "selection", "finder", "select"]) { invertSelection() },
        QuickCommand(id: "finderMoveTo", title: "Move Finder Selection To…", symbol: "folder.badge.plus", keywords: ["move", "selection", "finder", "folder"]) { moveOrCopy(copy: false) },
        QuickCommand(id: "finderCopyTo", title: "Copy Finder Selection To…", symbol: "doc.on.doc.fill", keywords: ["copy", "selection", "finder", "folder"]) { moveOrCopy(copy: true) },
        QuickCommand(id: "finderReopen", title: "Reopen Closed Finder Window", symbol: "arrow.uturn.backward.circle.fill", keywords: ["reopen", "finder", "window", "tab", "closed"]) { FinderWindows.shared.reopen() },
        QuickCommand(id: "finderFit", title: "Fit Finder Columns", symbol: "rectangle.split.3x1.fill", keywords: ["fit", "columns", "finder", "width"]) { ColumnFitter.fit() },
    ]

    // MARK: Show and hide an app

    /// Brings the app forward, or hides it when it is already in front. Opens it when it is not open.
    static func toggleApp(_ id: String) {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
                Tweaks.say("exclamationmark.triangle.fill", "That app is not on this Mac", id)
                return
            }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
            return
        }
        if app.isActive {
            app.hide()
            return
        }
        app.unhide()
        if AX.trusted { AX.bringToFront(pid: app.processIdentifier) } else { app.activate(options: [.activateAllWindows]) }
        if id == FinderKeys.finder { ensureWindow() }
    }

    static func ensureWindow() {
        TweakScript.run("tell application \"Finder\"\nif (count of Finder windows) = 0 then make new Finder window\nactivate\nend tell")
    }

    static func closeAll() {
        TweakScript.run("tell application \"Finder\" to close every window", failure: "Could not close the windows")
    }

    // MARK: Selection

    private static let selectionScript = """
    tell application "Finder"
        set out to ""
        repeat with one in (selection as alias list)
            set out to out & POSIX path of one & "//" & linefeed & "//"
        end repeat
        return out
    end tell
    """

    /// The paths in that answer. A name can have a line break in it, but no path has two slashes in
    /// a row, so those around the break tell where one path ends.
    nonisolated static func selected(_ answer: String) -> [URL] {
        answer.components(separatedBy: "//\n//").filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0) }
    }

    static func invertSelection() {
        let source = """
        tell application "Finder"
            if (count of Finder windows) = 0 then return
            set chosen to selection as alias list
            set others to {}
            repeat with one in (every item of (target of front Finder window) as alias list)
                if chosen does not contain (contents of one) then set end of others to (contents of one)
            end repeat
            select others
        end tell
        """
        TweakScript.run(source, failure: "Could not change the selection")
    }

    static func moveOrCopy(copy: Bool) {
        TweakScript.run(selectionScript, failure: "Could not read the selection") { answer in
            let items = selected(answer ?? "")
            guard !items.isEmpty else {
                if answer != nil { Tweaks.say("folder", "Nothing is selected in Finder") }
                return
            }
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = copy ? "Copy Here" : "Move Here"
            panel.message = (copy ? "Copy " : "Move ") + (items.count == 1 ? items[0].lastPathComponent : String(items.count) + " items")
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let folder = panel.url else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                let said = FolderMove.run(items, to: folder, copy: copy).said
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { Tweaks.say(copy ? "doc.on.doc.fill" : "folder.fill", said.title, said.detail) }
                }
            }
        }
    }

    /// The same address, or with a number after the name when something is already there.
    nonisolated static func free(_ url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else { return url }
        let folder = url.deletingLastPathComponent()
        let ending = url.pathExtension
        let name = url.deletingPathExtension().lastPathComponent
        for number in 2..<1000 {
            let next = folder.appendingPathComponent(name + " " + String(number) + (ending.isEmpty ? "" : "." + ending))
            if !FileManager.default.fileExists(atPath: next.path) { return next }
        }
        return folder.appendingPathComponent(name + " " + UUID().uuidString.prefix(6) + (ending.isEmpty ? "" : "." + ending))
    }

    // MARK: Paste as a file

    static func pasteAsFile(_ kind: PastedFile.Kind) {
        let board = NSPasteboard.general
        var data: Data?
        var name = "Pasted Text.txt"
        switch kind {
        case .image:
            if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) {
                data = bitmap.representation(using: .png, properties: [:])
            }
            name = "Pasted Image.png"
        case .text:
            let text = board.string(forType: .string) ?? ""
            data = Data(text.utf8)
            if looksLikeMarkdown(text) { name = "Pasted Text.md" }
        }
        guard let data else { return }
        TweakScript.run("tell application \"Finder\" to return POSIX path of (insertion location as alias)", failure: "Could not find Finder's folder") { answer in
            guard let path = answer?.trimmingCharacters(in: .whitespacesAndNewlines), path.hasPrefix("/") else { return }
            let url = free(URL(fileURLWithPath: path).appendingPathComponent(name))
            do {
                try data.write(to: url, options: .withoutOverwriting)
            } catch {
                Tweaks.say("exclamationmark.triangle.fill", "Could not make the file", "Perch cannot write to " + URL(fileURLWithPath: path).lastPathComponent)
                return
            }
            TweakScript.run("tell application \"Finder\" to select (POSIX file " + TweakScript.quoted(url.path) + " as alias)")
        }
    }

    private static func looksLikeMarkdown(_ text: String) -> Bool {
        let lines = text.split(whereSeparator: \.isNewline).prefix(40)
        return lines.contains { $0.hasPrefix("# ") || $0.hasPrefix("## ") || $0.hasPrefix("- ") || $0.hasPrefix("* ") || $0.hasPrefix("```") } || text.contains("](")
    }
}

// MARK: Move to and copy to

/// Items on their way to a folder, and what came of it.
struct FolderMove {
    /// A folder does not go into itself or into a folder inside it: a copy would find its own copy in
    /// there and copy that too, over and over. An item moved to the folder it is in stays as it is.
    enum Way: Equatable { case goes, stays, inside }

    let copy: Bool
    let folder: String
    var done = 0
    var failed = 0
    /// The names of the items that were left alone, by the reason.
    var inside: [String] = []
    var stayed: [String] = []

    static func run(_ items: [URL], to folder: URL, copy: Bool) -> FolderMove {
        var result = FolderMove(copy: copy, folder: folder.lastPathComponent)
        for item in items {
            switch way(of: item, to: folder, copy: copy) {
            case .inside: result.inside.append(item.lastPathComponent)
            case .stays: result.stayed.append(item.lastPathComponent)
            case .goes:
                let target = FinderExtras.free(folder.appendingPathComponent(item.lastPathComponent))
                do {
                    if copy { try FileManager.default.copyItem(at: item, to: target) } else { try FileManager.default.moveItem(at: item, to: target) }
                    result.done += 1
                } catch {
                    result.failed += 1
                }
            }
        }
        return result
    }

    static func way(of item: URL, to folder: URL, copy: Bool) -> Way {
        if let own = Spot(item.path, link: true), own.folder {
            // From the folder up to the top of the disk, along where it really is.
            var path = folder.path
            if let real = realpath(folder.path, nil) {
                path = String(cString: real)
                free(real)
            }
            while true {
                if Spot(path) == own { return .inside }
                let up = (path as NSString).deletingLastPathComponent
                if up == path || up.isEmpty { break }
                path = up
            }
        }
        if !copy, let here = Spot(item.deletingLastPathComponent().path), here == Spot(folder.path) { return .stays }
        return .goes
    }

    /// A file or folder as the disk knows it. One folder has many paths: in capitals, through a link,
    /// with /private in front. Its number on its disk is always the same.
    struct Spot: Equatable {
        let disk: Int64
        let number: UInt64
        let folder: Bool

        /// `link`: a link counts as itself, not as what it leads to.
        init?(_ path: String, link: Bool = false) {
            var info = stat()
            guard (link ? lstat(path, &info) : stat(path, &info)) == 0 else { return nil }
            disk = Int64(info.st_dev)
            number = UInt64(info.st_ino)
            folder = info.st_mode & S_IFMT == S_IFDIR
        }
    }

    /// What the notice says after it. A name comes last, so a long one takes none of the words away.
    var said: (title: String, detail: String) {
        var notes: [String] = []
        if inside.count == 1 { notes.append("Cannot go into itself: " + inside[0]) } else if inside.count > 1 { notes.append(String(inside.count) + " folders cannot go into themselves") }
        if stayed.count == 1 { notes.append("Already there: " + stayed[0]) } else if stayed.count > 1 { notes.append(String(stayed.count) + " are already there") }
        if failed > 0 { notes.append(String(failed) + " could not be reached") }
        let title = done == 0 ? (copy ? "Nothing was copied" : "Nothing was moved") : (copy ? "Copied " : "Moved ") + String(done) + (done == 1 ? " item" : " items")
        // The line has room for one reason. With more of them it says how many stayed behind.
        if notes.count > 1 { return (title, String(inside.count + stayed.count + failed) + (done == 0 ? " items" : " others") + (copy ? " were not copied" : " were not moved")) }
        return (title, notes.first ?? folder)
    }
}

// MARK: Closed windows

/// What a Finder window shows: a folder, or a place of Finder's own such as Recents or AirDrop.
struct FinderPlace {
    let path: String
    /// Finder's own places are small apps inside of Finder. Opening one brings up its window.
    let own: Bool
    private let spot: FolderMove.Spot?
    private let born: Int?

    init(folder: String) {
        path = folder
        own = false
        spot = FolderMove.Spot(folder)
        born = Self.birth(folder)
    }

    /// Nil for a window without a place to go back to: a search, a server that is gone.
    init?(named name: String) {
        guard let app = Self.owned[Self.spaced(name)] else { return nil }
        path = app
        own = true
        spot = nil
        born = nil
    }

    /// The apps of Finder's own places, by the name their window has.
    private static let owned: [String: String] = {
        let folder = "/System/Library/CoreServices/Finder.app/Contents/Applications/"
        let apps = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }
        var named: [String: String] = [:]
        for app in apps {
            let name = FileManager.default.displayName(atPath: folder + app)
            named[spaced(name.hasSuffix(".app") ? String(name.dropLast(4)) : name)] = folder + app
        }
        // The window of the computer has the name of this Mac.
        if apps.contains("Computer.app"), let mac = Host.current().localizedName { named[spaced(mac)] = folder + "Computer.app" }
        return named
    }()

    /// Finder writes iCloud Drive with a space that does not break.
    private static func spaced(_ name: String) -> String { name.replacingOccurrences(of: "\u{a0}", with: " ") }

    /// When a folder was made, in billionths of a second.
    private static func birth(_ path: String) -> Int? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        return info.st_birthtimespec.tv_sec &* 1_000_000_000 &+ info.st_birthtimespec.tv_nsec
    }

    /// Where it is now. A folder with another name or in another place is found by its number on the
    /// disk. Nil when it is gone or in the Trash. Asks the disk, and a server can take long to answer.
    var now: String? {
        if own || FolderMove.Spot(path)?.folder == true { return path }
        guard let spot else { return nil }
        let numbered = URL(fileURLWithPath: "/.vol/" + String(spot.disk) + "/" + String(spot.number))
        guard let moved = (try? numbered.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath, !moved.contains("/.Trash") else { return nil }
        // The next disk can get the number of one that was ejected, and its folders the same numbers.
        return Self.birth(moved) == born ? moved : nil
    }
}

/// The windows Finder has open and what the closed ones showed, the last one at the end.
struct FinderWindowList {
    struct Window {
        let id: String
        var place: FinderPlace?
    }

    private(set) var open: [Window] = []
    private(set) var closed: [FinderPlace] = []

    /// Asks Finder for its windows, front to back. A tab is a window here. "get" makes a list of them
    /// first: without it Finder does not know the windows the loop asks it about, one by one.
    static let script = """
    tell application "Finder"
        set out to ""
        repeat with one in (get every Finder window)
            try
                set entry to "" & (id of one) & ":"
                try
                    set entry to entry & (POSIX path of ((target of one) as alias))
                on error
                    set entry to entry & "?" & (name of one)
                end try
                set out to out & entry & "//" & linefeed & "//"
            end try
        end repeat
        return out
    end tell
    """

    /// The windows in that answer. As with the selection, no path has two slashes in a row.
    static func read(_ answer: String) -> [Window] {
        answer.components(separatedBy: "//\n//").compactMap { part in
            guard let colon = part.firstIndex(of: ":") else { return nil }
            let shown = part[part.index(after: colon)...]
            let place = shown.hasPrefix("/") ? FinderPlace(folder: String(shown)) : FinderPlace(named: String(shown.dropFirst()))
            return Window(id: String(part[..<colon]), place: place)
        }
    }

    mutating func saw(_ now: [Window]) {
        let there = Set(now.map(\.id))
        // Several at once are noted from front to back, the order in which ⌘W closes them.
        for window in open where !there.contains(window.id) {
            guard let place = window.place else { continue }
            closed.removeAll { $0.path == place.path }
            closed.append(place)
        }
        if closed.count > 20 { closed.removeFirst(closed.count - 20) }
        // A window that searches keeps the folder it showed before.
        let before = open
        open = now.map { window in Window(id: window.id, place: window.place ?? before.first { $0.id == window.id }?.place) }
    }

    /// The place of the last closed window. It leaves the list.
    mutating func last() -> FinderPlace? { closed.popLast() }

    /// Finder starts again or is not followed any more: the windows it had are not closed ones.
    mutating func startAgain() { open = [] }
}

/// Remembers what Finder's windows show, so ⇧⌘T can open a closed one again. Finder says through
/// Accessibility when its windows change, and then what they show is read through its scripting.
private func finderWindowEvent(observer: AXObserver, element: AXUIElement, notification: CFString, refcon: UnsafeMutableRawPointer?) {
    let name = notification as String
    MainActor.assumeIsolated { FinderWindows.shared.noticed(name, element) }
}

@MainActor
final class FinderWindows {
    static let shared = FinderWindows()
    private var observer: AXObserver?
    private var pid: pid_t = 0
    private var list = FinderWindowList()
    /// The windows whose end is waited for.
    private var windows: [AXUIElement] = []
    /// True while the windows are read for ⇧⌘T, not only their columns fitted.
    private var reading = false
    private var pending = false
    private var fits = false

    private init() {}

    private var wanted: Bool {
        let prefs = ToolPrefs.shared
        return Tools.running && AX.trusted && (prefs.finderReopenTab || (prefs.finderFitColumns && prefs.finderFitAuto))
    }

    func apply() {
        FrontApp.shared.watch("finderWindows", wanted) { app, _ in
            guard app.bundleIdentifier == FinderKeys.finder else { return }
            FinderWindows.shared.attach()
        }
        if wanted { attach() } else { detach() }
        let reads = wanted && ToolPrefs.shared.finderReopenTab
        guard reads != reading else { return }
        reading = reads
        list = FinderWindowList()
        // The windows that are open already.
        if reads { changed(fit: false) }
    }

    private func attach() {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: FinderKeys.finder).first else { return detach() }
        guard observer == nil || finder.processIdentifier != pid else { return }
        detach()
        var made: AXObserver?
        guard AXObserverCreate(finder.processIdentifier, finderWindowEvent, &made) == .success, let made else { return }
        let element = AXUIElementCreateApplication(finder.processIdentifier)
        for name in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXTitleChangedNotification, kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(made, element, name as CFString, nil)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .defaultMode)
        observer = made
        pid = finder.processIdentifier
        for window in AppWindows.list(pid) { waitForEnd(of: window) }
        changed()
    }

    private func detach() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode) }
        observer = nil
        pid = 0
        windows = []
        list.startAgain()
    }

    fileprivate func noticed(_ name: String, _ element: AXUIElement) {
        if name == kAXWindowCreatedNotification { waitForEnd(of: element) }
        guard name == kAXUIElementDestroyedNotification else { return changed() }
        // All that is in a window ends with the same notice. Only the window itself counts, and for one
        // that closes behind another there is no other notice.
        guard let index = windows.firstIndex(where: { CFEqual($0, element) }) else { return }
        windows.remove(at: index)
        changed(fit: false)
    }

    private func waitForEnd(of window: AXUIElement) {
        guard let observer else { return }
        AXObserverAddNotification(observer, window, kAXUIElementDestroyedNotification as CFString, nil)
        windows.append(window)
    }

    private func changed(fit: Bool = true) {
        if fit { fits = true }
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            MainActor.assumeIsolated { FinderWindows.shared.sample() }
        }
    }

    private func sample() {
        pending = false
        let prefs = ToolPrefs.shared
        if fits, prefs.finderFitColumns, prefs.finderFitAuto, FrontApp.shared.is_(FinderKeys.finder), !FocusCheck.dragging { ColumnFitter.fit(quiet: true) }
        fits = false
        // To ask a Finder that somebody quit would open it again.
        let there = NSRunningApplication.runningApplications(withBundleIdentifier: FinderKeys.finder).contains { $0.processIdentifier == pid }
        if reading, there { read() }
    }

    /// Reads what the windows show. Says false when Finder did not answer.
    private func read(_ done: @escaping @MainActor (Bool) -> Void = { _ in }) {
        let finder = pid
        MediaController.scriptQueue.async {
            let windows = MediaController.runScript(FinderWindowList.script).map(FinderWindowList.read)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let shared = FinderWindows.shared
                    if let windows, shared.reading, shared.pid == finder { shared.list.saw(windows) }
                    done(windows != nil)
                }
            }
        }
    }

    func reopen() {
        guard reading else {
            Tweaks.say("macwindow", "Reopening needs Accessibility", "Allow Perch in Settings, Finder")
            return
        }
        attach()
        // Once more right now: a window can have closed a moment ago, or on another Space without a word.
        read { answered in
            guard answered else {
                Tweaks.say("exclamationmark.triangle.fill", "Could not ask Finder", "Allow Automation in System Settings")
                return
            }
            FinderWindows.shared.openLast()
        }
    }

    /// Opens the last closed window, or the one before it when its folder is gone.
    private func openLast() {
        guard let place = list.last() else {
            Tweaks.say("macwindow", "No closed window to reopen")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let path = place.now
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let path else { return FinderWindows.shared.openLast() }
                    let file = "(POSIX file " + TweakScript.quoted(path) + " as alias)"
                    TweakScript.run("tell application \"Finder\"\nactivate\n" + (place.own ? "open " : "make new Finder window to ") + file + "\nend tell", failure: "Could not open the window")
                }
            }
        }
    }
}

// MARK: Column widths

/// Fits the columns of Finder's column view to the names in them. Finder does this itself on an
/// ⌥ double click at the foot of a column divider, so that is the click made here, and the
/// pointer is put back where it was. Experimental: it depends on how Finder draws its columns.
@MainActor
enum ColumnFitter {
    static func fit(quiet: Bool = false) {
        guard AX.trusted, let finder = NSRunningApplication.runningApplications(withBundleIdentifier: FinderKeys.finder).first else { return }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let window = AppWindows.element(app, kAXFocusedWindowAttribute), let browser = find(kAXBrowserRole, in: window, depth: 0) else {
            if !quiet { Tweaks.say("rectangle.split.3x1.fill", "No column view in front", "Switch Finder to columns first") }
            return
        }
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(browser, "AXColumns" as CFString, &ref) == .success, let columns = ref as? [AXUIElement],
              let first = columns.first, let frame = AXWindow.frame(first)
        else { return }
        let point = CGPoint(x: frame.maxX + 1, y: frame.maxY - 6)
        // The click is made only when Finder is what is under that point.
        var hit: AXUIElement?
        var owner: pid_t = 0
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success, let hit,
              AXUIElementGetPid(hit, &owner) == .success, owner == finder.processIdentifier
        else { return }
        let back = CGEvent(source: nil)?.location
        let source = Synthetic.source()
        for count in [1, 2] {
            for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                guard let click = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { continue }
                click.setIntegerValueField(.mouseEventClickState, value: Int64(count))
                click.flags = .maskAlternate
                click.post(tap: .cgSessionEventTap)
            }
        }
        if let back { CGWarpMouseCursorPosition(back) }
    }

    private static func find(_ role: String, in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 7 else { return nil }
        if AppWindows.text(element, kAXRoleAttribute) == role { return element }
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &ref) == .success, let children = ref as? [AXUIElement] else { return nil }
        for child in children {
            if let hit = find(role, in: child, depth: depth + 1) { return hit }
        }
        return nil
    }
}
