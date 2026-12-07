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
        if field.stringValue != text { field.stringValue = text }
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
            parent.text = field.stringValue
        }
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
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.horizontal, key.count > 1 ? 4 : 0)
                    .frame(minWidth: 17, minHeight: 17)
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.26), lineWidth: 1))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined(separator: " "))
    }
}

struct LauncherIconView: View {
    let icon: LauncherIcon
    var size: CGFloat = 22
    @ObservedObject private var icons = IconStudio.shared

    var body: some View {
        switch icon {
        case .file(let path):
            Image(nsImage: PerchIcon.image(for: path)).resizable().interpolation(.high).frame(width: size, height: size)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: size, height: size)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        case .tile(let name, let color):
            let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            Image(systemName: name)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background {
                    // A flat colour with a soft light on its top half, like a made icon.
                    shape.fill(color)
                        .overlay(shape.fill(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0)], startPoint: .top, endPoint: .center)))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
                }
        case .image(let image):
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
        case .glyph(let text):
            Text(text).font(.system(size: size * 0.86)).frame(width: size, height: size)
        case .swatch(let color):
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).fill(color).frame(width: size, height: size)
                .overlay(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
        }
    }
}

struct LauncherView: View {
    @ObservedObject private var launcher = Launcher.shared
    @ObservedObject private var store = LauncherStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mark: Color {
        let accent = Prefs.shared.accent
        return accent.luminance < 0.3 ? .white : accent
    }

    /// The room the floating buttons take at the bottom; lists end above it.
    private var footerRoom: CGFloat { Launcher.pillHeight + 16 }
    @State private var copied = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Launcher.radius, style: .continuous)
        VStack(spacing: 0) {
            fieldRow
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
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .bottomTrailing)))
            }
        }
        .background {
            shape
                .fill(Color(hex: "#111113").opacity(Glass.usable ? 0.72 : 0.66))
                .background {
                    if Glass.usable {
                        Glass(radius: Launcher.radius)
                    } else {
                        VisualEffect(material: .hudWindow).clipShape(shape)
                    }
                }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .padding(.top, 30)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(launcher.shown ? 1 : 0)
        .scaleEffect(launcher.shown || reduceMotion ? 1 : 0.97, anchor: .top)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.24, dampingFraction: 0.84), value: launcher.shown)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: launcher.actionsShown)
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
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(mark.opacity(0.3), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .fixedSize()
            }
            // The field stays in the window while a form shows, so it can take the keys back.
            LauncherField(text: $launcher.query, placeholder: placeholder)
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

    private var placeholder: String {
        if let prompt = launcher.prompt { return prompt.placeholder }
        if launcher.chatting {
            if launcher.chat.turns.isEmpty { return "Ask " + AIProvider.chosen.title + " anything" }
            return launcher.chat.continuing ? "Reply to " + AIProvider.chosen.title : "Ask something else"
        }
        if let page = launcher.page { return page.placeholder }
        return "Search for apps or commands…"
    }

    private func hint(_ keys: [String], _ verb: String) -> some View {
        HStack(spacing: 8) {
            Text(verb).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.45))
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
                Rectangle().fill(Color.white.opacity(0.09)).frame(width: 1)
                LauncherDetail(item: launcher.selected).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            list(compact: false)
        }
    }

    private var emptyState: some View {
        let note = launcher.emptyNote
        return VStack(spacing: 12) {
            Image(systemName: note.symbol).font(.system(size: 34, weight: .light)).foregroundStyle(Color.white.opacity(0.32))
            Text(note.title).font(.system(size: 14, weight: .medium)).foregroundStyle(Color.white.opacity(0.62))
            if !note.detail.isEmpty {
                Text(note.detail).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.42)).multilineTextAlignment(.center).frame(maxWidth: 380)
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

    /// The name of a group, small and grey above its rows.
    private func sectionHeader(_ title: String, first: Bool) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.45))
            .lineLimit(1)
            .padding(.leading, 16)
            .padding(.top, first ? 6 : 14)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    /// The bottom of the list fades out under the floating buttons.
    private var fadeMask: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: footerRoom + 10)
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
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.3))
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
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return LauncherIconView(icon: item.icon, size: 38)
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(Color.white.opacity(selected ? 0.14 : 0.05), in: shape)
            .overlay { if selected { shape.strokeBorder(Color.white.opacity(0.8), lineWidth: 2.5) } }
            .contentShape(Rectangle())
            .onTapGesture { launcher.activate(index) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .id(item.id)
    }

    private var recordingCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "keyboard").font(.system(size: 26, weight: .light)).foregroundStyle(mark)
            Text("Press the hot key for “" + (launcher.recording.map { launcher.title(for: $0) } ?? "") + "”")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            HStack(spacing: 6) {
                KeyCaps(keys: ["esc"])
                Text("Cancel").font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.55))
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.82))
        .accessibilityElement(children: .combine)
    }

    // MARK: The buttons at the bottom

    /// Two rounded buttons float over the bottom of the list: where you are on the left, what
    /// Return does and the actions on the right.
    private var footer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            place
            Spacer(minLength: 8)
            doing
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var place: some View {
        if let toast = launcher.toast {
            pill {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(mark)
                    Text(toast).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.white.opacity(0.9)).lineLimit(1)
                }
                .padding(.horizontal, 13)
            }
            .transition(.opacity)
        } else if launcher.chatting {
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .tile("sparkles", Color(hex: "#8E4EC6")), size: 18)
                    Text("AI Chat").font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.75))
                    Text(chatSource).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.4)).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else if let form = launcher.form {
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .tile(form.symbol, Color(hex: "#0090FF")), size: 18)
                    Text(form.title).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else if let page = launcher.page {
            let title = page == .emoji ? page.title + (launcher.selected.map { " – " + $0.title } ?? "") : page.title
            pill {
                HStack(spacing: 8) {
                    LauncherIconView(icon: .tile(page.symbol, page.tint), size: 18)
                    Text(title).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 13)
            }
        } else {
            Button { launcher.openSettings() } label: {
                PerchMarkShape(wing: false)
                    .fill(Color.white.opacity(0.62))
                    .frame(width: 17, height: 14)
                    .frame(width: Launcher.pillHeight, height: Launcher.pillHeight)
                    .background(Color(white: 0.16).opacity(0.95), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
            .accessibilityLabel("Launcher Settings")
            .help("Launcher Settings")
        }
    }

    @ViewBuilder
    private var doing: some View {
        if launcher.chatting {
            pill {
                HStack(spacing: 0) {
                    if launcher.chat.busy {
                        pillButton("Stop", keys: [], strong: true, first: true) { launcher.chat.cancel() }
                    } else {
                        let typed = !launcher.query.trimmingCharacters(in: .whitespaces).isEmpty
                        if typed || launcher.chat.lastAnswer.isEmpty {
                            pillButton("Ask", keys: ["↩"], strong: typed, first: true) { launcher.send() }
                        } else {
                            pillButton("Paste Answer", keys: ["⌘", "↩"], strong: true, first: true) { launcher.pasteAnswer() }
                        }
                    }
                    if !launcher.chat.busy, !launcher.chat.lastAnswer.isEmpty {
                        pillButton(copied ? "Copied" : "Copy", keys: [], strong: false, first: false) { copyAnswer() }
                        pillButton(launcher.chat.continuing ? "In Chat" : "Continue in Chat", keys: [], strong: false, first: false) {
                            launcher.chat.continuing = true
                            launcher.focusField()
                        }
                    }
                }
                .padding(.trailing, 5)
            }
        } else if let form = launcher.form {
            pill {
                Button { launcher.submitForm() } label: {
                    HStack(spacing: 8) {
                        Text(form.submitTitle).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.white.opacity(0.92))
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
                                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.white.opacity(0.92)).lineLimit(1)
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
                            Text("Actions").font(.system(size: 13)).foregroundStyle(Color.white.opacity(launcher.actionsShown ? 0.92 : 0.6))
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

    /// A rounded button floating over the list.
    /// Which provider and model the chat uses.
    private var chatSource: String {
        guard let turn = launcher.chat.turns.last else { return AIProvider.chosen.title }
        // A long model name would push into the buttons on the right.
        return turn.model.isEmpty || turn.model.count > 24 ? turn.provider.title : turn.provider.title + " · " + turn.model
    }

    private func copyAnswer() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(launcher.chat.lastAnswer, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }

    /// One command inside a footer pill: its name, then its keys when it has some.
    private func pillButton(_ title: String, keys: [String], strong: Bool, first: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: strong ? .medium : .regular))
                    .foregroundStyle(Color.white.opacity(strong ? 0.92 : 0.6))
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

    private func pill<Inside: View>(@ViewBuilder _ inside: () -> Inside) -> some View {
        inside()
            .frame(height: Launcher.pillHeight)
            .background(Color(white: 0.16).opacity(0.95), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
            .fixedSize()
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
            LauncherIconView(icon: item.icon, size: 22)
                .overlay(alignment: .bottom) {
                    if item.running { Circle().fill(Color.white.opacity(0.75)).frame(width: 3, height: 3).offset(y: 5) }
                }
            Text(item.title)
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.95))
                .lineLimit(1)
                .truncationMode(compact ? .tail : .middle)
            if !item.detail.isEmpty, item.detail != item.title, item.detail != item.kind, !compact {
                Text(item.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.42))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .layoutPriority(-1)
            }
            if let alias {
                Text(alias)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.horizontal, 5)
                    .frame(height: 18)
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                    .accessibilityLabel("Alias " + alias)
            }
            Spacer(minLength: 6)
            if favorite { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Color.white.opacity(0.4)).accessibilityLabel("Favorite") }
            if let hotkey { Text(hotkey.display).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.55)) }
            if let number { KeyCaps(keys: ["⌘", String(number)]).opacity(selected ? 1 : 0.7) }
            if !item.kind.isEmpty {
                Text(item.kind).font(.system(size: 13.5)).foregroundStyle(Color.white.opacity(0.42)).lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(selected ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.white.opacity(0.75))
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
            }
            .frame(width: 34)
            side(answer.text, answer.detail)
        }
        .frame(height: 118)
        .background(Color.white.opacity(selected ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(typed + " is " + answer.text)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func side(_ big: String, _ small: String) -> some View {
        VStack(spacing: 12) {
            Text(big)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .monospacedDigit()
            Text(small)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            if let item = launcher.selected {
                Text(item.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.45))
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
                            .foregroundStyle(action.destructive ? Color(hex: "#FF6363") : Color.white.opacity(0.92))
                            .padding(.horizontal, 8)
                            .frame(height: 36)
                            .background(Color.white.opacity(selected ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                            .onTapGesture { launcher.run(action) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(action.title)
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                            .id(action.id)
                        }
                        if actions.isEmpty {
                            Text("No action has that name").font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.5)).frame(height: 34)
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
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
            HStack(spacing: 0) {
                Text(launcher.actionFilter.isEmpty ? "Search for actions…" : launcher.actionFilter)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(launcher.actionFilter.isEmpty ? 0.4 : 0.95))
                    .lineLimit(1)
                if !launcher.actionFilter.isEmpty { Rectangle().fill(mark).frame(width: 1.5, height: 15).padding(.leading, 1) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
        }
        .frame(width: 350)
        .background(Color(white: 0.15), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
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
                                .foregroundStyle(Color.white.opacity(0.62))
                                .frame(width: 120, alignment: .trailing)
                                .padding(.top, 8)
                            VStack(alignment: .leading, spacing: 5) {
                                TextField(field.placeholder, text: value(index), axis: field.tall ? .vertical : .horizontal)
                                    .lineLimit(field.tall ? 4...7 : 1...1)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focus == field.id ? Color.white.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 1.5))
                                    .focused($focus, equals: field.id)
                                    .accessibilityLabel(field.label)
                                if !field.note.isEmpty {
                                    Text(field.note).font(.system(size: 11.5)).foregroundStyle(Color.white.opacity(0.45)).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(width: 400, alignment: .leading)
                        }
                    }
                    if let error = form.error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color(hex: "#FFB13B"))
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
        case .snippet(let snippet):
            TextDetail(text: snippet.text, mono: false, facts: [("Name", snippet.name ?? ""), ("Keyword", snippet.trigger), ("Characters", String(snippet.text.count))])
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
            Text("Information")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.45))
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(shown.enumerated()), id: \.offset) { index, fact in
                HStack(spacing: 12) {
                    Text(fact.0).font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.5))
                    Spacer(minLength: 8)
                    Text(fact.1).font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.9)).lineLimit(1).truncationMode(.middle)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(Color.white.opacity(index % 2 == 0 ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                .foregroundStyle(Color.white.opacity(0.9))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
        if let text = clip.text, clip.kind == .text || clip.kind == .code {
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
                    if let title = clip.title, !title.isEmpty { Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white) }
                    Text(clip.text ?? "").font(.system(size: 13)).foregroundStyle(Color(hex: "#6CB6FF")).textSelection(.enabled)
                    if let picture = ClipboardService.shared.picture(clip.preview) {
                        Image(nsImage: picture).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)).frame(maxHeight: 150)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                FactList(facts: facts)
            }
        case .color:
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: clip.text ?? "")).frame(width: 150, height: 150)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                    Text(clip.text ?? "").font(.system(size: 15, weight: .semibold, design: .monospaced)).foregroundStyle(.white).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                FactList(facts: facts)
            }
        case .image, .screenshot, .file:
            VStack(spacing: 0) {
                picture.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding([.horizontal, .top], 10)
                FactList(facts: facts + [("Name", (clip.paths?.first as NSString?)?.lastPathComponent ?? "")])
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let image = ClipboardService.shared.picture(clip.image) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else if let path = clip.paths?.first {
            FilePicture(path: path)
        } else {
            Image(systemName: "photo").font(.system(size: 40, weight: .light)).foregroundStyle(Color.white.opacity(0.35))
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
                Image(nsImage: made).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                        Circle().fill(event.color).frame(width: 9, height: 9)
                        Text(event.title).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    }
                    Text(LauncherSchedule.day(event.start) + ", " + LauncherSchedule.when(event)).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.75))
                    if let link = event.link {
                        Label(link.host ?? "Call", systemImage: "video.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(Color(hex: "#5BD778"))
                    }
                    if !event.notes.isEmpty {
                        Text(event.notes).font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.6)).lineSpacing(2).textSelection(.enabled).padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            FactList(facts: [("Calendar", event.calendar), ("Place", event.place.replacingOccurrences(of: "\n", with: ", "))])
        }
    }
}
