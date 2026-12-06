import Cocoa
import FinderSync

// The Finder Sync extension of Perch. It adds New File to the menu of a right click on a
// folder or the desktop. It is sandboxed and writes nothing itself: it tells Perch which kind
// of file was asked for and in which folder, and Perch makes the file.

@objc(PerchFinderSync)
final class PerchFinderSync: FIFinderSync {
    /// The kinds Perch knows, in the order of the menu.
    private static let kinds: [(id: String, title: String)] = [
        ("txt", "Text File"),
        ("md", "Markdown"),
        ("swift", "Swift"),
        ("py", "Python"),
        ("empty", "Empty File"),
    ]

    override init() {
        super.init()
        // Every folder, so the menu is there wherever a right click lands.
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForContainer || menuKind == .contextualMenuForItems else { return nil }
        // Perch makes the file. While it is not open the menu would do nothing, so it is not shown.
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "dev.perch.Perch").isEmpty else { return nil }
        let menu = NSMenu(title: "")
        let parent = NSMenuItem(title: "New File", action: nil, keyEquivalent: "")
        parent.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)
        let kinds = NSMenu(title: "New File")
        for (index, kind) in Self.kinds.enumerated() {
            let item = NSMenuItem(title: kind.title, action: #selector(newFile(_:)), keyEquivalent: "")
            item.tag = index
            kinds.addItem(item)
        }
        parent.submenu = kinds
        menu.addItem(parent)
        return menu
    }

    @objc func newFile(_ sender: NSMenuItem) {
        guard Self.kinds.indices.contains(sender.tag), let folder = FIFinderSyncController.default().targetedURL() else { return }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("dev.perch.Perch.newFile"), object: Self.kinds[sender.tag].id + "|" + folder.path,
            userInfo: nil, deliverImmediately: true
        )
    }
}
