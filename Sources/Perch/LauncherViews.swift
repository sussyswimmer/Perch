import AppKit
import QuickLookThumbnailing
import SwiftUI

// How the launcher looks: the search bar, the list or grid under it, the chosen row in full
// beside the list on some pages, the bar at the bottom, and the list of actions over it.

/// The text field. AppKit's own, so it takes the keys the moment the panel opens.
private struct LauncherField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 19, weight: .regular)
        field.textColor = .white
        field.lineBreakMode = .byTruncatingHead
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Search")
        Launcher.shared.field = field
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            hushSay("view puts \(text) over \(field.stringValue)")
            field.stringValue = text
        }
        // While an answer streams in this comes with every piece of it, and the words stay the same.
        guard field.placeholderAttributedString?.string != placeholder else { return }
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: NSColor.white.withAlphaComponent(0.36),
            .font: NSFont.systemFont(ofSize: 19, weight: .regular),
        ])
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: LauncherField
        init(_ parent: LauncherField) { self.parent = parent }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            hushSay("field \(field.stringValue)")
            parent.text = field.stringValue
        }
    }
}

/// The text field with the words that stand in it while it is empty. In a conversation they follow
/// the conversation, which has news of its own: the launcher does not say when it changes.
private struct LauncherSearch: View {
    @ObservedObject var launcher: Launcher
    @ObservedObject var chat: AIChat

    var body: some View {
        LauncherField(text: $launcher.query, placeholder: placeholder)
    }

    private var placeholder: String {
        if let prompt = launcher.prompt { return prompt.placeholder }
        if launcher.chatting {
            if chat.turns.isEmpty { return "Ask " + AIProvider.chosen.title + " anything" }
            return chat.continuing ? "Reply to " + AIProvider.chosen.title : "Ask something else"
        }
        if let page = launcher.page { return page.placeholder }
        return "Search for apps or commands…"
    }
}

/// Keys drawn each in a cap of its own.
struct KeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Film.secondary)
                    .padding(.horizontal, key.count > 1 ? 4 : 0)
                    .frame(minWidth: 17, minHeight: 17)
                    .overlay(Film.shape(Film.Radius.xs).strokeBorder(Film.strong, lineWidth: 1))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined(separator: " "))
    }
}

struct LauncherIconView: View {
    /// The size of an icon in a row of the list.
    nonisolated static let rowSize: CGFloat = 22

    let icon: LauncherIcon
    var size: CGFloat = Self.rowSize
    /// The fill of a symbol's tile: one step lighter than what the icon sits on.
    var plate: Color = Film.raised
    @ObservedObject private var icons = IconStudio.shared

    var body: some View {
        switch icon {
        case .file(let path):
            Image(nsImage: PerchIcon.image(for: path)).resizable().interpolation(.high).frame(width: size, height: size)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(Film.ink.opacity(0.9))
                .frame(width: size, height: size)
                .filmPane(plate, radius: Film.corner(size))
        case .tile(let name, _):
            // A command's own mark: white on a raised tile with an icon's corners, never a coloured tile.
            Image(systemName: name)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(Film.ink)
                .frame(width: size, height: size)
                .filmPane(plate, edge: Film.strong, radius: Film.corner(size))
        case .image(let image):
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: size, height: size)
                .clipShape(Film.shape(Film.corner(size)))
        case .glyph(let text):
            Text(text).font(.system(size: size * 0.86)).frame(width: size, height: size)
        case .swatch(let color):
            Film.shape(Film.corner(size)).fill(color).frame(width: size, height: size)
                .overlay(Film.shape(Film.corner(size)).strokeBorder(Film.strong, lineWidth: 1))
        }
    }
}

struct LauncherView: View {
    @ObservedObject private var launcher = Launcher.shared
    @ObservedObject private var store = LauncherStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mark: Color { Film.ink }

    /// The room the floating buttons take at the bottom; lists end above it.
    private var footerRoom: CGFloat { Launcher.pillHeight + 16 }

    var body: some View {
        let shape = Film.shape(Launcher.radius)
        VStack(spacing: 0) {
            fieldRow
            FilmRule()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mask { fadeMask }
                .overlay { if launcher.recording != nil { recordingCard } }
        }
        .frame(width: Launcher.width, height: Launcher.height)
        .overlay(alignment: .bottom) { footer }
        .overlay(alignment: .bottomTrailing) {
            if launcher.actionsShown {
                LauncherActionPanel(mark: mark)
                    .padding(.trailing, 8)
                    .padding(.bottom, 8)
                    .transition(.opacity)
            }
        }
        // A rounded graphite window with a hairline edge and no glass. The soft shadow lifts it off
        // the desktop the way the system one lifts the menu panel and the switcher.
        .background(Film.ground, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.4), radius: 28, y: 14)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(launcher.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : Film.ease, value: launcher.shown)
        .animation(reduceMotion ? nil : Film.ease, value: launcher.actionsShown)
        .environment(\.colorScheme, .dark)
    }

    // MARK: The search bar

    private var fieldRow: some View {
        HStack(spacing: 12) {
            if launcher.page != nil || launcher.chatting || launcher.form != nil || launcher.prompt != nil {
                Button { launcher.goBack() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .frame(width: 22, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .help("Back  esc")
            } else {
                PerchMarkShape(wing: false)
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 20, height: 16)
                    .frame(width: 22, height: 28)
                    .accessibilityHidden(true)
            }
            if let prompt = launcher.prompt {
                Label(prompt.title, systemImage: prompt.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Film.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .filmPane(Film.selected, edge: Film.strong, radius: Film.Radius.s)
                    .fixedSize()
            }
            // The field stays in the window while a form shows, so it can take the keys back.
            LauncherSearch(launcher: launcher, chat: launcher.chat)
                .frame(height: 28)
                .frame(maxWidth: launcher.form == nil ? .infinity : 0)
                .opacity(launcher.form == nil ? 1 : 0)
                .accessibilityHidden(launcher.form != nil)
            if launcher.form != nil { Spacer(minLength: 0) }
            trailing
        }
        .padding(.leading, 17)
        .padding(.trailing, 14)
        .frame(height: Launcher.fieldHeight)
    }

    @ViewBuilder
    private var trailing: some View {
        if launcher.chatting || launcher.form != nil {
            EmptyView()
        } else if let prompt = launcher.prompt {
            hint(["↩"], prompt.verb)
        } else if launcher.page == .clipboard {
            Button { launcher.cycleClipFilter() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "list.bullet").font(.system(size: 12, weight: .medium))
                    Text(launcher.clipFilter == .recent ? "All Types" : launcher.clipFilter.title).font(.system(size: 14))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.white.opacity(0.8))
                .padding(.horizontal, 6)
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kind of clip: " + launcher.clipFilter.title)
            .help("⌘P shows another kind")
        } else if launcher.page == nil, SystemPrefs.shared.aiAnswers, !launcher.query.hasPrefix("?") {
            hint(["⇥"], "Ask " + AIProvider.chosen.title)
        }
    }

    private func hint(_ keys: [String], _ verb: String) -> some View {
        HStack(spacing: 8) {
            Text(verb).font(.system(size: 13)).foregroundStyle(Film.label)
            KeyCaps(keys: keys)
        }
        .fixedSize()
    }

    // MARK: What is under it

    @ViewBuilder
    private var content: some View {
        if launcher.chatting {
            AIChatView(chat: launcher.chat, bottomRoom: footerRoom) { launcher.openSettings() }
        } else if launcher.form != nil {
            LauncherFormView(mark: mark)
        } else if launcher.items.isEmpty {
            emptyState
        } else if launcher.page == .emoji {
            grid
        } else if launcher.page?.split == true {
            HStack(spacing: 0) {
                list(compact: true).frame(width: Launcher.listWidth)
                Rectangle().fill(Film.hairline).frame(width: 1)
                LauncherDetail(item: launcher.selected).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            list(compact: false)
        }
    }

    private var emptyState: some View {
        let note = launcher.emptyNote
        return VStack(spacing: 12) {
            // A small still field from the rise line over the empty list, text on clear ground below it.
            LineField(shape: .rise, size: 0.42, y: 0.62, lines: 5, light: launcher.loading ? .drift : .still)
                .frame(maxWidth: .infinity)
                .frame(height: 96)
                .overlay(alignment: .bottom) { FilmRule() }
            Text(note.title).font(.system(size: 14, weight: .medium)).foregroundStyle(Film.secondary)
            if !note.detail.isEmpty {
                Text(note.detail).font(.system(size: 13)).foregroundStyle(Film.label).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
        }
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func list(compact: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(launcher.items.enumerated()), id: \.element.id) { index, item in
                        if index == 0 || launcher.items[index - 1].section != item.section {
                            sectionHeader(item.section, first: index == 0)
                        }
                        row(item, index: index, compact: compact)
                            .contentShape(Rectangle())
                            .onTapGesture { launcher.activate(index) }
                            .id(item.id)
                    }
                }
            }
            .contentMargins(.bottom, footerRoom + 6, for: .scrollContent)
            .onChange(of: launcher.selection) { _, new in
                guard launcher.items.indices.contains(new) else { return }
                proxy.scrollTo(launcher.items[new].id)
            }
            // Late results (files) rebuild the rows; the picked one stays in view.
            .onChange(of: launcher.items.map(\.id)) {
                guard launcher.selection > 0, launcher.items.indices.contains(launcher.selection) else { return }
                proxy.scrollTo(launcher.items[launcher.selection].id)
            }
        }
    }

    /// The name of a group, a small mono label above its rows.
    private func sectionHeader(_ title: String, first: Bool) -> some View {
        FilmLabel(title)
            .padding(.leading, 16)
            .padding(.top, first ? 6 : 14)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// The list ends at a hard edge above the bar of buttons at the bottom.
    private var fadeMask: some View {
        VStack(spacing: 0) {
            Color.black
            Color.clear.frame(height: footerRoom)
        }
    }

    @ViewBuilder
    private func row(_ item: LauncherItem, index: Int, compact: Bool) -> some View {
        if case .answer(let answer) = item.target {
            LauncherAnswerRow(answer: answer, typed: launcher.query, selected: index == launcher.selection)
        } else {
            LauncherRow(
                item: item, selected: index == launcher.selection, compact: compact,
                alias: launcher.page == nil ? store.aliases[item.id] : nil,
                hotkey: launcher.page == nil ? store.hotkeys[item.id] : nil,
                number: launcher.quickNumber(item),
                favorite: launcher.page == nil && item.section != "Favorites" && store.isFavorite(item.id)
            )
            .frame(height: Launcher.rowHeight)
        }
    }

    /// The emoji in groups, each group starting a row of its own under its name.
    private var gridGroups: [(title: String, indices: [Int])] {
        var out: [(title: String, indices: [Int])] = []
        for (index, item) in launcher.items.enumerated() {
            if out.last?.title == item.section { out[out.count - 1].indices.append(index) } else { out.append((item.section, [index])) }
        }
        return out
    }

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(gridGroups.enumerated()), id: \.offset) { number, group in
                        HStack(spacing: 10) {
                            sectionHeader(group.title, first: number == 0).fixedSize()
                            Text(String(group.indices.count))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Film.label)
                                .padding(.top, number == 0 ? 6 : 14)
                                .padding(.bottom, 7)
                            Spacer(minLength: 0)
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: Launcher.gridColumns), spacing: 8) {
                            ForEach(group.indices, id: \.self) { index in
                                emojiSquare(index)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .contentMargins(.bottom, footerRoom + 6, for: .scrollContent)
            .onChange(of: launcher.selection) { _, new in
                guard launcher.items.indices.contains(new) else { return }
                proxy.scrollTo(launcher.items[new].id)
            }
        }
    }

    private func emojiSquare(_ index: Int) -> some View {
        let item = launcher.items[index]
        let selected = index == launcher.selection
        return LauncherIconView(icon: item.icon, size: 38)
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .filmPane(selected ? Film.selected : Film.raised, radius: Film.Radius.l)
            .overlay { if selected { Film.shape(Film.Radius.l).strokeBorder(Film.ink, lineWidth: 2) } }
            .contentShape(Film.shape(Film.Radius.l))
            .onTapGesture { launcher.activate(index) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .id(item.id)
    }

    private var recordingCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "keyboard").font(.system(size: 26, weight: .light)).foregroundStyle(Film.ink)
            Text("Press the hot key for “" + (launcher.recording.map { launcher.title(for: $0) } ?? "") + "”")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            HStack(spacing: 6) {
                KeyCaps(keys: ["esc"])
                Text("Cancel").font(.system(size: 12)).foregroundStyle(Film.label)
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Film.ground.opacity(0.92))
        .accessibilityElement(children: .combine)
    }

    // MARK: The buttons at the bottom

    /// Two rounded buttons in a bar under a hairline: where you are on the left, what Return does
    /// and the actions on the right.
    private var footer: some View {
        // A long notice has the bar to itself for its moment: beside the actions both would be cut off.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 8) {
                place
                Spacer(minLength: 8)
                doing
            }
            if launcher.toast != nil { place.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(height: footerRoom, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { FilmRule() }
    }

    @ViewBuilder
    private var place: some View {
        if let toast = launcher.toast {
            pill {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Film.ink)
                    Text(toast).font(.system(size: 13, weight: .medium)).foregroundStyle(Film.ink).lineLimit(1)
                }
                .padding(.horizontal, 13)
            }
            .transition(.opacity)
        } else if launcher.chatting {
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .symbol("sparkles"), size: 18, plate: Film.lifted)
                    Text("AI Chat").font(.system(size: 13)).foregroundStyle(Film.ink.opacity(0.85))
                    ChatSource(chat: launcher.chat).font(.system(size: 13)).foregroundStyle(Film.label).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else if let form = launcher.form {
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .symbol(form.symbol), size: 18, plate: Film.lifted)
                    Text(form.title).font(.system(size: 13)).foregroundStyle(Film.ink.opacity(0.85)).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else if let page = launcher.page {
            let title = page == .emoji ? page.title + (launcher.selected.map { " – " + $0.title } ?? "") : page.title
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .symbol(page.symbol), size: 18, plate: Film.lifted)
                    Text(title).font(.system(size: 13)).foregroundStyle(Film.ink.opacity(0.85)).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else {
            Button { launcher.openSettings() } label: {
                PerchMarkShape(wing: false)
                    .fill(Film.secondary)
                    .frame(width: 17, height: 14)
                    .frame(width: Launcher.pillHeight, height: Launcher.pillHeight)
                    .filmPane(Film.raised, radius: Film.Radius.m)
                    .contentShape(Film.shape(Film.Radius.m))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Launcher Settings")
            .help("Launcher Settings")
        }
    }

    @ViewBuilder
    private var doing: some View {
        if launcher.chatting {
            pill { ChatButtons(chat: launcher.chat, typed: !launcher.query.trimmingCharacters(in: .whitespaces).isEmpty) }
        } else if let form = launcher.form {
            pill {
                Button { launcher.submitForm() } label: {
                    HStack(spacing: 8) {
                        Text(form.submitTitle).font(.system(size: 13, weight: .medium)).foregroundStyle(Film.ink)
                        KeyCaps(keys: ["⌘", "↩"])
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 9)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else if launcher.prompt == nil {
            pill {
                HStack(spacing: 0) {
                    if let title = launcher.primaryTitle {
                        Button { launcher.activate() } label: {
                            HStack(spacing: 8) {
                                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Film.ink).lineLimit(1)
                                KeyCaps(keys: ["↩"])
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 8)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button { launcher.actionsShown ? launcher.closeActions() : launcher.openActions() } label: {
                        HStack(spacing: 8) {
                            Text("Actions").font(.system(size: 13)).foregroundStyle(launcher.actionsShown ? Film.ink : Film.secondary)
                            KeyCaps(keys: ["⌘", "K"])
                        }
                        .padding(.leading, launcher.primaryTitle == nil ? 14 : 8)
                        .padding(.trailing, 9)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// A button box in the bar at the bottom: raised and rounded, with a hairline edge. Its corner
    /// is the window's less the space around it.
    private func pill<Inside: View>(@ViewBuilder _ inside: () -> Inside) -> some View {
        inside()
            .frame(height: Launcher.pillHeight)
            .filmPane(Film.raised, radius: Film.Radius.m)
            .fixedSize()
    }
}

// MARK: The bar of a conversation

// An answer begins, grows and ends without the launcher hearing of it. These two parts of the bar
// watch the conversation itself, and the rest of the window is not drawn again with every word.

/// Which provider and model the chat uses.
private struct ChatSource: View {
    @ObservedObject var chat: AIChat

    var body: some View { Text(name) }

    private var name: String {
        guard let turn = chat.turns.last else { return AIProvider.chosen.title }
        // A long model name would push into the buttons on the right.
        return turn.model.isEmpty || turn.model.count > 24 ? turn.provider.title : turn.provider.title + " · " + turn.model
    }
}

/// Stop while an answer is on its way. After it, Ask, or what can be done with the answer.
private struct ChatButtons: View {
    @ObservedObject var chat: AIChat
    /// Something is typed in the field.
    let typed: Bool
    @State private var copied = false

    var body: some View {
        HStack(spacing: 0) {
            if chat.busy {
                button("Stop", strong: true, first: true) { chat.cancel() }
            } else if typed || chat.lastAnswer.isEmpty {
                button("Ask", keys: ["↩"], strong: typed, first: true) { Launcher.shared.send() }
            } else {
                button("Paste Answer", keys: ["⌘", "↩"], strong: true, first: true) { Launcher.shared.pasteAnswer() }
            }
            if !chat.busy, !chat.lastAnswer.isEmpty {
                button(copied ? "Copied" : "Copy") { copyAnswer() }
                button(chat.continuing ? "In Chat" : "Continue in Chat") {
                    chat.continuing = true
                    Launcher.shared.focusField()
                }
            }
        }
        .padding(.trailing, 5)
    }

    private func copyAnswer() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(chat.lastAnswer, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }

    /// One command inside the pill: its name, then its keys when it has some.
    private func button(_ title: String, keys: [String] = [], strong: Bool = false, first: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: strong ? .medium : .regular))
                    .foregroundStyle(strong ? Film.ink : Film.secondary)
                    .lineLimit(1)
                if !keys.isEmpty { KeyCaps(keys: keys) }
            }
            .padding(.leading, first ? 14 : 8)
            .padding(.trailing, 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Rows

private struct LauncherRow: View {
    let item: LauncherItem
    let selected: Bool
    let compact: Bool
    let alias: String?
    let hotkey: KeyCombo?
    let number: Int?
    let favorite: Bool

    var body: some View {
        HStack(spacing: 12) {
            LauncherIconView(icon: item.icon)
                .overlay(alignment: .bottom) {
                    if item.running { Circle().fill(Film.ink.opacity(0.75)).frame(width: 3, height: 3).offset(y: 5) }
                }
            Text(item.title)
                .font(.system(size: 14))
                .foregroundStyle(Film.ink)
                .lineLimit(1)
                .truncationMode(compact ? .tail : .middle)
            if !item.detail.isEmpty, item.detail != item.title, item.detail != item.kind, !compact {
                Text(item.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Film.label)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .layoutPriority(-1)
            }
            if let alias {
                Text(alias)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Film.secondary)
                    .padding(.horizontal, 5)
                    .frame(height: 18)
                    .overlay(Film.shape(Film.Radius.xs).strokeBorder(Film.strong, lineWidth: 1))
                    .accessibilityLabel("Alias " + alias)
            }
            Spacer(minLength: 6)
            if favorite { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Film.label).accessibilityLabel("Favorite") }
            if let hotkey { Text(hotkey.display).font(.system(size: 12, weight: .medium)).foregroundStyle(Film.secondary) }
            if let number { KeyCaps(keys: ["⌘", String(number)]).opacity(selected ? 1 : 0.7) }
            if !item.kind.isEmpty {
                Text(item.kind).font(.system(size: 13.5)).foregroundStyle(Film.label).lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(selected ? Film.selected : Color.clear, in: Film.shape(Film.Radius.m))
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title + (item.kind.isEmpty ? "" : ", " + item.kind) + (item.detail.isEmpty ? "" : ", " + item.detail))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A sum or a conversion: what was asked on the left, the answer on the right.
private struct LauncherAnswerRow: View {
    let answer: Calculator.Answer
    let typed: String
    let selected: Bool
    @ObservedObject private var money = CurrencyRates.shared

    var body: some View {
        HStack(spacing: 0) {
            side(typed.trimmingCharacters(in: .whitespaces), "Question")
            VStack(spacing: 8) {
                Rectangle().fill(Film.hairline).frame(width: 1)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Film.secondary)
                Rectangle().fill(Film.hairline).frame(width: 1)
            }
            .frame(width: 34)
            side(answer.text, answer.detail)
        }
        .frame(height: 118)
        .filmPane(selected ? Film.selected : Film.raised, edge: selected ? Film.strong : Film.hairline, radius: Film.Radius.l)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(typed + " is " + answer.text)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func side(_ big: String, _ small: String) -> some View {
        VStack(spacing: 12) {
            Text(big)
                .filmHeading(26)
                .foregroundStyle(Film.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .monospacedDigit()
            Text(small)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Film.secondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .overlay(Film.shape(Film.Radius.s).strokeBorder(Film.hairline, lineWidth: 1))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
    }
}

// MARK: The list of actions

struct LauncherActionPanel: View {
    let mark: Color
    @ObservedObject private var launcher = Launcher.shared

    var body: some View {
        let actions = launcher.filteredActions
        VStack(spacing: 0) {
            if let item = launcher.selected {
                Text(item.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Film.label)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                            let selected = index == launcher.actionSelection
                            HStack(spacing: 10) {
                                Image(systemName: action.symbol)
                                    .font(.system(size: 13, weight: .medium))
                                    .frame(width: 18)
                                Text(action.title).font(.system(size: 14)).lineLimit(1)
                                Spacer(minLength: 8)
                                if let key = action.key { KeyCaps(keys: key.caps) }
                            }
                            .foregroundStyle(Film.ink)
                            .padding(.horizontal, 8)
                            .frame(height: 36)
                            .background(selected ? Film.selected : Color.clear, in: Film.shape(Film.Radius.m))
                            .contentShape(Rectangle())
                            .onTapGesture { launcher.run(action) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(action.title)
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                            .id(action.id)
                        }
                        if actions.isEmpty {
                            Text("No action has that name").font(.system(size: 12.5)).foregroundStyle(Film.label).frame(height: 34)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .frame(height: min(CGFloat(max(actions.count, 1)) * 36 + 8, 260))
                .onChange(of: launcher.actionSelection) { _, new in
                    if actions.indices.contains(new) { proxy.scrollTo(actions[new].id) }
                }
            }
            FilmRule()
            HStack(spacing: 0) {
                Text(launcher.actionFilter.isEmpty ? "Search for actions…" : launcher.actionFilter)
                    .font(.system(size: 14))
                    .foregroundStyle(launcher.actionFilter.isEmpty ? Film.label : Film.ink)
                    .lineLimit(1)
                if !launcher.actionFilter.isEmpty { Rectangle().fill(Film.ink).frame(width: 1.5, height: 15).padding(.leading, 1) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
        }
        .frame(width: 350)
        .filmPane(Film.lifted, edge: Film.strong, radius: Film.Radius.l)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Actions")
    }
}

// MARK: A form

struct LauncherFormView: View {
    let mark: Color
    @ObservedObject private var launcher = Launcher.shared
    @FocusState private var focus: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let form = launcher.form {
                    ForEach(form.fields.indices, id: \.self) { index in
                        let field = form.fields[index]
                        HStack(alignment: .top, spacing: 16) {
                            Text(field.label)
                                .font(.system(size: 13.5))
                                .foregroundStyle(Film.secondary)
                                .frame(width: 120, alignment: .trailing)
                                .padding(.top, 8)
                            TextField(field.placeholder, text: value(index))
                                .textFieldStyle(.plain)
                                .font(.system(size: 14))
                                .foregroundStyle(Film.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .filmPane(Film.well, edge: focus == field.id ? Film.ink.opacity(0.6) : Film.hairline, radius: Film.Radius.m)
                                .focused($focus, equals: field.id)
                                .accessibilityLabel(field.label)
                                .frame(width: 400, alignment: .leading)
                        }
                    }
                    if let error = form.error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Film.ink)
                            .padding(.leading, 136)
                    }
                }
            }
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
        }
        .onAppear { focus = launcher.form?.fields.first?.id }
    }

    private func value(_ index: Int) -> Binding<String> {
        Binding(
            get: {
                guard let fields = launcher.form?.fields, fields.indices.contains(index) else { return "" }
                return fields[index].value
            },
            set: { new in
                guard launcher.form?.fields.indices.contains(index) == true else { return }
                launcher.form?.fields[index].value = new
            }
        )
    }
}

// MARK: The chosen row in full

struct LauncherDetail: View {
    let item: LauncherItem?

    var body: some View {
        switch item?.target {
        case .clip(let clip): ClipDetail(clip: clip)
        case .open(let path): FileDetail(path: path)
        case .event(let event): EventDetail(event: event)
        case .note(let id):
            let note = FloatingNotes.shared.notes.first { $0.id == id }
            TextDetail(text: note?.text ?? "", mono: false, facts: [("Changed", note?.date.formatted(date: .abbreviated, time: .shortened) ?? ""), ("Characters", String(note?.text.count ?? 0))])
        default: Color.clear
        }
    }
}

/// The lines of facts under a preview: a name on the left, its value on the right.
private struct FactList: View {
    let facts: [(String, String)]

    var body: some View {
        let shown = facts.filter { !$0.1.isEmpty }
        VStack(alignment: .leading, spacing: 0) {
            FilmLabel("Information")
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(shown.enumerated()), id: \.offset) { index, fact in
                HStack(spacing: 12) {
                    Text(fact.0).font(.system(size: 12.5)).foregroundStyle(Film.label)
                    Spacer(minLength: 8)
                    Text(fact.1).font(.system(size: 12.5)).foregroundStyle(Film.ink.opacity(0.9)).lineLimit(1).truncationMode(.middle)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .overlay(alignment: .top) { if index > 0 { FilmRule() } }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, Launcher.pillHeight + 18)
    }
}

private struct TextDetail: View {
    let text: String
    let mono: Bool
    var styled: AttributedString?
    let facts: [(String, String)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Group {
                    if let styled { Text(styled) } else { Text(String(text.prefix(12_000))) }
                }
                .font(.system(size: 13, design: mono ? .monospaced : .default))
                .foregroundStyle(Film.ink.opacity(0.9))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .filmPane(Film.well, radius: Film.Radius.l)
            .padding([.horizontal, .top], 10)
            FactList(facts: facts)
        }
    }
}

private struct ClipDetail: View {
    let clip: Clip

    private var facts: [(String, String)] {
        var out = [("Kind", clip.kind.rawValue.capitalized)]
        if let app = clip.app { out.append(("Copied From", FileManager.default.displayName(atPath: app).replacingOccurrences(of: ".app", with: ""))) }
        out.append(("Copied", clip.date.formatted(date: .abbreviated, time: .shortened)))
        if clip.full != nil {
            // Counting would need all of it, and only its beginning is shown here.
            out.append(("Characters", "Over " + ClipboardService.textLimit.formatted() + ", all of them kept"))
        } else if let text = clip.text, clip.kind == .text || clip.kind == .code {
            out.append(("Characters", String(text.count)))
            out.append(("Words", String(text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count)))
        }
        if clip.pinned { out.append(("Pinned", "Yes")) }
        return out
    }

    var body: some View {
        switch clip.kind {
        case .text:
            TextDetail(text: clip.text ?? "", mono: false, facts: facts)
        case .code:
            TextDetail(text: clip.text ?? "", mono: true, styled: (clip.text ?? "").count < 8000 ? ClipboardService.shared.highlighted(clip) : nil, facts: facts)
        case .link:
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    if let title = clip.title, !title.isEmpty { Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Film.ink) }
                    Text(clip.text ?? "").font(.system(size: 13)).foregroundStyle(Film.secondary).underline(color: Film.strong).textSelection(.enabled)
                    if let picture = ClipboardService.shared.picture(clip.preview) {
                        Image(nsImage: picture).resizable().aspectRatio(contentMode: .fit).clipShape(Film.shape(Film.Radius.m)).frame(maxHeight: 150)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                FactList(facts: facts)
            }
        case .color:
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    Film.shape(Film.Radius.l).fill(Color(hex: clip.text ?? "")).frame(width: 150, height: 150)
                        .overlay(Film.shape(Film.Radius.l).strokeBorder(Film.strong, lineWidth: 1))
                    Text(clip.text ?? "").font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(Film.ink).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                FactList(facts: facts)
            }
        case .image, .screenshot, .file:
            VStack(spacing: 0) {
                picture.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .filmPane(Film.well, radius: Film.Radius.l)
                    .padding([.horizontal, .top], 10)
                FactList(facts: facts + [("Name", (clip.paths?.first as NSString?)?.lastPathComponent ?? "")])
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let image = ClipboardService.shared.picture(clip.image) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).clipShape(Film.shape(Film.Radius.m))
        } else if let path = clip.paths?.first {
            FilePicture(path: path)
        } else {
            Image(systemName: "photo").font(.system(size: 40, weight: .light)).foregroundStyle(Film.label)
        }
    }
}

/// A picture of a file: what Quick Look makes of it, and its icon until that is ready.
private struct FilePicture: View {
    let path: String
    @State private var made: NSImage?

    var body: some View {
        Group {
            if let made {
                Image(nsImage: made).resizable().aspectRatio(contentMode: .fit).clipShape(Film.shape(Film.Radius.s))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high).aspectRatio(contentMode: .fit).frame(maxWidth: 120, maxHeight: 120)
            }
        }
        .task(id: path) {
            made = nil
            let request = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: CGSize(width: 420, height: 260), scale: 2, representationTypes: .thumbnail)
            if let found = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request), !Task.isCancelled { made = found.nsImage }
        }
    }
}

private struct FileDetail: View {
    let path: String

    private var facts: [(String, String)] {
        let url = URL(fileURLWithPath: path)
        let values = try? url.resourceValues(forKeys: [.localizedTypeDescriptionKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey, .isDirectoryKey])
        var out = [("Name", url.lastPathComponent), ("Where", Launcher.place(path))]
        out.append(("Kind", values?.localizedTypeDescription ?? ""))
        if values?.isDirectory != true, let size = values?.fileSize { out.append(("Size", ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))) }
        out.append(("Created", values?.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? ""))
        out.append(("Changed", values?.contentModificationDate?.formatted(date: .abbreviated, time: .shortened) ?? ""))
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            FilePicture(path: path).padding(18).frame(maxWidth: .infinity, maxHeight: .infinity)
                .filmPane(Film.well, radius: Film.Radius.l)
                .padding([.horizontal, .top], 10)
            FactList(facts: facts)
        }
    }
}

private struct EventDetail: View {
    let event: ScheduleEvent

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Film.ink).frame(width: 7, height: 7)
                        Text(event.title).filmHeading(18).foregroundStyle(Film.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(LauncherSchedule.day(event.start) + ", " + LauncherSchedule.when(event)).font(.system(size: 13)).foregroundStyle(Film.secondary)
                    if let link = event.link {
                        Label(link.host ?? "Call", systemImage: "video.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(Film.ink)
                    }
                    if !event.notes.isEmpty {
                        Text(event.notes).font(.system(size: 12.5)).foregroundStyle(Film.secondary).lineSpacing(2).textSelection(.enabled).padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            FactList(facts: [("Calendar", event.calendar), ("Place", event.place.replacingOccurrences(of: "\n", with: ", "))])
        }
    }
}
