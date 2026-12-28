import AppKit
setvbuf(stdout, nil, _IOLBF, 0)
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let boss = MainActor.assumeIsolated { Main() }
app.delegate = boss
app.run()
