import AppKit
import SwiftUI

// Liquid Glass, the material of macOS 26 and later. Perch is built with an older kit that does
// not describe it, so the system's own glass view is looked up by name while the app runs. On an
// older macOS, or with the setting off, the plain blur stands in.

struct Glass: NSViewRepresentable {
    var radius: CGFloat = 0
    /// A color the glass takes on. Nil leaves it clear.
    var tint: Color?

    private static let glassClass: NSView.Type? = NSClassFromString("NSGlassEffectView") as? NSView.Type

    /// True when this Mac has the glass view at all.
    static var exists: Bool { glassClass != nil }

    /// True when backgrounds should be drawn as glass.
    @MainActor
    static var usable: Bool { exists && Prefs.shared.liquidGlass }

    func makeNSView(context: Context) -> NSView {
        guard let glass = Self.glassClass else {
            let blur = NSVisualEffectView()
            blur.material = .hudWindow
            blur.blendingMode = .behindWindow
            blur.state = .active
            return blur
        }
        return glass.init(frame: .zero)
    }

    func updateNSView(_ view: NSView, context: Context) {
        if view is NSVisualEffectView {
            view.wantsLayer = true
            view.layer?.cornerRadius = radius
            view.layer?.masksToBounds = true
            return
        }
        // The properties exist on the system's view; each is checked before it is set, so a
        // change in a later macOS cannot stop the app.
        if view.responds(to: NSSelectorFromString("setCornerRadius:")) {
            view.setValue(radius, forKey: "cornerRadius")
        }
        if view.responds(to: NSSelectorFromString("setTintColor:")) {
            view.setValue(tint.map { NSColor($0) }, forKey: "tintColor")
        }
    }
}

/// A picture for the glass check: stripes and words with a pane of glass over them.
struct GlassTestView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [.orange, .pink, .blue, .green], startPoint: .leading, endPoint: .trailing)
            Text("PERCH PERCH PERCH PERCH").font(.system(size: 44, weight: .black)).foregroundStyle(.black).fixedSize()
            Glass(radius: 30).frame(width: 300, height: 120)
            Text("Glass").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
        }
    }
}
