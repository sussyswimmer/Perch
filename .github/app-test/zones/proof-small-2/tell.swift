import AppKit
// Temporary: tell NAME [OBJECT] : a notice for every app, as macOS sends one when the screen is locked.
// tell arrow left|right mod... : an arrow key with the flags that it carries on a keyboard.
let a = Array(CommandLine.arguments.dropFirst())
guard let name = a.first else { print("tell NAME [OBJECT]"); exit(2) }
if name == "arrow" {
    let source = CGEventSource(stateID: .hidSystemState), mods: [String: (CGKeyCode, CGEventFlags)] = ["ctrl": (59, .maskControl), "cmd": (55, .maskCommand)]
    var held: CGEventFlags = []
    func key(_ code: CGKeyCode, _ down: Bool, _ flags: CGEventFlags) { let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down); e?.flags = flags; e?.post(tap: .cghidEventTap); usleep(40000) }
    for m in a.dropFirst(2) { held.insert(mods[m]!.1); key(mods[m]!.0, true, held) }
    for down in [true, false] { key(a[1] == "left" ? 123 : 124, down, held.union([.maskSecondaryFn, .maskNumericPad])) }
    for m in a.dropFirst(2).reversed() { held.remove(mods[m]!.1); key(mods[m]!.0, false, held) }
    exit(0)
}
DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: a.count > 1 ? a.dropFirst().joined(separator: " ") : nil, userInfo: nil, deliverImmediately: true)
RunLoop.main.run(until: Date().addingTimeInterval(0.15))
