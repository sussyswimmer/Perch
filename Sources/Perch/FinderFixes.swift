import AppKit
import ApplicationServices
import Carbon.HIToolbox

// Two things Finder does not do by itself.
//
// Cut and paste: ⌘X on files marks them, and ⌘V in another folder moves them there. Finder
// already has the move, on ⌘C followed by ⌥⌘V; a key tap turns the one pair of keys into the
// other, and only while Finder is the app in front. It needs the Accessibility permission.
//
// New File: an item in the menu of a right click on a folder or the desktop. The menu comes
// from a Finder Sync extension inside Perch.app. The extension is sandboxed and cannot write
// files, so it tells Perch which folder was clicked and Perch makes the file.

final class FinderCut: @unchecked Sendable {
    static let shared = FinderCut()

    private let lock = NSLock()
    /// True while cut and paste is on. The key tap is FinderKeys's, shared with the other Finder keys.
    private var isActive = false
    private var observer: NSObjectProtocol?
    private var finderFront = false
    /// True after ⌘X on files, until they have left their old place or something else is copied.
    private var pending = false
    private var pendingCount = 0
    /// True once ⌘V was pressed for them.
    private var pasted = false
    /// Where the cut files lay. Another file that takes the name of one later is not that file.
    private var places: [(path: String, spot: FolderMove.Spot)] = []
    /// The release of X goes on as the release of C, like its press did.
    private var releaseAsCopy = false
    private var keyC = Int64(kVK_ANSI_C)
    private var keyX = Int64(kVK_ANSI_X)
    private var keyV = Int64(kVK_ANSI_V)

    private init() {}

    var active: Bool { lock.withLock { isActive } }
    var running: Bool { active && FinderKeys.shared.running }

    /// Starts or stops cut and paste, after the setting and the permission.
    @MainActor
    func apply() {
        let wanted = SystemPrefs.shared.finderCut && HotkeyCenter.shared.enabled && AX.trusted
        guard wanted else {
            if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
            observer = nil
            lock.withLock {
                pending = false
                releaseAsCopy = false
                isActive = false
            }
            FinderKeys.shared.apply()
            return
        }
        // The keys that type c, x and v in the keyboard layout in use.
        let c = KeyNames.code(for: "c").map { Int64($0) } ?? Int64(kVK_ANSI_C)
        let x = KeyNames.code(for: "x").map { Int64($0) } ?? Int64(kVK_ANSI_X)
        let v = KeyNames.code(for: "v").map { Int64($0) } ?? Int64(kVK_ANSI_V)
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        lock.withLock {
            keyC = c
            keyX = x
            keyV = v
            finderFront = front
        }
        if observer == nil {
            observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let finder = app?.bundleIdentifier == "com.apple.finder"
                self?.lock.withLock { self?.finderFront = finder }
            }
        }
        lock.withLock { isActive = true }
        FinderKeys.shared.apply()
    }

    /// The tap missed keys for a moment.
    func forgetKeys() { lock.withLock { releaseAsCopy = false } }

    /// True when the keys go into a text field: a file being renamed, the search field. There
    /// ⌘X and ⌘V must stay cut and paste of text. When Finder does not answer, the same.
    private static func typingText() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &ref) == .success,
              let value = ref, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return true }
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(value as! AXUIElement, kAXRoleAttribute as CFString, &role) == .success, let name = role as? String else { return true }
        return [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(name)
    }

    /// Called by FinderKeys's tap. The key always goes on to Finder, as it came or changed.
    func handle(_ type: CGEventType, _ event: CGEvent) {
        if Synthetic.isOurs(event) { return }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let (front, c, x, v, waiting, count, release): (Bool, Int64, Int64, Int64, Bool, Int, Bool) = lock.withLock {
            (finderFront, keyC, keyX, keyV, pending, pendingCount, releaseAsCopy)
        }
        if type == .keyUp {
            if release, code == x {
                event.setIntegerValueField(.keyboardEventKeycode, value: c)
                lock.withLock { releaseAsCopy = false }
            }
            return
        }
        guard type == .keyDown, front else { return }
        // ⌘ and nothing else.
        let held = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        guard held == .maskCommand else { return }
        if code == x {
            guard !Self.typingText() else { return }
            // Finder copies the files. Whether it really did is checked a moment later.
            event.setIntegerValueField(.keyboardEventKeycode, value: c)
            let before = NSPasteboard.general.changeCount
            lock.withLock {
                releaseAsCopy = true
                pending = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
                let board = NSPasteboard.general
                let files = board.pasteboardItems?.filter { $0.types.contains(.fileURL) }.count ?? 0
                guard board.changeCount != before, files > 0 else { return }
                let count = board.changeCount
                let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
                lock.withLock {
                    pending = true
                    pendingCount = count
                    pasted = false
                    places = []
                }
                // Not on the main thread: a network drive can take its time.
                DispatchQueue.global(qos: .userInitiated).async { [self] in
                    let found = urls.compactMap { url in FolderMove.Spot(url.path, link: true).map { (path: url.path, spot: $0) } }
                    lock.withLock { if pendingCount == count { places = found } }
                }
                MainActor.assumeIsolated {
                    NoticeCenter.shared.post(.info(symbol: "scissors", title: "Cut " + String(files) + (files == 1 ? " item" : " items"), detail: "⌘V in another folder moves them"), hold: 3)
                }
            }
        } else if code == v, waiting {
            // Something else was copied since: this is a plain paste again.
            guard NSPasteboard.general.changeCount == count else {
                lock.withLock { pending = false }
                return
            }
            guard !Self.typingText() else { return }
            // Finder may have asked about a file of the same name and got Stop: then it is still a cut.
            if lock.withLock({ pasted }), !stillCut(count) { return }
            // With ⌥, Finder moves what was copied instead of copying it.
            event.flags.insert(.maskAlternate)
            lock.withLock { pasted = true }
        }
    }

    /// True while one of the cut files is where it was. When the drive does not say so in time, the
    /// cut is over and ⌘V copies.
    private func stillCut(_ count: Int) -> Bool {
        let files = lock.withLock { places }
        let answer = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInteractive).async { [self] in
            if !files.contains(where: { FolderMove.Spot($0.path, link: true) == $0.spot }) { forget(count) }
            answer.signal()
        }
        if answer.wait(timeout: .now() + 0.15) == .timedOut { forget(count) }
        return lock.withLock { pending }
    }

    private func forget(_ count: Int) { lock.withLock { if pendingCount == count { pending = false } } }
}

/// Makes the file the Finder extension asked for.
@MainActor
enum FinderNewFile {
    nonisolated static let extensionID = "dev.perch.Perch.FinderSync"
    static let request = Notification.Name("dev.perch.Perch.newFile")

    struct Kind {
        let id: String
        let ending: String
        let content: String
    }

    /// The only kinds there are. The request names one of them; it never carries a file name
    /// or content of its own.
    static let kinds = [
        Kind(id: "txt", ending: ".txt", content: ""),
        Kind(id: "md", ending: ".md", content: ""),
        Kind(id: "swift", ending: ".swift", content: "import Foundation\n\n"),
        Kind(id: "py", ending: ".py", content: "#!/usr/bin/env python3\n\n"),
        Kind(id: "empty", ending: "", content: ""),
    ]

    private static var observer: NSObjectProtocol?
    private static var recent: [Date] = []

    /// Listens for the extension, or stops, after the setting.
    static func apply() {
        let wanted = SystemPrefs.shared.finderNewFile && HotkeyCenter.shared.enabled
        if wanted, observer == nil {
            observer = DistributedNotificationCenter.default().addObserver(forName: request, object: nil, queue: .main) { note in
                let text = note.object as? String
                MainActor.assumeIsolated { handle(text) }
            }
        } else if !wanted, let old = observer {
            DistributedNotificationCenter.default().removeObserver(old)
            observer = nil
        }
    }

    /// A request is "kind|folder". Any app can send one, so it is held to what the menu can ask:
    /// one of the fixed kinds, in a folder that exists, while Finder is the app in front, and
    /// not more than a few in a row. A file that is already there is never written over.
    private static func handle(_ text: String?) {
        guard SystemPrefs.shared.finderNewFile, let text, text.count < 4096,
              let bar = text.firstIndex(of: "|"),
              let kind = kinds.first(where: { $0.id == text[..<bar] }),
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        else { return }
        // The menu was clicked a moment ago, so the mouse or a key was just used. A request
        // that comes while nobody touches the Mac is not from the menu.
        let state = CGEventSourceStateID.combinedSessionState
        let quiet = [CGEventType.leftMouseUp, .leftMouseDown, .rightMouseUp, .keyDown].map { CGEventSource.secondsSinceLastEventType(state, eventType: $0) }.min() ?? 99
        guard quiet < 2 else { return }
        let path = String(text[text.index(after: bar)...])
        guard path.hasPrefix("/"), !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return }
        let now = Date()
        recent = recent.filter { now.timeIntervalSince($0) < 10 }
        guard recent.count < 5 else { return }
        recent.append(now)
        create(kind, in: URL(fileURLWithPath: path).standardizedFileURL)
    }

    private static func create(_ kind: Kind, in folder: URL) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else { return }
        var url = folder.appendingPathComponent("Untitled" + kind.ending)
        var number = 2
        while FileManager.default.fileExists(atPath: url.path), number < 500 {
            url = folder.appendingPathComponent("Untitled " + String(number) + kind.ending)
            number += 1
        }
        do {
            try Data(kind.content.utf8).write(to: url, options: .withoutOverwriting)
        } catch {
            NoticeCenter.shared.post(.info(symbol: "exclamationmark.triangle.fill", title: "Could not make the file", detail: "Perch cannot write to " + folder.lastPathComponent), hold: 5)
            return
        }
        select(url)
    }

    /// Selects the new file in Finder and starts its renaming.
    private static func select(_ url: URL) {
        let quoted = url.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let source = "tell application \"Finder\"\nselect (POSIX file \"" + quoted + "\" as alias)\nend tell"
        MediaController.scriptQueue.async {
            // Finder shows a new file a moment after it is written.
            usleep(180_000)
            let worked = MediaController.runScript(source) != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard worked else {
                        // Without leave to script Finder, the file is shown the plain way.
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                        return
                    }
                    // Return on a selected file is Rename.
                    guard AX.trusted else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        MainActor.assumeIsolated {
                            guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return }
                            Synthetic.press(CGKeyCode(kVK_Return))
                        }
                    }
                }
            }
        }
    }

    // MARK: The extension

    static var extensionURL: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/PlugIns/PerchFinder.appex")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    enum ExtensionState {
        case on, off, missing
    }

    /// What macOS says about the extension. Asks pluginkit, so call it off the main thread.
    nonisolated static func extensionState() -> ExtensionState {
        let listing = runProcess("/usr/bin/pluginkit", ["-m", "-i", extensionID]).output
        guard let line = listing.split(separator: "\n").first(where: { $0.contains(extensionID) }) else { return .missing }
        return line.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? .on : .off
    }

    /// Tells macOS to use the extension or to leave it out of Finder's menus.
    static func setExtension(_ on: Bool, then: @escaping @MainActor (ExtensionState) -> Void) {
        let path = extensionURL?.path
        DispatchQueue.global(qos: .userInitiated).async {
            if on, let path { runProcess("/usr/bin/pluginkit", ["-a", path]) }
            runProcess("/usr/bin/pluginkit", ["-e", on ? "use" : "ignore", "-i", extensionID])
            let state = extensionState()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { then(state) }
            }
        }
    }

    static func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") { NSWorkspace.shared.open(url) }
    }
}
