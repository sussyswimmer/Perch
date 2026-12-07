import AppKit
import CoreAudio
import IOKit.ps
import SwiftUI

// Short notices in the notch panel: power, a new audio device, a finished download, the volume.
// Each source uses a public notification of the system, so none of them polls.

struct Notice: Equatable, Identifiable {
    enum Kind: Equatable {
        case charging(Int)
        case lowBattery(Int)
        case download(URL, Int64)
        /// Headphones, and how full their battery is when macOS says.
        case device(String, Double?)
        case volume(Double)
        case brightness(Double)
        case keyboard(Double)
        case done(String)
        case info(symbol: String, title: String, detail: String)
        case message(sender: String, text: String, chat: String)
        /// An app or site that a focus session keeps away was opened.
        case blocked(String)
    }

    var id = UUID()
    var kind: Kind

    /// Which meter a notice is, or zero for one that is not a meter.
    var meter: Int {
        switch kind {
        case .volume: return 1
        case .brightness: return 2
        case .keyboard: return 3
        default: return 0
        }
    }

    /// A notice that is only a meter, drawn narrower.
    var isSlim: Bool { meter != 0 }

    /// A notice with a field to answer in, drawn taller.
    var isTall: Bool {
        if case .message = kind { return true }
        return false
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
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var deviceListenerAdded = false
    private var downloads: DispatchSourceFileSystemObject?
    private var knownDownloads = Set<String>()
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

    /// Keeps the notice that is showing until it is dismissed: it is being read or answered.
    func keep() {
        token += 1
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
        setAudio(on && (prefs.noticeAudio || prefs.noticeVolume))
        setDownloads(on && prefs.noticeDownloads)
        MediaKeys.shared.apply()
        MessagesWatcher.shared.apply()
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

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// The four-character code of the volume the keyboard changes ('vmvc').
    private static let mainVolume = AudioObjectPropertySelector(0x766D_7663)
    private var audioOn = false

    private func setAudio(_ on: Bool) {
        guard on != audioOn else { return }
        audioOn = on
        guard on else {
            unwatchVolume()
            return
        }
        outputDevice = Self.defaultOutput()
        watchVolume()
        // Added once for the life of the app; the handler checks the settings itself.
        guard !deviceListenerAdded else { return }
        deviceListenerAdded = true
        var device = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &device, DispatchQueue.main) { _, _ in
            MainActor.assumeIsolated { NoticeCenter.shared.outputChanged() }
        }
    }

    private static func defaultOutput() -> AudioDeviceID {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return device
    }

    private func outputChanged() {
        guard audioOn else { return }
        let device = Self.defaultOutput()
        guard device != outputDevice, device != 0 else { return }
        unwatchVolume()
        outputDevice = device
        watchVolume()
        guard NotchPrefs.shared.noticeAudio else { return }
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var transportAddress = Self.address(kAudioDevicePropertyTransportType)
        AudioObjectGetPropertyData(device, &transportAddress, 0, nil, &size, &transport)
        guard transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE else { return }
        var name: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var nameAddress = Self.address(kAudioObjectPropertyName)
        AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &nameSize, &name)
        let title = name.map { $0.takeRetainedValue() as String } ?? "Headphones"
        post(.device(title, nil))
        // The battery level takes a moment to find; the ring appears when it is known.
        Hardware.headphoneBattery(named: title) { level in
            guard let level, let now = NoticeCenter.shared.current, case .device(let shown, _) = now.kind, shown == title else { return }
            NoticeCenter.shared.current?.kind = .device(title, level)
        }
    }

    private func watchVolume() {
        guard outputDevice != 0 else { return }
        var address = Self.address(Self.mainVolume, kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(outputDevice, &address) else { return }
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            MainActor.assumeIsolated { NoticeCenter.shared.volumeChanged() }
        }
        if AudioObjectAddPropertyListenerBlock(outputDevice, &address, DispatchQueue.main, block) == noErr { volumeListener = block }
    }

    private func unwatchVolume() {
        guard let block = volumeListener, outputDevice != 0 else { return }
        var address = Self.address(Self.mainVolume, kAudioDevicePropertyScopeOutput)
        AudioObjectRemovePropertyListenerBlock(outputDevice, &address, DispatchQueue.main, block)
        volumeListener = nil
    }

    private func volumeChanged() {
        guard audioOn, NotchPrefs.shared.noticeVolume else { return }
        var volume = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = Self.address(Self.mainVolume, kAudioDevicePropertyScopeOutput)
        guard AudioObjectGetPropertyData(outputDevice, &address, 0, nil, &size, &volume) == noErr else { return }
        post(.volume(Double(volume)), hold: 1.4)
    }

    // MARK: Downloads

    private static var downloadsURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Downloads")
    }

    /// Endings a browser gives a file that is still arriving.
    private static let partial: Set<String> = ["crdownload", "download", "part", "partial", "tmp", "opdownload"]

    private func setDownloads(_ on: Bool) {
        if on, downloads == nil {
            let url = Self.downloadsURL
            let descriptor = open(url.path, O_EVTONLY)
            guard descriptor >= 0 else { return }
            knownDownloads = Set((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated { NoticeCenter.shared.downloadsChanged() }
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            downloads = source
        } else if !on, let source = downloads {
            source.cancel()
            downloads = nil
        }
    }

    private func downloadsChanged() {
        let url = Self.downloadsURL
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
        let fresh = names.subtracting(knownDownloads)
        knownDownloads = names
        for name in fresh where !name.hasPrefix(".") {
            let file = url.appendingPathComponent(name)
            guard !Self.partial.contains(file.pathExtension.lowercased()) else { continue }
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            post(.download(file, Int64(size)), hold: 4)
            break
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
                text(url.lastPathComponent, ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) + " · Downloads")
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
            case .brightness(let level):
                meter(level < 0.5 ? "sun.min.fill" : "sun.max.fill", level)
            case .keyboard(let level):
                meter(level < 0.01 ? "light.min" : "light.max", level)
            case .info(let symbol, let title, let detail):
                Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(Film.ink)
                text(title, detail)
                Spacer(minLength: 0)
            case .blocked(let name):
                BlockedNotice(name: name)
            case .message(let sender, let words, let chat):
                MessageNotice(sender: sender, text: words, chat: chat)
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
        case .message:
            // A click in this one is a click on its field or a button inside.
            break
        case .info(let symbol, _, _) where symbol == "internaldrive.fill":
            // The disk alert and the end of Scan Everything open Perch Cleaner.
            NoticeCenter.shared.dismiss()
            CleanupWindow.shared.show(.everything)
        case .info(let symbol, _, _) where symbol == "arrow.down.app.fill":
            NoticeCenter.shared.dismiss()
            CleanupWindow.shared.showUpdates()
        default:
            NoticeCenter.shared.dismiss()
        }
    }
}
