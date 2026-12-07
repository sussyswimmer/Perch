import AppKit
import SwiftUI

// The Clean Up window. Dark glass like Settings, one list of what can go grouped by kind, and a
// bar at the bottom with what is ticked and the button that shows every path before anything
// moves. Space Lens and the app tools join the sidebar as they are built; until there is more
// than one section the window shows the cleanup alone, without a sidebar.

enum CleanupSection: String, CaseIterable, Identifiable {
    case everything, cleanup, lens, applications, startup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .everything: return "Scan Everything"
        case .cleanup: return "Cleanup"
        case .lens: return "Space Lens"
        case .applications: return "Applications"
        case .startup: return "Startup & Extensions"
        }
    }

    var symbol: String {
        switch self {
        case .everything: return "checklist"
        case .cleanup: return "trash"
        case .lens: return "chart.pie"
        case .applications: return "square.grid.2x2"
        case .startup: return "power"
        }
    }

    /// True for the sections that are built.
    var ready: Bool { self == .cleanup }

    static var shown: [CleanupSection] { allCases.filter(\.ready) }
}

/// The rows waiting in the sheet that asks before a move.
struct CleanupReview: Identifiable {
    let id = UUID()
    let rows: [CleanupItem]
    let context: CleanupContext
}

@MainActor
final class CleanupRouter: ObservableObject {
    static let shared = CleanupRouter()
    @Published var section: CleanupSection = .cleanup
    @Published var review: CleanupReview?
    /// Groups the user opened or closed. A group with more rows than `CleanupPane.long` starts closed.
    @Published var open: [CleanupCategory: Bool] = [:]

    private init() {}
}

@MainActor
final class CleanupWindow {
    static let shared = CleanupWindow()
    private var window: NSWindow?

    private init() {}

    func show(_ section: CleanupSection = .cleanup) {
        CleanupRouter.shared.section = section.ready ? section : .cleanup
        let window = self.window ?? make()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // The rows of an earlier scan stay; with none yet, the scan starts now.
        if CleanupScanner.shared.items.isEmpty, !CleanupScanner.shared.scanning { Cleaner.shared.scan() }
    }

    private func make() -> NSWindow {
        let hosting = NSHostingController(rootView: CleanupWindowView())
        hosting.sizingOptions = []
        hosting.sceneBridgingOptions = []
        let window = NSWindow(contentViewController: hosting)
        window.title = "Clean Up"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        let toolbar = NSToolbar(identifier: "PerchCleanUp")
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(CGSize(width: 880, height: 660))
        window.contentMinSize = CGSize(width: 720, height: 460)
        window.center()
        self.window = window
        return window
    }
}

struct CleanupWindowView: View {
    /// For pictures: a flat backdrop, as the window server is not there to draw the glass.
    var plain = false
    @ObservedObject private var router = CleanupRouter.shared

    var body: some View {
        HStack(spacing: 0) {
            if CleanupSection.shown.count > 1 {
                sidebar
                Rectangle().fill(SettingsTheme.rule).frame(width: 1)
            }
            CleanupPane()
        }
        .frame(minWidth: 720, maxWidth: .infinity, minHeight: 460, maxHeight: .infinity)
        .background { backdrop }
        .background(shortcuts)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .sheet(item: $router.review) { review in
            CleanupReviewSheet(rows: review.rows, context: review.context) {
                router.review = nil
            } move: {
                router.review = nil
                Cleaner.shared.move(review.rows, context: review.context)
            }
        }
    }

    @ViewBuilder private var backdrop: some View {
        if plain {
            Color(white: 0.11)
        } else {
            ZStack {
                VisualEffect(material: .hudWindow)
                Color.black.opacity(0.2)
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(CleanupSection.shown) { section in
                Button { router.section = section } label: {
                    Label(section.title, systemImage: section.symbol)
                        .font(.system(size: 13.5, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(router.section == section ? SettingsTheme.selection : .clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(router.section == section ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, SettingsMetrics.titleBar)
        .frame(width: 210)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.16))
    }

    /// Perch has no menu bar of its own, so the window's key commands live here, as in Settings.
    private var shortcuts: some View {
        Group {
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
            Button("Scan Again") { Cleaner.shared.scan() }
                .keyboardShortcut("r", modifiers: .command)
            ForEach(Array(CleanupSection.shown.prefix(9).enumerated()), id: \.element) { index, section in
                Button(section.title) { router.section = section }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

// MARK: Cleanup

struct CleanupPane: View {
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var cleaner = Cleaner.shared
    @ObservedObject private var router = CleanupRouter.shared

    /// A group with more rows than this starts closed.
    static let long = 12

    private var groups: [CleanupCategory] {
        var out: [CleanupCategory] = []
        for item in scanner.items where !out.contains(item.category) { out.append(item.category) }
        return out
    }

    private var chosen: [CleanupItem] { scanner.items.filter { $0.chosen && $0.selectable } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(SettingsTheme.rule).frame(height: 1)
            if groups.isEmpty { empty } else { list }
            Rectangle().fill(SettingsTheme.rule).frame(height: 1)
            footer
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "trash")
                .font(.system(size: 22, weight: .regular))
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
            Text("Cleanup")
                .font(.system(size: 26, weight: .bold))
                .tracking(-0.4)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            status
            Button(scanner.scanning ? "Stop" : "Scan Again") {
                if scanner.scanning { scanner.cancel() } else { cleaner.scan() }
            }
            .buttonStyle(CleanupButtonStyle())
            .disabled(cleaner.moving)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, SettingsMetrics.titleBar - 6)
        .padding(.bottom, 14)
    }

    @ViewBuilder private var status: some View {
        if cleaner.moving {
            Text("Moving to the Trash…").font(.system(size: 12)).foregroundStyle(.secondary)
        } else if scanner.scanning {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Measuring " + String(scanner.finished.count) + " of " + String(CleanupRules.all.count))
                    .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
            }
        } else if let date = scanner.scannedAt {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(Self.measured(date, now: context.date)).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    /// "Measured 2 minutes ago", or "just now" in the first minute.
    private static func measured(_ date: Date, now: Date) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return "Measured just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Measured " + formatter.localizedString(for: date, relativeTo: now)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            if scanner.scanning { ProgressView().controlSize(.small) }
            Text(scanner.scanning ? "Measuring…" : "Nothing to clean")
                .font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(groups, id: \.self) { category in
                    let rows = scanner.items.filter { $0.category == category }
                    let open = router.open[category] ?? (rows.count <= Self.long)
                    CleanupGroupHeader(category: category, rows: rows, open: open) {
                        router.open[category] = !open
                    }
                    if open {
                        ForEach(rows) { item in CleanupRowView(item: item) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let note = cleaner.note {
                Label(note, systemImage: "checkmark.circle")
                    .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text(chosen.isEmpty ? "Nothing is ticked" : String(chosen.count) + " ticked, " + DiskSize.text(chosen.reduce(Int64(0)) { $0 + $1.bytes }))
                    .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button("Move to Trash…") {
                router.review = CleanupReview(rows: chosen, context: CleanupContext.live())
            }
            .buttonStyle(CleanupButtonStyle(prominent: true))
            .disabled(chosen.isEmpty || scanner.scanning || cleaner.moving)
        }
        .padding(.horizontal, 24)
        .frame(height: 56)
    }
}

/// The line above each group: a box that ticks every row in it, the name, and the room they take.
private struct CleanupGroupHeader: View {
    let category: CleanupCategory
    let rows: [CleanupItem]
    let open: Bool
    let toggle: () -> Void
    @ObservedObject private var scanner = CleanupScanner.shared

    var body: some View {
        let boxes = rows.filter(\.selectable)
        HStack(spacing: 10) {
            if boxes.isEmpty {
                Color.clear.frame(width: 14, height: 14)
            } else {
                Toggle(sources: boxes.map { row in
                    Binding(get: { scanner.items.first { $0.id == row.id }?.chosen ?? false },
                            set: { scanner.set([row.id], chosen: $0) })
                }, isOn: \.self) { Text(category.title) }
                .toggleStyle(.checkbox)
                .labelsHidden()
            }
            Button(action: toggle) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(category.title).font(.system(size: 13, weight: .semibold))
                    Text(String(rows.count)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.tertiary)
                    Spacer(minLength: 8)
                    let total = rows.reduce(Int64(0)) { $0 + $1.bytes }
                    Text(total > 0 ? DiskSize.text(total) : "–")
                        .font(.system(size: 12.5)).monospacedDigit().foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(category.title + (open ? ", open" : ", closed"))
        }
        .padding(.horizontal, 8)
        .frame(height: 36)
        .padding(.top, 6)
        .help(CleanupRules.rule(category)?.explanation ?? "")
    }
}

/// One row: its box, the app's icon, the name and path, why it is not ticked, and its size.
/// A row that is a button (Empty Trash and the like) has the button where the box would act.
private struct CleanupRowView: View {
    let item: CleanupItem
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var cleaner = Cleaner.shared
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            if item.action == nil {
                Toggle(isOn: chosen) { Text(item.title) }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(!item.selectable)
            } else {
                Color.clear.frame(width: 14, height: 14)
            }
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13)).lineLimit(1)
                Text(item.detail).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            note
            Text(item.bytes > 0 ? DiskSize.text(item.bytes) : "–")
                .font(.system(size: 12.5)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 74, alignment: .trailing)
            trailing
        }
        .padding(.leading, 30)
        .padding(.trailing, 8)
        .frame(minHeight: 42)
        .background(hovering ? SettingsTheme.hover : .clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { if item.selectable { scanner.set([item.id], chosen: !item.chosen) } }
        .contextMenu {
            Button("Always Skip This") { scanner.skip(item) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var chosen: Binding<Bool> {
        Binding(get: { scanner.items.first { $0.id == item.id }?.chosen ?? item.chosen },
                set: { scanner.set([item.id], chosen: $0) })
    }

    @ViewBuilder private var icon: some View {
        if let app = item.ownerURL, FileManager.default.fileExists(atPath: app.path) {
            AppIcon(path: app.path, size: 24)
        } else {
            Image(systemName: item.category.symbol)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var note: some View {
        if let locked = item.locked {
            Label(locked, systemImage: "lock")
                .font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
        } else if !item.chosen, item.action == nil, let reason = item.reason {
            Text(reason).font(.system(size: 11.5)).foregroundStyle(.tertiary).lineLimit(1)
        }
    }

    @ViewBuilder private var trailing: some View {
        if item.locked == CleanupItem.needsFullDiskAccess {
            Button("Allow…") {
                if PermissionAsk.fullDiskAccess("Perch reads iPhone backups, Mail downloads and other apps' folders only to measure them. Nothing leaves this Mac.") {
                    scanner.rescan([item.category])
                }
            }
            .buttonStyle(CleanupButtonStyle())
        } else if let action = item.action, item.locked == nil {
            if cleaner.acting == item.category {
                ProgressView().controlSize(.small).frame(width: 60)
            } else {
                Button(action.command) { cleaner.perform(item) }
                    .buttonStyle(CleanupButtonStyle())
                    .disabled(cleaner.acting != nil)
            }
        }
    }
}

// MARK: Review

/// The sheet before a move: every path with its size, the total, and "Move to Trash", the only
/// button that acts.
struct CleanupReviewSheet: View {
    let rows: [CleanupItem]
    let context: CleanupContext
    let cancel: () -> Void
    let move: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CleanupConfirm.title(rows)).font(.system(size: 15, weight: .semibold))
            Text(CleanupConfirm.total(rows)).font(.system(size: 12)).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(CleanupConfirm.lines(rows, context: context)) { line in
                        HStack(spacing: 12) {
                            Text(line.path)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(line.size.isEmpty ? .secondary : .primary)
                                .lineLimit(1).truncationMode(.middle)
                                .padding(.leading, line.size.isEmpty ? 14 : 0)
                            Spacer(minLength: 8)
                            Text(line.size).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(height: 260)
            .background(SettingsTheme.field)
            .overlay(Rectangle().strokeBorder(SettingsTheme.cardEdge, lineWidth: 1))
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel", action: cancel)
                    .buttonStyle(CleanupButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Move to Trash", action: move)
                    .buttonStyle(CleanupButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 580)
        .environment(\.colorScheme, .dark)
    }
}

/// The window's buttons: white on the one that acts, a faint fill on the rest. Corners stay small.
struct CleanupButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(prominent ? Color.black : Color.white)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(prominent ? Color.white.opacity(configuration.isPressed ? 0.75 : 0.92) : Color.white.opacity(configuration.isPressed ? 0.16 : 0.09))
            )
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}
