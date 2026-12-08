import AppKit
import SwiftUI

// What used to be Liquid Glass. The Perch film has no glass, no blur and no tint: every surface
// that asked for glass now gets the film's solid graphite ground, whatever the old setting says. The
// type keeps its name and its parameters so the views that use it do not change.

struct Glass: NSViewRepresentable {
    /// Kept for callers. The ground has no corners of its own: a view that uses it cuts it to its shape.
    var radius: CGFloat = 0
    /// Kept for callers; the ground takes no tint.
    var tint: Color?

    private static let glassClass: NSView.Type? = NSClassFromString("NSGlassEffectView") as? NSView.Type

    /// True when this Mac has the system's glass view. Perch no longer draws it.
    static var exists: Bool { glassClass != nil }

    /// Always true: a view that draws its background through Glass gets the solid ground, never
    /// the blur that stood in for glass before.
    @MainActor
    static var usable: Bool { true }

    func makeNSView(context: Context) -> NSView {
        GroundView(frame: .zero)
    }

    func updateNSView(_ view: NSView, context: Context) {}

    /// A plain layer of the film's ground.
    private final class GroundView: NSView {
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = Film.groundNS.cgColor
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override var isOpaque: Bool { true }

        override func updateLayer() {
            layer?.backgroundColor = Film.groundNS.cgColor
        }
    }
}

/// A picture for the glass check: grey stripes and words with the ground over them. In the film
/// the pane is solid, so the words under it must not show.
struct GlassTestView: View {
    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { index in
                    Rectangle().fill(Color(white: index.isMultiple(of: 2) ? 0.85 : 0.35))
                }
            }
            Text("PERCH PERCH PERCH PERCH").font(.system(size: 44, weight: .black)).foregroundStyle(.black).fixedSize()
            Glass().frame(width: 300, height: 120)
            Text("Glass").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
        }
    }
}
