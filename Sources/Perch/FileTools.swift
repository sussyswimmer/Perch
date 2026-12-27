import AppKit
import Carbon.HIToolbox
import SwiftUI

// Tools for the clipboard and for files: paste without formatting, links without tracking
// parameters, a clipboard that empties itself, a key that renames in Finder, and installing the
// app inside a disk image.

/// Takes the parameters that only track a click out of a link.
enum LinkCleaner {
    static let exact: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "twclid", "ttclid", "igshid", "igsh",
        "mc_eid", "mc_cid", "_hsenc", "_hsmi", "hsctatracking", "mkt_tok", "vero_id", "vero_conv", "oly_anon_id", "oly_enc_id",
        "s_cid", "wickedid", "srsltid", "_ga", "_gl", "ref_src", "ref_url", "si", "feature", "share_id", "sxsrf", "ved", "ei",
        "spm", "scm", "trk", "trkinfo", "li_fat_id", "rdt_cid", "cmpid", "ncid", "soc_src", "soc_trk", "xtor",
    ]
    static let prefixes = ["utm_", "pk_", "piwik_", "mtm_", "hsa_", "pf_rd_", "pd_rd_", "__hs"]

    static func tracks(_ name: String) -> Bool {
        let lower = name.lowercased()
        return exact.contains(lower) || prefixes.contains { lower.hasPrefix($0) }
    }

    /// The link without its tracking parameters, or nil when the text is not one link or has none.
    static func clean(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count < 4096, !trimmed.contains(where: \.isWhitespace),
              trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://"),
              var parts = URLComponents(string: trimmed), let items = parts.percentEncodedQueryItems, !items.isEmpty
        else { return nil }
        // "si" and "feature" mean something else on most sites; they are share tags only here.
        let host = (parts.host ?? "").lowercased()
        let shareSites = ["youtube.com", "youtu.be", "spotify.com", "music.apple.com", "google.com"].contains { host == $0 || host.hasSuffix("." + $0) }
        let narrow: Set<String> = ["si", "feature", "ved", "ei", "sxsrf"]
        let kept = items.filter { item in
            let name = item.name.removingPercentEncoding ?? item.name
            if narrow.contains(name.lowercased()) { return !shareSites }
            return !tracks(name)
        }
        guard kept.count != items.count else { return nil }
        parts.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return parts.string
    }
}

@MainActor
final class FileTools: ObservableObject {
    static let shared = FileTools()
    /// The last link that was cleaned, for the page in the panel.
    @Published private(set) var lastCleaned: String?
    private var timer: Timer?
    private var lastCount = NSPasteboard.general.changeCount
    private var changedAt = Date()
    private var emptied = true
    private var finderToken: NSObjectProtocol?

    private init() {}

    func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("pastePlain", title: "Paste as Plain Text", on: prefs.pastePlain) { FileTools.shared.pastePlain() }
        let watching = (prefs.cleanURL || prefs.clearClipboard) && Tools.running
        if watching, timer == nil {
            lastCount = NSPasteboard.general.changeCount
            changedAt = Date()
            timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { _ in
                MainActor.assumeIsolated { FileTools.shared.tick() }
            }
            timer?.tolerance = 0.2
        } else if !watching {
            timer?.invalidate()
            timer = nil
        }
        let renaming = prefs.renameKey && Tools.running
        if renaming, finderToken == nil {
            finderToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { FileTools.shared.bindRename() }
            }
        } else if !renaming, let token = finderToken {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
            finderToken = nil
        }
        bindRename()
        DiskImages.shared.apply()
    }

    // MARK: Clipboard

    private static let secretTypes: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword"]

    private func tick() {
        let board = NSPasteboard.general
        let prefs = ToolPrefs.shared
        guard board.changeCount != lastCount else {
            // Nothing was copied for the time set: what is there is taken away.
            if prefs.clearClipboard, !emptied, Date().timeIntervalSince(changedAt) > max(1, prefs.clearAfter) * 60 {
                board.clearContents()
                lastCount = board.changeCount
                emptied = true
                ClipboardService.shared.noteOwnCopy()
            }
            return
        }
        lastCount = board.changeCount
        changedAt = Date()
        emptied = false
        guard prefs.cleanURL else { return }
        let types = board.types ?? []
        guard !types.contains(.fileURL), !types.contains(where: { Self.secretTypes.contains($0.rawValue) }),
              let text = board.string(forType: .string), let cleaned = LinkCleaner.clean(text)
        else { return }
        board.clearContents()
        board.setString(cleaned, forType: .string)
        lastCount = board.changeCount
        lastCleaned = cleaned
    }

    /// Cleans the link on the clipboard now, whatever the switch says. Returns what it did.
    @discardableResult
    func cleanNow() -> String {
        let board = NSPasteboard.general
        guard let text = board.string(forType: .string) else { return "There is no text on the clipboard." }
        guard let cleaned = LinkCleaner.clean(text) else { return "No link to clean is on the clipboard." }
        board.clearContents()
        board.setString(cleaned, forType: .string)
        lastCount = board.changeCount
        lastCleaned = cleaned
        return "Cleaned: " + cleaned
    }

    /// Pastes the text of the clipboard without its formatting, and puts back what was there.
    func pastePlain() {
        guard PermissionAsk.accessibility("To paste for you, Perch has to press ⌘V, and macOS allows that only with Accessibility.") else { return }
        let board = NSPasteboard.general
        guard let text = board.string(forType: .string) else {
            NSSound.beep()
            return
        }
        let kept: [[(NSPasteboard.PasteboardType, Data)]] = (board.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
        board.clearContents()
        board.setString(text, forType: .string)
        lastCount = board.changeCount
        ClipboardService.shared.noteOwnCopy()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            Synthetic.press(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            MainActor.assumeIsolated {
                let board = NSPasteboard.general
                // Something else was copied in the meantime: that stays.
                guard board.changeCount == FileTools.shared.lastCount else { return }
                board.clearContents()
                board.writeObjects(kept.map { pairs in
                    let item = NSPasteboardItem()
                    for (type, data) in pairs { item.setData(data, forType: type) }
                    return item
                })
                FileTools.shared.lastCount = board.changeCount
                ClipboardService.shared.noteOwnCopy()
            }
        }
    }

    // MARK: Rename in Finder

    /// The key is taken only while Finder is in front, so it stays free in every other app.
    private func bindRename() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        Tools.bind("rename", title: "Rename in Finder", on: ToolPrefs.shared.renameKey && front && AX.trusted) {
            // Return starts a rename of what is selected in Finder.
            Synthetic.press(CGKeyCode(kVK_Return))
        }
    }
}

// MARK: Disk images

/// Installs the one app inside a disk image: opens the image without showing it, copies the app
/// to Applications, closes the image and, when asked to, moves the image to the Trash. The app
/// keeps the mark macOS put on the download, so macOS still checks it at first launch.
@MainActor
final class DiskImages: ObservableObject {
    static let shared = DiskImages()
    @Published private(set) var images: [URL] = []
    /// The name of the image being installed now.
    @Published private(set) var busy: String?
    @Published private(set) var note: String?
    private var source: DispatchSourceFileSystemObject?
    private var known = Set<String>()

    private init() {}

    private static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    func apply() {
        let wanted = ToolPrefs.shared.dmgInstall && Tools.running
        if wanted, source == nil {
            let descriptor = open(Self.downloads.path, O_EVTONLY)
            guard descriptor >= 0 else { return }
            let made = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            made.setEventHandler { MainActor.assumeIsolated { DiskImages.shared.changed() } }
            made.setCancelHandler { close(descriptor) }
            made.resume()
            source = made
            scan()
            known = Set(images.map(\.path))
        } else if !wanted, let old = source {
            old.cancel()
            source = nil
        }
    }

    /// Reads the Downloads folder for disk images, newest first.
    func scan() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let found = (try? FileManager.default.contentsOfDirectory(at: Self.downloads, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        let list = found.filter { $0.pathExtension.lowercased() == "dmg" }.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast
            return da > db
        }
        if list != images { images = list }
    }

    private func changed() {
        scan()
        for image in images where !known.contains(image.path) {
            known.insert(image.path)
            NoticeCenter.shared.post(.info(symbol: "shippingbox.fill", title: image.lastPathComponent, detail: "Install it from Perch, under Tools"), hold: 5)
        }
    }

    func install(_ image: URL) {
        guard busy == nil else { return }
        busy = image.lastPathComponent
        note = nil
        let trash = ToolPrefs.shared.dmgTrash
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Self.work(image, trash: trash)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let tools = DiskImages.shared
                    tools.busy = nil
                    tools.note = result.text
                    tools.scan()
                    let said = Notice.lines(result.text)
                    NoticeCenter.shared.post(.info(symbol: result.done ? "checkmark.circle.fill" : "exclamationmark.triangle.fill", title: said.title, detail: said.detail), hold: 5)
                    if !result.done, result.open { NSWorkspace.shared.open(image) }
                }
            }
        }
    }

    /// The text has two sentences at most, one for each line of the notice.
    private nonisolated static func work(_ image: URL, trash: Bool) -> (done: Bool, text: String, open: Bool) {
        let attached = runProcess("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-plist", image.path])
        guard attached.status == 0, let data = attached.output.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]],
              let mount = entities.compactMap({ $0["mount-point"] as? String }).first
        else { return (false, "The image did not open. It may ask for a license or a password.", true) }
        defer { runProcess("/usr/bin/hdiutil", ["detach", mount, "-quiet"]) }
        let root = URL(fileURLWithPath: mount)
        let apps = ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []).filter { $0.pathExtension == "app" }
        guard apps.count == 1, let app = apps.first else {
            return (false, apps.isEmpty ? "There is no app in the image. It was opened instead." : "The image has several apps. It was opened instead.", true)
        }
        let target = URL(fileURLWithPath: "/Applications").appendingPathComponent(app.lastPathComponent)
        let name = app.deletingPathExtension().lastPathComponent
        if FileManager.default.fileExists(atPath: target.path) {
            let open = NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.standardizedFileURL.path == target.standardizedFileURL.path }
            if open { return (false, "Quit " + name + " first. Then install again.", false) }
            // The copy that is there goes to the Trash, where it can be taken back.
            guard (try? FileManager.default.trashItem(at: target, resultingItemURL: nil)) != nil else {
                return (false, "The old copy is in the way. It could not be moved to the Trash.", false)
            }
        }
        guard runProcess("/usr/bin/ditto", [app.path, target.path]).status == 0 else {
            return (false, "The app was not installed. It could not be copied to Applications.", false)
        }
        if trash { try? FileManager.default.trashItem(at: image, resultingItemURL: nil) }
        return (true, "Installed " + name + ". " + (trash ? "The image went to the Trash." : "It is in Applications."), false)
    }
}
