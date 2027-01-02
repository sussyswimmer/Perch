import AppKit
// Temporary. vdisplay WIDTH HEIGHT [hidpi]: a second display for as long as this program runs.
setvbuf(stdout, nil, _IOLBF, 0)
let a = CommandLine.arguments
let w = UInt32(a.count > 1 ? a[1] : "1440")!, h = UInt32(a.count > 2 ? a[2] : "900")!, dense = a.contains("hidpi")
let d = CGVirtualDisplayDescriptor()
d.queue = .main; d.name = "Test Display"; d.maxPixelsWide = w * 2; d.maxPixelsHigh = h * 2
d.sizeInMillimeters = CGSize(width: 520, height: 320); d.serialNum = 7; d.productID = 0x1234; d.vendorID = 0x3456
guard let display = CGVirtualDisplay(descriptor: d) else { print("no virtual display"); exit(1) }
let s = CGVirtualDisplaySettings()
s.hiDPI = dense ? 1 : 0
s.modes = dense ? [CGVirtualDisplayMode(width: w * 2, height: h * 2, refreshRate: 60)!, CGVirtualDisplayMode(width: w, height: h, refreshRate: 60)!] : [CGVirtualDisplayMode(width: w, height: h, refreshRate: 60)!]
print("virtual display", display.displayID, display.apply(s))
withExtendedLifetime(display) { RunLoop.main.run() }
