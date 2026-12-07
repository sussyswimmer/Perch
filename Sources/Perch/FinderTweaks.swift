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
    private var tap: KeyTap?
    private var tapEvents: [CGEventType] = []
    /// Keys whose press was kept from Finder, so their release is kept too. Tap thread only.
    private var kept = Set<Int64>()
    private var keptButton = false

    private init() {}

    var running: Bool { tap?.running ?? false }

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
        if wanted {
            if tap == nil || tapEvents != made.events {
                tap?.stop()
                tapEvents = made.events
                let new = KeyTap(name: "perch.finder", events: made.events) { [unowned self] type, event in self.handle(type, event) }
                new.reset = { [unowned self] in
                    self.kept.removeAll()
                    self.keptButton = false
                    FinderCut.shared.forgetKeys()
                }
                tap = new
            }
            tap?.start()
        } else {
            tap?.stop()
            tap = nil
            tapEvents = []
        }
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
            guard ordinary() else { return nil }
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
        SidebarSpacers.apply(prefs.finderSidebarSpacers && Tools.running)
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
        TweakScript.run("tell application \"Finder\" to close every window", failure: "Could not close Finder's windows")
    }

    // MARK: Selection

    private static let selectionScript = """
    tell application "Finder"
        set out to ""
        repeat with one in (selection as alias list)
            set out to out & POSIX path of one & linefeed
        end repeat
        return out
    end tell
    """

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
        TweakScript.run(source, failure: "Could not change Finder's selection")
    }

    static func moveOrCopy(copy: Bool) {
        TweakScript.run(selectionScript, failure: "Could not read Finder's selection") { answer in
            let paths = (answer ?? "").split(separator: "\n").map(String.init).filter { $0.hasPrefix("/") }
            guard !paths.isEmpty else {
                if answer != nil { Tweaks.say("folder", "Nothing is selected in Finder") }
                return
            }
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = copy ? "Copy Here" : "Move Here"
            panel.message = (copy ? "Copy " : "Move ") + (paths.count == 1 ? (paths[0] as NSString).lastPathComponent : String(paths.count) + " items")
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let folder = panel.url else { return }
            DispatchQueue.global(qos: .userInitiated).async {
                var failed = 0
                for path in paths {
                    let from = URL(fileURLWithPath: path)
                    let to = FinderExtras.free(folder.appendingPathComponent(from.lastPathComponent))
                    do {
                        if copy { try FileManager.default.copyItem(at: from, to: to) } else { try FileManager.default.moveItem(at: from, to: to) }
                    } catch {
                        failed += 1
                    }
                }
                let missed = failed
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        let done = paths.count - missed
                        Tweaks.say(copy ? "doc.on.doc.fill" : "folder.fill", (copy ? "Copied " : "Moved ") + String(done) + (done == 1 ? " item" : " items"), missed > 0 ? String(missed) + " could not be reached" : folder.lastPathComponent)
                    }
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

// MARK: Closed windows

/// Remembers the folders of Finder windows that close, so ⇧⌘T can open them again. Finder says
/// through Accessibility when its windows change, and then the folders are read through its
/// scripting.
private func finderWindowEvent(observer: AXObserver, element: AXUIElement, notification: CFString, refcon: UnsafeMutableRawPointer?) {
    MainActor.assumeIsolated { FinderWindows.shared.changed() }
}

@MainActor
final class FinderWindows {
    static let shared = FinderWindows()
    private var observer: AXObserver?
    private var pid: pid_t = 0
    private var known: [String: String] = [:]
    private var closed: [String] = []
    private var pending = false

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
    }

    private func attach() {
        guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: FinderKeys.finder).first else { return }
        guard observer == nil || finder.processIdentifier != pid else { return }
        detach()
        var made: AXObserver?
        guard AXObserverCreate(finder.processIdentifier, finderWindowEvent, &made) == .success, let made else { return }
        let element = AXUIElementCreateApplication(finder.processIdentifier)
        for name in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification, kAXTitleChangedNotification] {
            AXObserverAddNotification(made, element, name as CFString, nil)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .defaultMode)
        observer = made
        pid = finder.processIdentifier
        changed()
    }

    private func detach() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode) }
        observer = nil
        pid = 0
    }

    fileprivate func changed() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            MainActor.assumeIsolated { FinderWindows.shared.sample() }
        }
    }

    private func sample() {
        pending = false
        let prefs = ToolPrefs.shared
        if prefs.finderFitColumns, prefs.finderFitAuto, FrontApp.shared.is_(FinderKeys.finder), !FocusCheck.dragging { ColumnFitter.fit(quiet: true) }
        guard prefs.finderReopenTab else { return }
        let source = """
        tell application "Finder"
            set out to ""
            repeat with one in (every Finder window)
                try
                    set out to out & (id of one) & tab & (POSIX path of (target of one as alias)) & linefeed
                end try
            end repeat
            return out
        end tell
        """
        TweakScript.run(source) { answer in
            guard let answer else { return }
            var now: [String: String] = [:]
            for line in answer.split(separator: "\n") {
                let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
                if parts.count == 2 { now[parts[0]] = parts[1] }
            }
            let shared = FinderWindows.shared
            for (id, path) in shared.known where now[id] == nil {
                shared.closed.removeAll { $0 == path }
                shared.closed.append(path)
            }
            if shared.closed.count > 20 { shared.closed.removeFirst(shared.closed.count - 20) }
            shared.known = now
        }
    }

    func reopen() {
        while let path = closed.popLast() {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            TweakScript.run("tell application \"Finder\"\nactivate\nmake new Finder window to (POSIX file " + TweakScript.quoted(path) + " as alias)\nend tell", failure: "Could not open the window")
            return
        }
        Tweaks.say("macwindow", "No closed Finder window to reopen")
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

// MARK: Sidebar spacers

/// Gaps between the favorites of Finder's sidebar: empty folders with blank names, kept in
/// Perch's folder and added to the end of Favorites, where they can be dragged into place. The
/// sidebar list has only an old interface left, looked up by name. Experimental: if this macOS
/// refuses, the folders are shown so they can be dragged into the sidebar by hand.
@MainActor
enum SidebarSpacers {
    private typealias Create = @convention(c) (CFAllocator?, CFString, CFTypeRef?) -> Unmanaged<CFTypeRef>?
    private typealias Insert = @convention(c) (CFTypeRef, CFTypeRef, CFString?, OpaquePointer?, CFURL, CFDictionary?, CFArray?) -> Unmanaged<CFTypeRef>?
    private typealias Snapshot = @convention(c) (CFTypeRef, UnsafeMutablePointer<UInt32>?) -> Unmanaged<CFArray>?
    private typealias Resolve = @convention(c) (CFTypeRef, UInt32, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
    private typealias Remove = @convention(c) (CFTypeRef, CFTypeRef) -> Int32

    private static let handle = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices", RTLD_NOW)
    private static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        guard let handle, let found = dlsym(handle, name) else { return nil }
        return unsafeBitCast(found, to: type)
    }

    static var folder: URL { LayoutStore.directory.appendingPathComponent("Spacers", isDirectory: true) }

    static func apply(_ on: Bool) {
        let wanted = on ? max(1, min(6, Int(ToolPrefs.shared.finderSpacerCount))) : 0
        let added = UserDefaults.standard.integer(forKey: "finder.spacersAdded")
        guard wanted != added else { return }
        removeAll()
        UserDefaults.standard.set(0, forKey: "finder.spacersAdded")
        guard wanted > 0 else { return }
        add(wanted)
    }

    private static func list() -> CFTypeRef? {
        guard let create = symbol("LSSharedFileListCreate", Create.self), let kind = dlsym(handle, "kLSSharedFileListFavoriteItems") else { return nil }
        let name = UnsafeRawPointer(kind).load(as: CFString.self)
        return create(nil, name, nil)?.takeRetainedValue()
    }

    private static func add(_ count: Int) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var urls: [URL] = []
        for index in 1...count {
            // Each name is a different number of no-break spaces, so it looks empty and stays unique.
            let url = folder.appendingPathComponent(String(repeating: "\u{00A0}", count: index), isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            urls.append(url)
        }
        var inserted = 0
        if let list = list(), let insert = symbol("LSSharedFileListInsertItemURL", Insert.self), let last = dlsym(handle, "kLSSharedFileListItemLast") {
            let after = UnsafeRawPointer(last).load(as: CFTypeRef.self)
            for url in urls where insert(list, after, nil, nil, url as CFURL, nil, nil) != nil { inserted += 1 }
        }
        UserDefaults.standard.set(count, forKey: "finder.spacersAdded")
        if inserted < count {
            Tweaks.say("line.3.horizontal", "Drag the spacers into the sidebar", "This macOS does not let Perch add them", hold: 6)
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        }
    }

    private static func removeAll() {
        if let list = list(), let snapshot = symbol("LSSharedFileListCopySnapshot", Snapshot.self), let resolve = symbol("LSSharedFileListItemCopyResolvedURL", Resolve.self),
           let remove = symbol("LSSharedFileListItemRemove", Remove.self), let items = snapshot(list, nil)?.takeRetainedValue() as? [CFTypeRef] {
            for item in items {
                guard let url = resolve(item, 0x3, nil)?.takeRetainedValue() as URL?, url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path) else { continue }
                _ = remove(list, item)
            }
        }
        // The folders are Perch's own and empty.
        let made = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for url in made where url.lastPathComponent.allSatisfy({ $0 == "\u{00A0}" }) { try? FileManager.default.removeItem(at: url) }
    }
}
