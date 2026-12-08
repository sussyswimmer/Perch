import AppKit
import QuickLook
import SwiftUI

// Space Lens in the Cleaner window: a first screen that picks the place to map, then the map
// itself, with the current folder's list on the left, the rings in the middle and the basket of
// ticked items along the bottom. Graphite and white like the rest of the window; the rings are
// shades of grey, so a light ring is a big folder's, not a colour code.

struct LensModule: View {
    /// For pictures: the first screen, whatever was mapped.
    var start = false
    @ObservedObject private var lens = SpaceLens.shared

    var body: some View {
        if start || lens.tree == nil {
            CleanerStage(section: .lens, line: line, running: lens.scanning, action: { lens.scan() }, stop: { lens.cancel() }) {
                if lens.scanning {
                    Text(lens.progress.path.isEmpty ? " " : lens.shows(URL(fileURLWithPath: lens.progress.path)))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(CleanerStyle.ink3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 520)
                } else {
                    LensPlaces().padding(.top, 26)
                }
            }
        } else {
            LensMap()
        }
    }

    private var line: String {
        guard lens.scanning else { return "A map of what takes the room, folder by folder" }
        return "Mapped " + DiskSize.text(lens.progress.bytes) + " in " + lens.progress.files.formatted() + " files"
    }
}

/// The places to map: the home folder, the whole disk, every other disk, or a folder.
private struct LensPlaces: View {
    @ObservedObject private var lens = SpaceLens.shared

    var body: some View {
        HStack(spacing: 24) {
            ForEach(lens.places()) { place in
                tab(place.title, selected: lens.root.path == place.url.standardizedFileURL.path) { lens.choose(place.url) }
            }
            tab("Other Folder…", selected: false) { lens.chooseFolder() }
        }
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? CleanerStyle.ink : CleanerStyle.ink2)
                Rectangle().fill(selected ? Color.white : Color.clear).frame(height: 1)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: The map

private struct LensMap: View {
    @ObservedObject private var lens = SpaceLens.shared
    @State private var hovered: LensNode?

    var body: some View {
        VStack(spacing: 0) {
            LensTopBar()
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            HStack(spacing: 0) {
                LensList(hovered: $hovered).frame(width: 420)
                Rectangle().fill(CleanerStyle.hair).frame(width: 1)
                LensRings(hovered: $hovered)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            LensBasketBar()
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.space) {
            guard let node = hovered ?? lens.selected, node.kind != .smaller else { return .ignored }
            lens.preview = node.url
            return .handled
        }
        .quickLookPreview($lens.preview)
    }
}

private struct LensTopBar: View {
    @ObservedObject private var lens = SpaceLens.shared

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            CleanerBackButton { lens.up() }
                .disabled(lens.focus?.parent == nil)
            trail
            Spacer(minLength: 12)
            HStack(spacing: 22) {
                tab("Folders", selected: !lens.largest) { lens.largest = false }
                tab("Largest Files", selected: lens.largest) { lens.largest = true }
            }
            if let measured = lens.scannedAt {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    CleanerLabel(CleanupPane.measured(measured, now: context.date))
                }
            }
            Button("Scan Again") { lens.scan(lens.tree?.url) }
                .buttonStyle(CleanerLineButton(height: 32))
            Button("New Map") { lens.close() }
                .buttonStyle(CleanerLineButton(height: 32))
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 12)
    }

    /// The folders from the top of the map down to the middle of the rings; each one goes there.
    private var trail: some View {
        let nodes = lens.focus?.trail ?? []
        let shown = nodes.count > 4 ? Array(nodes.suffix(3)) : nodes
        return HStack(spacing: 6) {
            if nodes.count > 4 {
                Button { if let first = nodes.first { lens.go(first) } } label: {
                    Text(nodes.first?.name ?? "").font(.system(size: 13)).foregroundStyle(CleanerStyle.ink2)
                }
                .buttonStyle(.plain)
                chevron
                Text("…").font(.system(size: 13)).foregroundStyle(CleanerStyle.ink3)
                chevron
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, node in
                if index > 0 { chevron }
                let last = index == shown.count - 1
                Button { lens.go(node) } label: {
                    Text(node.name)
                        .font(.system(size: 13, weight: last ? .semibold : .regular))
                        .foregroundStyle(last ? CleanerStyle.ink : CleanerStyle.ink2)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.plain)
                .disabled(last)
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(CleanerStyle.ink3)
            .accessibilityHidden(true)
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? CleanerStyle.ink : CleanerStyle.ink2)
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(selected ? Color.white : Color.clear).frame(height: 1)
                }
                .fixedSize()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: The list

private struct LensList: View {
    @ObservedObject private var lens = SpaceLens.shared
    @Binding var hovered: LensNode?

    var body: some View {
        let focus = lens.focus
        let rows = lens.largest ? (focus?.largestFiles(50) ?? []) : (focus?.children ?? [])
        let top = rows.first?.bytes ?? 0
        VStack(spacing: 0) {
            HStack {
                CleanerLabel(String(rows.count) + (lens.largest ? (rows.count == 1 ? " largest file" : " largest files") : (rows.count == 1 ? " item" : " items")))
                Spacer()
                CleanerLabel(DiskSize.text(focus?.bytes ?? 0))
            }
            .padding(.horizontal, 20)
            .frame(height: 40)
            Rectangle().fill(CleanerStyle.hair).frame(height: 1)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { node in
                        LensRow(node: node, top: top, path: lens.largest, hovered: $hovered)
                    }
                }
            }
            .scrollIndicators(.automatic)
        }
    }
}

private struct LensRow: View {
    let node: LensNode
    /// The biggest row's size, which fills the bar.
    let top: Int64
    /// Where it is, under the name, for the largest files.
    let path: Bool
    @Binding var hovered: LensNode?
    @ObservedObject private var lens = SpaceLens.shared

    var body: some View {
        let lock = lens.lock(node)
        let inBasket = lens.inBasket(node)
        let held = !inBasket && lens.basket.contains { $0.holds(node) }
        let opens = node.isFolder && !node.children.isEmpty
        let chosen = lens.selected === node
        let lit = hovered === node
        HStack(spacing: 10) {
            Toggle(isOn: Binding(get: { inBasket || held }, set: { lens.tick(node, $0) })) { Text(node.name) }
                .toggleStyle(CleanerCheckbox())
                .disabled(lock != nil || held)
                .opacity(node.kind == .smaller ? 0 : 1)
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(CleanerStyle.ink3)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(node.name).font(.system(size: 13)).foregroundStyle(CleanerStyle.ink).lineLimit(1).truncationMode(.middle)
                if let under = under(lock) {
                    Text(under)
                        .font(.system(size: 11, design: path ? .monospaced : .default))
                        .foregroundStyle(CleanerStyle.ink3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            bar
            Text(DiskSize.text(node.bytes))
                .font(CleanerStyle.number)
                .foregroundStyle(CleanerStyle.ink2)
                .frame(width: 64, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(CleanerStyle.ink3)
                .opacity(opens ? 1 : 0)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(chosen ? CleanerStyle.selected : lit ? CleanerStyle.hover : Color.clear, in: Film.shape(Film.Radius.m))
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered = node } else if hovered === node { hovered = nil }
        }
        .onTapGesture {
            lens.selected = node
            if opens { withAnimation(.spring(duration: 0.35, bounce: 0)) { lens.open(node) } }
        }
        .contextMenu {
            if opens { Button("Open") { lens.open(node) } }
            if node.kind != .smaller {
                Button("Quick Look") { lens.preview = node.url }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(node.url.path, forType: .string)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        if node.locked { return "lock" }
        switch node.kind {
        case .folder: return "folder"
        case .package: return "shippingbox"
        case .file: return "doc"
        case .smaller: return "ellipsis"
        }
    }

    private func under(_ lock: String?) -> String? {
        if node.locked { return "Perch can't see inside this. Full Disk Access may help." }
        if node.kind == .smaller { return node.files.formatted() + (node.files == 1 ? " file under 1 MB" : " files under 1 MB") }
        if path { return lens.shows(node.url.deletingLastPathComponent()) }
        if let lock, !lock.isEmpty { return lock }
        return nil
    }

    private var bar: some View {
        let share = top > 0 ? CGFloat(node.bytes) / CGFloat(top) : 0
        return ZStack(alignment: .leading) {
            Capsule().fill(CleanerStyle.hair)
            Capsule().fill(Color.white.opacity(0.7)).frame(width: max(4, 44 * share))
        }
        .frame(width: 44, height: 4)
        .accessibilityHidden(true)
    }
}

// MARK: The rings

private struct LensRings: View {
    @ObservedObject private var lens = SpaceLens.shared
    @Binding var hovered: LensNode?

    var body: some View {
        GeometryReader { box in
            let size = box.size
            let shape = LensGeometry.frame(size)
            ZStack {
                Canvas { context, _ in draw(&context, shape: shape) }
                middle
                    .frame(width: shape.inner * 1.6)
                    .position(shape.center)
                    .allowsHitTesting(false)
            }
            .id(lens.focus?.id)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let node = LensGeometry.hit(point, size: size, segments: lens.segments).segment?.node
                    if hovered !== node { hovered = node }
                case .ended:
                    hovered = nil
                }
            }
            .gesture(SpatialTapGesture().onEnded { value in
                let hit = LensGeometry.hit(value.location, size: size, segments: lens.segments)
                withAnimation(.spring(duration: 0.35, bounce: 0)) {
                    if hit.center {
                        lens.up()
                    } else if let node = hit.segment?.node {
                        lens.selected = node
                        lens.open(node)
                    }
                }
            })
        }
        .accessibilityElement()
        .accessibilityLabel("Rings of " + (lens.focus?.name ?? "the map"))
    }

    private func draw(_ context: inout GraphicsContext, shape: (center: CGPoint, inner: CGFloat, ring: CGFloat)) {
        let ticked = lens.basket
        for segment in lens.segments {
            let inner = shape.inner + CGFloat(segment.depth) * shape.ring + 1
            let outer = inner + shape.ring - 2
            var path = Path()
            path.addArc(center: shape.center, radius: outer, startAngle: .radians(segment.start), endAngle: .radians(segment.end), clockwise: false)
            path.addArc(center: shape.center, radius: inner, startAngle: .radians(segment.end), endAngle: .radians(segment.start), clockwise: true)
            path.closeSubpath()
            let lit = hovered.map { $0.holds(segment.node) } ?? false
            let chosen = lens.selected.map { $0 === segment.node } ?? false
            context.fill(path, with: .color(Color.white.opacity(lit ? 0.92 : chosen ? 0.72 : segment.shade)))
            // The gap between two segments is a line of the ground.
            context.stroke(path, with: .color(Film.ground), lineWidth: 1.5)
            if ticked.contains(where: { $0.holds(segment.node) }) {
                context.stroke(path, with: .color(Color.white), lineWidth: 1)
                var cross = Path()
                let middle = (segment.start + segment.end) / 2
                let radius = (inner + outer) / 2
                let point = CGPoint(x: shape.center.x + radius * CGFloat(cos(middle)), y: shape.center.y + radius * CGFloat(sin(middle)))
                if (segment.end - segment.start) * Double(radius) > 10 {
                    cross.addEllipse(in: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
                    context.fill(cross, with: .color(Film.onInk))
                }
            }
        }
        let circle = Path(ellipseIn: CGRect(x: shape.center.x - shape.inner + 1, y: shape.center.y - shape.inner + 1, width: shape.inner * 2 - 2, height: shape.inner * 2 - 2))
        context.stroke(circle, with: .color(CleanerStyle.hair2), lineWidth: 1)
    }

    /// The middle: the folder the rings are around, or the segment under the pointer.
    private var middle: some View {
        let node = hovered ?? lens.focus
        return VStack(spacing: 6) {
            if hovered == nil, lens.focus?.parent != nil {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(CleanerStyle.ink3)
            }
            Text(node?.name ?? "")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CleanerStyle.ink)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
            Text(DiskSize.text(node?.bytes ?? 0))
                .font(.system(size: 18, weight: .semibold))
                .tracking(-0.5)
                .monospacedDigit()
                .foregroundStyle(CleanerStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let node, node.files > 1 {
                CleanerLabel(node.files.formatted() + " files").minimumScaleFactor(0.7)
            }
        }
    }
}

// MARK: The basket

private struct LensBasketBar: View {
    @ObservedObject private var lens = SpaceLens.shared
    @State private var access = SpaceLens.shared.hasAccess

    var body: some View {
        HStack(spacing: 12) {
            if let note = lens.note {
                Text(note).font(.system(size: 12.5)).foregroundStyle(CleanerStyle.ink2).lineLimit(2)
            } else if lens.basket.isEmpty {
                if lens.locked > 0, !access {
                    HStack(spacing: 8) {
                        Image(systemName: "lock").font(.system(size: 10)).accessibilityHidden(true)
                        Text(lens.locked == 1 ? "1 folder is closed to Perch." : String(lens.locked) + " folders are closed to Perch.")
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(CleanerStyle.ink2)
                    Button("Allow Full Disk Access…") {
                        if let url = URL(string: FullDiskAccess.settingsURL) { NSWorkspace.shared.open(url) }
                    }
                    .buttonStyle(CleanerLineButton(height: 32))
                } else {
                    CleanerLabel("Nothing ticked")
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(DiskSize.text(lens.basketBytes))
                        .font(.system(size: 20, weight: .semibold))
                        .tracking(-0.6)
                        .monospacedDigit()
                        .foregroundStyle(CleanerStyle.ink)
                    CleanerLabel(String(lens.basket.count) + " ticked", color: CleanerStyle.ink2)
                }
                Button("Clear") { lens.clear() }
                    .buttonStyle(CleanerLineButton(height: 32))
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(lens.basket.map(\.url)) }
                    .buttonStyle(CleanerLineButton(height: 32))
            }
            Spacer(minLength: 12)
            Button("Review and Move to Trash…") { lens.review() }
                .buttonStyle(CleanerSolidButton(height: 36))
                .disabled(lens.basket.isEmpty || lens.moving)
        }
        .padding(.horizontal, 24)
        .frame(height: 68)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            access = lens.hasAccess
        }
    }
}
