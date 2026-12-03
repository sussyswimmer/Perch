import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Wallpapers Perch makes itself: soft and bold gradients, and "rings", which redraws any picture
// as a field of circles sized by brightness. Nothing here changes the desktop until the user
// presses the button that says so.

enum WallpaperMode: String, CaseIterable, Identifiable {
    case light, abstract, rings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .abstract: return "Abstract"
        case .rings: return "Rings"
        }
    }
}

struct WallpaperRecipe: Identifiable, Equatable {
    let name: String
    let base: String
    let colors: [String]
    let seed: UInt64
    var id: String { name }

    static let light: [WallpaperRecipe] = [
        WallpaperRecipe(name: "Morning Haze", base: "#F3EEE8", colors: ["#FFD3B8", "#C9DCFF", "#FFF1C2", "#E7C8F2"], seed: 11),
        WallpaperRecipe(name: "Sea Glass", base: "#EAF4F1", colors: ["#B9EBD9", "#BFD9F5", "#E8F7C8", "#9FD8E0"], seed: 23),
        WallpaperRecipe(name: "Peach Fog", base: "#F8EDE6", colors: ["#FFC2A8", "#FFD9E4", "#FFE7B5", "#F2B8C6"], seed: 37),
        WallpaperRecipe(name: "Lilac Hour", base: "#EFEBF7", colors: ["#CDBDF5", "#F3C4E6", "#BFD4FA", "#E3D8FF"], seed: 41),
        WallpaperRecipe(name: "Linen", base: "#F2EFE9", colors: ["#E2DACB", "#D5DEE6", "#EFE3CF", "#DCD3DE"], seed: 53),
        WallpaperRecipe(name: "Sherbet", base: "#FFF4E8", colors: ["#FFB7A1", "#FFE08A", "#B8F0C8", "#A9D6FF"], seed: 67),
    ]

    static let abstract: [WallpaperRecipe] = [
        WallpaperRecipe(name: "Signal", base: "#07080F", colors: ["#1F4BFF", "#FF3B6B", "#12D6C5", "#7A2CFF"], seed: 101),
        WallpaperRecipe(name: "Lava Lamp", base: "#120408", colors: ["#FF4D1F", "#FFB02E", "#D61F6E", "#6A1BD1"], seed: 113),
        WallpaperRecipe(name: "Deep Field", base: "#02040C", colors: ["#0B3D91", "#1AA6B7", "#3B1E8C", "#0E6BD8"], seed: 127),
        WallpaperRecipe(name: "Arcade", base: "#0A0214", colors: ["#FF2BD6", "#2BE4FF", "#FFE62B", "#6B2BFF"], seed: 139),
        WallpaperRecipe(name: "Northern", base: "#020A0A", colors: ["#19E68C", "#1D7BFF", "#8CFFD2", "#5B2BD6"], seed: 151),
        WallpaperRecipe(name: "Ultraviolet", base: "#08020F", colors: ["#7A1CFF", "#FF2E93", "#2E5BFF", "#C61CFF"], seed: 163),
    ]
}

/// The drawing. Pure functions of their inputs, safe to call off the main thread.
enum WallpaperArt {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    private static func rgb(_ hex: String) -> (CGFloat, CGFloat, CGFloat) {
        var text = hex
        if text.hasPrefix("#") { text.removeFirst() }
        let value = UInt64(text, radix: 16) ?? 0
        return (CGFloat((value >> 16) & 0xFF) / 255, CGFloat((value >> 8) & 0xFF) / 255, CGFloat(value & 0xFF) / 255)
    }

    private static func canvas(_ size: CGSize) -> CGContext? {
        CGContext(
            data: nil, width: max(1, Int(size.width)), height: max(1, Int(size.height)),
            bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    /// Overlapping pools of color. A higher intensity makes the pools smaller and more defined.
    static func gradient(_ recipe: WallpaperRecipe, intensity: Double, size: CGSize) -> CGImage? {
        guard let context = canvas(size) else { return nil }
        let base = rgb(recipe.base)
        context.setFillColor(red: base.0, green: base.1, blue: base.2, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        // A small generator with a fixed seed, so a recipe always draws the same picture.
        var state = recipe.seed &* 0x9E37_79B9_7F4A_7C15
        func next() -> CGFloat {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return CGFloat((z ^ (z >> 31)) % 10_000) / 10_000
        }
        let reach = max(size.width, size.height)
        for round in 0..<2 {
            for hex in recipe.colors {
                let color = rgb(hex)
                let center = CGPoint(x: next() * size.width, y: next() * size.height)
                let radius = reach * (0.75 - 0.4 * CGFloat(intensity)) * (0.7 + 0.5 * next()) * (round == 0 ? 1 : 0.6)
                let alpha: CGFloat = round == 0 ? 0.95 : 0.7
                guard let gradient = CGGradient(
                    colorSpace: space,
                    colorComponents: [color.0, color.1, color.2, alpha, color.0, color.1, color.2, alpha * 0.45, color.0, color.1, color.2, 0],
                    locations: [0, 0.45, 1], count: 3
                ) else { continue }
                context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
            }
        }
        return context.makeImage()
    }

    /// The picture as rings on black: one ring per cell, larger and heavier where the picture is
    /// brighter, in the picture's own color.
    static func rings(from image: CGImage, cell: CGFloat, size: CGSize) -> CGImage? {
        let cell = max(cell, 3)
        let columns = max(1, Int(ceil(size.width / cell)))
        let rows = max(1, Int(ceil(size.height / cell)))
        guard
            let small = CGContext(
                data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            let context = canvas(size)
        else { return nil }
        // Shrink the picture to one pixel per cell, filling the frame.
        small.interpolationQuality = .high
        let scale = max(CGFloat(columns) / CGFloat(image.width), CGFloat(rows) / CGFloat(image.height))
        let drawn = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        small.draw(image, in: CGRect(
            x: (CGFloat(columns) - drawn.width) / 2, y: (CGFloat(rows) - drawn.height) / 2,
            width: drawn.width, height: drawn.height
        ))
        guard let pixels = small.data?.assumingMemoryBound(to: UInt8.self) else { return nil }

        context.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        // Center the grid, so partial cells are shared between opposite edges.
        let originX = (size.width - CGFloat(columns) * cell) / 2
        let originY = (size.height - CGFloat(rows) * cell) / 2
        for row in 0..<rows {
            for column in 0..<columns {
                let offset = (row * columns + column) * 4
                let r = CGFloat(pixels[offset]) / 255
                let g = CGFloat(pixels[offset + 1]) / 255
                let b = CGFloat(pixels[offset + 2]) / 255
                let light = 0.2126 * r + 0.7152 * g + 0.0722 * b
                // Lift the color toward full strength; the ring's size already carries brightness.
                let lift = min(2.4, 0.92 / max(max(r, max(g, b)), 0.05))
                // The eye reads ring size roughly as its square, so brightness is eased first.
                let response = pow(light, 0.6)
                let line = cell * (0.08 + 0.14 * response)
                let radius = cell * (0.16 + 0.21 * response)
                // The bitmap's first row is the top of the picture; drawing starts at the bottom.
                let center = CGPoint(
                    x: originX + (CGFloat(column) + 0.5) * cell,
                    y: size.height - originY - (CGFloat(row) + 0.5) * cell
                )
                context.setStrokeColor(red: min(r * lift, 1), green: min(g * lift, 1), blue: min(b * lift, 1), alpha: 0.3 + 0.7 * min(response * 1.3, 1))
                context.setLineWidth(line)
                context.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
        }
        return context.makeImage()
    }

    static func png(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}

@MainActor
final class WallpaperStudio: ObservableObject {
    static let shared = WallpaperStudio()

    @Published var mode = WallpaperMode.abstract { didSet { render() } }
    @Published var index = 0 { didSet { render() } }
    /// 0 is soft, 1 is defined.
    @Published var intensity = 0.45 { didSet { render() } }
    /// Ring spacing in points.
    @Published var ringSize = 14.0 { didSet { render() } }
    @Published var allScreens = true
    @Published private(set) var source: CGImage?
    @Published private(set) var preview: NSImage?
    @Published private(set) var working = false
    @Published private(set) var note: String?

    private static let previewSize = CGSize(width: 640, height: 400)
    private static var folder: URL { LayoutStore.directory.appendingPathComponent("Wallpapers", isDirectory: true) }

    private init() { render() }

    var recipes: [WallpaperRecipe] { mode == .light ? WallpaperRecipe.light : WallpaperRecipe.abstract }
    var recipe: WallpaperRecipe { recipes[min(max(index, 0), recipes.count - 1)] }
    var canApply: Bool { !working && (mode != .rings || source != nil) }
    var hasOriginal: Bool { UserDefaults.standard.string(forKey: "wallpaper.original") != nil }

    var title: String { mode == .rings ? "Rings" : recipe.name }

    /// Steps through every gradient, light ones first, for the wallpaper tile.
    func step(_ offset: Int) {
        let all: [(WallpaperMode, Int)] = WallpaperRecipe.light.indices.map { (.light, $0) } + WallpaperRecipe.abstract.indices.map { (.abstract, $0) }
        let here = all.firstIndex { $0.0 == mode && $0.1 == index } ?? (offset > 0 ? -1 : 0)
        let next = all[(here + offset + all.count) % all.count]
        mode = next.0
        index = next.1
    }

    func load(_ url: URL) {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ]
        guard
            let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
        else {
            note = "Perch could not read that file as a picture."
            return
        }
        note = nil
        source = image
        mode = .rings
        render()
    }

    func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use Picture"
        if panel.runModal() == .OK, let url = panel.url { load(url) }
    }

    private func image(size: CGSize, scale: CGFloat) -> CGImage? {
        Self.draw(mode: mode, recipe: recipe, intensity: intensity, ringSize: ringSize, source: source, size: size, scale: scale)
    }

    nonisolated private static func draw(mode: WallpaperMode, recipe: WallpaperRecipe, intensity: Double, ringSize: Double,
                                         source: CGImage?, size: CGSize, scale: CGFloat) -> CGImage? {
        switch mode {
        case .light, .abstract:
            return WallpaperArt.gradient(recipe, intensity: intensity, size: size)
        case .rings:
            guard let source else { return nil }
            return WallpaperArt.rings(from: source, cell: CGFloat(ringSize) * scale, size: size)
        }
    }

    /// Redraws the small preview. Cheap enough to run on every slider step.
    private func render() {
        let screenWidth = NSScreen.main?.frame.width ?? 1440
        let made = image(size: Self.previewSize, scale: Self.previewSize.width / screenWidth)
        preview = made.map { NSImage(cgImage: $0, size: Self.previewSize) }
    }

    /// Draws the picture at full screen size, saves it, and sets it as the desktop picture.
    func apply() {
        guard canApply else { return }
        let screens = allScreens ? NSScreen.screens : [NSScreen.main].compactMap { $0 }
        guard let largest = screens.max(by: { $0.frame.width * $0.backingScaleFactor < $1.frame.width * $1.backingScaleFactor }) else { return }
        let scale = largest.backingScaleFactor
        let size = CGSize(width: largest.frame.width * scale, height: largest.frame.height * scale)
        // Remember the picture from before Perch's first wallpaper, so it can be put back.
        if !hasOriginal, let current = NSWorkspace.shared.desktopImageURL(for: largest), !current.path.hasPrefix(Self.folder.path) {
            UserDefaults.standard.set(current.path, forKey: "wallpaper.original")
        }
        working = true
        note = nil
        let (mode, recipe, intensity, ringSize, source) = (mode, recipe, intensity, ringSize, source)
        let folder = Self.folder
        Task.detached(priority: .userInitiated) {
            var saved: URL?
            if let image = Self.draw(mode: mode, recipe: recipe, intensity: intensity, ringSize: ringSize, source: source, size: size, scale: scale) {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                // A new name each time: macOS does not reload a picture whose path has not changed.
                let url = folder.appendingPathComponent("perch-\(Int(Date().timeIntervalSince1970)).png")
                if WallpaperArt.png(image, to: url) { saved = url }
            }
            let result = saved
            await MainActor.run {
                self.working = false
                guard let result else {
                    self.note = "Perch could not save the wallpaper."
                    return
                }
                self.set(result, on: screens)
                self.prune(keeping: result)
            }
        }
    }

    /// Saves a picture drawn elsewhere (the artwork of a track) and sets it as the desktop picture of one display.
    func applyPicture(_ image: CGImage, on screen: NSScreen) {
        if !hasOriginal, let current = NSWorkspace.shared.desktopImageURL(for: screen), !current.path.hasPrefix(Self.folder.path) {
            UserDefaults.standard.set(current.path, forKey: "wallpaper.original")
        }
        let folder = Self.folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("perch-\(Int(Date().timeIntervalSince1970)).png")
        guard WallpaperArt.png(image, to: url) else {
            note = "Perch could not save the wallpaper."
            return
        }
        set(url, on: [screen])
        prune(keeping: url)
    }

    private func set(_ url: URL, on screens: [NSScreen]) {
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ]
        var failed = false
        for screen in screens {
            do {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
            } catch {
                failed = true
            }
        }
        note = failed ? "macOS did not accept the wallpaper on every display." : "Wallpaper set."
    }

    func restoreOriginal() {
        guard let path = UserDefaults.standard.string(forKey: "wallpaper.original") else { return }
        guard FileManager.default.fileExists(atPath: path) else {
            note = "The earlier picture is no longer at " + path
            return
        }
        set(URL(fileURLWithPath: path), on: NSScreen.screens)
        UserDefaults.standard.removeObject(forKey: "wallpaper.original")
        note = "The earlier wallpaper is back."
    }

    /// Keeps the newest few wallpapers Perch made and removes the older files.
    private func prune(keeping current: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        let old = files.filter { $0.lastPathComponent.hasPrefix("perch-") && $0 != current }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(3)
        for file in old { try? FileManager.default.removeItem(at: file) }
    }

    /// Writes one picture of each kind into a folder, for the --wallpaper-test development aid.
    func writeSamples(to directory: String, picture: URL?) {
        let size = CGSize(width: 1440, height: 900)
        for recipe in [WallpaperRecipe.light[0], WallpaperRecipe.abstract[0], WallpaperRecipe.abstract[3]] {
            if let image = WallpaperArt.gradient(recipe, intensity: 0.45, size: size) {
                _ = WallpaperArt.png(image, to: URL(fileURLWithPath: directory + "/wallpaper-" + recipe.name.replacingOccurrences(of: " ", with: "-") + ".png"))
            }
        }
        let chosen = picture ?? NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        let base = chosen.flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            ?? WallpaperArt.gradient(WallpaperRecipe.abstract[1], intensity: 0.8, size: CGSize(width: 720, height: 450))
        if let base, let image = WallpaperArt.rings(from: base, cell: 14, size: size) {
            _ = WallpaperArt.png(image, to: URL(fileURLWithPath: directory + "/wallpaper-rings.png"))
        }
    }
}

// MARK: Settings pane

struct WallpaperPane: View {
    @ObservedObject private var studio = WallpaperStudio.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Kind", selection: $studio.mode) {
                ForEach(WallpaperMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.bottom, 12)

            stage.padding(.bottom, 24)

            if studio.mode == .rings {
                SettingsSection("Picture", note: "Any picture works. Strong shapes and few colors read best.") {
                    HStack(spacing: 8) {
                        Button("Choose Picture…") { studio.chooseImage() }
                        Text("or drop one on the preview").settingsCaption()
                    }
                    SliderRow(title: "Ring size", value: $studio.ringSize, range: 6...40, display: { String(Int($0.rounded())) + " pt" })
                }
            } else {
                SettingsSection("Picture") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), alignment: .leading, spacing: 12) {
                        ForEach(Array(studio.recipes.enumerated()), id: \.element.id) { index, recipe in
                            RecipeSwatch(recipe: recipe, selected: index == studio.index) { studio.index = index }
                        }
                    }
                    SliderRow(title: "Definition", value: $studio.intensity, range: 0...1, display: { String(Int(($0 * 100).rounded())) + "%" })
                    Text("Low is a soft wash of color. High pulls the colors apart into pools.").settingsCaption()
                }
            }
            SettingsSection("Desktop") {
                if NSScreen.screens.count > 1 {
                    ChoiceRow(title: "Displays", selection: $studio.allScreens, options: [true, false], label: { $0 ? "All" : "Main only" })
                }
                HStack(spacing: 8) {
                    Button(studio.working ? "Drawing…" : "Set as Wallpaper") { studio.apply() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!studio.canApply)
                    if studio.hasOriginal {
                        Button("Put Back the Earlier Wallpaper") { studio.restoreOriginal() }
                    }
                    Spacer(minLength: 0)
                }
                if let note = studio.note {
                    Text(note).settingsCaption()
                } else {
                    Text("The desktop changes only when you press the button. Perch remembers the picture you have now, so you can put it back.")
                        .settingsCaption()
                }
            }
            SettingsSection("This window") {
                ToggleRow(
                    title: "Show the wallpaper behind Settings",
                    caption: "A blurred copy of the desktop picture behind these panes.",
                    isOn: $prefs.wallpaperBackdrop
                )
            }
        }
    }

    private var stage: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ZStack {
            Color.black
            if let preview = studio.preview {
                Image(nsImage: preview).resizable().aspectRatio(contentMode: .fill)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.plus").font(.system(size: 26))
                    Text("Drop a picture here, or click to choose one").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(width: SettingsMetrics.content, height: 230)
        .clipShape(shape)
        .overlay(shape.strokeBorder(targeted ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: targeted ? 2 : 1))
        .contentShape(shape)
        .onTapGesture { if studio.mode == .rings { studio.chooseImage() } }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadURLs(providers) { studio.load($0) }
            return true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wallpaper preview: " + studio.title)
        .accessibilityAddTraits(studio.mode == .rings ? .isButton : [])
    }
}

private struct RecipeSwatch: View {
    let recipe: WallpaperRecipe
    let selected: Bool
    let action: () -> Void
    @State private var image: NSImage?

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    Color(hex: recipe.base)
                    if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }
                }
                .frame(height: 52)
                .clipShape(frame)
                .overlay(frame.strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.14), lineWidth: selected ? 2 : 1))
                Text(recipe.name).font(.system(size: 12, weight: selected ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(recipe.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .task {
            let size = CGSize(width: 240, height: 110)
            image = WallpaperArt.gradient(recipe, intensity: 0.45, size: size).map { NSImage(cgImage: $0, size: size) }
        }
    }
}

// MARK: Dock tile

/// Steps through the generated wallpapers from the dock and sets the one in view.
struct WallpaperTile: View {
    let spec: TileSpec
    @ObservedObject private var studio = WallpaperStudio.shared
    @Environment(\.tile) private var t

    var body: some View {
        TileShell(spec.size) {
            HStack(spacing: 5 * t.u) {
                ZStack {
                    Color.black
                    if let preview = studio.preview {
                        Image(nsImage: preview).resizable().aspectRatio(contentMode: .fill)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: t.h - 12 * t.u)
                .clipShape(RoundedRectangle(cornerRadius: max(4, t.radius - 6 * t.u), style: .continuous))
                .accessibilityLabel("Wallpaper: " + studio.title)
                VStack(spacing: 3 * t.u) {
                    HStack(spacing: 3 * t.u) {
                        button(studio.working ? "hourglass" : "checkmark", "Set " + studio.title + " as the wallpaper") { studio.apply() }
                        button("gearshape.fill", "Wallpaper settings") { AppDelegate.shared?.showSettings(pane: .wallpaper) }
                    }
                    HStack(spacing: 3 * t.u) {
                        button("arrow.left", "Previous wallpaper") { studio.step(-1) }
                        button("arrow.right", "Next wallpaper") { studio.step(1) }
                    }
                }
            }
            .padding(.horizontal, 6 * t.u)
        }
        .help(studio.title)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8.5 * t.u, weight: .bold))
                .frame(width: 20 * t.u, height: 19 * t.u)
                .background(t.faint, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .help(label)
    }
}
