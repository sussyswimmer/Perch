import AppKit
import CoreMedia
import ScreenCaptureKit
import SwiftUI

// Things Perch asks the hardware: how full the headphones are, how bright the display and the
// keyboard are, how loud the Mac is playing, and Low Power Mode. Each one is optional. Where
// macOS gives no answer, the caller shows nothing.

enum Hardware {
    /// The battery of connected Bluetooth headphones, 0 to 1, read from the system's own report.
    /// The report takes a second or two, so the answer comes later, on the main thread.
    static func headphoneBattery(named name: String, done: @escaping @MainActor (Double?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let report = runProcess("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"]).output
            var level: Double?
            if let data = report.data(using: .utf8),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let sections = root["SPBluetoothDataType"] as? [[String: Any]] {
                for section in sections {
                    for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                        guard let facts = entry[name] as? [String: Any] else { continue }
                        let values = ["device_batteryLevelLeft", "device_batteryLevelRight", "device_batteryLevelMain"].compactMap { key in
                            (facts[key] as? String).flatMap { Double($0.replacingOccurrences(of: "%", with: "")) }
                        }
                        if !values.isEmpty { level = values.reduce(0, +) / Double(values.count) / 100 }
                    }
                }
            }
            let found = level
            DispatchQueue.main.async {
                MainActor.assumeIsolated { done(found) }
            }
        }
    }

    /// Turns Low Power Mode on. macOS asks for an administrator's password, because the setting
    /// is the system's. If that is refused, Battery settings open instead.
    @MainActor
    static func turnOnLowPower() {
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            NoticeCenter.shared.post(.info(symbol: "leaf.fill", title: "Low Power Mode", detail: "Already on"))
            return
        }
        MediaController.scriptQueue.async {
            let done = MediaController.runScript("do shell script \"/usr/bin/pmset -a lowpowermode 1\" with administrator privileges") != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if done {
                        NoticeCenter.shared.post(.info(symbol: "leaf.fill", title: "Low Power Mode", detail: "On"))
                    } else if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    /// The brightness of the built-in display, 0 to 1. macOS has no public way to read it, so
    /// this asks the system's own display library by name. Nil when that does not answer.
    static func displayBrightness() -> Double? {
        guard let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let symbol = dlsym(library, "DisplayServicesGetBrightness")
        else { return nil }
        typealias Read = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        var value: Float = 0
        guard unsafeBitCast(symbol, to: Read.self)(CGMainDisplayID(), &value) == 0, value.isFinite else { return nil }
        return Double(min(max(value, 0), 1))
    }

    /// The brightness of the keyboard light, 0 to 1, asked the same way. Nil when there is no answer.
    static func keyboardBrightness() -> Double? {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let kind = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let client = kind.init()
        let selector = NSSelectorFromString("brightnessForKeyboard:")
        guard client.responds(to: selector), let method = client.method(for: selector) else { return nil }
        typealias Read = @convention(c) (AnyObject, Selector, UInt64) -> Float
        let value = unsafeBitCast(method, to: Read.self)(client, selector, 1)
        return value.isFinite ? Double(min(max(value, 0), 1)) : nil
    }
}

// MARK: Brightness keys

/// Watches the brightness and keyboard-light keys, to show a meter in the notch panel. It only
/// listens (the keys work as always) and needs the Accessibility permission.
@MainActor
final class MediaKeys {
    static let shared = MediaKeys()
    fileprivate var tap: CFMachPort?
    private var source: CFRunLoopSource?

    private init() {}

    func apply() {
        let prefs = NotchPrefs.shared
        // The tweaks of the media keys (MediaKeyTap) use the same tap, and may keep a key back.
        let taking = MediaKeyTap.shared.wanted
        let on = ((prefs.enabled && prefs.noticeKeys) || taking) && AX.trusted
        if on, tap != nil, taking != active {
            // Listening and taking need different kinds of tap.
            stopTap()
        }
        if on, tap == nil {
            active = taking
            // Event type 14 is the system-defined event the special keys send.
            guard let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: taking ? .defaultTap : .listenOnly,
                eventsOfInterest: CGEventMask(1) << 14, callback: mediaKeyEvent, userInfo: nil
            ) else { return }
            let made = CFMachPortCreateRunLoopSource(nil, port, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), made, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            tap = port
            source = made
        } else if !on {
            stopTap()
        }
    }

    private var active = false

    private func stopTap() {
        guard let port = tap else { return }
        CGEvent.tapEnable(tap: port, enable: false)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        CFMachPortInvalidate(port)
        tap = nil
        source = nil
    }

    fileprivate func pressed(_ key: Int) {
        // The key has just gone down; the new level is there a moment later.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            MainActor.assumeIsolated {
                switch key {
                case 2, 3: if let level = Hardware.displayBrightness() { NoticeCenter.shared.post(.brightness(level), hold: 1.4) }
                case 21, 22: if let level = Hardware.keyboardBrightness() { NoticeCenter.shared.post(.keyboard(level), hold: 1.4) }
                default: break
                }
            }
        }
    }

    fileprivate func wake() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}

private func mediaKeyEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, info: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { MediaKeys.shared.wake() }
        }
    } else if type.rawValue == 14, let key = NSEvent(cgEvent: event), key.subtype.rawValue == 8 {
        let code = (key.data1 & 0xFFFF_0000) >> 16
        let down = ((key.data1 & 0xFF00) >> 8) == 0xA
        let repeated = key.data1 & 0x1 != 0
        // The tap runs on the main run loop.
        let kept = MainActor.assumeIsolated { MediaKeyTap.shared.take(code, down: down, repeated: repeated) }
        if kept { return nil }
        if down {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { MediaKeys.shared.pressed(code) }
            }
        }
    }
    return Unmanaged.passUnretained(event)
}

// MARK: Loudness

/// How loud the Mac is playing, for the particles of the full-screen player. It listens to the
/// system's sound through ScreenCaptureKit, which needs the Screen Recording permission, and
/// only while that player style is on the screen. Nothing is kept or sent: each block of sound
/// becomes one number.
final class SoundLevel: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    static let shared = SoundLevel()
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "perch.sound", qos: .userInteractive)
    private var stream: SCStream?
    private var value: Float = 0
    private var wanted = false
    private var starting = false

    /// Loudness from 0 to 1, or nil while Perch is not listening.
    var level: Double? {
        lock.lock()
        defer { lock.unlock() }
        return stream == nil ? nil : Double(value)
    }

    private func set(_ new: SCStream?) {
        lock.lock()
        stream = new
        value = 0
        lock.unlock()
    }

    private func take() -> SCStream? {
        lock.lock()
        defer { lock.unlock() }
        let old = stream
        stream = nil
        return old
    }

    private var isWanted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return wanted
    }

    private func want(_ on: Bool) {
        lock.lock()
        wanted = on
        lock.unlock()
    }

    /// True when a start may begin: none is under way and nothing is listening. Marks it begun.
    private func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        wanted = true
        guard !starting, stream == nil else { return false }
        starting = true
        return true
    }

    private func begun() {
        lock.lock()
        starting = false
        lock.unlock()
    }

    /// The stream ended by itself (the display slept, the permission went): Perch is not listening any more.
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        set(nil)
    }

    func start() {
        // One start at a time, so a second call can never leave a stream nobody holds.
        guard CGPreflightScreenCaptureAccess(), begin() else { return }
        Task {
            defer { begun() }
            guard let content = try? await SCShareableContent.current, let display = content.displays.first else { return }
            let setup = SCStreamConfiguration()
            setup.capturesAudio = true
            setup.excludesCurrentProcessAudio = true
            // The picture is not wanted: the smallest one, once a second.
            setup.width = 2
            setup.height = 2
            setup.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            let made = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: setup, delegate: self)
            do {
                try made.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
                try made.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
                try await made.startCapture()
            } catch {
                return
            }
            // Stopped again while it was starting.
            guard isWanted else {
                try? await made.stopCapture()
                return
            }
            set(made)
        }
    }

    func stop() {
        want(false)
        guard let old = take() else { return }
        Task { try? await old.stopCapture() }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        var sum: Float = 0
        var count = 0
        try? buffer.withAudioBufferList { list, _ in
            guard let first = list.first, let data = first.mData else { return }
            let total = Int(first.mDataByteSize) / MemoryLayout<Float>.size
            let samples = data.bindMemory(to: Float.self, capacity: total)
            // Every fourth sample is enough to tell how loud it is.
            var index = 0
            while index < total {
                sum += samples[index] * samples[index]
                count += 1
                index += 4
            }
        }
        guard count > 0 else { return }
        let now = min(1, (sum / Float(count)).squareRoot() * 3.2)
        lock.lock()
        // Up at once, down slowly, like a meter.
        value = max(now, value * 0.82)
        lock.unlock()
    }
}
