import AppKit
// Temporary: goes LETTERS (a, b or c) : types them and says which app macOS gave each one to.
setvbuf(stdout, nil, _IOLBF, 0)
alarm(20)
final class Given { var to: [String] = [] }
let given = Given()
let codes: [String: CGKeyCode] = ["a": 0, "b": 11, "c": 8]
let source = CGEventSource(stateID: .hidSystemState)
let port = CGEvent.tapCreate(tap: .cgAnnotatedSessionEventTap, place: .tailAppendEventTap, options: .listenOnly, eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: { _, _, e, info in
    let p = pid_t(e.getIntegerValueField(.eventTargetUnixProcessID))
    Unmanaged<Given>.fromOpaque(info!).takeUnretainedValue().to.append(NSRunningApplication(processIdentifier: p)?.localizedName ?? "pid \(p)")
    return Unmanaged.passUnretained(e)
}, userInfo: Unmanaged.passUnretained(given).toOpaque())
if let port {
    CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
}
for k in CommandLine.arguments.dropFirst() {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: codes[k] ?? 0, keyDown: down)
        e?.flags = []
        e?.post(tap: .cghidEventTap)
        CFRunLoopRunInMode(.defaultMode, 0.03, false)
    }
    CFRunLoopRunInMode(.defaultMode, 0.05, false)
}
CFRunLoopRunInMode(.defaultMode, 0.3, false)
print(port == nil ? "no tap" : given.to.isEmpty ? "nobody" : given.to.joined(separator: ","))
