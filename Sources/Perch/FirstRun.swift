import AppKit
import SwiftUI

/// The first run: three short steps in one small window instead of all of Settings. Pick a
/// starting point for the dock, choose whether it hides, and go. Settings open only when asked.
@MainActor
final class FirstRun: NSObject, NSWindowDelegate {
    static let shared = FirstRun()
    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        // The opening plays once, here, and opens into this window.
        OpeningAnimation.shared.play(into: window)
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: FirstRunView { [weak self] in self?.close() })
        hosting.sizingOptions = []
        let window = NSWindow(contentViewController: hosting)
        window.title = "Welcome to Perch"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(FirstRunView.size)
        window.center()
        return window
    }
}

struct FirstRunView: View {
    static let size = CGSize(width: 620, height: 470)
    let finish: () -> Void

    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var step: Int
    @State private var choice = "current"

    /// `step` opens another step than the first, for the snapshot of each step.
    init(step: Int = 0, finish: @escaping () -> Void) {
        _step = State(initialValue: step)
        self.finish = finish
    }

    /// Starting points: the dock as it is now, and three presets.
    private static let presets = ["Deep Work", "Daybreak", "Listening Room"]
    private var starts: [(id: String, name: String, tiles: [TileSpec], look: Look)] {
        var list: [(id: String, name: String, tiles: [TileSpec], look: Look)] = [
            ("current", "As it is", store.visibleTiles(editing: false, playing: true), store.look),
        ]
        for name in Self.presets {
            if let preset = Preset.all.first(where: { $0.name == name }) {
                list.append((name, name, store.presetTiles(preset), Palette.named(preset.palette).look))
            }
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Step " + String(step + 1) + " of 3")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.bottom, 6)
            Group {
                switch step {
                case 0: startStep
                case 1: hideStep
                default: doneStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            buttons
        }
        .padding(.horizontal, 32)
        .padding(.top, 44)
        .padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            ZStack {
                VisualEffect(material: .hudWindow)
                Color.black.opacity(0.2)
            }
            .ignoresSafeArea()
        }
        .animation(.easeOut(duration: 0.15), value: step)
    }

    // MARK: Steps

    private var startStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Choose a starting point").font(.system(size: 22, weight: .bold))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(starts, id: \.id) { start in
                    StartCard(name: start.name, tiles: start.tiles, look: start.look, selected: choice == start.id) {
                        choice = start.id
                    }
                }
            }
        }
    }

    private var hideStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Should the dock hide?").font(.system(size: 22, weight: .bold))
            VStack(spacing: 0) {
                option("Always show the dock", selected: !prefs.autohide) { prefs.autohide = false }
                Rectangle().fill(SettingsTheme.rule).frame(height: 1).padding(.horizontal, 14)
                option("Hide it until the pointer reaches the bottom edge", selected: prefs.autohide) { prefs.autohide = true }
            }
            .background(RoundedRectangle(cornerRadius: SettingsMetrics.card, style: .continuous).fill(SettingsTheme.card))
        }
    }

    private var doneStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Perch is ready").font(.system(size: 22, weight: .bold))
            VStack(spacing: 0) {
                fact("dock.rectangle", "The dock", "At the bottom of the screen")
                Rectangle().fill(SettingsTheme.rule).frame(height: 1).padding(.horizontal, 14)
                fact("rectangle.topthird.inset.filled", "The notch panel", NotchKey.shared.combo.map { "Point at the top of the screen, or press " + $0.display } ?? "Point at the top of the screen")
                Rectangle().fill(SettingsTheme.rule).frame(height: 1).padding(.horizontal, 14)
                fact("gearshape", "Settings", "In the menu bar icon")
            }
            .background(RoundedRectangle(cornerRadius: SettingsMetrics.card, style: .continuous).fill(SettingsTheme.card))
        }
    }

    private func option(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(selected ? Color(nsColor: .controlAccentColor) : Color.secondary)
                Text(title).font(.system(size: 13.5))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(.secondary).frame(width: 22)
            Text(title).font(.system(size: 13.5, weight: .medium))
            Spacer(minLength: 12)
            Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 10) {
            if step > 0 {
                Button("Back") { step -= 1 }
                    .controlSize(.large)
            }
            Spacer()
            if step == 2 {
                Button("Open Settings") {
                    finish()
                    AppDelegate.shared?.showSettings()
                }
                .controlSize(.large)
            }
            Button(step == 2 ? "Done" : "Continue", action: next)
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func next() {
        switch step {
        case 0:
            if choice != "current", let preset = Preset.all.first(where: { $0.name == choice }) { store.apply(preset) }
            step = 1
        case 1:
            step = 2
        default:
            finish()
        }
    }
}

/// A starting point: its bar on the wallpaper, and its name.
private struct StartCard: View {
    let name: String
    let tiles: [TileSpec]
    let look: Look
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let frame = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                GeometryReader { proxy in
                    ZStack {
                        WallpaperFill()
                        BarPreview(tiles: tiles, look: look, pinned: [], h: 40, maxWidth: proxy.size.width - 20)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(height: 96)
                .clipShape(frame)
                .overlay { if selected { frame.strokeBorder(Color(nsColor: .controlAccentColor), lineWidth: 2) } }
                Text(name)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
