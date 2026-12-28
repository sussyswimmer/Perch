import AppKit
import AudioToolbox
import CoreAudio
import SwiftUI

extension AudioObjectPropertyAddress {
    /// The address of a property of the system or one of its devices.
    init(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) {
        self.init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

// Sound tools: a volume for each app, a key that goes round the outputs, the outputs and inputs
// you prefer chosen by themselves, a key that mutes the microphone, and Music kept shut when a
// media key would open it.

/// MEASURE ONLY, never to be merged: a line with the time on stderr.
func hushSay(_ words: @autoclosure () -> String) {
    FileHandle.standardError.write((String(format: "HU %.3f ", Date().timeIntervalSince1970) + words() + "\n").data(using: .utf8)!)
}

enum AudioHW {
    struct Device: Identifiable, Equatable {
        let id: AudioDeviceID
        let name: String
        let uid: String
        let output: Bool
        let input: Bool
    }

    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func get<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ start: Value) -> Value? {
        var where_ = AudioObjectPropertyAddress(selector, scope)
        var value = start
        let ok = withUnsafeMutableBytes(of: &value) { bytes -> Bool in
            guard let base = bytes.baseAddress else { return false }
            var size = UInt32(bytes.count)
            return AudioObjectGetPropertyData(object, &where_, 0, nil, &size, base) == noErr
        }
        return ok ? value : nil
    }

    @discardableResult
    static func set<Value>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ value: Value) -> Bool {
        var where_ = AudioObjectPropertyAddress(selector, scope)
        var copy = value
        return withUnsafeMutableBytes(of: &copy) { bytes -> Bool in
            guard let base = bytes.baseAddress else { return false }
            return AudioObjectSetPropertyData(object, &where_, 0, nil, UInt32(bytes.count), base) == noErr
        }
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var where_ = AudioObjectPropertyAddress(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &where_, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func list(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var where_ = AudioObjectPropertyAddress(selector, scope)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(object, &where_, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &where_, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func streams(_ device: AudioDeviceID, _ scope: AudioObjectPropertyScope) -> Int {
        list(device, kAudioDevicePropertyStreams, scope).count
    }

    static var defaultOutput: AudioDeviceID { Self.get(system, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioDeviceID(0)) ?? 0 }
    static var defaultInput: AudioDeviceID { Self.get(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, AudioDeviceID(0)) ?? 0 }

    static func useOutput(_ id: AudioDeviceID) { set(system, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, id) }
    static func useInput(_ id: AudioDeviceID) { set(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, id) }

    /// The devices a person would choose from. Devices made of other devices are left out.
    static func devices() -> [Device] {
        list(system, kAudioHardwarePropertyDevices).compactMap { id in
            let transport = get(id, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0
            guard transport != kAudioDeviceTransportTypeAggregate else { return nil }
            let output = streams(id, kAudioDevicePropertyScopeOutput) > 0
            let input = streams(id, kAudioDevicePropertyScopeInput) > 0
            guard output || input, let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
            return Device(id: id, name: string(id, kAudioObjectPropertyName) ?? "Device", uid: uid, output: output, input: input)
        }
    }

    static var micMuted: Bool {
        let device = defaultInput
        return device != 0 && (get(device, kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, UInt32(0)) ?? 0) != 0
    }

    /// False when the microphone in use has no mute of its own.
    @discardableResult
    static func setMicMuted(_ on: Bool) -> Bool {
        let device = defaultInput
        guard device != 0 else { return false }
        return set(device, kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput, UInt32(on ? 1 : 0))
    }
}

// MARK: One app's sound, turned up or down

/// Takes the sound of one app before it reaches the speakers (a process tap that mutes the
/// original), and plays it again at another level on the output device. Only output is opened:
/// a device that also has a microphone is refused, because a device that joins the route brings
/// its inputs with it. With `mutes` off the app keeps playing by itself and Perch only listens.
final class AppRoute: @unchecked Sendable {
    let objects: [AudioObjectID]
    let outputUID: String
    let madeAt = Date()
    /// How long the app had its sound open on this route, over all the times it opened it.
    private(set) var openFor: TimeInterval
    /// The last look at the app, when it had its sound open then.
    private var openAt: Date?
    private let mutes: Bool
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let gain: UnsafeMutablePointer<Float>
    private let heard: UnsafeMutablePointer<Int32>
    /// MEASURE: calls of the sound thread, the loudest sample that came in and that went out since the last look.
    private let meter = UnsafeMutablePointer<Float>.allocate(capacity: 3)
    private let born = CFAbsoluteTimeGetCurrent()

    init?(objects: [AudioObjectID], output: AudioDeviceID, level: Float, mutes: Bool = true, openFor: TimeInterval = 0) {
        guard let uid = AudioHW.string(output, kAudioDevicePropertyDeviceUID) else { return nil }
        self.objects = objects
        self.openFor = openFor
        self.mutes = mutes
        outputUID = uid
        gain = .allocate(capacity: 1)
        gain.initialize(to: level)
        heard = .allocate(capacity: 1)
        heard.initialize(to: 0)
        meter.initialize(repeating: 0, count: 3)
        hushSay("route make objects \(objects) on \(uid) level \(level) mutes \(mutes)")
        guard build() else {
            hushSay("route NOT made: tap \(tapID) device \(aggregateID)")
            close()
            return nil
        }
        hushSay(String(format: "route made: tap %u device %u in %.0f ms", tapID, aggregateID, (CFAbsoluteTimeGetCurrent() - born) * 1000))
    }

    /// MEASURE: what the sound thread did since the last time this was asked.
    func tell(_ id: String) {
        let numbers = String(format: "calls %.0f, loudest in %.3f, out %.3f, level %.2f", meter[0], meter[1], meter[2], gain.pointee)
        hushSay("route of \((id as NSString).lastPathComponent): tap \(tapID), \(numbers), heard \(heard.pointee)")
        meter[0] = 0; meter[1] = 0; meter[2] = 0
    }

    deinit {
        close()
        meter.deallocate()
        gain.deallocate()
        heard.deallocate()
    }

    func set(_ level: Float) { gain.pointee = level }

    /// True once the tap has delivered a sample that was not silence.
    var hasHeard: Bool { heard.pointee != 0 }

    /// Notes whether the app has its sound open now. The time up to a look that finds it closed counts too:
    /// many apps open their sound for a second or two at a time.
    func look(open: Bool) {
        let now = Date()
        if let openAt { openFor += now.timeIntervalSince(openAt) }
        openAt = open ? now : nil
    }

    /// Forgets what was heard, so the route has to hear the app again.
    func forget() {
        heard.pointee = 0
        openFor = 0
        openAt = nil
    }

    private func build() -> Bool {
        let description = CATapDescription(stereoMixdownOfProcesses: objects)
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = mutes ? CATapMuteBehavior.mutedWhenTapped : CATapMuteBehavior.unmuted
        description.name = "Perch mixer"
        guard AudioHardwareCreateProcessTap(description, &tapID) == noErr, let tapUID = AudioHW.string(tapID, kAudioTapPropertyUID) else { return false }
        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var formatAddress = AudioObjectPropertyAddress(kAudioTapPropertyFormat)
        guard AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &formatSize, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32
        else { return false }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Perch mixer",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: tapUID]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID) == noErr else { return false }
        // The tap's stream and nothing else may come in: no microphone is ever opened here.
        guard AudioHW.streams(aggregateID, kAudioObjectPropertyScopeInput) == 1 else { return false }
        let gain = gain
        let heard = heard
        let meter = meter
        var proc: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, aggregateID, nil) { _, input, _, output, _ in
            AppRoute.render(input, output, gain.pointee, heard, meter)
        }
        guard status == noErr, let proc else { return false }
        procID = proc
        let started = AudioDeviceStart(aggregateID, proc)
        hushSay("route start \(started), rate \(format.mSampleRate) channels \(format.mChannelsPerFrame)")
        return started == noErr
    }

    func close() {
        if tapID != kAudioObjectUnknown { hushSay("route close: tap \(tapID) device \(aggregateID)") }
        if let procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        // With the tap gone the app plays straight to the output again.
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// The sound thread. Left and right of the tap go to the first two channels of the output,
    /// times the level; nothing here waits, allocates or locks.
    private static func render(_ input: UnsafePointer<AudioBufferList>, _ output: UnsafeMutablePointer<AudioBufferList>, _ gain: Float, _ heard: UnsafeMutablePointer<Int32>, _ meter: UnsafeMutablePointer<Float>) {
        meter[0] += 1
        let outs = UnsafeMutableAudioBufferListPointer(output)
        for buffer in outs {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard ins.count > 0, let first = ins[0].mData else { return }
        let inChannels = max(1, Int(ins[0].mNumberChannels))
        let frames = Int(ins[0].mDataByteSize) / (MemoryLayout<Float>.size * inChannels)
        let left = first.assumingMemoryBound(to: Float.self)
        // Two buffers of one channel each, or one buffer with the channels side by side.
        let split = inChannels == 1 && ins.count > 1 && ins[1].mData != nil
        let right = split ? ins[1].mData!.assumingMemoryBound(to: Float.self) : left
        var loud = false
        var channel = 0
        for buffer in outs {
            guard let data = buffer.mData else { continue }
            let outChannels = max(1, Int(buffer.mNumberChannels))
            let count = min(frames, Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * outChannels))
            let target = data.assumingMemoryBound(to: Float.self)
            for own in 0..<outChannels where channel + own < 2 {
                let side = channel + own
                for frame in 0..<count {
                    let sample: Float
                    if split {
                        sample = side == 0 ? left[frame] : right[frame]
                    } else {
                        sample = left[frame * inChannels + min(side, inChannels - 1)]
                    }
                    if sample != 0 { loud = true }
                    if abs(sample) > meter[1] { meter[1] = abs(sample) }
                    if abs(sample * gain) > meter[2] { meter[2] = abs(sample * gain) }
                    target[frame * outChannels + own] = max(-1, min(1, sample * gain))
                }
            }
            channel += outChannels
        }
        if loud { heard.pointee = 1 }
    }
}

@MainActor
final class AppVolumes: ObservableObject {
    static let shared = AppVolumes()

    struct App: Identifiable, Equatable {
        /// The path of the app.
        let id: String
        let name: String
        var objects: [AudioObjectID]
        var playing: Bool
    }

    @Published private(set) var apps: [App] = []
    @Published private(set) var levels: [String: Double] = [:]
    @Published private(set) var muted = Set<String>()
    @Published private(set) var pinned: [String] = []
    /// Why the levels do nothing right now, when they do nothing.
    @Published private(set) var note: String?
    private var routes: [String: AppRoute] = [:]
    /// True once any app was heard: macOS has allowed System Audio Recording, and an app that is
    /// silent is only silent.
    private var allowed = false
    /// Apps Perch took the sound of and heard nothing from. They play by themselves again, and Perch
    /// takes them as soon as it hears anything.
    private var doubted = Set<String>()
    private var listeners: [String: AppRoute] = [:]
    private var listenTimer: Timer?
    private var watching = false
    private var watchingProcesses = false
    private var timer: Timer?
    private var demo = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: "sound.levels"), let made = try? JSONDecoder().decode([String: Double].self, from: data) { levels = made }
        pinned = ToolPrefs.list(UserDefaults.standard.string(forKey: "sound.pinned") ?? "")
    }

    func apply() {
        let wanted = ToolPrefs.shared.mixer && Tools.running
        if wanted, timer == nil {
            watchPermissions()
            watchProcesses()
            // Not a whole number of seconds. An app that beeps every two or six seconds would be found
            // between its sounds at each look, and would not get its own sound back (givesUp).
            timer = Timer.scheduledTimer(withTimeInterval: 2.1, repeats: true) { _ in
                MainActor.assumeIsolated { AppVolumes.shared.refresh() }
            }
            timer?.tolerance = 0.4
            refresh()
        } else if !wanted {
            timer?.invalidate()
            timer = nil
            closeAll()
            if !demo { apps = [] }
        }
    }

    func level(_ id: String) -> Double { levels[id] ?? 1 }

    func setLevel(_ id: String, _ value: Double) {
        let level = max(0, min(2, value))
        if abs(level - 1) < 0.02 { levels[id] = nil } else { levels[id] = level }
        save()
        retune(id)
    }

    func toggleMute(_ id: String) {
        if muted.contains(id) { muted.remove(id) } else { muted.insert(id) }
        retune(id)
    }

    private func retune(_ id: String) {
        if let route = routes[id], wantsRoute(id) {
            route.set(gain(id))
            return
        }
        // The permission may have come since: listen anew. Not at every step of a slider.
        if let old = listeners[id], Date().timeIntervalSince(old.madeAt) > 2 { stopListening(id) }
        reconcile()
    }

    func togglePin(_ id: String) {
        if let index = pinned.firstIndex(of: id) { pinned.remove(at: index) } else { pinned.append(id) }
        UserDefaults.standard.set(pinned.joined(separator: "\n"), forKey: "sound.pinned")
        refresh()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(levels) { UserDefaults.standard.set(data, forKey: "sound.levels") }
    }

    /// Before, "Safari Graphics and Media" had a line of its own on some Macs. What was set there goes on for
    /// the app the service works for, unless that has its own.
    private func handOver(_ service: String, to id: String) {
        if let level = levels.removeValue(forKey: service) {
            if levels[id] == nil { levels[id] = level }
            save()
        }
        if let index = pinned.firstIndex(of: service) {
            if pinned.contains(id) { pinned.remove(at: index) } else { pinned[index] = id }
            UserDefaults.standard.set(pinned.joined(separator: "\n"), forKey: "sound.pinned")
        }
    }

    private func gain(_ id: String) -> Float { muted.contains(id) ? 0 : Float(level(id)) }
    private func wantsRoute(_ id: String) -> Bool { muted.contains(id) || levels[id] != nil }

    /// Looks at once when a process that plays sound is new, and does not wait for the timer: Safari makes one
    /// for its first page with sound, and a level kept for it is to be there before that page is heard.
    private func watchProcesses() {
        guard !watchingProcesses else { return }
        watchingProcesses = true
        var where_ = AudioObjectPropertyAddress(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioHW.system, &where_, .main) { _, _ in
            MainActor.assumeIsolated {
                if AppVolumes.shared.timer != nil { AppVolumes.shared.refresh() }
            }
        }
    }

    /// Looks at which apps make sound now, and builds or drops the routes to match.
    func refresh() {
        // With nobody at the screen the list can wait. A level cannot: a muted app that starts anew behind
        // the lock is to stay silent.
        guard !demo, Power.shared.awake || !levels.isEmpty || !muted.isEmpty else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        let running = NSWorkspace.shared.runningApplications.filter { $0.bundleURL != nil && $0.processIdentifier != me && $0.activationPolicy != .prohibited }
        let roots = running.compactMap { app -> (path: String, name: String)? in
            // Not Perch, and not a helper of it: what they play is no app's. macOS also counts the service that
            // plays the pages of Safari as an app, "Safari Graphics and Media". Its sound is Safari's.
            guard let url = app.bundleURL, url.path != Bundle.main.bundlePath, url.pathExtension != "xpc" else { return nil }
            return (url.path, app.localizedName ?? url.deletingPathExtension().lastPathComponent)
        }
        var found: [String: App] = [:]
        for object in AudioHW.list(AudioHW.system, kAudioHardwarePropertyProcessObjectList) {
            guard let pid = AudioHW.get(object, kAudioProcessPropertyPID, kAudioObjectPropertyScopeGlobal, pid_t(0)), pid != me, pid > 0,
                  // A helper process inside an app's bundle counts as that app, a helper app inside it too.
                  // The sound of a web page in Safari comes from a service of macOS that works for Safari.
                  let owner = ProcessOwner.find(pid, { path in
                      roots.filter { path.hasPrefix($0.path + "/") }.min { $0.path.count < $1.path.count }
                  })
            else { continue }
            if let service = running.first(where: { $0.processIdentifier == pid })?.bundleURL, service.pathExtension == "xpc" {
                handOver(service.path, to: owner.path)
            }
            let playing = (AudioHW.get(object, kAudioProcessPropertyIsRunningOutput, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0) != 0
            var entry = found[owner.path] ?? App(id: owner.path, name: owner.name, objects: [], playing: false)
            entry.objects.append(object)
            entry.playing = entry.playing || playing
            found[owner.path] = entry
        }
        let shown = found.values.filter { $0.playing || pinned.contains($0.id) || wantsRoute($0.id) }
        for (id, route) in routes { route.tell(id) }
        let sorted = shown.sorted { a, b in
            let pa = pinned.firstIndex(of: a.id) ?? Int.max
            let pb = pinned.firstIndex(of: b.id) ?? Int.max
            return pa != pb ? pa < pb : a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        if sorted != apps { apps = sorted }
        reconcile()
    }

    private func reconcile() {
        guard ToolPrefs.shared.mixer, Tools.running, !demo else { return }
        let output = AudioHW.defaultOutput
        let usable = output != 0 && AudioHW.streams(output, kAudioDevicePropertyScopeInput) == 0
        let uid = AudioHW.string(output, kAudioDevicePropertyDeviceUID) ?? ""
        var problem: String?
        if !usable, apps.contains(where: { wantsRoute($0.id) }) {
            problem = "Not available on an output with a microphone"
        }
        if (Array(routes.values) + Array(listeners.values)).contains(where: { $0.hasHeard }) { allowed = true }
        if allowed { doubted = [] }
        for app in apps {
            let wanted = usable && wantsRoute(app.id) && !app.objects.isEmpty
            var openFor: TimeInterval = 0
            if let route = routes[app.id] {
                route.look(open: app.playing)
                if route.objects != app.objects { hushSay("objects of \(app.name) were \(route.objects), are \(app.objects)") }
                if route.outputUID != uid { hushSay("output was \(route.outputUID), is \(uid)") }
                openFor = route.openFor
                if Self.givesUp(openFor, heard: route.hasHeard, allowed: allowed, level: gain(app.id)) {
                    route.close()
                    routes[app.id] = nil
                    doubted.insert(app.id)
                } else if !wanted || route.objects != app.objects || route.outputUID != uid {
                    route.close()
                    routes[app.id] = nil
                } else {
                    continue
                }
            }
            // An app turned all the way down needs no permission: it is to be silent.
            if wanted, doubted.contains(app.id), gain(app.id) > 0 {
                // Between its sounds too: a short one is over before the next look.
                listen(to: app, on: output, uid: uid)
                if app.playing {
                    problem = "Perch hears nothing from " + app.name + ", so its level is left alone. If it is playing, allow Perch under Privacy & Security, System Audio Recording Only."
                }
                continue
            }
            stopListening(app.id)
            guard wanted else { continue }
            if let made = AppRoute(objects: app.objects, output: output, level: gain(app.id), openFor: openFor) {
                made.look(open: app.playing)
                routes[app.id] = made
            } else {
                problem = "The sound of " + app.name + " could not be taken. Its level was left alone."
            }
        }
        for id in routes.keys where !apps.contains(where: { $0.id == id }) {
            routes[id]?.close()
            routes[id] = nil
        }
        for id in listeners.keys where !apps.contains(where: { $0.id == id }) { stopListening(id) }
        lookForSound(!listeners.isEmpty)
        if problem != note {
            hushSay("note: \(problem ?? "none")")
            note = problem
        }
    }

    func closeAll() {
        routes.values.forEach { $0.close() }
        routes = [:]
        listeners.values.forEach { $0.close() }
        listeners = [:]
        lookForSound(false)
    }

    // MARK: Apps that were not heard

    /// Whether the app gets its own sound back: Perch has it, the app had its sound open for four
    /// seconds in all, and nothing came. macOS has most likely not allowed System Audio Recording, and
    /// the app must not stay silent because of Perch. Once any app was heard the silence is the app's
    /// own, and its level has to be there when it starts to play.
    nonisolated static func givesUp(_ open: TimeInterval, heard: Bool, allowed: Bool, level: Float) -> Bool {
        !heard && !allowed && level > 0 && open >= 4
    }

    /// Listens to an app that plays by itself. Made anew each minute while the app has its sound open: one
    /// made before macOS allowed it may stay deaf.
    private func listen(to app: App, on output: AudioDeviceID, uid: String) {
        if let old = listeners[app.id] {
            if old.objects == app.objects, old.outputUID == uid, !app.playing || Date().timeIntervalSince(old.madeAt) < 60 { return }
            stopListening(app.id)
        }
        listeners[app.id] = AppRoute(objects: app.objects, output: output, level: 0, mutes: false)
    }

    private func stopListening(_ id: String) {
        listeners[id]?.close()
        listeners[id] = nil
    }

    /// Four looks a second while Perch listens, so a level comes in right after the first sound.
    private func lookForSound(_ on: Bool) {
        if on, listenTimer == nil {
            listenTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
                MainActor.assumeIsolated {
                    if AppVolumes.shared.listeners.values.contains(where: { $0.hasHeard }) { AppVolumes.shared.reconcile() }
                }
            }
            listenTimer?.tolerance = 0.05
        } else if !on {
            listenTimer?.invalidate()
            listenTimer = nil
        }
    }

    private typealias Register = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<Int32>, DispatchQueue, @escaping @convention(block) (Int32) -> Void) -> UInt32

    /// A permission changed somewhere on this Mac. It may have been this one, given or taken away, so
    /// every app has to be heard again. macOS does not promise this notice; without it Perch listens
    /// anew each minute.
    private func watchPermissions() {
        guard !watching, let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "notify_register_dispatch") else { return }
        watching = true
        var token: Int32 = 0
        _ = unsafeBitCast(symbol, to: Register.self)("com.apple.tcc.access.changed", &token, .main) { _ in
            // A moment for the change to be in force.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                MainActor.assumeIsolated { AppVolumes.shared.permissionsChanged() }
            }
        }
    }

    private func permissionsChanged() {
        allowed = false
        routes.values.forEach { $0.forget() }
        for id in Array(listeners.keys) { stopListening(id) }
        reconcile()
    }

    /// Fixed rows for the snapshot development aid.
    func showDemo() {
        demo = true
        apps = [
            App(id: "/System/Applications/Music.app", name: "Music", objects: [], playing: true),
            App(id: "/Applications/Safari.app", name: "Safari", objects: [], playing: true),
            App(id: "/System/Applications/Podcasts.app", name: "Podcasts", objects: [], playing: false),
        ]
        levels = ["/System/Applications/Music.app": 1.6, "/System/Applications/Podcasts.app": 0.35]
        pinned = ["/System/Applications/Music.app"]
    }
}

// MARK: Outputs, inputs and the microphone

@MainActor
final class SoundKeys: ObservableObject {
    static let shared = SoundKeys()
    @Published private(set) var micMuted = false
    @Published private(set) var devices: [AudioHW.Device] = []
    @Published private(set) var output = AudioDeviceID(0)
    @Published private(set) var input = AudioDeviceID(0)
    private var listening = false
    private var musicToken: NSObjectProtocol?
    private var keyMonitor: Any?
    private var lastMediaKey = Date.distantPast

    private init() {}

    var outputOrder: [String] {
        get { ToolPrefs.list(UserDefaults.standard.string(forKey: "sound.priorityOut") ?? "") }
        set {
            UserDefaults.standard.set(newValue.joined(separator: "\n"), forKey: "sound.priorityOut")
            objectWillChange.send()
            choosePreferred()
        }
    }

    var inputOrder: [String] {
        get { ToolPrefs.list(UserDefaults.standard.string(forKey: "sound.priorityIn") ?? "") }
        set {
            UserDefaults.standard.set(newValue.joined(separator: "\n"), forKey: "sound.priorityIn")
            objectWillChange.send()
            choosePreferred()
        }
    }

    func apply() {
        let prefs = ToolPrefs.shared
        Tools.bind("output", title: "Next Sound Output", on: prefs.outputKey) { SoundKeys.shared.nextOutput() }
        Tools.bind("mic", title: "Mute Microphone", on: prefs.micKey) { SoundKeys.shared.toggleMic() }
        listen()
        read()
        if prefs.devicePriority, Tools.running { choosePreferred() }
        setMusicBlock(prefs.musicBlock && Tools.running)
    }

    /// The current devices, read again. The panel calls it when it opens.
    func read() {
        let list = AudioHW.devices()
        if list != devices { devices = list }
        let out = AudioHW.defaultOutput
        if out != output { output = out }
        let into = AudioHW.defaultInput
        if into != input { input = into }
        let quiet = AudioHW.micMuted
        if quiet != micMuted { micMuted = quiet }
    }

    private func listen() {
        guard !listening else { return }
        listening = true
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            var where_ = AudioObjectPropertyAddress(selector)
            AudioObjectAddPropertyListenerBlock(AudioHW.system, &where_, .main) { _, _ in
                MainActor.assumeIsolated {
                    SoundKeys.shared.read()
                    if selector == kAudioHardwarePropertyDevices { SoundKeys.shared.choosePreferred() }
                    AppVolumes.shared.refresh()
                }
            }
        }
    }

    func use(output id: AudioDeviceID) {
        AudioHW.useOutput(id)
        read()
    }

    func use(input id: AudioDeviceID) {
        AudioHW.useInput(id)
        read()
    }

    func nextOutput() {
        let outputs = AudioHW.devices().filter(\.output)
        guard outputs.count > 1 else {
            NoticeCenter.shared.post(.info(symbol: "speaker.wave.2.fill", title: outputs.first?.name ?? "No sound output", detail: "The only output"))
            return
        }
        let now = outputs.firstIndex { $0.id == AudioHW.defaultOutput } ?? -1
        let next = outputs[(now + 1) % outputs.count]
        use(output: next.id)
        NoticeCenter.shared.post(.info(symbol: "speaker.wave.2.fill", title: next.name, detail: "Sound output"))
    }

    func toggleMic() {
        let on = !AudioHW.micMuted
        if AudioHW.setMicMuted(on) {
            micMuted = on
            NoticeCenter.shared.post(.info(symbol: on ? "mic.slash.fill" : "mic.fill", title: on ? "Microphone muted" : "Microphone on", detail: ""))
        } else {
            NoticeCenter.shared.post(.info(symbol: "mic.slash", title: "This microphone has no mute", detail: "Its level is set in Sound settings"), hold: 4)
        }
    }

    /// Makes the first device of each list that is connected the one in use.
    func choosePreferred() {
        guard ToolPrefs.shared.devicePriority, Tools.running else { return }
        let list = AudioHW.devices()
        if let name = outputOrder.first(where: { wanted in list.contains { $0.output && $0.name == wanted } }),
           let device = list.first(where: { $0.output && $0.name == name }), device.id != AudioHW.defaultOutput {
            AudioHW.useOutput(device.id)
        }
        if let name = inputOrder.first(where: { wanted in list.contains { $0.input && $0.name == wanted } }),
           let device = list.first(where: { $0.input && $0.name == name }), device.id != AudioHW.defaultInput {
            AudioHW.useInput(device.id)
        }
        read()
    }

    // MARK: Music kept shut

    /// macOS opens Music when a play key is pressed and nothing else can play. While this is on,
    /// a Music that opens within two seconds of a media key is closed again at once. Opening
    /// Music yourself works as always.
    private func setMusicBlock(_ on: Bool) {
        if on, musicToken == nil {
            keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined) { event in
                // Subtype 8 is the media keys: play, next, previous and the like.
                guard event.subtype.rawValue == 8 else { return }
                let key = (event.data1 & 0xFFFF_0000) >> 16
                guard [16, 17, 18, 19, 20].contains(key) else { return }
                MainActor.assumeIsolated { SoundKeys.shared.lastMediaKey = Date() }
            }
            musicToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.bundleIdentifier == "com.apple.Music" else { return }
                MainActor.assumeIsolated {
                    guard Date().timeIntervalSince(SoundKeys.shared.lastMediaKey) < 2 else { return }
                    app.forceTerminate()
                }
            }
        } else if !on, let token = musicToken {
            NSWorkspace.shared.notificationCenter.removeObserver(token)
            musicToken = nil
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }
}
