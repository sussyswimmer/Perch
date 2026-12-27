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
        window.makeKeyAndOrderFront(nil)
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
        let window = perchWindow(hosting, title: "Welcome to Perch", delegate: self)
        window.setContentSize(FirstRunView.size)
        window.center()
        return window
    }
}

struct FirstRunView: View {
    static let size = CGSize(width: 620, height: 540)
    let finish: () -> Void

    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var store = LayoutStore.shared
    @State private var step: Int
    @State private var choice = "current"
    /// The starting point the dock has taken, or nil while it is as it was.
    @State private var taken: String?

    /// `step` opens another step than the first, for the snapshot of each step.
    init(step: Int = 0, finish: @escaping () -> Void) {
        _step = State(initialValue: step)
        self.finish = finish
    }

    /// Starting points: the dock as it is now, and three presets.
    private static let presets = ["Deep Work", "Daybreak", "Listening Room"]
    private var starts: [(id: String, name: String, tiles: [TileSpec], look: Look)] {
        // After Back the dock already shows a starting point, and "As it is" is what was there before.
        let before = taken == nil ? nil : store.beforePreset
        var list: [(id: String, name: String, tiles: [TileSpec], look: Look)] = [
            ("current", "As it is", before?.tiles ?? store.visibleTiles(editing: false, playing: true), before?.look ?? store.look),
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
            hero
            VStack(alignment: .leading, spacing: 0) {
                FilmLabel("Step " + String(step + 1) + " of 3")
                    .padding(.bottom, 10)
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
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Film.ground)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(Film.ease, value: step)
    }

    /// The film's lines across the top, seen from a different place at each step. The words sit
    /// below them on the clear ground.
    private var hero: some View {
        LineField(shape: .rise, size: 0.5, x: [0.64, 0.42, 0.74][min(step, 2)], y: 0.6, light: .drift, mirror: step == 1)
            .frame(width: Self.size.width, height: 112)
            .overlay(alignment: .bottom) { FilmRule() }
    }

    // MARK: Steps

    private var startStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Choose a starting point").filmHeading(22).foregroundStyle(Film.ink)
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
            Text("Should the dock hide?").filmHeading(22).foregroundStyle(Film.ink)
            VStack(spacing: 0) {
                FirstRunOption(title: "Always show the dock", selected: !prefs.autohide) { prefs.autohide = false }
                FilmRule()
                FirstRunOption(title: "Hide it until the pointer reaches the bottom edge", selected: prefs.autohide) { prefs.autohide = true }
            }
            .filmPane()
        }
    }

    private var doneStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Perch is ready").filmHeading(22).foregroundStyle(Film.ink)
            VStack(spacing: 0) {
                fact("dock.rectangle", "The dock", "At the bottom of the screen")
                FilmRule()
                fact("rectangle.topthird.inset.filled", "The notch panel", NotchKey.shared.combo.map { "Point at the top of the screen, or press " + $0.display } ?? "Point at the top of the screen")
                FilmRule()
                fact("gearshape", "Settings", "In the menu bar icon")
            }
            .filmPane()
        }
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Film.secondary).frame(width: 22)
            Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Film.ink)
            Spacer(minLength: 12)
            Text(detail).font(.system(size: 13)).foregroundStyle(Film.secondary).lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 10) {
            if step > 0 {
                Button("Back") { step -= 1 }
                    .buttonStyle(FilmButtonStyle(kind: .secondary, height: 32))
            }
            Spacer()
            if step == 2 {
                Button("Open Settings") {
                    finish()
                    AppDelegate.shared?.showSettings()
                }
                .buttonStyle(FilmButtonStyle(kind: .secondary, height: 32))
            }
            Button(step == 2 ? "Done" : "Continue", action: next)
                .buttonStyle(FilmButtonStyle(kind: .primary, height: 32))
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Gives the dock the starting point that was chosen. One taken before goes first, so "As it is"
    /// brings back the dock as it was, and Back and Continue alone change nothing.
    private func takeChoice() {
        guard choice != taken ?? "current" else { return }
        if taken != nil { store.undoPreset() }
        taken = nil
        guard let preset = Preset.all.first(where: { $0.name == choice }) else { return }
        store.apply(preset)
        taken = choice
    }

    private func next() {
        switch step {
        case 0:
            takeChoice()
            step = 1
        case 1:
            step = 2
        default:
            finish()
        }
    }
}

/// One answer of a step: a round mark, filled when chosen, and the row lit under the pointer.
private struct FirstRunOption: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().strokeBorder(selected ? Film.ink : Film.strong, lineWidth: 1)
                    if selected { Circle().fill(Film.ink).padding(3) }
                }
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13.5))
                    .foregroundStyle(selected ? Film.ink : Film.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            // The light sits 4 pt inside the pane, so its corner is the pane's less 4.
            .background { Film.shape(Film.Radius.l - 4).fill(selected ? Film.selected : hovering ? Film.hover : Color.clear).padding(4) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Film.ease, value: hovering)
        .animation(Film.ease, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
                .clipShape(Film.shape(Film.Radius.l))
                .overlay { Film.shape(Film.Radius.l).strokeBorder(selected ? Film.ink : Film.hairline, lineWidth: selected ? 2 : 1) }
                Text(name)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Film.ink : Film.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
