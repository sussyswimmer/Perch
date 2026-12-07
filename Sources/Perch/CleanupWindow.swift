import AppKit
import CoreImage
import SwiftUI

// Perch Cleaner: a window of its own, opened from Settings > Cleaner and from the panel. It is
// drawn in the line style of the Perch film: a black ground, white type, white hairlines, square
// edges, and the film's lines over Perch's mark at the top. Space Lens and the app tools join the
// sidebar as they are built; until there is more than one section the window shows the cleanup
// alone, without a sidebar.

// MARK: Style

/// The tokens of the Perch line style: black, white, and white dimmed. No colour.
enum CleanerStyle {
    static let ink = Color.white
    /// Secondary text.
    static let ink2 = Color.white.opacity(0.64)
    /// Labels and quiet text.
    static let ink3 = Color.white.opacity(0.5)
    static let hair = Color.white.opacity(0.14)
    static let hair2 = Color.white.opacity(0.3)
    static let hover = Color.white.opacity(0.04)
    static let fade = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.16)
    static let sweep = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.7)
    static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)
    static let number = Font.system(size: 12, weight: .regular, design: .monospaced)

    /// The film's lines over Perch's mark, drawn once with line-field.js into Resources/Cleaner.
    static let header = art("header")
    static let plate = art("plate")

    private static func art(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Cleaner") else { return nil }
        return NSImage(contentsOf: url)
    }
}

/// A small label: monospaced, upper case, spaced out.
struct CleanerLabel: View {
    let text: String
    var color: Color = CleanerStyle.ink3

    init(_ text: String, color: Color = CleanerStyle.ink3) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(CleanerStyle.mono)
            .tracking(0.9)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// The film's lines, cut to the space they are given. Lines run off both edges, so any crop of
/// the middle reads the same.
struct CleanerArt: View {
    let image: NSImage?
    let height: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                Color.black
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// The white block: the button that acts.
struct CleanerSolidButton: ButtonStyle {
    var height: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        SolidButtonBody(configuration: configuration, height: height)
    }
}

private struct SolidButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color.black)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(configuration.isPressed ? Color(white: 0.74) : hovering ? Color(white: 0.86) : Color.white)
            .opacity(enabled ? 1 : 0.3)
            .contentShape(Rectangle())
            .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
    }
}

/// A hairline box. On hover a line of light slides once along its top edge.
struct CleanerLineButton: ButtonStyle {
    var height: CGFloat = 36

    func makeBody(configuration: Configuration) -> some View {
        LineButtonBody(configuration: configuration, height: height)
    }
}

private struct LineButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hovering = false
    @State private var swept = false

    var body: some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(CleanerStyle.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(configuration.isPressed ? Color.white.opacity(0.06) : Color.clear)
            .overlay(Rectangle().strokeBorder(hovering ? Color.white.opacity(0.5) : CleanerStyle.hair2, lineWidth: 1))
            .overlay(alignment: .top) { light }
            .clipped()
            .opacity(enabled ? 1 : 0.3)
            .contentShape(Rectangle())
            .onHover { inside in
                withAnimation(CleanerStyle.fade) { hovering = inside }
                if inside, enabled, !still {
                    withAnimation(CleanerStyle.sweep) { swept = true }
                } else {
                    var reset = Transaction()
                    reset.disablesAnimations = true
                    withTransaction(reset) { swept = false }
                }
            }
    }

    private var light: some View {
        GeometryReader { box in
            CleanerSweep()
                .frame(width: box.size.width, height: 1)
                .offset(x: swept ? box.size.width : -box.size.width)
        }
        .frame(height: 1)
        .allowsHitTesting(false)
    }
}

/// A short line of light: hard in the middle, gone at both ends.
private struct CleanerSweep: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: .white.opacity(0), location: 0),
            .init(color: .white, location: 0.45),
            .init(color: .white, location: 0.55),
            .init(color: .white.opacity(0), location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }
}

/// A square box: a hairline when empty, white with a black tick when on, a black bar when some
/// of what it stands for is on.
struct CleanerCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        CheckboxBody(configuration: configuration)
    }
}

private struct CheckboxBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let filled = configuration.isOn || configuration.isMixed
        Button {
            configuration.isOn = configuration.isMixed ? true : !configuration.isOn
        } label: {
            ZStack {
                Rectangle().fill(filled ? Color.white : Color.clear)
                Rectangle().strokeBorder(filled ? Color.white : CleanerStyle.hair2, lineWidth: 1)
                if configuration.isMixed {
                    Rectangle().fill(Color.black).frame(width: 7, height: 1.5)
                } else if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.black)
                }
            }
            .frame(width: 15, height: 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

// MARK: Window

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
    static let title = "Perch Cleaner"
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
        window.title = Self.title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = true
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.setContentSize(CGSize(width: 880, height: 700))
        window.contentMinSize = CGSize(width: 720, height: 520)
        window.center()
        self.window = window
        return window
    }
}

struct CleanupWindowView: View {
    /// For pictures. The window is plain black either way, so pictures and the window match.
    var plain = false
    @ObservedObject private var router = CleanupRouter.shared

    var body: some View {
        HStack(spacing: 0) {
            if CleanupSection.shown.count > 1 {
                sidebar
                Rectangle().fill(CleanerStyle.hair).frame(width: 1)
            }
            CleanupPane()
        }
        .frame(minWidth: 720, maxWidth: .infinity, minHeight: 520, maxHeight: .infinity)
        .background(Color.black)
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

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(CleanupSection.shown) { section in
                Button { router.section = section } label: {
                    HStack(spacing: 10) {
                        Image(systemName: section.symbol).frame(width: 18).accessibilityHidden(true)
                        Text(section.title)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(router.section == section ? CleanerStyle.ink : CleanerStyle.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(router.section == section ? Color.white.opacity(0.08) : .clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(router.section == section ? .isSelected : [])
            }
        }
        .padding(.top, 60)
        .frame(width: 210)
        .frame(maxHeight: .infinity, alignment: .top)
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
            CleanerScanLine(running: scanner.scanning || cleaner.moving)
            if groups.isEmpty { empty } else { list }
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            footer
        }
    }

    /// The film's lines over the mark, and under their base line the name of the window.
    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(CleanupWindow.title)
                .font(.system(size: 26, weight: .semibold))
                .tracking(-1.0)
                .foregroundStyle(CleanerStyle.ink)
                .accessibilityAddTraits(.isHeader)
            if let found {
                Text(found).font(.system(size: 13)).monospacedDigit().foregroundStyle(CleanerStyle.ink2)
            }
            Spacer(minLength: 12)
            status
            Button(scanner.scanning ? "Stop" : "Scan Again") {
                if scanner.scanning { scanner.cancel() } else { cleaner.scan() }
            }
            .buttonStyle(CleanerLineButton())
            .disabled(cleaner.moving)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .frame(height: 200)
        // In the background, the picture takes the width it is given and adds none of its own.
        .background(alignment: .top) { CleanerArt(image: CleanerStyle.header, height: 168) }
    }

    private var found: String? {
        // Purgeable space is macOS's to give back, so it is not counted as found.
        let bytes = scanner.items.filter { $0.category != .purgeable }.reduce(Int64(0)) { $0 + $1.bytes }
        return bytes > 0 ? DiskSize.text(bytes) + " found" : nil
    }

    @ViewBuilder private var status: some View {
        if cleaner.moving {
            CleanerLabel("Moving to the Trash")
        } else if scanner.scanning {
            CleanerLabel("Measuring " + String(scanner.finished.count) + " of " + String(CleanupRules.all.count))
        } else if let date = scanner.scannedAt {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                CleanerLabel(Self.measured(date, now: context.date))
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
        Text(scanner.scanning ? "Measuring…" : "Nothing to clean")
            .font(.system(size: 13))
            .foregroundStyle(CleanerStyle.ink2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element) { index, category in
                    let rows = scanner.items.filter { $0.category == category }
                    let open = router.open[category] ?? (rows.count <= Self.long)
                    if index > 0 { Rectangle().fill(CleanerStyle.hair).frame(height: 1).padding(.horizontal, 28) }
                    CleanupGroupHeader(category: category, rows: rows, open: open) {
                        router.open[category] = !open
                    }
                    if open {
                        ForEach(rows) { item in CleanupRowView(item: item) }
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.automatic)
    }

    private var footer: some View {
        HStack(spacing: 16) {
            if let note = cleaner.note {
                Text(note).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
            } else {
                CleanerLabel(chosen.isEmpty ? "Nothing ticked" : String(chosen.count) + " ticked · " + DiskSize.text(chosen.reduce(Int64(0)) { $0 + $1.bytes }), color: CleanerStyle.ink2)
            }
            Spacer(minLength: 12)
            Button("Move to Trash…") {
                router.review = CleanupReview(rows: chosen, context: CleanupContext.live())
            }
            .buttonStyle(CleanerSolidButton())
            .disabled(chosen.isEmpty || scanner.scanning || cleaner.moving)
        }
        .padding(.horizontal, 28)
        .frame(height: 72)
    }
}

/// The hairline under the header. While Perch measures or moves, light drifts along it.
private struct CleanerScanLine: View {
    let running: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Rectangle()
            .fill(CleanerStyle.hair)
            .frame(height: 1)
            .overlay {
                if running, !still {
                    TimelineView(.animation) { context in
                        GeometryReader { box in
                            let pass = 2.8
                            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: pass) / pass
                            let eased = t * t * (3 - 2 * t)
                            CleanerSweep()
                                .frame(width: 220, height: 1)
                                .offset(x: -220 + (box.size.width + 220) * eased)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .clipped()
            .accessibilityHidden(true)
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
        HStack(spacing: 14) {
            if boxes.isEmpty {
                Color.clear.frame(width: 15, height: 15)
            } else {
                Toggle(sources: boxes.map { row in
                    Binding(get: { scanner.items.first { $0.id == row.id }?.chosen ?? false },
                            set: { scanner.set([row.id], chosen: $0) })
                }, isOn: \.self) { Text(category.title) }
                .toggleStyle(CleanerCheckbox())
            }
            Button(action: toggle) {
                HStack(spacing: 10) {
                    CleanerLabel(category.title, color: CleanerStyle.ink2)
                    CleanerLabel(String(rows.count))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(CleanerStyle.ink3)
                        .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    let total = rows.reduce(Int64(0)) { $0 + $1.bytes }
                    Text(total > 0 ? DiskSize.text(total) : "–")
                        .font(CleanerStyle.number)
                        .foregroundStyle(CleanerStyle.ink2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(category.title + (open ? ", open" : ", closed"))
        }
        .padding(.horizontal, 28)
        .frame(height: 46)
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
        HStack(spacing: 14) {
            if item.action == nil {
                Toggle(isOn: chosen) { Text(item.title) }
                    .toggleStyle(CleanerCheckbox())
                    .disabled(!item.selectable)
            } else {
                Color.clear.frame(width: 15, height: 15)
            }
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).lineLimit(1)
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
            trailing
        }
        .padding(.horizontal, 28)
        .frame(minHeight: 50)
        .background(hovering ? CleanerStyle.hover : Color.clear)
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
        .onTapGesture { if item.selectable, item.action == nil { scanner.set([item.id], chosen: !item.chosen) } }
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

    /// The app's own icon, in grey like everything else here, or a white symbol for the kind.
    @ViewBuilder private var icon: some View {
        if let app = item.ownerURL, FileManager.default.fileExists(atPath: app.path) {
            Image(nsImage: GreyIcons.icon(app.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        } else {
            Image(systemName: item.category.symbol)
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
        } else if !item.chosen, item.action == nil, let reason = item.reason {
            Text(reason).font(.system(size: 11.5)).foregroundStyle(CleanerStyle.ink3).lineLimit(1)
        }
    }

    @ViewBuilder private var trailing: some View {
        if item.locked == CleanupItem.needsFullDiskAccess {
            Button("Allow…") {
                if PermissionAsk.fullDiskAccess("Perch reads iPhone backups, Mail downloads and other apps' folders only to measure them. Nothing leaves this Mac.") {
                    scanner.rescan([item.category])
                }
            }
            .buttonStyle(CleanerLineButton(height: 30))
        } else if let action = item.action, item.locked == nil {
            if cleaner.acting == item.category {
                CleanerLabel("Working").frame(minWidth: 60)
            } else {
                Button(action.command) { cleaner.perform(item) }
                    .buttonStyle(CleanerLineButton(height: 30))
                    .disabled(cleaner.acting != nil)
            }
        }
    }
}

/// App icons in grey, kept once per app. The picture itself is grey, so it stays grey wherever
/// it is drawn, pictures for the README included.
@MainActor
enum GreyIcons {
    private static var cache: [String: NSImage] = [:]
    private static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func icon(_ path: String) -> NSImage {
        if let hit = cache[path] { return hit }
        let icon = NSWorkspace.shared.icon(forFile: path)
        var rect = CGRect(x: 0, y: 0, width: 64, height: 64)
        guard let source = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              let filter = CIFilter(name: "CIColorControls") else { return icon }
        filter.setValue(CIImage(cgImage: source), forKey: kCIInputImageKey)
        filter.setValue(0, forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage,
              let grey = context.createCGImage(output, from: output.extent) else { return icon }
        let image = NSImage(cgImage: grey, size: CGSize(width: 32, height: 32))
        cache[path] = image
        return image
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
        VStack(alignment: .leading, spacing: 0) {
            Text(CleanupConfirm.title(rows))
                .font(.system(size: 18, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(CleanerStyle.ink)
            Text(CleanupConfirm.total(rows))
                .font(.system(size: 13))
                .foregroundStyle(CleanerStyle.ink2)
                .padding(.top, 6)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(CleanupConfirm.lines(rows, context: context)) { line in
                        HStack(spacing: 12) {
                            Text(line.path)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(line.size.isEmpty ? CleanerStyle.ink3 : CleanerStyle.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.leading, line.size.isEmpty ? 14 : 0)
                            Spacer(minLength: 8)
                            Text(line.size).font(CleanerStyle.number).foregroundStyle(CleanerStyle.ink2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                    }
                }
                .padding(.vertical, 8)
            }
            .frame(height: 260)
            .overlay(Rectangle().strokeBorder(CleanerStyle.hair, lineWidth: 1))
            .padding(.top, 20)
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel", action: cancel)
                    .buttonStyle(CleanerLineButton(height: 40))
                    .keyboardShortcut(.cancelAction)
                Button("Move to Trash", action: move)
                    .buttonStyle(CleanerSolidButton())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 24)
        }
        .padding(28)
        .frame(width: 600)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: Settings

/// Settings > Cleaner: the plate that opens Perch Cleaner, the places it skips, and its access.
struct CleanerPane: View {
    @ObservedObject private var prefs = Prefs.shared
    @State private var access = FullDiskAccess.granted(home: FileManager.default.homeDirectoryForCurrentUser)

    var body: some View {
        SettingsForm {
            CleanerPlate()
        } content: {
            SettingsSection("Places Perch Cleaner Skips", note: "One folder per line") {
                TextEditor(text: $prefs.cleanupIgnore)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(SettingsTheme.field)
                    .frame(height: 90)
                    .accessibilityLabel("Places Perch Cleaner skips")
            }
            SettingsSection("Access") {
                SettingsRow("Full Disk Access") {
                    Text(access ? "Allowed" : "Not allowed").foregroundStyle(.secondary)
                    Button("Open Settings…") {
                        if let url = URL(string: FullDiskAccess.settingsURL) { NSWorkspace.shared.open(url) }
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            access = FullDiskAccess.granted(home: FileManager.default.homeDirectoryForCurrentUser)
        }
    }
}

/// A black plate in the Settings pane: the film's lines over the mark, the name under their base
/// line, what the last measure found, and the button that opens the window.
struct CleanerPlate: View {
    @ObservedObject private var scanner = CleanupScanner.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CleanupWindow.title)
                .font(.system(size: 22, weight: .semibold))
                .tracking(-0.8)
                .foregroundStyle(CleanerStyle.ink)
                .padding(.horizontal, 20)
                .padding(.bottom, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .frame(height: 150)
                .background(alignment: .top) { CleanerArt(image: CleanerStyle.plate, height: 150) }
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 16) {
                Text(summary)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(CleanerStyle.ink2)
                Spacer(minLength: 12)
                Button("Open Perch Cleaner") { CleanupWindow.shared.show(.cleanup) }
                    .buttonStyle(CleanerSolidButton(height: 36))
            }
            .padding(20)
        }
        .background(Color.black)
        .overlay(Rectangle().strokeBorder(CleanerStyle.hair, lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private var summary: String {
        let bytes = scanner.items.filter { $0.category != .purgeable }.reduce(Int64(0)) { $0 + $1.bytes }
        if scanner.scanning { return "Measuring…" }
        guard bytes > 0 else { return "Caches, logs, leftovers and the Trash" }
        let ticked = scanner.items.filter { $0.chosen && $0.selectable }.reduce(Int64(0)) { $0 + $1.bytes }
        return DiskSize.text(bytes) + " found, " + DiskSize.text(ticked) + " ticked"
    }
}
