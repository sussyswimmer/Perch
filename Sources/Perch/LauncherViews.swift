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
        field.font = .systemFont(ofSize: 18, weight: .regular)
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
            .font: NSFont.systemFont(ofSize: 18, weight: .regular),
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
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .padding(.horizontal, key.count > 1 ? 5 : 0)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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
            Image(systemName: name)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(
                    LinearGradient(colors: [color.opacity(0.95), color.opacity(0.72)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                )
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

    private var line: some View { Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            fieldRow
            line
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { if launcher.recording != nil { recordingCard } }
            if !launcher.chatting {
                line
                bottomBar
            }
        }
        .frame(width: Launcher.width, height: Launcher.height)
        .overlay(alignment: .bottomTrailing) {
            if launcher.actionsShown {
                LauncherActionPanel(mark: mark)
                    .padding(.trailing, 8)
                    .padding(.bottom, Launcher.barHeight + 8)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97, anchor: .bottomTrailing)))
            }
        }
        .background {
            shape
                .fill(Color.black.opacity(Glass.usable ? 0.6 : 0.56))
                .background {
                    if Glass.usable {
                        Glass(radius: 16)
                    } else {
                        VisualEffect(material: .hudWindow).clipShape(shape)
                    }
                }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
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
        HStack(spacing: 10) {
            if launcher.page != nil || launcher.chatting || launcher.form != nil || launcher.prompt != nil {
                Button { launcher.goBack() } label: {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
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
            if let form = launcher.form {
                Label(form.title, systemImage: form.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
            }
            // The field stays in the window while a form shows, so it can take the keys back.
            LauncherField(text: $launcher.query, placeholder: placeholder)
                .frame(height: 26)
                .frame(maxWidth: launcher.form == nil ? .infinity : 0)
                .opacity(launcher.form == nil ? 1 : 0)
                .accessibilityHidden(launcher.form != nil)
            if launcher.form != nil { Spacer(minLength: 0) }
            trailing
        }
        .padding(.horizontal, 16)
        .frame(height: Launcher.fieldHeight)
    }

    @ViewBuilder
    private var trailing: some View {
        if launcher.chatting {
            hint(["⌘", "↩"], "Paste Answer")
        } else if launcher.form != nil {
            EmptyView()
        } else if let prompt = launcher.prompt {
            hint(["↩"], prompt.verb)
        } else if launcher.page == .clipboard {
            Button { launcher.cycleClipFilter() } label: {
                HStack(spacing: 6) {
                    Text(launcher.clipFilter == .recent ? "All Kinds" : launcher.clipFilter.title).font(.system(size: 12, weight: .medium))
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(Color.white.opacity(0.8))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kind of clip: " + launcher.clipFilter.title)
            .help("⌘P shows another kind")
        } else if launcher.page == nil, SystemPrefs.shared.aiAnswers, !launcher.query.isEmpty, !launcher.query.hasPrefix("?") {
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
        return "Search for apps and commands…"
    }

    private func hint(_ keys: [String], _ verb: String) -> some View {
        HStack(spacing: 6) {
            Text(verb).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.55))
            KeyCaps(keys: keys)
        }
        .fixedSize()
    }

    // MARK: What is under it

    @ViewBuilder
    private var content: some View {
        if launcher.chatting {
            AIChatView(chat: launcher.chat) { launcher.openSettings() }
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
        return VStack(spacing: 8) {
            Image(systemName: note.symbol).font(.system(size: 30, weight: .light)).foregroundStyle(Color.white.opacity(0.4))
            Text(note.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.white.opacity(0.9))
            if !note.detail.isEmpty {
                Text(note.detail).font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.5)).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
        }
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func list(compact: Bool) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    let tiles = showsTiles
                    if tiles { quickStrip }
                    ForEach(Array(launcher.items.enumerated()), id: \.element.id) { index, item in
                        if index == 0 || launcher.items[index - 1].section != item.section {
                            sectionHeader(item.section, divider: index > 0 || tiles)
                        }
                        row(item, index: index, compact: compact)
                            .contentShape(Rectangle())
                            .onTapGesture { launcher.activate(index) }
                            .id(item.id)
                    }
                }
                .padding(.bottom, 10)
            }
            .onChange(of: launcher.selection) { _, new in
                guard launcher.items.indices.contains(new) else { return }
                proxy.scrollTo(launcher.items[new].id)
            }
        }
    }

    /// The squares show on the first screen only: no page, nothing typed.
    private var showsTiles: Bool {
        launcher.page == nil && !launcher.quick.isEmpty && launcher.query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var quickStrip: some View {
        HStack(spacing: 8) {
            ForEach(Array(launcher.quick.enumerated()), id: \.element.id) { index, item in
                LauncherQuickTile(item: item, label: Launcher.quickLabel(item), number: index + 1) { launcher.perform(item) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    /// A rule between groups, then the name of the group in small capitals.
    private func sectionHeader(_ title: String, divider: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if divider {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 16).padding(.top, 10)
            }
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Color.white.opacity(0.42))
                .lineLimit(1)
                .padding(.leading, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                favorite: launcher.page == nil && item.section != "Favorites" && store.isFavorite(item.id)
            )
            .frame(height: Launcher.rowHeight)
        }
    }

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: Launcher.gridColumns), spacing: 6) {
                    ForEach(Array(launcher.items.enumerated()), id: \.element.id) { index, item in
                        let selected = index == launcher.selection
                        LauncherIconView(icon: item.icon, size: 34)
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(Color.white.opacity(selected ? 0.16 : 0.045), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay {
                                if selected { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.3), lineWidth: 1) }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { launcher.activate(index) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(item.title)
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                            .id(item.id)
                    }
                }
                .padding(12)
            }
            .onChange(of: launcher.selection) { _, new in
                guard launcher.items.indices.contains(new) else { return }
                proxy.scrollTo(launcher.items[new].id)
            }
        }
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

    // MARK: The bar at the bottom

    private var bottomBar: some View {
        HStack(spacing: 8) {
            if let toast = launcher.toast {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(mark)
                Text(toast).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.88)).lineLimit(1)
            } else if launcher.page == .emoji, let item = launcher.selected {
                LauncherIconView(icon: item.icon, size: 18)
                Text(item.title).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.7)).lineLimit(1)
            } else {
                if let symbol = launcher.page?.symbol {
                    Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.white.opacity(0.5)).frame(width: 18)
                } else {
                    PerchMarkShape(wing: false).fill(Color.white.opacity(0.5)).frame(width: 16, height: 13).frame(width: 18).accessibilityHidden(true)
                }
                Text(launcher.page?.title ?? "Perch").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.5)).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let form = launcher.form {
                Button { launcher.submitForm() } label: {
                    HStack(spacing: 7) {
                        Text(form.submitTitle).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.white.opacity(0.9))
                        KeyCaps(keys: ["⌘", "↩"])
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if launcher.prompt == nil {
                if let title = launcher.primaryTitle {
                    Button { launcher.activate() } label: {
                        HStack(spacing: 7) {
                            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.white.opacity(0.9)).lineLimit(1)
                            KeyCaps(keys: ["↩"])
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1.5, height: 14).padding(.horizontal, 4)
                }
                Button { launcher.actionsShown ? launcher.closeActions() : launcher.openActions() } label: {
                    HStack(spacing: 7) {
                        Text("Actions").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.white.opacity(0.75))
                        KeyCaps(keys: ["⌘", "K"])
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(height: Launcher.barHeight)
        .background(Color.white.opacity(0.045))
    }
}

// MARK: Rows

private struct LauncherRow: View {
    let item: LauncherItem
    let selected: Bool
    let compact: Bool
    let alias: String?
    let hotkey: KeyCombo?
    let favorite: Bool

    var body: some View {
        HStack(spacing: 10) {
            LauncherIconView(icon: item.icon, size: 22)
                .overlay(alignment: .bottom) {
                    if item.running { Circle().fill(Color.white.opacity(0.75)).frame(width: 3, height: 3).offset(y: 5) }
                }
            Text(item.title)
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.95))
                .lineLimit(1)
                .truncationMode(compact ? .tail : .middle)
            if !item.detail.isEmpty, !compact {
                Text(item.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.45))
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
            if !item.kind.isEmpty {
                Text(item.kind).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.45)).lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title + (item.kind.isEmpty ? "" : ", " + item.kind) + (item.detail.isEmpty ? "" : ", " + item.detail))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// One of the squares at the top of the first screen: a command, its short name and its key.
private struct LauncherQuickTile: View {
    let item: LauncherItem
    let label: String
    let number: Int
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                LauncherIconView(icon: item.icon, size: 26)
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text("⌘" + String(number))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 84)
            .background(Color.white.opacity(hovered ? 0.1 : 0.045), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(label)
        .accessibilityHint("Command " + String(number))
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
            Image(systemName: "arrow.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.white.opacity(0.35)).frame(width: 34)
            side(answer.text, answer.detail)
        }
        .padding(.horizontal, 6)
        .frame(height: 92)
        .background(Color.white.opacity(selected ? 0.12 : 0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .padding(.horizontal, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(typed + " is " + answer.text)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func side(_ big: String, _ small: String) -> some View {
        VStack(spacing: 7) {
            Text(big)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .monospacedDigit()
            Text(small)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.55))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 0) {
            if let item = launcher.selected {
                Text(item.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                            let selected = index == launcher.actionSelection
                            HStack(spacing: 10) {
                                Image(systemName: action.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(width: 18)
                                Text(action.title).font(.system(size: 13)).lineLimit(1)
                                Spacer(minLength: 8)
                                if let key = action.key { KeyCaps(keys: key.caps) }
                            }
                            .foregroundStyle(action.destructive ? Color(hex: "#FF6363") : Color.white.opacity(0.92))
                            .padding(.horizontal, 8)
                            .frame(height: 34)
                            .background(Color.white.opacity(selected ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
                }
                .frame(height: min(CGFloat(max(actions.count, 1)) * 34 + 6, 244))
                .onChange(of: launcher.actionSelection) { _, new in
                    if actions.indices.contains(new) { proxy.scrollTo(actions[new].id) }
                }
            }
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
            HStack(spacing: 0) {
                Text(launcher.actionFilter.isEmpty ? "Search for actions…" : launcher.actionFilter)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(launcher.actionFilter.isEmpty ? 0.4 : 0.95))
                    .lineLimit(1)
                if !launcher.actionFilter.isEmpty { Rectangle().fill(mark).frame(width: 1.5, height: 15).padding(.leading, 1) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
        }
        .frame(width: 340)
        .background(Color(white: 0.12), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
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
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.6))
                                .frame(width: 120, alignment: .trailing)
                                .padding(.top, 8)
                            VStack(alignment: .leading, spacing: 5) {
                                TextField(field.placeholder, text: value(index), axis: field.tall ? .vertical : .horizontal)
                                    .lineLimit(field.tall ? 4...7 : 1...1)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focus == field.id ? mark.opacity(0.8) : Color.white.opacity(0.12), lineWidth: 1))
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
        VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, fact in
                if index > 0 { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
                HStack(spacing: 12) {
                    Text(fact.0).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.48))
                    Spacer(minLength: 8)
                    Text(fact.1).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.88)).lineLimit(1).truncationMode(.middle)
                }
                .frame(height: 28)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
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
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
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
                Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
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
                Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
                FactList(facts: facts)
            }
        case .image, .screenshot, .file:
            VStack(spacing: 0) {
                picture.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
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
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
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
            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
            FactList(facts: [("Calendar", event.calendar), ("Place", event.place.replacingOccurrences(of: "\n", with: ", "))])
        }
    }
}
