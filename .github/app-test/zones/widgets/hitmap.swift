import AppKit
// hitmap X0 Y0 X1 Y1 STEP NUMBER : which window takes a click at each point, y from the top. C is window NUMBER.
let a = CommandLine.arguments.dropFirst().compactMap { Int($0) }
_ = NSApplication.shared
let high = NSScreen.screens[0].frame.height
var letters: [Int: Character] = [a[5]: "C", 0: "."]
var pool = Array("abdefghijk"), counts: [Character: Int] = [:]
for y in stride(from: a[1], through: a[3], by: a[4]) {
    var line = ""
    for x in stride(from: a[0], through: a[2], by: a[4]) {
        let n = NSWindow.windowNumber(at: NSPoint(x: CGFloat(x), y: high - CGFloat(y)), belowWindowWithWindowNumber: 0)
        if letters[n] == nil { letters[n] = pool.isEmpty ? "?" : pool.removeFirst() }
        let c = letters[n]!; line.append(c); counts[c, default: 0] += 1
    }
    print("   " + line)
}
let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for (n, c) in letters where counts[c] != nil {
    let w = all.first { $0[kCGWindowNumber as String] as? Int == n }
    print("   \(c) = \(counts[c]!) points, window \(n) \(w?[kCGWindowOwnerName as String] as? String ?? "-") layer \(w?[kCGWindowLayer as String] as? Int ?? -1)")
}
