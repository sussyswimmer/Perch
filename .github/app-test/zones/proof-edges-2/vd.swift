import AppKit
// vd WxH [WxH …]: a second display, new to the Mac each time so that it remembers no place for it, for as long as this runs. Each SIGUSR1 gives it the next of its sizes.
setvbuf(stdout, nil, _IOLBF, 0)
let sizes = CommandLine.arguments.dropFirst().map { $0.split(separator: "x").map { UInt32($0)! } }
let d = CGVirtualDisplayDescriptor()
d.queue = .main; d.name = "Test Display"; d.maxPixelsWide = 3000; d.maxPixelsHigh = 3000
d.sizeInMillimeters = CGSize(width: 520, height: 320); d.serialNum = UInt32(ProcessInfo.processInfo.environment["SERIAL"] ?? "") ?? UInt32(getpid()); d.productID = 0x1234; d.vendorID = 0x3456
guard let display = CGVirtualDisplay(descriptor: d) else { print("no virtual display"); exit(1) }
func modes(_ list: [[UInt32]]) -> Bool {
    let s = CGVirtualDisplaySettings(); s.hiDPI = 0
    s.modes = list.map { CGVirtualDisplayMode(width: $0[0], height: $0[1], refreshRate: 60)! }
    return display.apply(s)
}
print("virtual display", display.displayID, modes([sizes[0]]))
var at = 0
signal(SIGUSR1, SIG_IGN)
let next = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
next.setEventHandler { at = (at + 1) % sizes.count; print("size", sizes[at], modes([sizes[at]])) }
next.resume()
withExtendedLifetime(display) { RunLoop.main.run() }
