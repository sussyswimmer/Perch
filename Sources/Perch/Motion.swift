import SwiftUI

/// Perch's motion, as a few named curves used everywhere. Things that happen many times a day
/// (clicks, hovers) are quick and do not overshoot. The notch lands softly, about 1% past its
/// end. More bounce than that is kept for rare moments only.
enum Motion {
    /// Small state changes: a switch, a selection, a tile moving into place.
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.9)
    /// Panels and larger moves: a notice dropping in, a card growing.
    static let smooth = Animation.spring(response: 0.35, dampingFraction: 0.86)
    /// The notch opening and closing, the same both ways.
    static let notch = Animation.spring(response: 0.38, dampingFraction: 0.82)
    /// Pressing down on something.
    static let press = Animation.easeOut(duration: 0.1)
    /// Letting go of something, and the pointer arriving or leaving.
    static let release = Animation.easeOut(duration: 0.15)
}
