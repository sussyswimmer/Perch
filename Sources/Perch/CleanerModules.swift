import AppKit
import Combine
import SwiftUI

// Perch Cleaner's modules, laid out the way CleanMyMac lays out its own, in Perch's line style:
// a sidebar of modules; a first screen with the module's own lines, its name and one Scan
// button; a summary with the one number that matters; and the lists behind Review.

// MARK: Sidebar

struct CleanerSidebar: View {
    @ObservedObject private var router = CleanupRouter.shared
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var center = AppCenter.shared
    @ObservedObject private var startup = StartupCenter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CleanupWindow.title)
                .font(.system(size: 15, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(CleanerStyle.ink)
                .padding(.horizontal, 20)
                .padding(.top, 54)
                .padding(.bottom, 18)
                .accessibilityAddTraits(.isHeader)
            ForEach(CleanupSection.shown) { section in
                CleanerSidebarRow(section: section, selected: router.section == section, trailing: trailing(section)) {
                    router.section = section
                }
            }
            Spacer(minLength: 24)
            CleanerDiskMeter()
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
        }
        .frame(width: 220)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func trailing(_ section: CleanupSection) -> String? {
        switch section {
        case .cleanup:
            guard scanner.scannedAt != nil, !scanner.scanning else { return nil }
            let bytes = CleanupModule.found(scanner.items)
            return bytes > 0 ? DiskSize.text(bytes) : nil
        case .applications:
            return center.apps.isEmpty ? nil : String(center.apps.count)
        case .startup:
            return startup.items.isEmpty ? nil : String(startup.items.count)
        default:
            return nil
        }
    }
}

private struct CleanerSidebarRow: View {
    let section: CleanupSection
    let selected: Bool
    let trailing: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: .light))
                    .frame(width: 18)
                    .foregroundStyle(selected ? CleanerStyle.ink : CleanerStyle.ink3)
                    .accessibilityHidden(true)
                Text(section.title)
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? CleanerStyle.ink : CleanerStyle.ink2)
                Spacer(minLength: 6)
                if let trailing { CleanerLabel(trailing) }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(selected ? CleanerStyle.selected : hovering ? CleanerStyle.hover : Color.clear, in: Film.shape(Film.Radius.m))
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The startup disk: its name, a thin bar filled as far as the disk is, and the room left.
struct CleanerDiskMeter: View {
    @State private var space = CleanerDiskMeter.read()
    private static let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CleanerLabel(space?.name ?? "Startup disk")
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(CleanerStyle.hair)
                    Capsule().fill(Color.white.opacity(0.72)).frame(width: max(4, box.size.width * used))
                }
            }
            .frame(height: 4)
            if let space {
                Text(DiskSize.text(space.free) + " free of " + DiskSize.text(space.total))
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(CleanerStyle.ink2)
            }
        }
        .onReceive(Self.tick) { _ in space = Self.read() }
        .accessibilityElement(children: .combine)
    }

    private var used: CGFloat {
        guard let space, space.total > 0 else { return 0 }
        return CGFloat(space.total - space.free) / CGFloat(space.total)
    }

    struct Space {
        let name: String
        let free: Int64
        let total: Int64
    }

    static func read() -> Space? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey, .volumeLocalizedNameKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, total > 0 else { return nil }
        return Space(name: values.volumeLocalizedName ?? "Startup disk", free: values.volumeAvailableCapacityForImportantUsage ?? 0, total: Int64(total))
    }
}

// MARK: First screen

/// A module's first screen: its lines, its name, one line of what it looks at or what it is
/// doing, and one button. While it scans, light drifts along the line under the picture.
struct CleanerStage<Extra: View>: View {
    let section: CleanupSection
    let line: String
    let running: Bool
    let action: () -> Void
    var stop: (() -> Void)?
    /// What sits between the line and the button, such as the places Space Lens can map.
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 36)
            CleanerArt(image: CleanerStyle.hero(section), height: 210, anchor: .bottom)
            CleanerScanLine(running: running)
            Text(section.title)
                .font(.system(size: 34, weight: .semibold))
                .tracking(-1.4)
                .foregroundStyle(CleanerStyle.ink)
                .padding(.top, 34)
                .accessibilityAddTraits(.isHeader)
            Text(line)
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(CleanerStyle.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
                .padding(.horizontal, 40)
            extra()
            Group {
                if running {
                    if let stop {
                        Button(action: stop) { Text("Stop").frame(minWidth: 112) }
                            .buttonStyle(CleanerLineButton(height: 44))
                    } else {
                        CleanerLabel("Looking").frame(height: 44)
                    }
                } else {
                    Button(action: action) { Text("Scan").frame(minWidth: 112) }
                        .buttonStyle(CleanerSolidButton(height: 44))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 30)
            Spacer(minLength: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension CleanerStage where Extra == EmptyView {
    init(section: CleanupSection, line: String, running: Bool, action: @escaping () -> Void, stop: (() -> Void)? = nil) {
        self.init(section: section, line: line, running: running, action: action, stop: stop) { EmptyView() }
    }
}

// MARK: Summary

struct CleanerSummaryLine: Identifiable {
    let id: String
    let title: String
    var count: String?
    let value: String
    let open: () -> Void
}

/// What a scan found: the module's lines, one big number, a card with a line for each kind of
/// thing found that opens the list at that kind, and the buttons.
struct CleanerSummary<Buttons: View>: View {
    let section: CleanupSection
    let number: String
    let unit: String
    let measured: Date?
    let note: String?
    let lines: [CleanerSummaryLine]
    let again: () -> Void
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        VStack(spacing: 0) {
            CleanerArt(image: CleanerStyle.hero(section), height: 150, anchor: .bottom)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(number)
                    .font(.system(size: 52, weight: .semibold))
                    .tracking(-2.2)
                    .monospacedDigit()
                    .foregroundStyle(CleanerStyle.ink)
                    .lineLimit(1)
                CleanerLabel(unit, color: CleanerStyle.ink2)
                Spacer(minLength: 12)
                if let measured {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        CleanerLabel(CleanupPane.measured(measured, now: context.date))
                    }
                }
                Button("Scan Again", action: again).buttonStyle(CleanerLineButton())
            }
            .padding(.horizontal, 36)
            .padding(.top, 26)
            .padding(.bottom, 18)
            if let note {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(CleanerStyle.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 36)
                    .padding(.bottom, 14)
            }
            ScrollView {
                if !lines.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(lines) { line in CleanerSummaryRow(line: line, last: line.id == lines.last?.id) }
                    }
                    .filmPane(Film.raised, edge: CleanerStyle.hair)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
                }
            }
            .scrollIndicators(.automatic)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack(spacing: 12) {
                Spacer(minLength: 0)
                buttons()
            }
            .padding(.horizontal, 36)
            .frame(height: 76)
        }
    }
}

private struct CleanerSummaryRow: View {
    let line: CleanerSummaryLine
    /// The last line of the card has no rule under it.
    var last = false
    @State private var hovering = false

    var body: some View {
        Button(action: line.open) {
            HStack(spacing: 12) {
                CleanerLabel(line.title, color: hovering ? CleanerStyle.ink : CleanerStyle.ink2)
                if let count = line.count { CleanerLabel(count) }
                Spacer(minLength: 12)
                Text(line.value)
                    .font(CleanerStyle.number)
                    .foregroundStyle(CleanerStyle.ink)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(hovering ? CleanerStyle.ink : CleanerStyle.ink3)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(hovering ? CleanerStyle.hover : Color.clear)
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(CleanerStyle.hair).frame(height: 1).padding(.horizontal, 12) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
    }
}

// MARK: Rows

/// One thing that can go: its box, an icon, the name and path, why it is not ticked, its size,
/// and whatever the caller puts at the end.
struct CleanerItemRow<Trailing: View>: View {
    let item: CleanupItem
    @Binding var chosen: Bool
    /// "Always Skip This" in the row's menu.
    var skip: (() -> Void)?
    /// A symbol for the kind of thing, in place of its app's icon.
    var symbol: String?
    /// A name in place of the item's own, where a group above already names it.
    var title: String?
    @ViewBuilder var trailing: () -> Trailing
    @State private var hovering = false

    init(item: CleanupItem, chosen: Binding<Bool>, skip: (() -> Void)? = nil, symbol: String? = nil, title: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.item = item
        self._chosen = chosen
        self.skip = skip
        self.symbol = symbol
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 14) {
            if item.action == nil {
                Toggle(isOn: $chosen) { Text(item.title) }
                    .toggleStyle(CleanerCheckbox())
                    .disabled(!item.selectable)
            } else {
                Color.clear.frame(width: 15, height: 15)
            }
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title ?? item.title).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).lineLimit(1)
                Text(item.detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(CleanerStyle.ink3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            note
            Text(item.bytes > 0 ? DiskSize.text(item.bytes) : "–")
                .font(CleanerStyle.number)
                .foregroundStyle(CleanerStyle.ink2)
                .frame(width: 78, alignment: .trailing)
            trailing()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 50)
        .background(hovering ? CleanerStyle.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
        .onTapGesture { if item.selectable, item.action == nil { chosen.toggle() } }
        .contextMenu {
            if let skip { Button("Always Skip This", action: skip) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// The app's own icon, in grey like everything else here, or a white symbol for the kind.
    @ViewBuilder private var icon: some View {
        if symbol == nil, let app = item.ownerURL, FileManager.default.fileExists(atPath: app.path) || item.url == app {
            Image(nsImage: GreyIcons.icon(app.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        } else {
            Image(systemName: symbol ?? item.category.symbol)
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(CleanerStyle.ink3)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var note: some View {
        if let locked = item.locked {
            HStack(spacing: 6) {
                Image(systemName: "lock").font(.system(size: 10)).accessibilityHidden(true)
                Text(locked).lineLimit(1)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(CleanerStyle.ink2)
        } else if !chosen, item.action == nil, let reason = item.reason {
            Text(reason).font(.system(size: 11.5)).foregroundStyle(CleanerStyle.ink3).lineLimit(1)
        }
    }
}

extension CleanerItemRow where Trailing == EmptyView {
    init(item: CleanupItem, chosen: Binding<Bool>, skip: (() -> Void)? = nil, symbol: String? = nil, title: String? = nil) {
        self.init(item: item, chosen: chosen, skip: skip, symbol: symbol, title: title) { EmptyView() }
    }
}

/// The small button with a chevron that goes back to the summary.
struct CleanerBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 10)
        }
        .buttonStyle(CleanerLineButton(height: 32))
        .keyboardShortcut("[", modifiers: .command)
        .accessibilityLabel("Back to the summary")
        .help("Back to the summary")
    }
}

// MARK: Cleanup

struct CleanupModule: View {
    /// For pictures: the first screen, whatever was found.
    var start = false
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var cleaner = Cleaner.shared
    @ObservedObject private var router = CleanupRouter.shared

    /// What a scan found, without purgeable space, which is macOS's to give back.
    static func found(_ items: [CleanupItem]) -> Int64 {
        items.filter { $0.category != .purgeable }.reduce(Int64(0)) { $0 + $1.bytes }
    }

    var body: some View {
        if start || scanner.scanning || cleaner.moving || (scanner.items.isEmpty && scanner.scannedAt == nil) {
            CleanerStage(section: .cleanup, line: line, running: !start && (scanner.scanning || cleaner.moving)) {
                cleaner.scan()
            } stop: {
                scanner.cancel()
            }
        } else if router.cleanupReviewing {
            CleanupPane()
        } else {
            summary
        }
    }

    private var line: String {
        if !start, cleaner.moving { return "Moving to the Trash" }
        if !start, scanner.scanning {
            let bytes = Self.found(scanner.items)
            return "Measuring " + String(scanner.finished.count) + " of " + String(CleanupRules.all.count)
                + (bytes > 0 ? " · " + DiskSize.text(bytes) + " so far" : "")
        }
        return "Caches, logs, leftovers of deleted apps and the Trash"
    }

    private var chosen: [CleanupItem] { scanner.items.filter { $0.chosen && $0.selectable } }

    private var groups: [CleanupCategory] {
        var out: [CleanupCategory] = []
        for item in scanner.items where !out.contains(item.category) { out.append(item.category) }
        return out
    }

    private var summary: some View {
        let picked = chosen
        let bytes = picked.reduce(Int64(0)) { $0 + $1.bytes }
        return CleanerSummary(
            section: .cleanup, number: DiskSize.text(Self.found(scanner.items)), unit: "found",
            measured: scanner.scannedAt, note: cleaner.note,
            lines: groups.map { category in
                let rows = scanner.items.filter { $0.category == category }
                let total = rows.reduce(Int64(0)) { $0 + $1.bytes }
                return CleanerSummaryLine(id: category.rawValue, title: category.title, count: String(rows.count), value: total > 0 ? DiskSize.text(total) : "–") {
                    router.open[category] = true
                    router.focus = category
                    router.cleanupReviewing = true
                }
            },
            again: { cleaner.scan() }
        ) {
            Button("Review") { router.cleanupReviewing = true }
                .buttonStyle(CleanerLineButton(height: 40))
            Button(picked.isEmpty ? "Move to Trash…" : "Move " + DiskSize.text(bytes) + " to the Trash…") {
                router.review = CleanupReview(rows: picked, context: CleanupContext.live())
            }
            .buttonStyle(CleanerSolidButton())
            .disabled(picked.isEmpty || cleaner.moving)
        }
    }
}

// MARK: Applications

struct AppsModule: View {
    /// For pictures: the first screen, whatever was found.
    var start = false
    @ObservedObject private var center = AppCenter.shared
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        if start || (!center.reviewing && center.apps.isEmpty && (center.scanning || center.scannedAt == nil)) {
            CleanerStage(section: .applications, line: center.scanning && !start ? "Reading the app folders" : "Every app, its size and what it leaves behind", running: center.scanning && !start) {
                center.scan()
            }
        } else if center.reviewing {
            AppsDetail()
        } else {
            summary
        }
    }

    private func show(_ filter: AppFilter) {
        center.filter = filter
        center.query = ""
        center.tab = .apps
        center.reviewing = true
    }

    private var summary: some View {
        let all = center.apps
        var lines: [CleanerSummaryLine] = []
        func add(_ filter: AppFilter, _ title: String, always: Bool = false) {
            let list = center.apps(filter)
            guard always || !list.isEmpty else { return }
            lines.append(CleanerSummaryLine(id: filter.rawValue, title: title, count: String(list.count), value: DiskSize.text(AppCenter.total(list))) { show(filter) })
        }
        add(.unused, "Not opened in 90 days", always: true)
        if !center.orphans.isEmpty || center.scanning {
            let ids = Set(center.orphans.compactMap(\.ownerID))
            lines.append(CleanerSummaryLine(
                id: "leftovers", title: "Leftovers of removed apps", count: center.scanning ? nil : String(ids.count),
                value: center.scanning ? "…" : DiskSize.text(center.orphanBytes)
            ) {
                center.tab = .leftovers
                center.reviewing = true
            })
        }
        let updates = updater.updates.count
        lines.append(CleanerSummaryLine(
            id: "updates", title: "Updates", count: updater.checkedAt == nil || updater.checking ? nil : String(updates),
            value: updater.checking ? "…" : updater.checkedAt == nil ? "Not checked" : updates == 0 ? "Up to date" : ""
        ) {
            center.tab = .updates
            center.reviewing = true
        })
        add(.intel, "Intel only")
        add(.appStore, "From the App Store")
        add(.homebrew, "From Homebrew")
        add(.setapp, "From Setapp")
        if let biggest = all.max(by: { ($0.bytes ?? 0) < ($1.bytes ?? 0) }), let bytes = biggest.bytes {
            lines.append(CleanerSummaryLine(id: "largest", title: "Largest: " + biggest.name, value: DiskSize.text(bytes)) { show(.largest) })
        }
        let unit = center.measuring ? "apps · measuring" : "apps · " + DiskSize.text(AppCenter.total(all))
        return CleanerSummary(
            section: .applications, number: String(all.count), unit: unit, measured: center.scanning ? nil : center.scannedAt,
            note: center.note, lines: lines, again: { center.scan() }
        ) {
            Button("Leftovers") {
                center.tab = .leftovers
                center.reviewing = true
            }
            .buttonStyle(CleanerLineButton(height: 40))
            Button("Review Apps") { show(.all) }
                .buttonStyle(CleanerSolidButton())
        }
    }
}

/// The lists behind the summary: every app with what it left, the leftovers of removed apps, and
/// the updates.
struct AppsDetail: View {
    @ObservedObject private var center = AppCenter.shared
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        VStack(spacing: 0) {
            top
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            switch center.tab {
            case .apps:
                HStack(spacing: 0) {
                    AppList().frame(width: 300)
                    Rectangle().fill(CleanerStyle.hair).frame(width: 1)
                    AppDetailPane()
                }
            case .leftovers:
                LeftoversList()
            case .updates:
                UpdatesList()
            }
        }
    }

    private var top: some View {
        HStack(alignment: .bottom, spacing: 22) {
            CleanerBackButton { center.reviewing = false }
                .padding(.bottom, 10)
            ForEach(AppsTab.allCases) { tab in
                let selected = center.tab == tab
                Button { center.tab = tab } label: {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            Text(tab.title)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? CleanerStyle.ink : CleanerStyle.ink2)
                            CleanerLabel(count(tab))
                        }
                        Rectangle().fill(selected ? Color.white : Color.clear).frame(height: 1)
                    }
                    .fixedSize()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 12)
            if center.scanning || center.measuring {
                CleanerLabel(center.scanning ? "Reading" : "Measuring").padding(.bottom, 18)
            }
            Button("Scan Again") { center.scan() }
                .buttonStyle(CleanerLineButton(height: 32))
                .disabled(center.scanning)
                .padding(.bottom, 10)
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
    }

    private func count(_ tab: AppsTab) -> String {
        switch tab {
        case .apps: return String(center.apps.count)
        case .leftovers: return String(Set(center.orphans.compactMap(\.ownerID)).count)
        case .updates: return updater.checkedAt == nil || updater.checking ? "" : String(updater.updates.count)
        }
    }
}

private struct AppList: View {
    @ObservedObject private var center = AppCenter.shared

    var body: some View {
        let shown = center.shown
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(CleanerStyle.ink3)
                        .accessibilityHidden(true)
                    TextField("Search", text: $center.query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Film.well, in: Film.shape(Film.Radius.m))
                .overlay(Film.shape(Film.Radius.m).strokeBorder(CleanerStyle.hair, lineWidth: 1))
                Menu {
                    Picker("Show", selection: $center.filter) {
                        ForEach(AppFilter.allCases) { filter in Text(filter.title).tag(filter) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 12))
                        .foregroundStyle(CleanerStyle.ink)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 30, height: 30)
                .background(Film.control, in: Film.shape(Film.Radius.m))
                .overlay(Film.shape(Film.Radius.m).strokeBorder(CleanerStyle.hair, lineWidth: 1))
                .accessibilityLabel("Show")
            }
            .padding(14)
            HStack {
                CleanerLabel(center.filter.title, color: CleanerStyle.ink2)
                Spacer(minLength: 8)
                CleanerLabel(String(shown.count) + " · " + DiskSize.text(AppCenter.total(shown)))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { app in
                        AppRow(app: app, selected: center.selected?.id == app.id, open: center.isRunning(app))
                    }
                }
            }
            .scrollIndicators(.automatic)
        }
    }
}

private struct AppRow: View {
    let app: AppEntry
    let selected: Bool
    let open: Bool
    @State private var hovering = false

    var body: some View {
        Button { AppCenter.shared.choose(app) } label: {
            HStack(spacing: 12) {
                Image(nsImage: GreyIcons.icon(app.url.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(app.name).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).lineLimit(1)
                        if open {
                            Circle().fill(Color.white).frame(width: 4, height: 4).accessibilityLabel("Open")
                        }
                    }
                    Text(app.version.isEmpty ? app.source.title : app.version + " · " + app.source.title)
                        .font(CleanerStyle.mono)
                        .foregroundStyle(CleanerStyle.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(app.bytes.map(DiskSize.text) ?? "…")
                    .font(CleanerStyle.number)
                    .foregroundStyle(CleanerStyle.ink2)
            }
            .padding(.horizontal, 10)
            .frame(height: 50)
            .background(selected ? CleanerStyle.selected : hovering ? CleanerStyle.hover : Color.clear, in: Film.shape(Film.Radius.m))
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct AppDetailPane: View {
    @ObservedObject private var center = AppCenter.shared

    var body: some View {
        if let app = center.selected {
            detail(app)
        } else {
            VStack(spacing: 14) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 26, weight: .ultraLight))
                    .foregroundStyle(CleanerStyle.ink3)
                    .accessibilityHidden(true)
                Text("Choose an app, or drop one here")
                    .font(.system(size: 13))
                    .foregroundStyle(CleanerStyle.ink2)
                if let note = center.note {
                    Text(note).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).multilineTextAlignment(.center).padding(.horizontal, 30)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func detail(_ app: AppEntry) -> some View {
        let open = center.isRunning(app)
        let uninstall = center.chosenParts(reset: false)
        let reset = center.chosenParts(reset: true)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                Image(nsImage: GreyIcons.icon(app.url.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name)
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.8)
                        .foregroundStyle(CleanerStyle.ink)
                        .lineLimit(1)
                    Text(app.bundleID).font(CleanerStyle.mono).foregroundStyle(CleanerStyle.ink3).lineLimit(1)
                }
                Spacer(minLength: 8)
                if open {
                    Button("Quit " + app.name) { center.quit(app) }
                        .buttonStyle(CleanerLineButton(height: 32))
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)
            Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 14) {
                GridRow {
                    fact("Version", app.version.isEmpty ? "–" : app.version)
                    fact("Size", app.bytes.map(DiskSize.text) ?? "Measuring")
                    fact("Source", app.source.title)
                }
                GridRow {
                    fact("Last opened", Self.opened(app.lastOpened))
                    fact("Runs on", app.kind.title)
                    fact("State", open ? "Open" : "Closed")
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 18)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack {
                CleanerLabel(center.loadingParts ? "Looking" : String(center.parts.count) + (center.parts.count == 1 ? " part" : " parts"), color: CleanerStyle.ink2)
                Spacer(minLength: 8)
                CleanerLabel(DiskSize.text(center.parts.reduce(Int64(0)) { $0 + $1.bytes }))
            }
            .padding(.horizontal, 28)
            .frame(height: 40)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(center.parts) { part in
                        CleanerItemRow(item: part, chosen: Binding(
                            get: { center.parts.first { $0.id == part.id }?.chosen ?? false },
                            set: { center.setPart(part.id, chosen: $0) }
                        ), symbol: AppInventory.symbol(part))
                    }
                }
            }
            .scrollIndicators(.automatic)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            VStack(alignment: .leading, spacing: 12) {
                if let note = center.note {
                    Text(note).font(.system(size: 12.5)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
                } else {
                    CleanerLabel(uninstall.isEmpty ? "Nothing ticked" : String(uninstall.count) + " ticked · " + DiskSize.text(uninstall.reduce(Int64(0)) { $0 + $1.bytes }), color: CleanerStyle.ink2)
                }
                HStack(spacing: 10) {
                    if let stuck = center.stuck {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([stuck]) }
                            .buttonStyle(CleanerLineButton(height: 40))
                    }
                    Spacer(minLength: 0)
                    if app.cask != nil, Homebrew.path != nil {
                        Button("Uninstall with Homebrew…") { center.brewUninstall(app) }
                            .buttonStyle(CleanerLineButton(height: 40))
                            .disabled(open || center.busy)
                    }
                    Button("Reset…") { center.review(reset: true) }
                        .buttonStyle(CleanerLineButton(height: 40))
                        .disabled(open || reset.isEmpty || center.busy || center.loadingParts)
                        .help("Moves only its data, settings and caches, so it opens as if new")
                    Button("Uninstall…") { center.review(reset: false) }
                        .buttonStyle(CleanerSolidButton())
                        .disabled(open || uninstall.isEmpty || center.busy || center.loadingParts)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CleanerLabel(title)
            Text(value).font(.system(size: 13)).monospacedDigit().foregroundStyle(CleanerStyle.ink).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    static func opened(_ date: Date?) -> String {
        guard let date else { return "Never" }
        if Date().timeIntervalSince(date) < 3_600 { return "Just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date()).prefix(1).uppercased() + formatter.localizedString(for: date, relativeTo: Date()).dropFirst()
    }
}

/// Data whose app is gone, one group per app, with when it last changed.
private struct LeftoversList: View {
    @ObservedObject private var center = AppCenter.shared

    private var groups: [(id: String, rows: [CleanupItem])] {
        var order: [String] = []
        var rows: [String: [CleanupItem]] = [:]
        for item in center.orphans {
            let id = item.ownerID ?? item.url.lastPathComponent
            if rows[id] == nil { order.append(id) }
            rows[id, default: []].append(item)
        }
        return order.map { ($0, rows[$0] ?? []) }.sorted {
            $0.rows.reduce(Int64(0)) { $0 + $1.bytes } > $1.rows.reduce(Int64(0)) { $0 + $1.bytes }
        }
    }

    var body: some View {
        let picked = center.chosenOrphans
        VStack(spacing: 0) {
            if center.orphans.isEmpty {
                Text(center.scanning ? "Looking…" : "No leftovers of removed apps")
                    .font(.system(size: 13))
                    .foregroundStyle(CleanerStyle.ink2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                            if index > 0 { Rectangle().fill(CleanerStyle.hair).frame(height: 1).padding(.horizontal, 28) }
                            header(group.id, group.rows)
                            ForEach(group.rows) { row in
                                CleanerItemRow(item: row, chosen: Binding(
                                    get: { center.orphans.first { $0.id == row.id }?.chosen ?? false },
                                    set: { center.setOrphans([row.id], chosen: $0) }
                                ), symbol: "folder", title: row.url.deletingLastPathComponent().lastPathComponent)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
                .scrollIndicators(.automatic)
            }
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack(spacing: 16) {
                if let note = center.note {
                    Text(note).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
                } else {
                    CleanerLabel(picked.isEmpty ? "Nothing ticked" : String(picked.count) + " ticked · " + DiskSize.text(picked.reduce(Int64(0)) { $0 + $1.bytes }), color: CleanerStyle.ink2)
                }
                Spacer(minLength: 12)
                Button("Move to Trash…") { center.reviewOrphans() }
                    .buttonStyle(CleanerSolidButton())
                    .disabled(picked.isEmpty || center.busy)
            }
            .padding(.horizontal, 28)
            .frame(height: 72)
        }
    }

    private func header(_ id: String, _ rows: [CleanupItem]) -> some View {
        let boxes = rows.filter(\.selectable)
        let name = rows.first?.ownerApp ?? AppLeftovers.guessName(id)
        let changed = rows.compactMap(\.date).max()
        return HStack(spacing: 14) {
            if boxes.isEmpty {
                Color.clear.frame(width: 15, height: 15)
            } else {
                Toggle(sources: boxes.map { row in
                    Binding(get: { center.orphans.first { $0.id == row.id }?.chosen ?? false },
                            set: { center.setOrphans([row.id], chosen: $0) })
                }, isOn: \.self) { Text(name) }
                .toggleStyle(CleanerCheckbox())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(CleanerStyle.ink)
                Text(id).font(CleanerStyle.mono).foregroundStyle(CleanerStyle.ink3).lineLimit(1)
            }
            Spacer(minLength: 12)
            if let changed { CleanerLabel("Changed " + AppDetailPane.opened(changed).lowercased()) }
            Text(DiskSize.text(rows.reduce(Int64(0)) { $0 + $1.bytes }))
                .font(CleanerStyle.number)
                .foregroundStyle(CleanerStyle.ink2)
                .frame(width: 78, alignment: .trailing)
        }
        .padding(.horizontal, 28)
        .frame(height: 54)
    }
}
