import AppKit
import AVFoundation
import CoreAudio

// Temporary. ear NAME, who: added here. As an app: a steady tone (Info.plist: Lead = seconds of silence first). As a tool: sound list | default NAME | rms NAME SECONDS | plays
setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
func ids() -> [AudioDeviceID] {
    var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), n = UInt32(0)
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n)
    var out = [AudioDeviceID](repeating: 0, count: Int(n) / 4); AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &out); return out
}
func name(_ d: AudioDeviceID) -> String {
    var a = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), n = UInt32(8); var s: Unmanaged<CFString>?
    return AudioObjectGetPropertyData(d, &a, 0, nil, &n, &s) == noErr ? (s?.takeRetainedValue() as String? ?? "?") : "?"
}
func streams(_ d: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Int {
    var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: scope, mElement: 0), n = UInt32(0); AudioObjectGetPropertyDataSize(d, &a, 0, nil, &n); return Int(n) / 4
}
func standard(_ sel: AudioObjectPropertySelector) -> AudioDeviceID {
    var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), n = UInt32(4), d = AudioDeviceID(0); AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &d); return d
}
final class Meter: @unchecked Sendable { var sum = 0.0, count = 0, peak: Float = 0 }
if args.count > 1, ["list", "default", "rms", "plays", "ear", "who"].contains(args[1]) {
    switch args[1] {
    case "list": for d in ids() { print("\(d) \"\(name(d))\" out \(streams(d, kAudioDevicePropertyScopeOutput)) in \(streams(d, kAudioDevicePropertyScopeInput))\(d == standard(kAudioHardwarePropertyDefaultOutputDevice) ? " OUTPUT" : "")\(d == standard(kAudioHardwarePropertyDefaultInputDevice) ? " INPUT" : "")") }
    case "plays": // each program whose sound is open now
        func value(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> Int32 {
            var at = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), v = Int32(-1), n = UInt32(4); AudioObjectGetPropertyData(o, &at, 0, nil, &n, &v); return v
        }
        var at = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), size = UInt32(0)
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size)
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / 4); AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &objects)
        for o in objects where value(o, kAudioProcessPropertyIsRunningOutput) == 1 {
            let p = value(o, kAudioProcessPropertyPID); var b = [CChar](repeating: 0, count: 4096); _ = proc_pidpath(p, &b, 4096); print(String(cString: b).split(separator: "/").last.map(String.init) ?? "?", p, terminator: "; ")
        }
        print("")
    case "default":
        guard var d = ids().first(where: { name($0) == args[2] && streams($0, args.contains("input") ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput) > 0 }) else { print("no device \(args[2])"); exit(1) }
        for sel in args.contains("input") ? [kAudioHardwarePropertyDefaultInputDevice] : [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0); print("default", args[2], AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, 4, &d))
        }
    case "who": // every program macOS knows a sound of: its number there, its process, whether it plays and on which devices
        func value(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> Int32 {
            var at = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0), v = Int32(-1), n = UInt32(4); AudioObjectGetPropertyData(o, &at, 0, nil, &n, &v); return v
        }
        func many(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> [AudioObjectID] {
            var at = AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: 0), size = UInt32(0)
            AudioObjectGetPropertyDataSize(o, &at, 0, nil, &size); if size == 0 { return [] }
            var all = [AudioObjectID](repeating: 0, count: Int(size) / 4); AudioObjectGetPropertyData(o, &at, 0, nil, &size, &all); return all
        }
        for o in many(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList, kAudioObjectPropertyScopeGlobal) {
            let p = value(o, kAudioProcessPropertyPID); var b = [CChar](repeating: 0, count: 4096); _ = proc_pidpath(p, &b, 4096)
            let on = many(o, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput).map { name($0) }.joined(separator: "+")
            print("object \(o) pid \(p) \(String(cString: b).split(separator: "/").last.map(String.init) ?? "?") plays \(value(o, kAudioProcessPropertyIsRunningOutput)) on [\(on)]")
        }
    case "ear": // ear NAME : the level of each tenth of a second with the time, until it is stopped
        guard let d = ids().first(where: { name($0) == args[2] }) else { print("no device \(args[2])"); exit(1) }
        let meter = Meter(), lock = NSLock(); var proc: AudioDeviceIOProcID?
        AudioDeviceCreateIOProcIDWithBlock(&proc, d, nil) { _, input, _, _, _ in
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)); lock.lock(); defer { lock.unlock() }
            for b in list { guard let p = b.mData?.assumingMemoryBound(to: Float.self) else { continue }; for i in 0..<Int(b.mDataByteSize) / 4 { meter.sum += Double(p[i] * p[i]); meter.count += 1 } }
        }
        AudioDeviceStart(d, proc)
        while true {
            usleep(100_000); lock.lock(); let n = meter.count, level = (meter.sum / Double(max(1, n))).squareRoot(); meter.sum = 0; meter.count = 0; lock.unlock()
            print(String(format: "%.3f %.4f %d", Date().timeIntervalSince1970, level, n))
        }
    default:
        guard let d = ids().first(where: { name($0) == args[2] }) else { print("no device \(args[2])"); exit(1) }
        let meter = Meter(), lock = NSLock(); var proc: AudioDeviceIOProcID?
        AudioDeviceCreateIOProcIDWithBlock(&proc, d, nil) { _, input, _, _, _ in
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)); lock.lock(); defer { lock.unlock() }
            for b in list { guard let p = b.mData?.assumingMemoryBound(to: Float.self) else { continue }; for i in 0..<Int(b.mDataByteSize) / 4 { meter.sum += Double(p[i] * p[i]); meter.count += 1; meter.peak = max(meter.peak, abs(p[i])) } }
        }
        AudioDeviceStart(d, proc); var line = ""
        for _ in 0..<Int((Double(args[3]) ?? 2) * 2) { usleep(500_000); lock.lock(); line += String(format: "%.3f ", (meter.sum / Double(max(1, meter.count))).squareRoot()); meter.sum = 0; meter.count = 0; lock.unlock() }
        print("level each half second:", line)
    }
    exit(0)
}
let lead = Double(Bundle.main.object(forInfoDictionaryKey: "Lead") as? String ?? "0") ?? 0
let engine = AVAudioEngine(), format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
var frame = 0.0
let source = AVAudioSourceNode(format: format) { _, _, count, list in
    let out = UnsafeMutableAudioBufferListPointer(list)
    for i in 0..<Int(count) { let v = frame < lead * 48000 ? 0 : Float(sin(frame * 2 * .pi * 440 / 48000) * 0.25); frame += 1; for b in out { b.mData!.assumingMemoryBound(to: Float.self)[i] = v } }
    return noErr
}
engine.attach(source); engine.connect(source, to: engine.mainMixerNode, format: format)
// Every = seconds between short sounds of about one second; the sound is closed in between.
let every = Double(Bundle.main.object(forInfoDictionaryKey: "Every") as? String ?? "0") ?? 0
func begin() { do { try engine.start() } catch { NSLog("no sound: \(error)") } }
begin()
if every > 0 {
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { engine.stop() }
    Timer.scheduledTimer(withTimeInterval: every, repeats: true) { _ in begin(); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { engine.stop() } }
}
let app = NSApplication.shared; app.setActivationPolicy(.regular); app.run()
