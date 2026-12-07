import AppKit
import SwiftUI

// What the window ring looks like: the ring at the pointer, the pane where the window will land,
// the small picture of each action, and the button that records the keys of an action.

/// The color that marks the chosen part: the accent, or white when the accent is too dark to
/// read on the dark glass.
@MainActor
private var ringMark: Color {
    let accent = Prefs.shared.accent
    return accent.luminance < 0.3 ? .white : accent
}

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
            Circle()
                .fill(Color.black.opacity(0.44))
                .background(VisualEffect(material: .hudWindow).clipShape(Circle()))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.13), lineWidth: 1))
                .frame(width: 152, height: 152)
                .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
            ForEach(0..<8, id: \.self) { index in
                RingArc(sector: index)
                    .stroke(index == sector ? mark : Color.white.opacity(0.15), style: StrokeStyle(lineWidth: index == sector ? 16 : 11, lineCap: .butt))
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
                .fill(middle ? mark : Color.white.opacity(0.07))
                .frame(width: 50, height: 50)
            ActionGlyph(action: ring.selection, color: middle ? .black : .white)
                .frame(width: 26, height: 18)
            Text(ring.selection?.title.uppercased() ?? " ")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.black.opacity(0.62)))
                .offset(y: 98)
                .opacity(ring.selection == nil ? 0 : 1)
        }
        .frame(width: WindowRing.side, height: WindowRing.side)
        .scaleEffect(ring.shown || reduceMotion ? 1 : 0.84)
        .opacity(ring.shown ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.22, dampingFraction: 0.78), value: ring.shown)
        .animation(.easeOut(duration: 0.12), value: ring.selection)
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
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(color.opacity(0.8), lineWidth: 1.3)
                    RoundedRectangle(cornerRadius: 1.2, style: .continuous)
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
            shape
                .fill(Color.black.opacity(Glass.usable ? 0.26 : 0.2))
                .background {
                    if Glass.usable {
                        Glass(radius: radius)
                    } else {
                        VisualEffect(material: .hudWindow).clipShape(shape)
                    }
                }
                .overlay(shape.strokeBorder(mark.opacity(0.9), lineWidth: 2))
                .overlay(shape.inset(by: 2).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .frame(width: max(rect.width - 12, 0), height: max(rect.height - 12, 0))
                .offset(x: rect.minX + 6, y: rect.minY + 6)
                .opacity(preview.rect == nil ? 0 : 1)
                .scaleEffect(preview.rect == nil && !reduceMotion ? 0.97 : 1, anchor: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.26, dampingFraction: 0.82), value: preview.rect)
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

    var body: some View {
        HStack(spacing: 4) {
            Button(action: { recording ? stop() : start() }) {
                Text(label)
                    .font(.system(size: 12, weight: key == nil || recording ? .regular : .semibold, design: recording || key == nil ? .default : .rounded))
                    .foregroundStyle(recording ? Color.accentColor : key == nil ? Color.secondary : Color.primary)
                    .lineLimit(1)
                    .frame(width: 84, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(recording ? 0.04 : 0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(recording ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key.map { "Keys " + $0.display } ?? "No keys")
            .accessibilityHint("Press to record new keys")
            .help(recording ? "Esc cancels" : "Click, then press one key or two together")
            Button { onChange(nil) } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(key != nil && !recording ? 1 : 0)
            .disabled(key == nil || recording)
            .accessibilityLabel("Remove the keys")
            .help("Remove the keys")
        }
        .onDisappear(perform: stop)
    }

    private var label: String {
        if recording {
            return taken.isEmpty ? "Press keys" : RingKey(keys: taken, shift: shift).display
        }
        return key?.display ?? "None"
    }

    private func start() {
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
        recording = false
    }
}
