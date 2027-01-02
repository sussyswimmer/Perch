// Temporary: taps PID [SECONDS] prints the event taps of a program on one line. With SECONDS it then listens so long and
// prints every change of the modifiers as KEY:FLAGS, the flags in hexadecimal, as it reaches the apps behind all taps.
import CoreGraphics
import Foundation

setvbuf(stdout, nil, _IONBF, 0)
let a = CommandLine.arguments, pid = a.count > 1 ? Int32(a[1]) ?? 0 : 0
var n: UInt32 = 0
CGGetEventTapList(0, nil, &n)
var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n))
CGGetEventTapList(n, &list, &n)
func line(_ t: CGEventTapInformation) -> String {
    let kind = t.options == .defaultTap ? "may keep events" : "listens", state = t.enabled ? "on" : "off"
    return kind + ", " + state + ", events " + String(t.eventsOfInterest, radix: 16)
}
let mine: [String] = list.prefix(Int(n)).filter { $0.tappingProcess == pid }.map(line)
print("event taps: " + (mine.isEmpty ? "none" : mine.joined(separator: "; ")))

guard a.count > 2, let seconds = Double(a[2]) else { exit(0) }
print("modifiers:", terminator: "")
guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: 1 << CGEventType.flagsChanged.rawValue, callback: { _, _, e, _ in
    print(" \(e.getIntegerValueField(.keyboardEventKeycode)):\(String(e.flags.rawValue, radix: 16))", terminator: "")
    return Unmanaged.passUnretained(e)
}, userInfo: nil) else { print(" this shell may not listen"); exit(0) }
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
CGEvent.tapEnable(tap: port, enable: true)
CFRunLoopRunInMode(.defaultMode, seconds, false)
print("")
