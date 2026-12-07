import SwiftUI

/// Perch's motion, as a few named curves used everywhere. Things that happen many times a day
/// (clicks, hovers, the notch opening) are quick and do not overshoot. A little bounce is kept
/// for rare moments only.
enum Motion {
    /// Small state changes: a switch, a selection, a tile moving into place.
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.9)
    /// Panels and larger moves: the notch opening, a drawer, a card growing.
    static let smooth = Animation.spring(response: 0.35, dampingFraction: 0.86)
    /// Rare moments only, such as the first run.
    static let bouncy = Animation.spring(response: 0.4, dampingFraction: 0.75)
    /// Pressing down on something.
    static let press = Animation.easeOut(duration: 0.1)
    /// Letting go of something, and the pointer arriving or leaving.
    static let release = Animation.easeOut(duration: 0.15)
}
