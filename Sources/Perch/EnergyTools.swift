import AppKit
import IOKit.pwr_mgt
import SwiftUI

// Energy and displays: more ways to use the keep-awake switch (the switch itself is in
// Focus.swift), the brightness of the displays macOS can dim, and Bluetooth that goes off while
// the Mac sleeps.

extension KeepAwake {
    func toggle() {
        on ? release() : set(minutes: nil)
    }

    /// The display setting changed while it runs: the same end time, with or without the display.
    func refresh() {
        guard on else { return }
        set(minutes: until.map { max(1, Int(($0.timeIntervalSinceNow / 60).rounded(.up))) })
    }

    /// The stops of the panel's slider, in minutes: 0 is off, nil runs until it is turned off.
    static let stops: [Int?] = [0, 15, 30, 60, 120, 180, 300, 480, nil]

    static func stopTitle(_ stop: Int?) -> String {
        guard let stop else { return "Until off" }
        if stop == 0 { return "Off" }
        if stop < 60 { return String(stop) + " min" }
        return stop == 60 ? "1 hour" : String(stop / 60) + " hours"
    }

    /// The stop the slider sits on: the length it was set to, rounded up to the next stop.
    var stopIndex: Int {
        guard on else { return 0 }
        guard let length else { return Self.stops.count - 1 }
        return Self.stops.firstIndex { stop in stop.map { $0 > 0 && $0 >= length } ?? true } ?? Self.stops.count - 1
    }

    func apply(stop index: Int) {
        let index = min(max(index, 0), Self.stops.count - 1)
        guard index != stopIndex else { return }
        let stop = Self.stops[index]
        if stop == 0 { release() } else { set(minutes: stop) }
    }

    var summary: String {
        guard on, let until else { return "" }
        return "Until " + until.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: Displays

enum DisplayControl {
    struct Screen: Identifiable {
        let id: CGDirectDisplayID
        let name: String
        let builtIn: Bool
        let detail: String
    }

    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    @MainActor
    static func screens() -> [Screen] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let id = CGDirectDisplayID(number.uint32Value)
            let size = screen.frame.size
            let scale = screen.backingScaleFactor
            let detail = String(Int(size.width * scale)) + " × " + String(Int(size.height * scale)) + ", " + String(screen.maximumFramesPerSecond) + " Hz"
            return Screen(id: id, name: screen.localizedName, builtIn: CGDisplayIsBuiltin(id) != 0, detail: detail)
        }
    }

    /// The brightness of a display, 0 to 1. macOS answers for its own displays and for the few
    /// outside displays it can dim itself; for the rest there is no answer.
    static func brightness(_ id: CGDirectDisplayID) -> Double? {
        guard let library, let symbol = dlsym(library, "DisplayServicesGetBrightness") else { return nil }
        typealias Read = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        var value: Float = 0
        guard unsafeBitCast(symbol, to: Read.self)(id, &value) == 0, value.isFinite else { return nil }
        return Double(min(max(value, 0), 1))
    }

    @discardableResult
    static func setBrightness(_ id: CGDirectDisplayID, _ value: Double) -> Bool {
        guard let library, let symbol = dlsym(library, "DisplayServicesSetBrightness") else { return false }
        typealias Write = @convention(c) (CGDirectDisplayID, Float) -> Int32
        return unsafeBitCast(symbol, to: Write.self)(id, Float(min(max(value, 0), 1))) == 0
    }

    /// One sixteenth of the range, as the brightness keys step, on the display with the menu bar.
    @MainActor static func stepBrightness(_ direction: Double) {
        let id = CGMainDisplayID()
        let now = brightness(id) ?? 0.5
        setBrightness(id, ((now * 16).rounded() + direction) / 16)
    }

    /// Puts every display to sleep now. The Mac itself stays awake.
    static func sleepDisplays() {
        DispatchQueue.global(qos: .userInitiated).async { runProcess("/usr/bin/pmset", ["displaysleepnow"]) }
    }
}

// MARK: Bluetooth during sleep

/// Switches Bluetooth off when the Mac goes to sleep and on again when it wakes, so headphones
/// and mice do not wake it and do not stay connected to a closed Mac.
@MainActor
final class BluetoothSleep {
    static let shared = BluetoothSleep()
    private var tokens: [NSObjectProtocol] = []
    private var turnedOff = false

    private init() {}

    private typealias Get = @convention(c) () -> Int32
    private typealias Set = @convention(c) (Int32) -> Void

    private static let calls: (get: Get, set: Set)? = {
        guard let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_NOW),
              let get = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState"),
              let set = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState")
        else { return nil }
        return (unsafeBitCast(get, to: Get.self), unsafeBitCast(set, to: Set.self))
    }()

    /// False on a macOS that does not let an app switch Bluetooth.
    static var possible: Bool { calls != nil }

    func apply() {
        let wanted = ToolPrefs.shared.bluetoothSleep && Tools.running && Self.possible
        if wanted, tokens.isEmpty {
            let center = NSWorkspace.shared.notificationCenter
            tokens.append(center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { BluetoothSleep.shared.sleeping() }
            })
            tokens.append(center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { BluetoothSleep.shared.woke() }
            })
        } else if !wanted, !tokens.isEmpty {
            tokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
            tokens = []
            // Bluetooth that Perch switched off is not left off.
            woke()
        }
    }

    private func sleeping() {
        guard let calls = Self.calls, calls.get() != 0 else { return }
        calls.set(0)
        turnedOff = true
    }

    private func woke() {
        guard turnedOff, let calls = Self.calls else { return }
        turnedOff = false
        calls.set(1)
    }
}
