import AppKit
import SwiftUI

// The screens one level below the Tools tab of the menu bar panel.

struct PanelPageView: View {
    let page: PanelPage
    @ObservedObject private var model = MenuPanel.shared

    var body: some View {
        FittedScroll(limit: model.plain ? 4000 : model.bodyLimit + 44) {
            VStack(alignment: .leading, spacing: 12) {
                switch page {
                case .cleaner: CleanerPage()
                case .uninstaller: UninstallerPage()
                case .brew: BrewPage()
                case .media: MediaPage()
                case .processes: ProcessesPage()
                case .ports: PortsPage()
                case .images: ImagesPage()
                case .colors: ColorsPage()
                case .layout: LayoutPage()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The button a page ends on: the one thing it is there to do.
private struct PageAction: View {
    let title: String
    var symbol: String?
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(.small) } else if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .semibold)) }
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34)
        }
        .buttonStyle(PanelButtonStyle(selected: true))
    }
}

private struct PageField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(PanelStyle.faint).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(PanelStyle.title)
                .foregroundStyle(PanelStyle.text)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: PanelStyle.inner + 1, style: .continuous).fill(PanelStyle.card))
    }
}

/// A row that can be ticked, with a size at its right end. A row that starts unticked says why in
/// one line, and a row that can't be ticked says what stops it.
private struct SizedRow: View {
    @Binding var item: CleanupItem

    var body: some View {
        Toggle(isOn: $item.chosen) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                    Text(item.detail).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim).lineLimit(2).truncationMode(.middle)
                    if let locked = item.locked {
                        Text(locked).font(PanelStyle.caption).foregroundStyle(PanelStyle.warn).lineLimit(1)
                    } else if !item.chosen, let reason = item.reason {
                        Text(reason).font(PanelStyle.caption).foregroundStyle(PanelStyle.faint).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                Text(item.bytes > 0 ? DiskSize.text(item.bytes) : "–").font(PanelStyle.number).foregroundStyle(PanelStyle.dim)
            }
        }
        .toggleStyle(.checkbox)
        .tint(PanelStyle.accent)
        .disabled(!item.selectable)
    }
}

// MARK: Cleaner

struct CleanerPage: View {
    @ObservedObject private var cleaner = Cleaner.shared
    @ObservedObject private var scanner = CleanupScanner.shared

    /// The panel shows this many rows of a group; the rest are in the full view.
    private static let shown = 5

    /// The groups in the order of the rules, the ones that are buttons (the Trash, Homebrew,
    /// purgeable space) included.
    private var groups: [CleanupCategory] {
        var out: [CleanupCategory] = []
        for item in scanner.items where !out.contains(item.category) { out.append(item.category) }
        return out
    }

    /// A row of the scanner's list, found by its id, so a tick lands on the right row while rows still arrive.
    private func binding(_ item: CleanupItem) -> Binding<CleanupItem> {
        Binding(
            get: { scanner.items.first { $0.id == item.id } ?? item },
            set: { new in
                if let index = scanner.items.firstIndex(where: { $0.id == new.id }) { scanner.items[index] = new }
            }
        )
    }

    var body: some View {
        if groups.isEmpty {
            PanelSection(title: "Safe to clear") {
                PanelCard { PanelNote(text: cleaner.scanning ? "Measuring…" : cleaner.note ?? "Nothing to clean") }
            }
        } else {
            ForEach(groups, id: \.self) { category in
                let rows = scanner.items.filter { $0.category == category }
                PanelSection(title: category.title) {
                    PanelCard {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(rows.prefix(Self.shown)) { item in
                                if item.action == nil { SizedRow(item: binding(item)) } else { ActionRow(item: item) }
                            }
                            if rows.count > Self.shown {
                                Button { openFullView() } label: {
                                    Text(String(rows.count - Self.shown) + " more").font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(String(rows.count - Self.shown) + " more " + category.title + " in Perch Cleaner")
                            }
                        }
                    }
                }
            }
            if scanner.scanning { PanelNote(text: "Measuring…") }
        }
        if let note = cleaner.note, !groups.isEmpty { PanelNote(text: note, symbol: "checkmark.circle") }
        PageAction(title: cleaner.chosenBytes > 0 ? "Move " + DiskSize.text(cleaner.chosenBytes) + " to the Trash" : "Nothing is ticked", symbol: "trash.fill", busy: cleaner.scanning) { cleaner.clean() }
            .disabled(cleaner.chosenBytes == 0 || cleaner.scanning)
            .onAppear {
                // A list measured in the last five minutes stays, with the ticks the user set.
                let stale = scanner.scannedAt.map { Date().timeIntervalSince($0) > 300 } ?? true
                if !MenuPanel.shared.plain, scanner.items.isEmpty || stale { cleaner.scan() }
            }
        Button { openFullView() } label: {
            Text("Open Perch Cleaner").font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 32)
        }
        .buttonStyle(PanelButtonStyle())
    }

    private func openFullView() {
        MenuPanel.shared.close()
        CleanupWindow.shared.show(.cleanup)
    }
}

/// A row that is a button: the Trash, Homebrew's old files, purgeable space, old simulators.
private struct ActionRow: View {
    let item: CleanupItem
    @ObservedObject private var cleaner = Cleaner.shared

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(2)
                Text(item.locked ?? item.detail).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 6)
            Text(item.bytes > 0 ? DiskSize.text(item.bytes) : "–").font(PanelStyle.number).foregroundStyle(PanelStyle.dim)
            if let action = item.action, item.locked == nil {
                if cleaner.acting == item.category {
                    ProgressView().controlSize(.small)
                } else {
                    Button { cleaner.perform(item, fromPanel: true) } label: {
                        Text(Self.label(action)).font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                    }
                    .buttonStyle(PanelButtonStyle())
                    .disabled(cleaner.acting != nil)
                    .accessibilityLabel(action.command)
                }
            }
        }
    }

    /// Short words for the panel's narrow rows; the question after the click names the command.
    private static func label(_ action: CleanupAction) -> String {
        switch action {
        case .emptyTrash: return "Empty"
        case .brewCleanup: return "brew cleanup"
        case .deleteSimulators: return "Delete"
        case .freePurgeable: return "Free Up"
        }
    }
}

// MARK: Uninstaller

struct UninstallerPage: View {
    @ObservedObject private var tools = Uninstaller.shared

    var body: some View {
        if let app = tools.selected {
            PanelSection(title: app.name) {
                PanelCard {
                    VStack(alignment: .leading, spacing: 10) {
                        if tools.parts.isEmpty { PanelNote(text: "Looking for what it left behind…") }
                        ForEach($tools.parts) { $part in SizedRow(item: $part) }
                    }
                }
            }
            if let note = tools.note { PanelNote(text: note, symbol: "exclamationmark.triangle") }
            let total = tools.parts.filter(\.chosen).reduce(Int64(0)) { $0 + $1.bytes }
            HStack(spacing: PanelStyle.gap) {
                Button { tools.choose(nil) } label: {
                    Text("Cancel").font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 34)
                }
                .buttonStyle(PanelButtonStyle())
                PageAction(title: "Move " + DiskSize.text(total) + " to the Trash", symbol: "trash.fill", busy: tools.busy) { tools.uninstall() }
                    .disabled(tools.busy || total == 0)
            }
        } else {
            PageField(prompt: "Find an app", text: $tools.query)
            if let note = tools.note { PanelNote(text: note, symbol: "checkmark.circle") }
            PanelCard(padding: 4) {
                VStack(spacing: 2) {
                    if tools.shown.isEmpty { PanelNote(text: tools.apps.isEmpty ? "Reading Applications…" : "No app has that name.").padding(6) }
                    ForEach(tools.shown.prefix(40)) { app in
                        Button { tools.choose(app) } label: {
                            HStack(spacing: 8) {
                                AppIcon(path: app.url.path, size: 20)
                                Text(app.name).font(PanelStyle.title).lineLimit(1)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(PanelStyle.faint).accessibilityHidden(true)
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 32)
                        }
                        .buttonStyle(PanelButtonStyle(compact: true))
                    }
                }
            }
            .onAppear { if !MenuPanel.shared.plain { tools.load() } }
        }
    }
}

// MARK: Homebrew

struct BrewPage: View {
    @ObservedObject private var brew = Brew.shared

    var body: some View {
        if !(brew.installed || MenuPanel.shared.plain) {
            PanelCard { PanelNote(text: "Homebrew isn’t installed", symbol: "mug") }
        } else {
            if let count = brew.count {
                HStack(spacing: PanelStyle.gap) {
                    PanelStat(title: "Tools", value: String(count.formulae), symbol: "terminal.fill")
                    PanelStat(title: "Apps", value: String(count.casks), symbol: "app.fill")
                    PanelStat(title: "Out of date", value: String(brew.outdated.count), symbol: "arrow.up.circle.fill", color: brew.outdated.isEmpty ? PanelStyle.text : PanelStyle.warn)
                }
            }
            if !brew.outdated.isEmpty {
                PanelSection(title: "Out of date") {
                    PanelCard {
                        VStack(spacing: 9) {
                            ForEach(brew.outdated) { package in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(package.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                                        Text(package.installed + " → " + package.latest).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Button { brew.upgrade(package) } label: {
                                        Text("Update").font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                                    }
                                    .buttonStyle(PanelButtonStyle())
                                    .disabled(brew.busy != nil)
                                    .accessibilityLabel("Update " + package.name)
                                }
                            }
                        }
                    }
                }
            }
            if let busy = brew.busy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(busy).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                }
                .padding(.horizontal, 4)
            }
            if let note = brew.note { PanelNote(text: note) }
            HStack(spacing: PanelStyle.gap) {
                Button { brew.check(fetch: true) } label: {
                    Text("Check now").font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).frame(height: 34)
                }
                .buttonStyle(PanelButtonStyle())
                .disabled(brew.busy != nil)
                if !brew.outdated.isEmpty {
                    PageAction(title: "Update all", symbol: "arrow.up.circle.fill") { brew.upgrade(nil) }.disabled(brew.busy != nil)
                }
            }
            .onAppear { if !MenuPanel.shared.plain, brew.count == nil { brew.check(fetch: false) } }
        }
    }
}

// MARK: Media

struct MediaPage: View {
    @ObservedObject private var media = MediaTools.shared

    var body: some View {
        PanelSection(title: "How small") {
            HStack(spacing: 6) {
                ForEach(MediaTools.Quality.allCases) { quality in
                    Button { media.quality = quality } label: {
                        Text(quality.title).font(.system(size: 11, weight: .medium)).frame(maxWidth: .infinity).frame(height: 30)
                    }
                    .buttonStyle(PanelButtonStyle(selected: media.quality == quality))
                    .accessibilityAddTraits(media.quality == quality ? .isSelected : [])
                }
            }
        }
        PageAction(title: media.working.map { "Working on " + $0 + "…" } ?? "Choose pictures or videos", symbol: "plus", busy: media.working != nil) {
            MenuPanel.shared.run {
                MediaTools.shared.choose()
                MenuPanel.shared.show(page: .media)
            }
        }
        .disabled(media.working != nil)
        if !media.results.isEmpty {
            PanelSection(title: "Done") {
                PanelCard {
                    VStack(spacing: 9) {
                        ForEach(media.results) { result in
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1).truncationMode(.middle)
                                    if let problem = result.problem {
                                        Text(problem).font(PanelStyle.caption).foregroundStyle(PanelStyle.warn).fixedSize(horizontal: false, vertical: true)
                                    } else {
                                        Text(result.summary)
                                            .font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                                    }
                                }
                                Spacer(minLength: 4)
                                if let url = result.url {
                                    Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                                        Text("Show").font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                                    }
                                    .buttonStyle(PanelButtonStyle())
                                    .accessibilityLabel("Show " + result.name + " in Finder")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: Processes and ports

struct ProcessesPage: View {
    @ObservedObject private var tools = ProcessTools.shared

    var body: some View {
        PageField(prompt: "Find a process by name or number", text: $tools.query)
        if let note = tools.note { PanelNote(text: note) }
        PanelCard(padding: 4) {
            VStack(spacing: 2) {
                if tools.shown.isEmpty { PanelNote(text: tools.loading ? "Reading…" : "Nothing has that name.").padding(6) }
                ForEach(tools.shown.prefix(40)) { process in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(process.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                            Text("No. \(process.id)  ·  \(Fmt.bytes(process.memory))").font(PanelStyle.caption).foregroundStyle(PanelStyle.faint)
                        }
                        Spacer(minLength: 4)
                        Text(Fmt.percent(process.cpu)).font(PanelStyle.number).foregroundStyle(process.cpu >= 0.8 ? PanelStyle.warn : PanelStyle.dim)
                        Menu {
                            Button("Quit") { tools.quit(process) }
                            Button("Force Quit") { tools.forceQuit(process) }
                            Button("Force Quit with What It Started") { tools.forceQuitTree(process) }
                            Divider()
                            Button("Quit and Open Again") { tools.restart(process) }
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.system(size: 13)).foregroundStyle(PanelStyle.dim)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel("Stop " + process.name)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 36)
                }
            }
        }
        .onAppear { if !MenuPanel.shared.plain { tools.refresh() } }
    }
}

struct PortsPage: View {
    @ObservedObject private var tools = ProcessTools.shared

    var body: some View {
        if let note = tools.note { PanelNote(text: note) }
        PanelSection(title: "Listening") {
            PanelCard(padding: 4) {
                VStack(spacing: 2) {
                    if tools.ports.isEmpty { PanelNote(text: tools.loading ? "Reading…" : "No open ports").padding(6) }
                    ForEach(tools.ports) { port in
                        HStack(spacing: 8) {
                            Text(String(port.port)).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(PanelStyle.text).frame(width: 52, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(port.command).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                                Text(port.address == "*" ? "Open to the network" : "This Mac only").font(PanelStyle.caption).foregroundStyle(port.address == "*" ? PanelStyle.warn : PanelStyle.faint)
                            }
                            Spacer(minLength: 4)
                            Button { tools.free(port) } label: {
                                Text("Stop").font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                            }
                            .buttonStyle(PanelButtonStyle())
                            .accessibilityLabel("Stop \(port.command) on port \(port.port)")
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 38)
                    }
                }
            }
        }
            .onAppear { if !MenuPanel.shared.plain { tools.refresh() } }
    }
}

// MARK: Disk images

struct ImagesPage: View {
    @ObservedObject private var images = DiskImages.shared

    var body: some View {
        PanelSection(title: "In Downloads") {
            if images.images.isEmpty {
                PanelCard { PanelNote(text: "No disk images", symbol: "shippingbox") }
            } else {
                PanelCard {
                    VStack(spacing: 9) {
                        ForEach(images.images, id: \.path) { image in
                            HStack(spacing: 8) {
                                Image(systemName: "shippingbox.fill").font(.system(size: 13)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                                Text(image.lastPathComponent).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 4)
                                Button { images.install(image) } label: {
                                    Text(images.busy == image.lastPathComponent ? "Installing…" : "Install").font(.system(size: 11, weight: .medium)).padding(.horizontal, 10).frame(height: 24)
                                }
                                .buttonStyle(PanelButtonStyle())
                                .disabled(images.busy != nil)
                                .accessibilityLabel("Install " + image.lastPathComponent)
                            }
                        }
                    }
                }
            }
        }
        if let note = images.note { PanelNote(text: note) }
        FeatureCard(id: "tool.dmgInstall")
            .onAppear { if !MenuPanel.shared.plain { images.scan() } }
    }
}

// MARK: Colors

struct ColorsPage: View {
    @ObservedObject private var colors = ColorPick.shared

    var body: some View {
        PageAction(title: "Pick a color from the screen", symbol: "eyedropper.halffull") { MenuPanel.shared.run { ColorPick.shared.pick() } }
        PanelSection(title: "Copy as") {
            HStack(spacing: 5) {
                ForEach(ColorPick.Format.allCases) { format in
                    Button { colors.format = format } label: {
                        Text(format.title).font(.system(size: 11, weight: .medium)).frame(maxWidth: .infinity).frame(height: 28)
                    }
                    .buttonStyle(PanelButtonStyle(selected: colors.format == format))
                    .accessibilityAddTraits(colors.format == format ? .isSelected : [])
                }
            }
        }
        PanelSection(title: "Picked last") {
            if colors.recent.isEmpty {
                PanelCard { PanelNote(text: "No colors yet", symbol: "paintpalette") }
            } else {
                PanelCard {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                        ForEach(colors.recent, id: \.self) { hex in
                            Button { colors.copy(hex) } label: {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(hex: hex))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                                    .frame(height: 34)
                            }
                            .buttonStyle(.plain)
                            .help(ColorPick.text(hex, as: colors.format))
                            .accessibilityLabel("Copy " + ColorPick.text(hex, as: colors.format))
                        }
                    }
                }
            }
        }
    }
}

// MARK: Window layout

struct LayoutPage: View {
    var body: some View {
        PanelSection(title: "Move the window in front") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(WindowAction.allCases.filter(\.inPanel)) { action in
                    Button { WindowMover.shared.perform(action) } label: {
                        VStack(spacing: 5) {
                            Image(systemName: action.symbol).font(.system(size: 16, weight: .medium)).frame(height: 20)
                            Text(action.title).font(.system(size: 11, weight: .medium)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .frame(height: 64)
                    }
                    .buttonStyle(PanelButtonStyle())
                }
            }
        }
        PanelRow(symbol: "keyboard", title: "Window ring and its keys") { MenuPanel.shared.openSettings(.windows) }
    }
}
