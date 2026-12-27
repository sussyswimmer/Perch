import AppKit
import CoreAudio
import IOKit.ps
import SwiftUI

// Short notices in the notch panel: power, a new audio device, a finished download.
// Each source uses a public notification of the system, so none of them polls.

struct Notice: Equatable, Identifiable {
    enum Kind: Equatable {
        case charging(Int)
        case lowBattery(Int)
        case download(URL, Int64)
        /// Headphones, and how full their battery is when macOS says.
        case device(String, Double?)
        /// The volume after Perch lowered it on waking.
        case volume(Double)
        /// The keyboard light after Perch's own keys set it.
        case keyboard(Double)
        case done(String)
        case info(symbol: String, title: String, detail: String)
        /// An app or site that a focus session keeps away was opened.
        case blocked(String)
    }

    var id = UUID()
    var kind: Kind

    /// Which meter a notice is, or zero for one that is not a meter.
    var meter: Int {
        switch kind {
        case .volume: return 1
        case .keyboard: return 2
        default: return 0
        }
    }

    /// A notice that is only a meter, drawn narrower.
    var isSlim: Bool { meter != 0 }

    /// The disk alert and the updates of other apps open Perch Cleaner.
    static let disk = "internaldrive.fill"
    static let updates = "arrow.down.app.fill"

    /// A text of one or two sentences as the two lines of a notice, without the stops at their ends.
    static func lines(_ text: String) -> (title: String, detail: String) {
        func bare(_ line: Substring) -> String { String(line.hasSuffix(".") ? line.dropLast() : line) }
        guard let end = text.range(of: ". ", options: .backwards) else { return (bare(text[...]), "") }
        return (String(text[..<end.lowerBound]), bare(text[end.upperBound...]))
    }

    /// True when a click on it does something, and does not only put it away.
    var answersClick: Bool {
        switch kind {
        case .lowBattery, .download: return true
        case .info(let symbol, _, _): return symbol == Self.disk || symbol == Self.updates
        default: return false
        }
    }
}

/// The new files in a folder that downloads go to, and which of them are there in full. A browser
/// renames the file at the end, fills an empty one, or writes straight into it; so does `curl`.
struct Arrivals {
    enum Found: Equatable { case gone, folder, file(Int64) }

    /// Endings a browser gives a file that is still arriving.
    private static let partial: Set<String> = ["crdownload", "download", "part", "partial", "tmp", "opdownload"]
    /// A file that did not grow for this long is complete.
    private static let still = 3.0

    private var known: Set<String>
    /// Files not known to be complete: their size, and since when it is that.
    private var waiting: [String: (size: Int64, since: Date)] = [:]

    init(known: Set<String>) { self.known = known }

    /// True while a file has to be looked at again: its growing tells nobody. One that stays as it is
    /// for ten minutes is only looked at when the folder changes.
    func isWaiting(_ now: Date) -> Bool {
        waiting.values.contains { now.timeIntervalSince($0.since) < 600 }
    }

    static func isPartial(_ name: String) -> Bool { partial.contains((name as NSString).pathExtension.lowercased()) }

    /// The files that are complete since the last look. `names` are those in the folder now, or nil
    /// when none came or went.
    mutating func look(_ names: Set<String>?, now: Date, find: (String) -> Found) -> [String] {
        let names = names ?? known
        let ended = known.subtracting(names).contains(where: Self.isPartial)
        for name in names.subtracting(known) where !name.hasPrefix(".") && !Self.isPartial(name) { waiting[name] = (0, now) }
        known = names
        var done: [String] = []
        for (name, last) in waiting.sorted(by: { $0.key < $1.key }) {
            switch find(name) {
            case .gone: waiting[name] = nil
            case .folder: done.append(name)
            case .file(let size):
                let arriving = size == 0 || Self.partial.contains { names.contains(name + "." + $0) }
                // The file with the ending of the browser went as this one was filled: that was the end.
                if !arriving, ended && last.size == 0 || size == last.size && now.timeIntervalSince(last.since) >= Self.still {
                    done.append(name)
                } else if size != last.size {
                    waiting[name] = (size, now)
                }
            }
        }
        done.forEach { waiting[$0] = nil }
        return done
    }
}

@MainActor
final class NoticeCenter: ObservableObject {
    static let shared = NoticeCenter()

    @Published private(set) var current: Notice?
    private var token = 0
    private var powerSource: CFRunLoopSource?
    private var wasPlugged: Bool?
    private var warnedLow = false
    private var outputDevice = AudioDeviceID(0)
    private var deviceListenerAdded = false
    private var downloads: DispatchSourceFileSystemObject?
    private var arrivals: Arrivals?
    private var arrivalTimer: Timer?
    private var demo = false

    private init() {}

    func post(_ kind: Notice.Kind, hold: Double = 3) {
        guard !demo else { return }
        // A changing meter keeps its place instead of dropping in again.
        let new = Notice(kind: kind)
        if let now = current, now.isSlim, now.meter == new.meter {
            current?.kind = kind
        } else {
            current = new
        }
        token += 1
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
            MainActor.assumeIsolated {
                if self.token == mine { self.current = nil }
            }
        }
    }

    func dismiss() {
        token += 1
        current = nil
    }

    /// A fixed notice for the snapshot development aid.
    func showDemo(_ kind: Notice.Kind?) {
        demo = true
        current = kind.map { Notice(kind: $0) }
    }

    /// Starts or stops each source to match the settings.
    func apply() {
        let prefs = NotchPrefs.shared
        let on = prefs.enabled
        setPower(on && prefs.noticePower)
        setAudio(on && prefs.noticeAudio)
        setDownloads(on && prefs.noticeDownloads)
    }

    // MARK: Power

    private func setPower(_ on: Bool) {
        if on, powerSource == nil {
            wasPlugged = Self.readPower()?.plugged
            let source = IOPSNotificationCreateRunLoopSource({ _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { NoticeCenter.shared.powerChanged() }
                }
            }, nil)?.takeRetainedValue()
            if let source {
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                powerSource = source
            }
        } else if !on, let source = powerSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = nil
        }
    }

    static func readPower() -> (percent: Int, plugged: Bool)? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in list {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }
            let level = info[kIOPSCurrentCapacityKey] as? Int ?? 0
            let full = max(info[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
            let plugged = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return (Int((Double(level) / Double(full) * 100).rounded()), plugged)
        }
        return nil
    }

    private func powerChanged() {
        guard let power = Self.readPower() else { return }
        if power.plugged, wasPlugged == false { post(.charging(power.percent)) }
        if power.plugged || power.percent > 20 {
            warnedLow = false
        } else if !warnedLow {
            warnedLow = true
            post(.lowBattery(power.percent), hold: 5)
        }
        wasPlugged = power.plugged
    }

    // MARK: Audio

    private var audioOn = false

    private func setAudio(_ on: Bool) {
        guard on != audioOn else { return }
        audioOn = on
        guard on else { return }
        outputDevice = Self.defaultOutput()
        // Added once for the life of the app; the handler checks the settings itself.
        guard !deviceListenerAdded else { return }
        deviceListenerAdded = true
        var device = AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &device, DispatchQueue.main) { _, _ in
            MainActor.assumeIsolated { NoticeCenter.shared.outputChanged() }
        }
    }

    private static func defaultOutput() -> AudioDeviceID {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return device
    }

    private func outputChanged() {
        guard audioOn else { return }
        let device = Self.defaultOutput()
        guard device != outputDevice, device != 0 else { return }
        outputDevice = device
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var transportAddress = AudioObjectPropertyAddress(kAudioDevicePropertyTransportType)
        AudioObjectGetPropertyData(device, &transportAddress, 0, nil, &size, &transport)
        guard transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE else { return }
        var name: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var nameAddress = AudioObjectPropertyAddress(kAudioObjectPropertyName)
        AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &nameSize, &name)
        let title = name.map { $0.takeRetainedValue() as String } ?? "Headphones"
        post(.device(title, nil))
        // The battery level takes a moment to find; the ring appears when it is known.
        Hardware.headphoneBattery(named: title) { level in
            guard let level, let now = NoticeCenter.shared.current, case .device(let shown, _) = now.kind, shown == title else { return }
            NoticeCenter.shared.current?.kind = .device(title, level)
        }
    }

    // MARK: Downloads

    private static var downloadsURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    private func setDownloads(_ on: Bool) {
        if on, downloads == nil {
            let url = Self.downloadsURL
            let descriptor = open(url.path, O_EVTONLY)
            guard descriptor >= 0 else { return }
            arrivals = Arrivals(known: Set((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []))
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated {
                    let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.downloadsURL.path)) ?? []
                    NoticeCenter.shared.lookAtDownloads(Set(names))
                }
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            downloads = source
        } else if !on, let source = downloads {
            source.cancel()
            downloads = nil
            arrivals = nil
            waitForDownloads(false)
        }
    }

    /// Looks what came to the folder and is complete. Without names it only looks at the files that
    /// were still arriving.
    private func lookAtDownloads(_ names: Set<String>?) {
        let folder = Self.downloadsURL
        let now = Date()
        func bytes(_ name: String) -> Int64? {
            let found = try? folder.appendingPathComponent(name).resourceValues(forKeys: [.fileSizeKey])
            return found?.fileSize.map { Int64($0) }
        }
        let done = arrivals?.look(names, now: now) { name in
            if let size = bytes(name) { return .file(size) }
            return FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) ? .folder : .gone
        }
        if let name = done?.first { post(.download(folder.appendingPathComponent(name), bytes(name) ?? 0), hold: 4) }
        waitForDownloads(arrivals?.isWaiting(now) == true)
    }

    private func waitForDownloads(_ on: Bool) {
        if on, arrivalTimer == nil {
            arrivalTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                MainActor.assumeIsolated { NoticeCenter.shared.lookAtDownloads(nil) }
            }
            arrivalTimer?.tolerance = 0.3
        } else if !on {
            arrivalTimer?.invalidate()
            arrivalTimer = nil
        }
    }
}

/// The inside of a notice.
struct NoticeView: View {
    let notice: Notice
    let accent: Color

    var body: some View {
        HStack(spacing: 12) {
            switch notice.kind {
            case .charging(let percent):
                text("Charging", String(percent) + "%")
                Spacer(minLength: 8)
                Image(systemName: "battery.100percent.bolt")
                    .font(.system(size: 24))
                    .foregroundStyle(Film.ink)
            case .lowBattery(let percent):
                Image(systemName: "battery.25percent").font(.system(size: 24)).foregroundStyle(Film.ink)
                text(String(percent) + "% Battery", "Click to turn on Low Power Mode")
                Spacer(minLength: 0)
            case .download(let url, let bytes):
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 34, height: 34)
                text(url.lastPathComponent, (bytes > 0 ? ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + " · " : "") + "Downloads")
                Spacer(minLength: 8)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Film.ink)
            case .device(let name, let battery):
                Image(systemName: "headphones").font(.system(size: 22)).foregroundStyle(Film.ink)
                text(name, "Connected")
                Spacer(minLength: 0)
                if let battery {
                    ZStack {
                        RingGauge(value: battery, color: Film.ink, width: 3.5)
                        Text(String(Int((battery * 100).rounded()))).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Film.ink)
                    }
                    .frame(width: 36, height: 36)
                    .transition(.opacity)
                    .accessibilityLabel("Battery " + String(Int((battery * 100).rounded())) + " percent")
                }
            case .volume(let level):
                meter(level < 0.01 ? "speaker.slash.fill" : level < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill", level)
            case .keyboard(let level):
                meter(level < 0.01 ? "light.min" : "light.max", level)
            case .info(let symbol, let title, let detail):
                Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(Film.ink)
                text(title, detail)
                Spacer(minLength: 0)
            case .blocked(let name):
                BlockedNotice(name: name)
            case .done(let title):
                Image(systemName: "bell.fill").font(.system(size: 20)).foregroundStyle(Film.ink)
                text(title, "Time is up")
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: act)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func meter(_ symbol: String, _ level: Double) -> some View {
        Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(Film.ink).frame(width: 26)
        SegMeter(value: level, color: Film.ink, segments: 16).frame(height: 8)
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Film.ink).lineLimit(1).truncationMode(.middle)
            Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(Film.secondary).lineLimit(1)
        }
    }

    private func act() {
        switch notice.kind {
        case .lowBattery:
            NoticeCenter.shared.dismiss()
            Hardware.turnOnLowPower()
        case .download(let url, _):
            NSWorkspace.shared.activateFileViewerSelecting([url])
            NoticeCenter.shared.dismiss()
        case .info(let symbol, _, _) where symbol == Notice.disk:
            NoticeCenter.shared.dismiss()
            CleanupWindow.shared.show(.cleanup)
        case .info(let symbol, _, _) where symbol == Notice.updates:
            NoticeCenter.shared.dismiss()
            CleanupWindow.shared.showUpdates()
        default:
            NoticeCenter.shared.dismiss()
        }
    }
}
