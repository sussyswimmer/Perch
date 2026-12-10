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
        .buttonStyle(FilmButtonStyle(kind: .primary, height: 34))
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
        .filmPane(Film.well, edge: PanelStyle.edge, radius: PanelStyle.inner)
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
                                Film.shape(Film.Radius.s)
                                    .fill(Color(hex: hex))
                                    .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.strong, lineWidth: 1))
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
