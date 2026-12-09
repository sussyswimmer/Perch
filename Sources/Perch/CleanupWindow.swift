import AppKit
import CoreImage
import SwiftUI

// Perch Cleaner: a window of its own, opened from Settings > Cleaner, the panel, the launcher and
// the menu bar. It is laid out like CleanMyMac (a sidebar of modules, each with a first screen,
// a summary and the lists behind it; CleanerModules.swift) and drawn in the line style of the
// Perch film: a graphite ground, white type, white hairlines, rounded controls, and the film's lines
// over each module's own shape.

// MARK: Style

/// The tokens of the Perch line style, by the names the Cleaner uses: the film's ink, its greys and
/// its hairlines. No colour.
enum CleanerStyle {
    static let ink = Film.ink
    /// Secondary text.
    static let ink2 = Film.secondary
    /// Labels and quiet text.
    static let ink3 = Film.label
    static let hair = Film.hairline
    static let hair2 = Film.strong
    /// A row under the pointer.
    static let hover = Film.hover
    /// A chosen row.
    static let selected = Film.selected
    static let fade = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.16)
    static let sweep = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.7)
    static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)
    static let number = Font.system(size: 12, weight: .regular, design: .monospaced)

    /// The film's lines over Perch's mark, drawn once with line-field.js into Resources/Cleaner.
    static let header = art("header")
    static let plate = art("plate")
    private static let heroes: [CleanupSection: NSImage] = Dictionary(uniqueKeysWithValues: CleanupSection.allCases.compactMap { section in
        art("hero-" + section.rawValue).map { (section, $0) }
    })

    /// The film's lines over a module's own shape, with the shape at the bottom edge.
    static func hero(_ section: CleanupSection) -> NSImage? { heroes[section] }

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
/// the middle reads the same. The pictures are white lines on black, so they are screened onto
/// the surface under them: the black adds nothing and only the lines show.
struct CleanerArt: View {
    let image: NSImage?
    let height: CGFloat
    /// Which part stays when the picture is cut to fit: the module pictures keep their bottom edge.
    var anchor: Alignment = .center
    /// The surface the lines are on.
    var ground: Color = Film.ground

    var body: some View {
        // The picture hangs over a frame that asks for no width of its own, so it never widens
        // what holds it; what spills over is cut off.
        ground
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .overlay(alignment: anchor) {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .blendMode(.screen)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// The ink block with dark type: the button that acts.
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
        let shape = Film.shape(Film.Radius.m)
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Film.onInk)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(Film.ink.opacity(configuration.isPressed ? 0.8 : hovering ? 0.92 : 1), in: shape)
            .opacity(enabled ? 1 : 0.3)
            .contentShape(shape)
            .onHover { inside in withAnimation(CleanerStyle.fade) { hovering = inside } }
    }
}

/// A quiet rounded box with a hairline edge. On hover a line of light slides once along its top edge.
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
        let shape = Film.shape(height < 26 ? Film.Radius.s : Film.Radius.m)
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(CleanerStyle.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(configuration.isPressed ? CleanerStyle.selected : hovering ? CleanerStyle.hover : Film.control, in: shape)
            .overlay(shape.strokeBorder(hovering ? CleanerStyle.hair2 : CleanerStyle.hair, lineWidth: 1))
            // The light keeps to the straight part of the top edge, clear of the corners.
            .overlay(alignment: .top) { light.padding(.horizontal, Film.Radius.m) }
            .opacity(enabled ? 1 : 0.3)
            .contentShape(shape)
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
        .clipped()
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

/// A small rounded box: a hairline when empty, the ink with a dark tick when on, a dark bar when
/// some of what it stands for is on.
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
        let shape = Film.shape(Film.Radius.xs)
        Button {
            configuration.isOn = configuration.isMixed ? true : !configuration.isOn
        } label: {
            ZStack {
                shape.fill(filled ? Film.ink : Color.clear)
                shape.strokeBorder(filled ? Film.ink : CleanerStyle.hair2, lineWidth: 1)
                if configuration.isMixed {
                    Capsule().fill(Film.onInk).frame(width: 7, height: 1.5)
                } else if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Film.onInk)
                }
            }
            .frame(width: 15, height: 15)
            .contentShape(shape)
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
    var ready: Bool { true }

    static var shown: [CleanupSection] { allCases.filter(\.ready) }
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

/// The rows waiting in the sheet that asks before a move.
struct CleanupReview: Identifiable {
    let id = UUID()
    let rows: [CleanupItem]
    let context: CleanupContext
    /// What "Move to Trash" does. Without one, the cleanup moves the rows and measures again.
    var perform: (@MainActor (CleanupReview) -> Void)?
}

@MainActor
final class CleanupRouter: ObservableObject {
    static let shared = CleanupRouter()
    @Published var section: CleanupSection = .cleanup
    @Published var review: CleanupReview?
    /// Groups the user opened or closed. A group with more rows than `CleanupPane.long` starts closed.
    @Published var open: [CleanupCategory: Bool] = [:]
    /// The cleanup's list, after its summary.
    @Published var cleanupReviewing = false
    /// The group the list scrolls to when it opens from a line of the summary.
    @Published var focus: CleanupCategory?

    private init() {}
}

@MainActor
final class CleanupWindow {
    static let shared = CleanupWindow()
    static let title = "Perch Cleaner"
    private var window: NSWindow?

    private init() {}

    var isKey: Bool { window?.isKeyWindow == true }

    func show(_ section: CleanupSection = .cleanup) {
        CleanupRouter.shared.section = section.ready ? section : .cleanup
        let window = self.window ?? make()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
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
        window.backgroundColor = Film.groundNS
        window.isReleasedWhenClosed = false
        window.setContentSize(CGSize(width: 1040, height: 720))
        window.contentMinSize = CGSize(width: 900, height: 600)
        window.center()
        self.window = window
        return window
    }
}

struct CleanupWindowView: View {
    /// For pictures. The window is plain graphite either way, so pictures and the window match.
    var plain = false
    /// For pictures: each module's first screen.
    var start = false
    @ObservedObject private var router = CleanupRouter.shared

    var body: some View {
        HStack(spacing: 0) {
            CleanerSidebar()
            Rectangle().fill(CleanerStyle.hair).frame(width: 1)
            Group {
                switch router.section {
                case .applications: AppsModule(start: start)
                case .lens: LensModule(start: start)
                case .startup: StartupModule(start: start)
                case .everything: EverythingModule(start: start)
                default: CleanupModule(start: start)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 900, maxWidth: .infinity, minHeight: 600, maxHeight: .infinity)
        .background(Film.ground)
        .background(shortcuts)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        // An app dropped anywhere on the window opens the uninstaller on it; a folder or a disk
        // opens Space Lens on it.
        .dropDestination(for: URL.self) { urls, _ in
            if let app = urls.first(where: { $0.pathExtension == "app" }) {
                AppCenter.shared.open(app)
                return true
            }
            guard let folder = urls.first else { return false }
            SpaceLens.shared.dropped(folder)
            return true
        }
        .sheet(item: $router.review) { review in
            CleanupReviewSheet(rows: review.rows, context: review.context) {
                router.review = nil
            } move: {
                router.review = nil
                if let perform = review.perform {
                    perform(review)
                } else {
                    Cleaner.shared.move(review.rows, context: review.context)
                }
            }
        }
    }

    /// Perch has no menu bar of its own, so the window's key commands live here, as in Settings.
    private var shortcuts: some View {
        Group {
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
            Button("Scan Again") {
                switch router.section {
                case .applications: AppCenter.shared.scan()
                case .lens: SpaceLens.shared.scan(SpaceLens.shared.tree?.url)
                case .startup: StartupCenter.shared.scan()
                case .everything: ScanEverything.shared.run()
                default: Cleaner.shared.scan()
                }
            }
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

    /// The module's lines, and under their base line its name.
    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            CleanerBackButton { router.cleanupReviewing = false }
            Text(CleanupSection.cleanup.title)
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
        .background(alignment: .top) { CleanerArt(image: CleanerStyle.hero(.cleanup), height: 140, anchor: .bottom) }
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
    static func measured(_ date: Date, now: Date) -> String {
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
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element) { index, category in
                    let rows = scanner.items.filter { $0.category == category }
                    let open = router.open[category] ?? (rows.count <= Self.long)
                    if index > 0 { Rectangle().fill(CleanerStyle.hair).frame(height: 1).padding(.horizontal, 28) }
                    CleanupGroupHeader(category: category, rows: rows, open: open) {
                        router.open[category] = !open
                    }
                    .id(category)
                    if open {
                        ForEach(rows) { item in CleanupRowView(item: item) }
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.automatic)
        .onAppear {
            guard let focus = router.focus else { return }
            router.focus = nil
            proxy.scrollTo(focus, anchor: .top)
        }
        }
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
struct CleanerScanLine: View {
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

/// One row of the cleanup, with its rule's button (Empty Trash and the like) where it has one.
private struct CleanupRowView: View {
    let item: CleanupItem
    @ObservedObject private var scanner = CleanupScanner.shared
    @ObservedObject private var cleaner = Cleaner.shared

    var body: some View {
        CleanerItemRow(item: item, chosen: chosen, skip: { scanner.skip(item) }) { trailing }
    }

    private var chosen: Binding<Bool> {
        Binding(get: { scanner.items.first { $0.id == item.id }?.chosen ?? item.chosen },
                set: { scanner.set([item.id], chosen: $0) })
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
            .filmPane(Film.well, edge: CleanerStyle.hair, radius: Film.Radius.m)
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
        .background(Film.ground)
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
                    .background(SettingsTheme.field, in: Film.shape(Film.Radius.m))
                    .overlay(Film.shape(Film.Radius.m).strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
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

/// A raised plate in the Settings pane: the film's lines over the mark, the name under their base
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
                .background(alignment: .top) { CleanerArt(image: CleanerStyle.plate, height: 150, ground: Film.raised) }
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
        .filmPane(Film.raised, edge: CleanerStyle.hair)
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
