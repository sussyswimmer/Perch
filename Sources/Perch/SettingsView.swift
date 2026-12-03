import AppKit
import SwiftUI

// The settings window: a sidebar of panes on the left, one pane on the right. Every pane is laid
// out on the same two columns, a narrow one for section names and a wide one for controls.

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, layout, widgets, wallpaper, notch, permissions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .layout: return "Layout"
        case .widgets: return "Widgets & Spaces"
        case .wallpaper: return "Wallpaper"
        case .notch: return "Notch & Music"
        case .permissions: return "Permissions"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .layout: return "rectangle.3.group"
        case .widgets: return "square.grid.2x2"
        case .wallpaper: return "photo"
        case .notch: return "rectangle.topthird.inset.filled"
        case .permissions: return "lock"
        }
    }

    var summary: String {
        switch self {
        case .general: return "What Perch does while it runs."
        case .appearance: return "How the dock looks on your desktop."
        case .layout: return "Which apps are pinned, their order, and where the gaps go."
        case .widgets: return "The tiles in the dock, the Spaces that hold them, and how they behave."
        case .wallpaper: return "Desktop pictures Perch draws: gradients, and any picture as rings."
        case .notch: return "The panel at the top of the display, its notices, the clipboard history and the music views."
        case .permissions: return "What macOS lets Perch see and control."
        }
    }
}

@MainActor
final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()
    @Published var pane: SettingsPane = .general
    private init() {}
}

enum SettingsMetrics {
    static let window = CGSize(width: 800, height: 580)
    static let sidebar: CGFloat = 196
    static let margin: CGFloat = 32
    static let labelColumn: CGFloat = 128
    static let gutter: CGFloat = 24
    /// Width of a pane between its margins.
    static let content: CGFloat = window.width - sidebar - 1 - margin * 2
}

struct SettingsView: View {
    @ObservedObject private var router = SettingsRouter.shared
    @ObservedObject private var prefs = Prefs.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color.primary.opacity(0.1))
                .frame(width: 1)
            detail
        }
        .frame(
            minWidth: SettingsMetrics.window.width, maxWidth: .infinity,
            minHeight: SettingsMetrics.window.height, maxHeight: .infinity
        )
        .background(Color(nsColor: .windowBackgroundColor))
        .background(closeShortcut)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Perch")
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.4)
                Text("A dock of your own")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 22)
            .accessibilityElement(children: .combine)

            VStack(spacing: 2) {
                ForEach(Array(SettingsPane.allCases.enumerated()), id: \.element) { index, pane in
                    SidebarRow(pane: pane, index: index, selected: router.pane == pane) { select(pane) }
                }
            }

            Spacer(minLength: 0)

            Text("Version " + version)
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 56)
        .padding(.bottom, 16)
        .frame(width: SettingsMetrics.sidebar, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(VisualEffect(material: .sidebar))
    }

    private var detail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(router.pane.title)
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(router.pane.summary)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 24)
                paneBody
            }
            .padding(.horizontal, SettingsMetrics.margin)
            .padding(.top, 48)
            .padding(.bottom, 32)
            .frame(width: SettingsMetrics.content + SettingsMetrics.margin * 2, alignment: .leading)
        }
        .id(router.pane)
        .transition(.opacity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                if prefs.wallpaperBackdrop {
                    // The desktop picture, blurred and veiled so the text over it stays readable.
                    WallpaperFill().blur(radius: 36).opacity(0.5)
                    Color(nsColor: .windowBackgroundColor).opacity(0.55)
                }
            }
            .clipped()
        }
    }

    @ViewBuilder
    private var paneBody: some View {
        switch router.pane {
        case .general: GeneralPane()
        case .appearance: AppearancePane()
        case .layout: LayoutPane()
        case .widgets: WidgetsPane()
        case .wallpaper: WallpaperPane()
        case .notch: NotchPane()
        case .permissions: PermissionsPane()
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    private func select(_ pane: SettingsPane) {
        guard pane != router.pane else { return }
        if reduceMotion {
            router.pane = pane
        } else {
            withAnimation(.easeOut(duration: 0.14)) { router.pane = pane }
        }
    }

    /// Perch has no menu bar of its own, so Command-W needs a home.
    private var closeShortcut: some View {
        Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
            .keyboardShortcut("w", modifiers: .command)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

private struct SidebarRow: View {
    let pane: SettingsPane
    let index: Int
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: pane.symbol)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .frame(width: 18)
                Text(pane.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.1 : hovering ? 0.05 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(pane.title + " (⌘" + String(index + 1) + ")")
    }
}

/// Press feedback for custom buttons: a slight squeeze, or only a dim with Reduce Motion on.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: Pane building blocks

/// One band of a pane: a rule, the section name in the left column, controls in the right one.
struct SettingsSection<Content: View>: View {
    let title: String
    let note: String?
    let content: Content

    init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Color.primary.opacity(0.12))
                .frame(height: 1)
            HStack(alignment: .top, spacing: SettingsMetrics.gutter) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    if let note { Text(note).settingsCaption() }
                }
                .frame(width: SettingsMetrics.labelColumn, alignment: .leading)
                VStack(alignment: .leading, spacing: 14) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 18)
        }
    }
}

extension View {
    /// Small secondary text under a control or a section name.
    func settingsCaption() -> some View {
        font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let caption { Text(caption).settingsCaption() }
            }
            Spacer(minLength: 12)
            Toggle(isOn: $isOn) { Text(title) }
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var display: (Double) -> String = { String(format: "%.0f", $0) }

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
                .frame(width: 124, alignment: .leading)
            Slider(value: $value, in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(display(value))
            Text(display(value))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}

/// A short list of choices shown side by side.
struct ChoiceRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13))
            Spacer(minLength: 12)
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(label(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
    }
}

// MARK: Dock preview

/// The desktop picture, so the preview shows the dock over what is really behind it.
@MainActor
final class Wallpaper: ObservableObject {
    static let shared = Wallpaper()
    @Published private(set) var image: NSImage?
    private var loading = false
    private var loadedURL: URL?
    private init() {}

    /// Reads the picture again only when the desktop picture has changed.
    func load() {
        guard !loading,
              let screen = NSScreen.main,
              let url = NSWorkspace.shared.desktopImageURL(for: screen),
              url != loadedURL
        else { return }
        loading = true
        loadedURL = url
        Task.detached(priority: .utility) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1400,
            ]
            var thumbnail: CGImage?
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }
            let result = thumbnail
            await MainActor.run {
                self.loading = false
                self.image = result.map { NSImage(cgImage: $0, size: .zero) }
            }
        }
    }
}

/// Fills its frame with the desktop picture, or a plain backdrop when the picture cannot be read
/// (a dynamic or video wallpaper).
struct WallpaperFill: View {
    @ObservedObject private var wallpaper = Wallpaper.shared

    var body: some View {
        Color(white: 0.32)
            .overlay(alignment: .bottom) {
                if let image = wallpaper.image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
            }
            .clipped()
    }
}

/// A small live copy of the dock with the current settings.
struct DockStage: View {
    static let size = CGSize(width: SettingsMetrics.content, height: 124)
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var media = MediaController.shared

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack(alignment: .bottom) {
            WallpaperFill()
            BarPreview(
                tiles: store.visibleTiles(editing: false, playing: media.now != nil),
                look: store.look, pinned: store.space.pinned, h: 44, maxWidth: Self.size.width - 32
            )
            .padding(.bottom, 14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.14)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the dock with the current settings")
        .onAppear { Wallpaper.shared.load() }
    }
}
