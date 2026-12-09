import AppKit
import SwiftUI

// Perch's mark (PerchMark.swift) in the app's own views: a shape for the menu bar panel, the
// launcher and Settings, and the template image in the menu bar. They live apart from the drawing
// because Scripts/make-icon.sh and make-intro.sh compile PerchMark.swift on its own, with CoreGraphics only.

/// The mark as a SwiftUI shape, for the menu bar panel and Settings.
struct PerchMarkShape: Shape {
    /// The full drawing, with the bird's eye. Below about 24 points use the small drawing.
    var wing = true

    func path(in rect: CGRect) -> Path {
        let shape = wing ? PerchMark.whole : PerchMark.plainWhole
        return Path(PerchMark.fitted(shape, into: rect, flipped: true, box: shape.boundingBoxOfPath))
    }
}

extension PerchMark {
    /// The mark for the menu bar: a template image, so macOS colors it like the icons beside it.
    @MainActor static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(fitted(plainWhole, into: rect, box: plainWhole.boundingBoxOfPath))
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Perch"
        return image
    }
}
