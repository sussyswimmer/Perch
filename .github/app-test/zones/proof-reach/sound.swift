import AppKit
import AVFoundation
import CoreAudio

// Temporary. As an app: a steady tone (Info.plist: Lead = seconds of silence first). As a tool: sound list | default NAME | rms NAME SECONDS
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
if args.count > 1, ["list", "default", "rms"].contains(args[1]) {
    switch args[1] {
    case "list": for d in ids() { print("\(d) \"\(name(d))\" out \(streams(d, kAudioDevicePropertyScopeOutput)) in \(streams(d, kAudioDevicePropertyScopeInput))\(d == standard(kAudioHardwarePropertyDefaultOutputDevice) ? " OUTPUT" : "")\(d == standard(kAudioHardwarePropertyDefaultInputDevice) ? " INPUT" : "")") }
    case "default":
        guard var d = ids().first(where: { name($0) == args[2] }) else { print("no device \(args[2])"); exit(1) }
        for sel in args.contains("input") ? [kAudioHardwarePropertyDefaultInputDevice] : [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0); print("default", args[2], AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, 4, &d))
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
// Every = seconds between short sounds, each Long seconds; the sound is closed in between.
let every = Double(Bundle.main.object(forInfoDictionaryKey: "Every") as? String ?? "0") ?? 0
let long = Double(Bundle.main.object(forInfoDictionaryKey: "Long") as? String ?? "1") ?? 1
func begin() { do { try engine.start() } catch { NSLog("no sound: \(error)") } }
begin()
if every > 0 {
    DispatchQueue.main.asyncAfter(deadline: .now() + long) { engine.stop() }
    Timer.scheduledTimer(withTimeInterval: every, repeats: true) { _ in begin(); DispatchQueue.main.asyncAfter(deadline: .now() + long) { engine.stop() } }
}
let app = NSApplication.shared; app.setActivationPolicy(.regular); app.run()
