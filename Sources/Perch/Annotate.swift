import AppKit
import Carbon.HIToolbox
import CoreImage
import SwiftUI

// The annotation editor for a screenshot: arrows, boxes, a highlighter, text, pixelated
// patches over what should not be read, numbered steps, and a crop. The marks are kept in the
// pixels of the picture, and one drawing routine serves both the editor and the finished file.

enum MarkTool: String, CaseIterable, Identifiable {
    case arrow, box, highlight, text, blur, step, crop
    var id: String { rawValue }

    var title: String {
        switch self {
        case .arrow: return "Arrow"
        case .box: return "Box"
        case .highlight: return "Highlight"
        case .text: return "Text"
        case .blur: return "Pixelate"
        case .step: return "Steps"
        case .crop: return "Crop"
        }
    }

    var symbol: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .box: return "rectangle"
        case .highlight: return "highlighter"
        case .text: return "textformat"
        case .blur: return "checkerboard.rectangle"
        case .step: return "1.circle"
        case .crop: return "crop"
        }
    }
}

struct Mark: Identifiable {
    let id = UUID()
    var tool: MarkTool
    var start: CGPoint
    var end: CGPoint
    /// The path of the highlighter.
    var points: [CGPoint] = []
    var text = ""
    var number = 0
    var color: Color
    /// What a Pixelate box shows in place of the picture, made when the box is done.
    var patch: CGImage?

    var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }
}

/// Draws a picture and its marks. Everything is in the pixels of the picture; the caller scales.
/// `pixelated` is the whole picture in blocks, for a Pixelate box that is still being drawn.
enum MarkPainter {
    static func draw(_ context: inout GraphicsContext, image: CGImage, pixelated: CGImage?, marks: [Mark], unit: CGFloat, skip: UUID?) {
        let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.draw(Image(decorative: image, scale: 1), in: full)
        for mark in marks where mark.id != skip {
            switch mark.tool {
            case .blur:
                let rect = mark.rect
                context.drawLayer { layer in
                    layer.clip(to: Path(rect))
                    if let patch = mark.patch {
                        layer.draw(Image(decorative: patch, scale: 1), in: rect.integral)
                    } else if let pixelated {
                        layer.draw(Image(decorative: pixelated, scale: 1), in: full)
                    } else {
                        layer.fill(Path(rect), with: .color(Color(white: 0.5)))
                    }
                }
            case .box:
                context.stroke(
                    Path(roundedRect: mark.rect, cornerRadius: unit * 1.2),
                    with: .color(mark.color), style: StrokeStyle(lineWidth: unit * 1.3, lineJoin: .round)
                )
            case .highlight:
                guard mark.points.count > 1 else { continue }
                var path = Path()
                path.addLines(mark.points)
                context.stroke(path, with: .color(mark.color.opacity(0.4)), style: StrokeStyle(lineWidth: unit * 6, lineCap: .round, lineJoin: .round))
            case .arrow:
                let dx = mark.end.x - mark.start.x
                let dy = mark.end.y - mark.start.y
                let length = (dx * dx + dy * dy).squareRoot()
                guard length > unit * 2 else { continue }
                let ux = dx / length
                let uy = dy / length
                let head = min(unit * 6, length * 0.5)
                let neck = CGPoint(x: mark.end.x - ux * head * 0.85, y: mark.end.y - uy * head * 0.85)
                var shaft = Path()
                shaft.move(to: mark.start)
                shaft.addLine(to: neck)
                context.stroke(shaft, with: .color(mark.color), style: StrokeStyle(lineWidth: unit * 1.5, lineCap: .round))
                var tip = Path()
                tip.move(to: mark.end)
                tip.addLine(to: CGPoint(x: mark.end.x - ux * head - uy * head * 0.5, y: mark.end.y - uy * head + ux * head * 0.5))
                tip.addLine(to: CGPoint(x: mark.end.x - ux * head + uy * head * 0.5, y: mark.end.y - uy * head - ux * head * 0.5))
                tip.closeSubpath()
                context.fill(tip, with: .color(mark.color))
            case .text:
                guard !mark.text.isEmpty else { continue }
                let words = context.resolve(Text(mark.text).font(.system(size: unit * 5.5, weight: .bold)).foregroundColor(mark.color))
                context.drawLayer { layer in
                    layer.addFilter(.shadow(color: .black.opacity(0.45), radius: unit * 0.5, x: 0, y: unit * 0.3))
                    layer.draw(words, at: mark.start, anchor: .topLeading)
                }
            case .step:
                let radius = unit * 3.6
                let circle = Path(ellipseIn: CGRect(x: mark.start.x - radius, y: mark.start.y - radius, width: radius * 2, height: radius * 2))
                context.drawLayer { layer in
                    layer.addFilter(.shadow(color: .black.opacity(0.35), radius: unit * 0.6, x: 0, y: unit * 0.3))
                    layer.fill(circle, with: .color(mark.color))
                }
                let ink: Color = mark.color.luminance > 0.6 ? .black : .white
                context.draw(Text(String(mark.number)).font(.system(size: unit * 4, weight: .bold)).foregroundColor(ink), at: mark.start, anchor: .center)
            case .crop:
                break
            }
        }
    }
}

@MainActor
final class AnnotateModel: ObservableObject {
    static let palette: [Color] = [Color(hex: "#FF453A"), Color(hex: "#FFD60A"), Color(hex: "#32D74B"), Color(hex: "#0A84FF"), .white, .black]

    let shot: Shot
    let size: CGSize
    /// The width of a thin line, in pixels of the picture. Everything else is a multiple of it.
    let unit: CGFloat
    @Published var marks: [Mark] = []
    @Published var draft: Mark?
    @Published var tool = MarkTool.arrow
    @Published var color = AnnotateModel.palette[0]
    @Published var crop: CGRect?
    @Published var editing: UUID?
    @Published private(set) var pixelated: CGImage?
    private var ignoreDrag = false
    /// What was done, in order, so Undo takes back the last thing, be it a mark or a crop.
    private var steps: [Step] = []

    private enum Step {
        case mark(UUID)
        /// With the crop there was before.
        case crop(CGRect?)
    }

    init(_ shot: Shot) {
        self.shot = shot
        size = CGSize(width: shot.image.width, height: shot.image.height)
        unit = min(max(max(size.width, size.height) / 420, 2), 10)
        let image = shot.image
        Task { @MainActor [weak self] in
            let made = await Task.detached(priority: .userInitiated) { AnnotateModel.pixelate(image) }.value
            self?.pixelated = made
        }
    }

    nonisolated private static func pixelate(_ image: CGImage) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(leastBlock(image), forKey: kCIInputScaleKey)
        filter.setValue(CIVector(x: 0, y: 0), forKey: kCIInputCenterKey)
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: input.extent)
    }

    nonisolated private static func leastBlock(_ image: CGImage) -> Double {
        max(12, Double(max(image.width, image.height)) / 80)
    }

    /// How many blocks cover a box: three rows at most, and no block smaller than the least one. Large
    /// letters are about as high as the box drawn over them, so a third of it hides them too.
    nonisolated static func blocks(over size: CGSize, least: Double) -> (columns: Int, rows: Int) {
        let rows = min(max(Int(size.height / least), 1), 3)
        let side = max(size.height / Double(rows), least)
        return (max(Int(size.width / side), 1), rows)
    }

    /// The picture inside a box in large blocks, each the average of what it covers.
    nonisolated private static func patch(_ image: CGImage, over box: CGRect) -> CGImage? {
        guard let part = image.cropping(to: box.integral) else { return nil }
        let size = CGSize(width: part.width, height: part.height)
        let count = blocks(over: size, least: leastBlock(image))
        guard let few = redraw(part, CGSize(width: count.columns, height: count.rows), .high) else { return nil }
        return redraw(few, size, .none)
    }

    nonisolated private static func redraw(_ image: CGImage, _ size: CGSize, _ quality: CGInterpolationQuality) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.interpolationQuality = quality
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    private func inside(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, 0), size.width), y: min(max(point.y, 0), size.height))
    }

    /// The pointer went down or moved. Both points are in pixels of the picture.
    func drag(from first: CGPoint, to now: CGPoint, scale: CGFloat) {
        if let id = editing {
            // A click in the words is the field's. One away from them ends them, and makes nothing new.
            let field = marks.first { $0.id == id }.map { fieldFrame($0, scale: scale) }
            let inWords = field?.contains(CGPoint(x: first.x * scale, y: first.y * scale)) ?? false
            if !inWords { commitText() }
            ignoreDrag = true
        }
        guard !ignoreDrag else { return }
        let start = inside(first)
        let end = inside(now)
        switch tool {
        case .text, .step:
            break
        case .highlight:
            if draft == nil { draft = Mark(tool: .highlight, start: start, end: start, points: [start], color: color) }
            draft?.points.append(end)
            draft?.end = end
        default:
            if draft == nil { draft = Mark(tool: tool, start: start, end: end, color: color) }
            draft?.end = end
        }
    }

    /// The size of the letters while they are typed, in points of the window: never too small to read.
    func fieldSize(_ scale: CGFloat) -> CGFloat { max(unit * 5.5 * scale, 9) }

    /// Where the field for the words stands, in points of the window.
    func fieldFrame(_ words: Mark, scale: CGFloat) -> CGRect {
        CGRect(
            x: words.start.x * scale, y: words.start.y * scale,
            width: max((size.width - words.start.x) * scale - 4, 80), height: fieldSize(scale) * 1.3
        )
    }

    private func add(_ mark: Mark) {
        marks.append(mark)
        steps.append(.mark(mark.id))
    }

    private func setCrop(_ rect: CGRect?) {
        guard rect != crop else { return }
        steps.append(.crop(crop))
        crop = rect
    }

    func dragEnded(at last: CGPoint) {
        defer {
            draft = nil
            ignoreDrag = false
        }
        guard !ignoreDrag else { return }
        let point = inside(last)
        switch tool {
        case .text:
            let mark = Mark(tool: .text, start: point, end: point, color: color)
            add(mark)
            editing = mark.id
        case .step:
            let next = marks.filter { $0.tool == .step }.count + 1
            add(Mark(tool: .step, start: point, end: point, number: next, color: color))
        case .crop:
            guard let rect = draft?.rect.integral, rect.width >= 16, rect.height >= 16 else {
                setCrop(nil)
                return
            }
            setCrop(rect)
        case .highlight:
            if let draft, draft.points.count > 2 { add(draft) }
        case .arrow:
            if let draft, abs(draft.end.x - draft.start.x) + abs(draft.end.y - draft.start.y) > unit * 3 { add(draft) }
        case .box, .blur:
            guard var made = draft, made.rect.width > unit * 2, made.rect.height > unit * 2 else { return }
            if made.tool == .blur { made.patch = Self.patch(shot.image, over: made.rect) }
            add(made)
        }
    }

    func commitText() {
        guard let id = editing else { return }
        editing = nil
        // Nothing can be done while words are open, so words that stayed empty are the last step.
        if let words = marks.first(where: { $0.id == id }), words.text.trimmingCharacters(in: .whitespaces).isEmpty { undo() }
    }

    func setText(_ text: String, of id: UUID) {
        guard let index = marks.firstIndex(where: { $0.id == id }) else { return }
        marks[index].text = text
    }

    /// Takes back the last thing done. While words are typed that is those words.
    func undo() {
        editing = nil
        switch steps.popLast() {
        case .mark(let id): marks.removeAll { $0.id == id }
        case .crop(let before): crop = before
        case nil: break
        }
    }

    var canUndo: Bool { !steps.isEmpty }
    /// True when closing the editor would lose something.
    var changed: Bool { !marks.isEmpty || crop != nil }

    /// The finished picture: the marks drawn in, cut to the crop.
    func export() -> CGImage? {
        commitText()
        let full = CGRect(origin: .zero, size: size)
        let area = (crop ?? full).intersection(full).integral
        guard area.width >= 1, area.height >= 1 else { return nil }
        let image = shot.image
        let all = marks
        let line = unit
        let content = Canvas { context, _ in
            context.translateBy(x: -area.minX, y: -area.minY)
            // Every box has its own blocks by now; one without them comes out gray, never as the picture.
            MarkPainter.draw(&context, image: image, pixelated: nil, marks: all, unit: line, skip: nil)
        }
        .frame(width: area.width, height: area.height)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.cgImage
    }

    /// A few marks on the picture, for the snapshot development aid.
    func showDemo() {
        let w = size.width
        let h = size.height
        marks = [
            Mark(tool: .box, start: CGPoint(x: w * 0.17, y: h * 0.2), end: CGPoint(x: w * 0.45, y: h * 0.29), color: Self.palette[0]),
            Mark(tool: .arrow, start: CGPoint(x: w * 0.7, y: h * 0.2), end: CGPoint(x: w * 0.47, y: h * 0.245), color: Self.palette[0]),
            Mark(tool: .text, start: CGPoint(x: w * 0.71, y: h * 0.17), end: .zero, text: "Start here", color: Self.palette[0]),
            Mark(tool: .highlight, start: .zero, end: .zero, points: [CGPoint(x: w * 0.19, y: h * 0.41), CGPoint(x: w * 0.6, y: h * 0.41)], color: Self.palette[1]),
            Mark(tool: .blur, start: CGPoint(x: w * 0.19, y: h * 0.5), end: CGPoint(x: w * 0.62, y: h * 0.6), color: Self.palette[0]),
            Mark(tool: .step, start: CGPoint(x: w * 0.82, y: h * 0.45), end: .zero, number: 1, color: Self.palette[3]),
            Mark(tool: .step, start: CGPoint(x: w * 0.82, y: h * 0.58), end: .zero, number: 2, color: Self.palette[3]),
        ]
        for index in marks.indices where marks[index].tool == .blur {
            marks[index].patch = Self.patch(shot.image, over: marks[index].rect)
        }
        steps = marks.map { .mark($0.id) }
    }
}

struct AnnotateView: View {
    @ObservedObject var model: AnnotateModel
    let close: () -> Void
    @State private var note: String?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            FilmRule()
            canvas
                .padding(22)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Film.well)
        }
        .background(Film.ground)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Toolbar

    private var toolbar: some View {
        // The chosen tool's block sits 3 pt inside the group, so its corner is 3 less.
        let chosen = Film.shape(Film.Radius.l - 3)
        return HStack(spacing: 14) {
            HStack(spacing: 2) {
                ForEach(MarkTool.allCases) { tool in
                    let active = model.tool == tool
                    Button {
                        model.commitText()
                        model.tool = tool
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tool.symbol)
                                .font(.system(size: 14, weight: .medium))
                                .frame(height: 16)
                            // The button is as wide as its word, so "Highlight" is never cut.
                            Text(tool.title)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .foregroundStyle(active ? Film.onInk : Film.secondary)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 58)
                        .frame(height: 40)
                        .background(active ? Film.ink : Color.white.opacity(0.001), in: chosen)
                        .contentShape(chosen)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(tool.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            .padding(3)
            .filmPane(Film.raised, radius: Film.Radius.l)

            HStack(spacing: 7) {
                ForEach(Array(AnnotateModel.palette.enumerated()), id: \.offset) { _, color in
                    let active = model.color == color
                    Button { model.color = color } label: {
                        // The pen's colour stays: choosing it is this swatch's job. The swatch is a dot.
                        Circle()
                            .fill(color)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(Film.strong, lineWidth: 1))
                            .padding(3)
                            .overlay(Circle().strokeBorder(Color.white.opacity(active ? 0.95 : 0), lineWidth: 1.5))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color")
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }

            Button { model.undo() } label: {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(ShotPillStyle(filled: false))
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!model.canUndo && model.editing == nil)
            .opacity(model.canUndo || model.editing != nil ? 1 : 0.4)
            .accessibilityLabel("Undo")
            .help("Undo (⌘Z)")

            Spacer(minLength: 8)

            if let note {
                Text(note)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Film.secondary)
            }
            Button("Copy") { finish { Screenshotter.shared.copy($0); say("Copied") } }
                .buttonStyle(ShotPillStyle(filled: false))
            Button("Save") { finish { if Screenshotter.shared.save($0) != nil { close() } } }
                .buttonStyle(ShotPillStyle(filled: false))
                .keyboardShortcut("s", modifiers: .command)
            Button("Pin") { finish { Screenshotter.shared.pin($0); close() } }
                .buttonStyle(ShotPillStyle(filled: false))
            Button("Done") { finish { Screenshotter.shared.adopt($0); close() } }
                .buttonStyle(ShotPillStyle(filled: true))
                .help("Keeps the marked picture as the latest screenshot")
        }
        // Room for the window's close, minimize and zoom buttons.
        .padding(.leading, 84)
        .padding(.trailing, 14)
        .frame(height: 58)
    }

    private func say(_ words: String) {
        note = words
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if note == words { note = nil } }
    }

    private func finish(_ then: (Shot) -> Void) {
        guard let image = model.export() else {
            say("Too large to draw")
            return
        }
        then(Shot(image: image, scale: model.shot.scale, place: nil))
    }

    // MARK: Canvas

    private var canvas: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / model.size.width, proxy.size.height / model.size.height)
            let shown = CGSize(width: model.size.width * scale, height: model.size.height * scale)
            let image = model.shot.image
            let patches = model.pixelated
            let marks = model.marks + (model.draft.map { $0.tool == .crop ? [] : [$0] } ?? [])
            let unit = model.unit
            let editing = model.editing
            let crop = model.draft.flatMap { $0.tool == .crop ? $0.rect : nil } ?? model.crop
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    context.scaleBy(x: scale, y: scale)
                    MarkPainter.draw(&context, image: image, pixelated: patches, marks: marks, unit: unit, skip: editing)
                    if let crop {
                        // What the crop takes away goes dark.
                        var outside = Path(CGRect(x: 0, y: 0, width: size.width / scale, height: size.height / scale))
                        outside.addRect(crop)
                        context.fill(outside, with: .color(.black.opacity(0.6)), style: FillStyle(eoFill: true))
                        context.stroke(Path(crop), with: .color(.white), lineWidth: 1 / scale)
                    }
                }
                if let words = model.marks.first(where: { $0.id == editing }) {
                    let place = model.fieldFrame(words, scale: scale)
                    WordsField(text: words.text, size: model.fieldSize(scale), color: words.color) {
                        model.setText($0, of: words.id)
                    } done: {
                        model.commitText()
                    }
                    .frame(width: place.width, height: place.height, alignment: .topLeading)
                    // SwiftUI already leaves out the room a text field keeps before its first letter.
                    .offset(x: place.minX, y: place.minY)
                    .id(words.id)
                }
            }
            .frame(width: shown.width, height: shown.height)
            .clipped()
            .overlay(Rectangle().strokeBorder(Film.hairline, lineWidth: 1).allowsHitTesting(false))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        model.drag(
                            from: CGPoint(x: value.startLocation.x / scale, y: value.startLocation.y / scale),
                            to: CGPoint(x: value.location.x / scale, y: value.location.y / scale),
                            scale: scale
                        )
                    }
                    .onEnded { value in
                        model.dragEnded(at: CGPoint(x: value.location.x / scale, y: value.location.y / scale))
                    }
            )
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            .accessibilityLabel("Screenshot with " + String(model.marks.count) + " marks")
        }
    }
}

/// The field for the words, where they will stand in the picture. AppKit's own, because SwiftUI's did
/// not get the keyboard here on macOS 26, and then nothing can be typed.
private struct WordsField: NSViewRepresentable {
    let text: String
    let size: CGFloat
    let color: Color
    let typed: (String) -> Void
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = Field()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = NSColor(color)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Words")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        let font = NSFont.systemFont(ofSize: size, weight: .bold)
        if field.font != font {
            field.font = font
            field.placeholderAttributedString = NSAttributedString(string: "Type, then Return", attributes: [
                .foregroundColor: NSColor(color).withAlphaComponent(0.6), .font: font,
            ])
        }
        if field.stringValue != text { field.stringValue = text }
    }

    private final class Field: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // One turn later, when the click that made the field is over.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: WordsField

        init(_ parent: WordsField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.typed(field.stringValue)
        }

        // Return and Esc end the words.
        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) || selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
            parent.done()
            return true
        }
    }
}

/// The editor's window. Esc reaches it when nothing in it has the keyboard, which is nearly always.
private final class AnnotateWindow: NSWindow {
    var onEsc: () -> Void = {}

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape { onEsc() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { onEsc() }
}

@MainActor
final class Annotator: NSObject, NSWindowDelegate {
    static let shared = Annotator()
    private var windows: [NSWindow] = []

    /// The narrowest the window may get: the whole toolbar, plus room for the "Copied" note in it.
    /// A window narrower than its toolbar squeezed Copy, Save and Pin down to empty circles.
    static func narrowest(_ hosting: NSHostingController<AnnotateView>) -> CGFloat {
        max(900, ceil(hosting.sizeThatFits(in: CGSize(width: 0, height: 10_000)).width) + 60)
    }

    func open(_ shot: Shot) {
        let model = AnnotateModel(shot)
        let window = AnnotateWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        let hosting = NSHostingController(rootView: AnnotateView(model: model) { [weak window] in window?.close() })
        hosting.sizingOptions = []
        let narrowest = Self.narrowest(hosting)
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let room = CGSize(width: screen.visibleFrame.width * 0.82, height: screen.visibleFrame.height * 0.84)
        let wanted = CGSize(width: shot.pointSize.width + 44, height: shot.pointSize.height + 44 + 59)
        // On a small screen the toolbar still gets its whole width, past the usual share of the screen.
        let size = CGSize(
            width: min(max(wanted.width, narrowest), max(room.width, narrowest)),
            height: min(max(wanted.height, 520), room.height)
        )
        window.contentViewController = hosting
        window.title = "Annotate Screenshot"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Film.groundNS
        window.isReleasedWhenClosed = false
        window.minSize = CGSize(width: narrowest, height: 420)
        window.setContentSize(size)
        window.center()
        window.delegate = self
        window.onEsc = { [weak window] in
            if let window { Self.leave(window, model) }
        }
        windows.append(window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Esc: ends the words being typed, else closes the editor. It asks first when something was drawn.
    private static func leave(_ window: NSWindow, _ model: AnnotateModel) {
        guard window.attachedSheet == nil else { return }
        guard model.editing == nil else { return model.commitText() }
        guard model.changed else { return window.close() }
        let alert = NSAlert()
        alert.messageText = "Close without saving?"
        alert.informativeText = "What you drew and cropped here is lost. Save or Done keeps it."
        let close = alert.addButton(withTitle: "Close")
        close.hasDestructiveAction = true
        // Return alone does not throw it away. Esc is Cancel.
        close.keyEquivalent = ""
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { answer in
            guard answer == .alertFirstButtonReturn else { return }
            MainActor.assumeIsolated { window.close() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windows.removeAll { $0 === window }
    }
}
