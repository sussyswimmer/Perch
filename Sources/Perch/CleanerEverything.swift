import AppKit
import SwiftUI

// Scan Everything: the window's first module. One Scan runs the cleanup, reads the apps and what
// they left, what starts on its own, and the app updates, all at once; the summary then has one
// number (what can go to the Trash) and a line for each module that opens it there.

@MainActor
final class ScanEverything: ObservableObject {
    static let shared = ScanEverything()

    @Published private(set) var running = false
    @Published private(set) var finishedAt: Date?
    private var watch: Timer?

    private init() {}

    func run() {
        guard !running else { return }
        running = true
        Cleaner.shared.scan()
        AppCenter.shared.scan()
        StartupCenter.shared.scan()
        AppUpdater.shared.check(force: true)
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { ScanEverything.shared.poll() }
        }
    }

    var busy: Bool {
        CleanupScanner.shared.scanning || AppCenter.shared.scanning || AppCenter.shared.measuring || StartupCenter.shared.scanning || AppUpdater.shared.checking
    }

    private func poll() {
        guard !busy else { return }
        watch?.invalidate()
        watch = nil
        running = false
        finishedAt = Date()
        // A notice in the notch, for when the window is behind something else by then.
        if CleanerPrefs.scanNotice, !CleanupWindow.shared.isKey {
            NoticeCenter.shared.post(.info(symbol: "internaldrive.fill", title: "Scan done", detail: DiskSize.text(Self.canGo) + " can go"), hold: 5)
        }
    }

    /// What the cleanup ticked, and the leftovers of removed apps.
    static var canGo: Int64 {
        let picked = CleanupScanner.shared.items.filter { $0.chosen && $0.selectable && $0.category != .purgeable }.reduce(Int64(0)) { $0 + $1.bytes }
        return picked + AppCenter.shared.orphanBytes
    }

    func showDemo() {
        running = false
        finishedAt = Date()
    }
}

/// The two Perch Cleaner switches in the Features pane.
enum CleanerPrefs {
    static var scanNotice: Bool {
        get { UserDefaults.standard.object(forKey: "cleaner.scanNotice") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "cleaner.scanNotice") }
    }

    static var weeklyUpdates: Bool {
        get { UserDefaults.standard.bool(forKey: "cleaner.weeklyUpdates") }
        set { UserDefaults.standard.set(newValue, forKey: "cleaner.weeklyUpdates") }
    }
}

struct EverythingModule: View {
    /// For pictures: the first screen, whatever was found.
    var start = false
    @ObservedObject private var scan = ScanEverything.shared
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var center = AppCenter.shared
    @ObservedObject private var startup = StartupCenter.shared
    @ObservedObject private var updater = AppUpdater.shared
    @ObservedObject private var router = CleanupRouter.shared

    var body: some View {
        if start || scan.running || scan.finishedAt == nil {
            CleanerStage(section: .everything, line: line, running: scan.running && !start) {
                scan.run()
            }
        } else {
            summary
        }
    }

    private var line: String {
        guard scan.running, !start else { return "Cleanup, apps, updates and what starts on its own, in one scan" }
        var left: [String] = []
        if scanner.scanning { left.append("cleanup") }
        if center.scanning || center.measuring { left.append("apps") }
        if startup.scanning { left.append("startup items") }
        if updater.checking { left.append("updates") }
        return left.isEmpty ? "Adding it up" : "Looking at " + ListFormatter.localizedString(byJoining: left)
    }

    private var summary: some View {
        var lines: [CleanerSummaryLine] = []
        let found = CleanupModule.found(scanner.items)
        lines.append(CleanerSummaryLine(id: "cleanup", title: "Cleanup", count: String(scanner.items.count), value: DiskSize.text(found)) {
            router.section = .cleanup
            router.cleanupReviewing = false
        })
        if !center.orphans.isEmpty {
            let owners = Set(center.orphans.compactMap(\.ownerID)).count
            lines.append(CleanerSummaryLine(id: "leftovers", title: "Leftovers of removed apps", count: String(owners), value: DiskSize.text(center.orphanBytes)) {
                router.section = .applications
                center.tab = .leftovers
                center.reviewing = true
            })
        }
        let unused = center.apps(.unused)
        lines.append(CleanerSummaryLine(id: "unused", title: "Apps not opened in 90 days", count: String(unused.count), value: DiskSize.text(AppCenter.total(unused))) {
            router.section = .applications
            center.filter = .unused
            center.query = ""
            center.tab = .apps
            center.reviewing = true
        })
        lines.append(CleanerSummaryLine(id: "updates", title: "App updates", count: String(updater.updates.count), value: updater.updates.isEmpty ? "Up to date" : "") {
            router.section = .applications
            center.tab = .updates
            center.reviewing = true
        })
        let gone = startup.items.filter(\.programMissing).count
        lines.append(CleanerSummaryLine(
            id: "startup", title: "Starts on its own", count: String(startup.items.count),
            value: gone > 0 ? String(gone) + (gone == 1 ? " starts a program that is gone" : " start a program that is gone") : String(startup.items.filter(\.running).count) + " running"
        ) {
            router.section = .startup
            startup.reviewing = false
        })
        lines.append(CleanerSummaryLine(id: "lens", title: "Space Lens", value: "Map the disk") { router.section = .lens })
        let picked = scanner.items.filter { $0.chosen && $0.selectable }
        let bytes = picked.reduce(Int64(0)) { $0 + $1.bytes }
        return CleanerSummary(
            section: .everything, number: DiskSize.text(ScanEverything.canGo), unit: "can go",
            measured: scan.finishedAt, note: Cleaner.shared.note, lines: lines, again: { scan.run() }
        ) {
            Button("Review Cleanup") {
                router.section = .cleanup
                router.cleanupReviewing = true
            }
            .buttonStyle(CleanerLineButton(height: 40))
            Button(picked.isEmpty ? "Move to Trash…" : "Move " + DiskSize.text(bytes) + " to the Trash…") {
                router.review = CleanupReview(rows: picked, context: CleanupContext.live())
            }
            .buttonStyle(CleanerSolidButton())
            .disabled(picked.isEmpty || Cleaner.shared.moving)
        }
    }
}
