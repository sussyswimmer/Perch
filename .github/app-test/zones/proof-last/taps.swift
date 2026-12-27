import CoreGraphics
import Foundation
// Temporary: every tap of the keyboard on this Mac: whose, on or off, and how slow its answers were.
var count: UInt32 = 0
CGGetEventTapList(0, nil, &count)
var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(count))
CGGetEventTapList(count, &list, &count)
for t in list.prefix(Int(count)) { print("  tap \(t.eventTapID) of \(t.tappingProcess) on=\(t.enabled) events=\(String(t.eventsOfInterest, radix: 16)) slowest=\(t.maxUsecLatency)us") }
