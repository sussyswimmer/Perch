import AppKit
import SwiftUI

// What the window ring looks like: the ring at the pointer, the pane where the window will land,
// the small picture of each action, and the button that records the keys of an action.

/// The color that marks the chosen part: white, as everywhere in the film's look.
@MainActor
private var ringMark: Color { Film.ink }

/// One of the eight parts of the ring, as a line along the circle. Counted from the right
/// against the clock, as the pointer's angle is.
struct RingArc: Shape {
    let sector: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let middle = Double(sector) * Double.pi / 4
        // A little short of a full eighth, so the parts stand apart.
        let half = Double.pi / 8 - 0.07
        var path = Path()
        let steps = 18
        for step in 0...steps {
            let angle = middle - half + 2 * half * Double(step) / Double(steps)
            let point = CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y - radius * CGFloat(sin(angle)))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// The ring at the pointer while the trigger is held.
struct RingView: View {
    @ObservedObject private var ring = WindowRing.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let mark = ringMark
        let sector = ring.selection?.sector
        let middle = ring.selection != nil && sector == nil
        ZStack {
            // A round graphite pane with a hairline edge; the ring of eight parts sits inside it.
            Circle()
                .fill(Film.ground)
                .overlay(Circle().strokeBorder(Film.hairline, lineWidth: 1))
                .frame(width: 152, height: 152)
            ForEach(0..<8, id: \.self) { index in
                RingArc(sector: index)
                    .stroke(index == sector ? mark : Film.hairline, style: StrokeStyle(lineWidth: index == sector ? 16 : 11, lineCap: .butt))
                    .frame(width: 112, height: 112)
            }
            // Where the pointer is heading, a dot outside the ring.
            if let angle = ring.pointerAngle {
                Circle()
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 5, height: 5)
                    .offset(x: CGFloat(cos(angle)) * 68, y: -CGFloat(sin(angle)) * 68)
            }
            Circle()
                .fill(middle ? mark : Film.raised)
                .overlay(Circle().strokeBorder(middle ? mark : Film.hairline, lineWidth: 1))
                .frame(width: 50, height: 50)
            ActionGlyph(action: ring.selection, color: middle ? Film.onInk : .white)
                .frame(width: 26, height: 18)
            Text(ring.selection?.title.uppercased() ?? " ")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(Film.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .filmPane(Film.ground, radius: Film.Radius.xs)
                .offset(y: 98)
                .opacity(ring.selection == nil ? 0 : 1)
        }
        .frame(width: WindowRing.side, height: WindowRing.side)
        .opacity(ring.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : Film.ease, value: ring.shown)
        .animation(reduceMotion ? nil : Film.ease, value: ring.selection)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small screen with the part an action gives the window filled in, or the action's symbol
/// for one that is not a place.
struct ActionGlyph: View {
    let action: WindowAction?
    var color: Color = .white

    var body: some View {
        if let action, let unit = action.glyphUnit {
            GeometryReader { geo in
                let inset: CGFloat = 3
                let width = geo.size.width - inset * 2
                let height = geo.size.height - inset * 2
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .strokeBorder(color.opacity(0.8), lineWidth: 1)
                    Rectangle()
                        .fill(color)
                        .frame(width: max(unit.width * width - 1, 2), height: max(unit.height * height - 1, 2))
                        .offset(x: inset + unit.minX * width + 0.5, y: inset + unit.minY * height + 0.5)
                }
            }
            .accessibilityHidden(true)
        } else if let action {
            Image(systemName: action.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
        }
    }
}

/// The pane that shows where the window will land.
struct WindowPreviewView: View {
    @ObservedObject private var preview = WindowPreview.shared
    @ObservedObject private var prefs = SystemPrefs.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last place, kept so the pane fades out where it was.
    @State private var last = CGRect.zero

    var body: some View {
        let rect = preview.rect ?? last
        let radius = CGFloat(prefs.previewRadius)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let mark = ringMark
        ZStack(alignment: .topLeading) {
            Color.clear
            // Dimmed black, no glass: a 2 px white edge marks where the window will land. Its
            // corners follow the setting for them (0 is square).
            shape
                .fill(Color.black.opacity(0.32))
                .overlay(shape.strokeBorder(mark, lineWidth: 2))
                .overlay(shape.inset(by: 2).strokeBorder(Film.hairline, lineWidth: 1))
                .frame(width: max(rect.width - 12, 0), height: max(rect.height - 12, 0))
                .offset(x: rect.minX + 6, y: rect.minY + 6)
                .opacity(preview.rect == nil ? 0 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : Motion.smooth, value: preview.rect)
        .onChange(of: preview.rect) { _, new in
            if let new { last = new }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A button that shows the keys of an action and takes new ones when clicked: one key, or two
/// held together, with Shift or not. They work while the trigger is held.
struct RingKeyRecorder: View {
    let key: RingKey?
    let onChange: (RingKey?) -> Void
    @State private var recording = false
    @State private var monitor: Any?
    @State private var down: [UInt16] = []
    @State private var taken: [UInt16] = []
    @State private var shift = false
    /// Ends the recorder that waits now. One at a time, or the first takes the keys of the second.
    private static var ending: (@MainActor () -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            Button(action: { recording ? stop() : start() }) {
                Text(label)
                    .font(.system(size: 12, weight: key == nil || recording ? .regular : .semibold))
                    .foregroundStyle(key == nil && !recording ? Film.secondary : Film.ink)
                    .lineLimit(1)
                    .frame(width: 84, height: 22)
                    .background(recording ? Film.selected : Film.hover, in: Film.shape(Film.Radius.s))
                    .overlay(Film.shape(Film.Radius.s).strokeBorder(recording ? Film.ink : Film.strong, lineWidth: 1))
                    .contentShape(Film.shape(Film.Radius.s))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key.map { "Keys " + $0.display } ?? "No keys")
            .accessibilityHint("Press to record new keys")
            .help(recording ? "Esc cancels" : "Click, then press one key or two together")
            Button { onChange(nil) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Film.secondary)
            }
            .buttonStyle(.plain)
            .opacity(key != nil && !recording ? 1 : 0)
            .disabled(key == nil || recording)
            .accessibilityLabel("Remove the keys")
            .help("Remove the keys")
        }
        .onDisappear(perform: stop)
        // Its window closed or left: the monitor would go on taking the keys of every Perch window.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private var label: String {
        if recording {
            return taken.isEmpty ? "Press keys" : RingKey(keys: taken, shift: shift).display
        }
        return key?.display ?? "None"
    }

    private func start() {
        Self.ending?()
        Self.ending = stop
        recording = true
        down = []
        taken = []
        shift = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            switch event.type {
            case .keyDown:
                if event.keyCode == 53 {
                    stop()
                    return nil
                }
                if event.isARepeat { return nil }
                if event.modifierFlags.contains(.shift) { shift = true }
                if !down.contains(event.keyCode) { down.append(event.keyCode) }
                if !taken.contains(event.keyCode), taken.count < 2 { taken.append(event.keyCode) }
                return nil
            case .keyUp:
                down.removeAll { $0 == event.keyCode }
                if down.isEmpty, !taken.isEmpty {
                    let made = RingKey(keys: taken, shift: shift)
                    stop()
                    onChange(made)
                }
                return nil
            case .flagsChanged:
                if event.modifierFlags.contains(.shift) { shift = true }
                return event
            default:
                return event
            }
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { Self.ending = nil }
        recording = false
    }
}
