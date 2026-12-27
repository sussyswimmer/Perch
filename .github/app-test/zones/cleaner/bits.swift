import AppKit
import Carbon.HIToolbox
let a = Array(CommandLine.arguments.dropFirst())
let fm = FileManager.default
let source = CGEventSource(stateID: .hidSystemState)
func press(_ code: Int, _ flags: CGEventFlags = []) {
    for down in [true, false] { let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down); e?.flags = flags; e?.post(tap: .cghidEventTap); usleep(8000) }
}
switch a.first ?? "" {
case "files":
    let base = URL(fileURLWithPath: a[1]); try? fm.removeItem(at: base)
    try! fm.createDirectory(at: base.appendingPathComponent("real"), withIntermediateDirectories: true)
    try! Data("x".utf8).write(to: base.appendingPathComponent("real/file.txt"))
    try! fm.createSymbolicLink(at: base.appendingPathComponent("link"), withDestinationURL: base.appendingPathComponent("real"))
    let seen = (try? fm.contentsOfDirectory(at: base.appendingPathComponent("link"), includingPropertiesForKeys: nil)) ?? []
    print("contentsOfDirectory on a link:", seen.map(\.path))
    let self1 = base.appendingPathComponent("self"); try! fm.createDirectory(at: self1.appendingPathComponent("sub"), withIntermediateDirectories: true)
    do { try fm.copyItem(at: self1, to: self1.appendingPathComponent("self")); print("copy into itself: no error") } catch { print("copy into itself:", error.localizedDescription) }
    let count = fm.enumerator(atPath: self1.path)?.reduce(0) { n, _ in n + 1 } ?? 0
    print("items inside after:", count)
    do { try fm.moveItem(at: self1, to: self1.appendingPathComponent("moved")); print("move into itself: no error") } catch { print("move into itself:", error.localizedDescription) }
case "quick", "quickshift", "quickfn":
    press(Int(a[1])!, a[0] == "quickshift" ? .maskShift : a[0] == "quickfn" ? .maskSecondaryFn : []); usleep(useconds_t(Double(a[3])! * 1_000_000)); press(Int(a[2])!)
case "layout":
    let list = TISCreateInputSourceList([kTISPropertyInputSourceID: a[1]] as CFDictionary, true).takeRetainedValue() as! [TISInputSource]
    guard let one = list.first else { print("no layout"); exit(1) }
    print("enable", TISEnableInputSource(one), "select", TISSelectInputSource(one))
    let now = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
    print("now", Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(now, kTISPropertyInputSourceID)).takeUnretainedValue())
case "cursor":
    typealias Visible = @convention(c) () -> Int32
    if let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGCursorIsVisible") { print("pointer visible:", unsafeBitCast(f, to: Visible.self)()) } else { print("no call") }
case "hold": // hold CODE SECONDS: ⌘ and a key held as on a keyboard, with its repeats
    func send(_ code: Int, _ down: Bool, _ flags: CGEventFlags, _ again: Bool = false) { let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down); e?.flags = flags; if again { e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }; e?.post(tap: .cghidEventTap) }
    send(55, true, .maskCommand); usleep(30000); send(Int(a[1])!, true, .maskCommand)
    let end = Date().addingTimeInterval(Double(a[2])!); let first = Date().addingTimeInterval(0.4)
    while Date() < end { usleep(90000); if Date() > first { send(Int(a[1])!, true, .maskCommand, true) } }
    send(Int(a[1])!, false, .maskCommand); usleep(30000); send(55, false, [])
default: break
}
