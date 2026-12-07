import AppKit
import CoreText
import SwiftUI

// What's New.
//
// After an update, the new copy of Perch opens on a page about what changed: a picture across the
// top, the version in big numerals, then the story with its screenshots. The pages come with the
// app, one folder per version, in Resources/WhatsNew:
//
//   WhatsNew/0.8.1/article.json   the words (WhatsNewArticle)
//   WhatsNew/0.8.1/*.png          the pictures it names
//   WhatsNew/fonts/               Perch's typefaces, the ones of its website (SIL Open Font License)
//
// A page opens by itself once, after an update to its version (switch "whatsNew"), and stays at
// What's New in the menu bar menu and in Settings > General. Each page lists the others at its end.

/// One page: the words of article.json and the folder its pictures are in.
struct WhatsNewArticle: Decodable, Identifiable, Equatable {
    /// A part of the story. Each block sets one of heading, text, image, images or list.
    struct Block: Decodable, Equatable {
        var heading: String?
        /// A paragraph. **Bold** and [links](https://…) inside it are kept.
        var text: String?
        var image: String?
        /// Two or three pictures side by side.
        var images: [String]?
        /// What a picture shows, for VoiceOver.
        var alt: String?
        var caption: String?
        var list: [String]?
    }

    let version: String
    /// yyyy-MM-dd
    let date: String?
    let title: String
    let dek: String?
    let hero: String?
    let heroAlt: String?
    let blocks: [Block]
    var folder = URL(fileURLWithPath: "/")

    var id: String { version }

    enum CodingKeys: String, CodingKey { case version, date, title, dek, hero, heroAlt, blocks }

    func picture(_ name: String) -> NSImage? {
        WhatsNewLibrary.image(folder.appendingPathComponent(name))
    }

    var shownDate: String? {
        guard let date else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let day = parser.date(from: date) else { return nil }
        return day.formatted(.dateTime.day().month(.wide).year())
    }
}

enum WhatsNewLibrary {
    /// The pages in this copy of Perch, or in the folder after --whats-new-dir.
    static var root: URL? {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--whats-new-dir"), args.indices.contains(index + 1) {
            return URL(fileURLWithPath: args[index + 1], isDirectory: true)
        }
        return Bundle.main.resourceURL?.appendingPathComponent("WhatsNew", isDirectory: true)
    }

    /// Every page, newest first. A folder counts only when its name is the version in its page.
    static func articles() -> [WhatsNewArticle] {
        guard let root, let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        let pages = folders.compactMap { folder -> WhatsNewArticle? in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("article.json")),
                  var article = try? JSONDecoder().decode(WhatsNewArticle.self, from: data),
                  article.version == folder.lastPathComponent
            else { return nil }
            article.folder = folder
            return article
        }
        return pages.sorted { PerchVersion.isNewer($0.version, than: $1.version) }
    }

    nonisolated(unsafe) private static var images: [URL: NSImage] = [:]

    static func image(_ url: URL) -> NSImage? {
        if let image = images[url] { return image }
        let image = NSImage(contentsOf: url)
        images[url] = image
        return image
    }
}

// MARK: Type and ink

/// Perch's three typefaces, read from the app with the weight (and for Bricolage, the optical
/// size) set on their variable axes. Without the files, the system's faces stand in.
@MainActor
enum ArticleType {
    private static let weightAxis: UInt32 = 0x7767_6874  // 'wght'
    private static let opticalAxis: UInt32 = 0x6F70_737A  // 'opsz'
    private static var descriptors: [String: CTFontDescriptor] = [:]
    private static var fonts: [String: CTFont] = [:]

    static func display(_ size: CGFloat, _ weight: CGFloat = 700) -> Font {
        font("bricolage-grotesque", size, [weightAxis: weight, opticalAxis: min(max(size, 12), 96)])
            .map(Font.init) ?? .system(size: size, weight: .bold)
    }

    static func body(_ size: CGFloat, _ weight: CGFloat = 400) -> Font {
        bodyFont(size, weight).map(Font.init) ?? .system(size: size)
    }

    static func mono(_ size: CGFloat, _ weight: CGFloat = 500) -> Font {
        font("jetbrains-mono", size, [weightAxis: weight]).map(Font.init) ?? .system(size: size, design: .monospaced)
    }

    static func bodyFont(_ size: CGFloat, _ weight: CGFloat) -> CTFont? {
        font("instrument-sans", size, [weightAxis: weight])
    }

    private static func font(_ file: String, _ size: CGFloat, _ axes: [UInt32: CGFloat]) -> CTFont? {
        let key = file + "-" + String(describing: size) + "-" + axes.sorted { $0.key < $1.key }.map { String(describing: $0.value) }.joined(separator: ",")
        if let font = fonts[key] { return font }
        guard var descriptor = descriptor(file) else { return nil }
        for (axis, value) in axes {
            descriptor = CTFontDescriptorCreateCopyWithVariation(descriptor, NSNumber(value: axis) as CFNumber, value)
        }
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        fonts[key] = font
        return font
    }

    private static func descriptor(_ file: String) -> CTFontDescriptor? {
        if let descriptor = descriptors[file] { return descriptor }
        let folders = [WhatsNewLibrary.root, Bundle.main.resourceURL?.appendingPathComponent("WhatsNew")].compactMap { $0 }
        for folder in folders {
            let url = folder.appendingPathComponent("fonts/" + file + ".woff2")
            if let found = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first {
                descriptors[file] = found
                return found
            }
        }
        return nil
    }
}

/// The page's colors: Perch's night palette, the one of the dark bands on its website.
enum ArticleInk {
    static let night = Color(red: 0x0B / 255, green: 0x0D / 255, blue: 0x13 / 255)
    static let raised = Color(red: 0x14 / 255, green: 0x18 / 255, blue: 0x22 / 255)
    static let pressed = Color(red: 0x1E / 255, green: 0x23 / 255, blue: 0x30 / 255)
    static let line = Color(red: 0x24 / 255, green: 0x29 / 255, blue: 0x37 / 255)
    static let edge = Color(red: 0x3A / 255, green: 0x41 / 255, blue: 0x52 / 255)
    static let text = Color(red: 0xEE / 255, green: 0xF0 / 255, blue: 0xF5 / 255)
    static let body = Color(red: 0xD3 / 255, green: 0xD8 / 255, blue: 0xE3 / 255)
    static let quiet = Color(red: 0xA8 / 255, green: 0xB0 / 255, blue: 0xC2 / 255)
    static let accent = Color(red: 0xA9 / 255, green: 0xBC / 255, blue: 0xFF / 255)
    static let nightColor = NSColor(red: 0x0B / 255, green: 0x0D / 255, blue: 0x13 / 255, alpha: 1)
}

private enum ArticleMetrics {
    static let width: CGFloat = 760
    static let margin: CGFloat = 56
    static let column: CGFloat = width - 2 * margin
    static let measure: CGFloat = 580
    static let hero: CGFloat = 400
}

// MARK: Window

@MainActor
final class WhatsNew: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = WhatsNew()

    @AppStorage("whatsNew.automatic") var automatic = true
    /// The film plays once on a Mac, before the page of the update that brought it (IntroFilm.swift).
    @AppStorage("whatsNew.film") var film = true
    @Published var current: WhatsNewArticle?
    @Published private(set) var articles: [WhatsNewArticle] = []
    private(set) var window: NSWindow?

    /// The pages come with the app and do not change while it runs, so they are counted once.
    private static let bundled = !WhatsNewLibrary.articles().isEmpty

    /// Read without publishing anything, so a view or a menu can ask while it is drawn.
    var hasPages: Bool { Self.bundled }

    var others: [WhatsNewArticle] { articles.filter { $0.version != current?.version } }

    func reload() {
        articles = WhatsNewLibrary.articles()
    }

    /// Called once Perch has started. After an update to this version, the page about it opens.
    /// Returns true when it did.
    func launched(updated: Bool) -> Bool {
        let defaults = UserDefaults.standard
        let version = Updater.current
        let seen = defaults.string(forKey: "whatsNew.seen") ?? ""
        defaults.set(version, forKey: "whatsNew.seen")
        // A copy without a record of a page shown is new on this Mac, unless an update opened it.
        let moved = seen.isEmpty ? updated : PerchVersion.isNewer(version, than: seen)
        guard moved else { return false }
        reload()
        // The newest page of this copy that is newer than the last one shown.
        let page = automatic ? articles.first(where: {
            !PerchVersion.isNewer($0.version, than: version) && (seen.isEmpty || PerchVersion.isNewer($0.version, than: seen))
        }) : nil
        if film, IntroFilm.shared.playOnce(then: { [weak self] in
            if let page { self?.show(page, activate: true) }
        }) {
            return true
        }
        guard let page else { return false }
        show(page, activate: true)
        return true
    }

    /// Opens the newest page, or the one asked for.
    func show(_ page: WhatsNewArticle? = nil, activate: Bool = true) {
        reload()
        guard let page = page ?? articles.first else { return }
        current = page
        let window = window ?? makeWindow()
        self.window = window
        if activate {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: WhatsNewView(model: self))
        hosting.sizingOptions = []
        let window = NSWindow(contentViewController: hosting)
        window.title = "What's New in Perch"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = ArticleInk.nightColor
        window.isReleasedWhenClosed = false
        window.delegate = self
        let room = (NSScreen.main?.visibleFrame.height ?? 900) - 60
        window.setContentSize(CGSize(width: ArticleMetrics.width, height: min(900, room)))
        window.contentMinSize = CGSize(width: ArticleMetrics.width, height: 480)
        window.contentMaxSize = CGSize(width: ArticleMetrics.width, height: 4000)
        window.center()
        return window
    }
}

// MARK: Page

struct WhatsNewView: View {
    @ObservedObject var model: WhatsNew
    /// False draws the whole page at its full height, for pictures of it.
    var scrolls = true

    var body: some View {
        Group {
            if scrolls {
                ScrollViewReader { reader in
                    ScrollView(.vertical) {
                        page.id("top")
                    }
                    .scrollIndicators(.automatic)
                    .onChange(of: model.current?.version) {
                        reader.scrollTo("top", anchor: .top)
                    }
                }
            } else {
                page
            }
        }
        .frame(width: ArticleMetrics.width)
        .background(ArticleInk.night)
        .environment(\.colorScheme, .dark)
        .onExitCommand { model.close() }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let article = model.current {
                ArticlePage(article: article, animated: scrolls)
                    .id(article.version)
                    .transition(.opacity)
            }
            ending
        }
        .frame(width: ArticleMetrics.width, alignment: .leading)
    }

    /// The other pages, then Done.
    private var ending: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.others.isEmpty {
                Text(model.others.contains { PerchVersion.isNewer($0.version, than: model.current?.version ?? "") } ? "OTHER UPDATES" : "EARLIER UPDATES")
                    .font(ArticleType.mono(11, 600))
                    .tracking(1.6)
                    .foregroundStyle(ArticleInk.quiet)
                    .padding(.bottom, 12)
                    .accessibilityAddTraits(.isHeader)
                Rule()
                ForEach(model.others) { other in
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.current = other }
                    } label: {
                        EarlierRow(article: other)
                    }
                    .buttonStyle(.plain)
                    Rule()
                }
            }
            HStack {
                Spacer()
                Button("Done") { model.close() }
                    .buttonStyle(SquareButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 32)
        }
        .padding(.horizontal, ArticleMetrics.margin)
        .padding(.top, 56)
        .padding(.bottom, 40)
    }
}

struct ArticlePage: View {
    let article: WhatsNewArticle
    var animated = true
    @State private var shown = false

    private var still: Bool { !animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var visible: Bool { shown || !animated }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            VStack(alignment: .leading, spacing: 0) {
                head
                Rule().padding(.top, 36).padding(.bottom, 12)
                ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in
                    BlockView(block: block, article: article)
                }
            }
            .padding(.horizontal, ArticleMetrics.margin)
        }
        .onAppear {
            guard animated else { return }
            if still { shown = true } else { withAnimation(.spring(response: 0.7, dampingFraction: 0.88)) { shown = true } }
        }
    }

    /// The picture across the top, faded into the page, with the version standing on its lower edge.
    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let name = article.hero, let image = article.picture(name) {
                    Color.clear
                        .overlay(Image(nsImage: image).resizable().interpolation(.high).scaledToFill())
                        .clipped()
                        .accessibilityElement()
                        .accessibilityLabel(article.heroAlt ?? "")
                        .accessibilityAddTraits(.isImage)
                } else {
                    ArticleInk.raised
                }
            }
            .opacity(visible ? 1 : 0)
            // The traffic lights sit on the picture; a shade keeps them clear.
            LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.22))
                .accessibilityHidden(true)
            LinearGradient(stops: [
                .init(color: ArticleInk.night.opacity(0), location: 0.42),
                .init(color: ArticleInk.night.opacity(0.82), location: 0.82),
                .init(color: ArticleInk.night, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .accessibilityHidden(true)
            Text(article.version)
                .font(ArticleType.display(136, 800))
                .tracking(-5)
                .foregroundStyle(ArticleInk.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.leading, ArticleMetrics.margin - 6)
                .offset(y: visible || still ? 46 : 70)
                .opacity(visible ? 1 : 0)
                .accessibilityHidden(true)
        }
        .frame(width: ArticleMetrics.width, height: ArticleMetrics.hero)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("WHAT'S NEW IN PERCH " + article.version)
                    .foregroundStyle(ArticleInk.accent)
                Spacer()
                if let date = article.shownDate {
                    Text(date.uppercased()).foregroundStyle(ArticleInk.quiet)
                }
            }
            .font(ArticleType.mono(11, 600))
            .tracking(1.6)
            .padding(.top, 72)
            Text(article.title)
                .font(ArticleType.display(42, 720))
                .tracking(-0.8)
                .foregroundStyle(ArticleInk.text)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .accessibilityAddTraits(.isHeader)
            if let dek = article.dek {
                Text(dek)
                    .font(ArticleType.body(19))
                    .foregroundStyle(ArticleInk.quiet)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: ArticleMetrics.measure, alignment: .leading)
                    .padding(.top, 16)
            }
        }
        .opacity(visible ? 1 : 0)
        .offset(y: visible || still ? 0 : 12)
        .animation(still ? nil : .spring(response: 0.7, dampingFraction: 0.9).delay(0.08), value: shown)
    }
}

private struct BlockView: View {
    let block: WhatsNewArticle.Block
    let article: WhatsNewArticle

    var body: some View {
        if let heading = block.heading {
            Text(heading)
                .font(ArticleType.display(26, 660))
                .tracking(-0.3)
                .foregroundStyle(ArticleInk.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 26)
                .padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader)
        }
        if let text = block.text {
            Text(Prose.styled(text, size: 16))
                .foregroundStyle(ArticleInk.body)
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: ArticleMetrics.measure, alignment: .leading)
                .padding(.bottom, 16)
        }
        if let name = block.image, let image = article.picture(name) {
            Figure(images: [image], alt: block.alt, caption: block.caption)
        }
        if let names = block.images {
            let images = names.compactMap { article.picture($0) }
            if !images.isEmpty { Figure(images: images, alt: block.alt, caption: block.caption) }
        }
        if let items = block.list {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 { Rule() }
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Rectangle()
                            .fill(ArticleInk.accent)
                            .frame(width: 6, height: 6)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                            .accessibilityHidden(true)
                        Text(Prose.styled(item, size: 16))
                            .foregroundStyle(ArticleInk.body)
                            .lineSpacing(6)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: ArticleMetrics.measure, alignment: .leading)
                    }
                    .padding(.vertical, 13)
                }
            }
            .padding(.bottom, 16)
        }
    }
}

/// Pictures at the width of the column, with square edges and a hairline around each.
private struct Figure: View {
    let images: [NSImage]
    let alt: String?
    let caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(images.enumerated()), id: \.offset) { _, image in
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .overlay(Rectangle().strokeBorder(ArticleInk.line, lineWidth: 1))
                }
            }
            .frame(width: ArticleMetrics.column, alignment: .leading)
            .accessibilityElement()
            .accessibilityLabel(alt ?? caption ?? "")
            .accessibilityAddTraits(.isImage)
            if let caption {
                Text(caption)
                    .font(ArticleType.body(13))
                    .foregroundStyle(ArticleInk.quiet)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: ArticleMetrics.measure, alignment: .leading)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 28)
    }
}

private struct EarlierRow: View {
    let article: WhatsNewArticle
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(article.version)
                .font(ArticleType.display(24, 760))
                .tracking(-0.6)
                .foregroundStyle(ArticleInk.text)
                .frame(width: 92, alignment: .leading)
            Text(article.title)
                .font(ArticleType.body(15))
                .foregroundStyle(ArticleInk.quiet)
                .lineLimit(1)
            Spacer(minLength: 12)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? ArticleInk.accent : ArticleInk.quiet)
                .offset(x: hovering ? 3 : 0)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 12)
        .background(hovering ? ArticleInk.raised : .clear)
        .padding(.horizontal, -12)
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the page about Perch " + article.version)
    }
}

private struct Rule: View {
    var body: some View {
        Rectangle().fill(ArticleInk.line).frame(height: 1).accessibilityHidden(true)
    }
}

/// A square button with a hairline edge: filled on hover, darker while pressed.
struct SquareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SquareButton(configuration: configuration)
    }

    private struct SquareButton: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(ArticleType.body(14, 600))
                .foregroundStyle(enabled ? ArticleInk.text : ArticleInk.quiet)
                .padding(.horizontal, 26)
                .frame(minHeight: 36)
                .background(configuration.isPressed ? ArticleInk.pressed : hovering ? ArticleInk.raised : .clear)
                .overlay(Rectangle().strokeBorder(hovering ? ArticleInk.quiet : ArticleInk.edge, lineWidth: 1))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// Markdown inside a line: bold in Instrument Sans's own bold, links in the accent, underlined.
@MainActor
enum Prose {
    static func styled(_ text: String, size: CGFloat) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var string = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        let regular = ArticleType.body(size)
        let strong = ArticleType.body(size, 640)
        for run in string.runs {
            let range = run.range
            if run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
                string[range].font = strong
                string[range].foregroundColor = ArticleInk.text
            } else if run.inlinePresentationIntent?.contains(.code) == true {
                string[range].font = ArticleType.mono(size - 1.5)
            } else {
                string[range].font = regular
            }
            if run.link != nil {
                string[range].foregroundColor = ArticleInk.accent
                string[range].underlineStyle = .single
            }
        }
        return string
    }
}

// MARK: Pictures from the command line

/// --whats-new-shot <dir>   pictures of every page: whats-new-<version>.png, the whole page at its
///                          full length, and whats-new-window.png, the window as it opens
///                          (--whats-new-dir <folder> reads the pages from that folder)
@MainActor
enum WhatsNewCheck {
    static func run() -> Bool {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--whats-new-shot"), args.indices.contains(index + 1) else { return false }
        let directory = args[index + 1]
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let model = WhatsNew.shared
        model.reload()
        guard !model.articles.isEmpty else {
            print("no pages in " + (WhatsNewLibrary.root?.path ?? "the app"))
            exit(1)
        }
        var pages = model.articles
        func next() {
            guard let page = pages.first else {
                // Last, the window as it opens on the newest page.
                model.show(activate: false)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    MainActor.assumeIsolated {
                        if let view = model.window?.contentView { write(view, to: directory + "/whats-new-window.png") }
                        print("wrote " + String(model.articles.count) + " pages to " + directory)
                        exit(0)
                    }
                }
                return
            }
            pages.removeFirst()
            model.current = page
            let host = NSHostingView(rootView: WhatsNewView(model: model, scrolls: false))
            let size = host.fittingSize
            host.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: CGRect(x: 40, y: 40, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                MainActor.assumeIsolated {
                    write(host, to: directory + "/whats-new-" + page.version + ".png")
                    print(page.version + ": " + String(Int(size.width)) + "x" + String(Int(size.height)))
                    window.orderOut(nil)
                    next()
                }
            }
        }
        next()
        return true
    }

    private static func write(_ view: NSView, to path: String) {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
