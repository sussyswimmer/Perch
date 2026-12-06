import AppKit
import IOKit
import IOKit.ps
import SwiftUI

// Readings the panel shows beside the ones the stats tiles already take: memory pressure, time
// since the Mac started, every disk, the health of the battery, the batteries of accessories,
// and a speed test. Also the readouts in the menu bar and the alerts. All of it is read only
// while the panel is open or a readout or an alert is switched on.

struct VolumeInfo: Identifiable, Equatable {
    var id: String { url.path }
    let url: URL
    let name: String
    let total: Int64
    let free: Int64
    let inside: Bool
    let ejectable: Bool
    var used: Double { total > 0 ? Double(total - free) / Double(total) : 0 }
}

struct BatteryInfo: Equatable {
    var cycles: Int?
    /// What the battery holds now against what it held when new, 0 to 1.
    var health: Double?
    /// Degrees Celsius.
    var temperature: Double?
    var minutesLeft: Int?
    /// Positive while it charges, negative while it runs the Mac.
    var watts: Double?
}

struct AccessoryBattery: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let percent: Int
}

@MainActor
final class Monitor: ObservableObject {
    static let shared = Monitor()
    /// 1 is normal, 2 is a warning, 4 is critical: the levels macOS itself reports.
    @Published private(set) var pressure = 1
    @Published private(set) var startedAt = Date()
    @Published private(set) var volumes: [VolumeInfo] = []
    @Published private(set) var battery = BatteryInfo()
    @Published private(set) var accessories: [AccessoryBattery] = []
    @Published private(set) var address: String?
    @Published private(set) var speed: (down: Double, up: Double)?
    @Published private(set) var testing = false
    @Published private(set) var speedNote: String?

    private var item: NSStatusItem?
    private var timer: Timer?
    private var hot = 0
    private var lastAlert: [String: Date] = [:]
    private var demo = false
    private var readingAccessories = false

    private init() {}

    /// True while something needs the readings of SystemStats though no stats tile is in the dock.
    var watching: Bool { timer != nil }

    func apply() {
        let prefs = ToolPrefs.shared
        let readouts = prefs.readouts && Tools.running
        if readouts, item == nil {
            let made = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            made.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
            made.button?.target = self
            made.button?.action = #selector(readoutClicked)
            item = made
        } else if !readouts, let old = item {
            NSStatusBar.system.removeStatusItem(old)
            item = nil
        }
        let wanted = (readouts || prefs.alerts) && Tools.running
        if wanted, timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                MainActor.assumeIsolated { Monitor.shared.tick() }
            }
            timer?.tolerance = 0.5
            tick()
        } else if !wanted {
            timer?.invalidate()
            timer = nil
        }
    }

    @objc private func readoutClicked() {
        MenuPanel.shared.toggle(from: item?.button)
    }

    private func tick() {
        guard Power.shared.awake else { return }
        let now = SystemStats.shared.now
        let prefs = ToolPrefs.shared
        if let button = item?.button {
            var parts: [String] = []
            for kind in ToolPrefs.list(prefs.readoutKinds) {
                switch kind {
                case "cpu": parts.append("CPU " + Fmt.percent(now.cpu))
                case "memory": parts.append("MEM " + Fmt.percent(now.memory))
                case "temp": if let temp = now.temp { parts.append(String(Int(temp.rounded())) + "°") }
                case "network": parts.append("↓" + Fmt.shortRate(now.down) + " ↑" + Fmt.shortRate(now.up))
                case "battery": if let level = now.battery { parts.append(Fmt.percent(level)) }
                default: break
                }
            }
            let text = parts.isEmpty ? "CPU " + Fmt.percent(now.cpu) : parts.joined(separator: "  ")
            if button.title != text { button.title = text }
            button.setAccessibilityLabel("Perch readings: " + text)
        }
        guard prefs.alerts else { return }
        // A busy moment is not news: the processor has to stay high for ten seconds.
        hot = now.cpu * 100 >= prefs.alertCPU ? hot + 1 : 0
        if hot >= 5 {
            let top = now.topCPU.first.map { $0.name + " uses the most" } ?? "Open the panel to see what uses it"
            alert("cpu", symbol: "cpu.fill", title: "Processor at " + Fmt.percent(now.cpu), detail: top)
        }
        if let temp = now.temp, temp >= prefs.alertTemp {
            alert("temp", symbol: "thermometer.high", title: "Running hot: " + String(Int(temp.rounded())) + "°", detail: "The Mac may slow down to cool off")
        }
        if now.diskTotal > 0, Double(now.diskFree) / 1_073_741_824 <= prefs.alertDisk {
            alert("disk", symbol: "internaldrive.fill", title: "The disk is nearly full", detail: Fmt.bytes(Double(now.diskFree)) + " left")
        }
    }

    private func alert(_ kind: String, symbol: String, title: String, detail: String) {
        if let last = lastAlert[kind], Date().timeIntervalSince(last) < 600 { return }
        lastAlert[kind] = Date()
        NoticeCenter.shared.post(.info(symbol: symbol, title: title, detail: detail), hold: 6)
    }

    // MARK: Readings for the open panel

    func refresh() {
        guard !demo else { return }
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 { pressure = Int(level) }
        var boot = timeval()
        var bootSize = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &boot, &bootSize, nil, 0) == 0, boot.tv_sec > 0 {
            let date = Date(timeIntervalSince1970: Double(boot.tv_sec))
            if abs(date.timeIntervalSince(startedAt)) > 1 { startedAt = date }
        }
        let found = Self.readVolumes()
        if found != volumes { volumes = found }
        let power = Self.readBattery()
        if power != battery { battery = power }
        let ip = Self.readAddress()
        if ip != address { address = ip }
        guard !readingAccessories else { return }
        readingAccessories = true
        DispatchQueue.global(qos: .utility).async {
            let list = Self.readAccessories()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Monitor.shared.readingAccessories = false
                    if list != Monitor.shared.accessories { Monitor.shared.accessories = list }
                }
            }
        }
    }

    private static func readVolumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), let total = values.volumeTotalCapacity, total > 0 else { return nil }
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
            return VolumeInfo(
                url: url, name: values.volumeName ?? url.lastPathComponent, total: Int64(total), free: free,
                inside: values.volumeIsInternal ?? false, ejectable: (values.volumeIsEjectable ?? false) || (values.volumeIsRemovable ?? false)
            )
        }
    }

    private static func readBattery() -> BatteryInfo {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return BatteryInfo() }
        defer { IOObjectRelease(service) }
        var ref: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &ref, kCFAllocatorDefault, 0) == KERN_SUCCESS, let values = ref?.takeRetainedValue() as? [String: Any] else { return BatteryInfo() }
        func number(_ key: String) -> Double? { (values[key] as? NSNumber)?.doubleValue }
        var info = BatteryInfo()
        info.cycles = number("CycleCount").map { Int($0) }
        if let now = number("AppleRawMaxCapacity") ?? number("MaxCapacity"), let design = number("DesignCapacity"), design > 0, now > 100 {
            info.health = min(1, now / design)
        }
        // Hundredths of a degree.
        if let raw = number("Temperature"), raw > 0 { info.temperature = raw / 100 }
        if let minutes = number("TimeRemaining"), minutes > 0, minutes < 6000 { info.minutesLeft = Int(minutes) }
        if let volts = number("Voltage"), let amps = (values["Amperage"] as? NSNumber)?.int64Value {
            info.watts = volts * Double(amps) / 1_000_000
        }
        return info
    }

    /// Keyboards, mice and trackpads that report how full their battery is.
    private nonisolated static func readAccessories() -> [AccessoryBattery] {
        let result = runProcess("/usr/sbin/ioreg", ["-r", "-a", "-k", "BatteryPercent"])
        guard result.status == 0, let data = result.output.data(using: .utf8),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]]
        else { return [] }
        var out: [AccessoryBattery] = []
        for entry in list {
            guard let percent = (entry["BatteryPercent"] as? NSNumber)?.intValue, let name = entry["Product"] as? String, !out.contains(where: { $0.name == name }) else { continue }
            out.append(AccessoryBattery(name: name, percent: percent))
        }
        return out
    }

    /// The address of this Mac on the local network.
    private static func readAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var found: String?
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            defer { cursor = entry.pointee.ifa_next }
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET), entry.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                found = String(cString: host)
                if name == "en0" { break }
            }
        }
        return found
    }

    func eject(_ volume: VolumeInfo) {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: volume.url)
        } catch {
            NoticeCenter.shared.post(.info(symbol: "eject.fill", title: volume.name + " is in use", detail: "Close what uses it, then eject again"), hold: 4)
        }
        refresh()
    }

    /// Measures the connection with the tool that comes with macOS. It takes about fifteen seconds
    /// and sends and fetches test data from Apple.
    func testSpeed() {
        guard !testing else { return }
        testing = true
        speedNote = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = runProcess("/usr/bin/networkQuality", ["-c"])
            var measured: (down: Double, up: Double)?
            if let start = result.output.firstIndex(of: "{"), let data = String(result.output[start...]).data(using: .utf8),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let down = (root["dl_throughput"] as? NSNumber)?.doubleValue, let up = (root["ul_throughput"] as? NSNumber)?.doubleValue {
                measured = (down, up)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    Monitor.shared.testing = false
                    Monitor.shared.speed = measured
                    Monitor.shared.speedNote = measured == nil ? "The test did not finish. Check the connection." : nil
                }
            }
        }
    }

    /// Bits per second, as megabits.
    static func megabits(_ value: Double) -> String {
        let mbps = value / 1_000_000
        let number: String = mbps >= 100 ? String(format: "%.0f", mbps) : String(format: "%.1f", mbps)
        return number + " Mbps"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let days: Int = minutes / 1440
        let hours: Int = (minutes % 1440) / 60
        let rest: Int = minutes % 60
        if days > 0 { return String(days) + "d " + String(hours) + "h" }
        if hours > 0 { return String(hours) + "h " + String(rest) + "m" }
        return String(rest) + "m"
    }

    func showDemo() {
        demo = true
        pressure = 1
        startedAt = Date().addingTimeInterval(-274_320)
        volumes = [
            VolumeInfo(url: URL(fileURLWithPath: "/"), name: "Macintosh HD", total: 994_000_000_000, free: 412_000_000_000, inside: true, ejectable: false),
            VolumeInfo(url: URL(fileURLWithPath: "/Volumes/Archive"), name: "Archive", total: 2_000_000_000_000, free: 640_000_000_000, inside: false, ejectable: true),
        ]
        battery = BatteryInfo(cycles: 212, health: 0.93, temperature: 31.4, minutesLeft: 48, watts: 38.5)
        accessories = [AccessoryBattery(name: "Magic Keyboard", percent: 82), AccessoryBattery(name: "MX Master 3", percent: 46)]
        address = "192.168.1.24"
        speed = (486_000_000, 41_000_000)
    }
}
