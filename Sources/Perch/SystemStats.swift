import AppKit
import Darwin
import IOKit
import IOKit.ps

// System measurements for the stats tiles. Everything is read through public interfaces
// (Mach host statistics, IOKit, libproc). Temperature and fan speed come from the SMC and are
// simply absent on Macs that do not report them.

struct AppLoad: Identifiable, Sendable {
    let name: String
    let path: String
    /// Bytes of memory, or processor use where 1 is one whole core.
    let value: Double
    var id: String { path }
}

struct StatsSnapshot: Sendable {
    /// Share of all cores in use, 0 to 1.
    var cpu = 0.0
    var cores: [Double] = []
    var memUsed: UInt64 = 0
    var memTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    var gpu: Double?
    /// Degrees Celsius, averaged over the CPU sensors.
    var temp: Double?
    /// Speed of each fan in turns per minute. Empty on a Mac without fans.
    var fans: [Double] = []
    var fanMax = 0.0
    var thermal = ProcessInfo.ThermalState.nominal
    var diskFree: Int64 = 0
    var diskTotal: Int64 = 0
    var battery: Double?
    var charging = false
    var plugged = false
    /// Bytes per second.
    var down = 0.0
    var up = 0.0
    var topMemory: [AppLoad] = []
    var topCPU: [AppLoad] = []

    var memory: Double { memTotal > 0 ? Double(memUsed) / Double(memTotal) : 0 }
    var fan: Double? { fans.isEmpty ? nil : fans.reduce(0, +) / Double(fans.count) }
}

enum Fmt {
    static func percent(_ value: Double) -> String { String(Int((value * 100).rounded())) + "%" }

    static func bytes(_ value: Double) -> String {
        let gb = value / 1_073_741_824
        if gb >= 100 { return String(format: "%.0f GB", gb) }
        if gb >= 1 { return String(format: "%.1f GB", gb) }
        return String(format: "%.0f MB", value / 1_048_576)
    }

    /// Room on a disk. Counted in thousands, as Finder and everything else on the Mac does.
    static func disk(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_000_000_000
        if gb >= 999.5 { return String(format: "%.2f TB", gb / 1000) }
        if gb >= 99.95 { return String(format: "%.0f GB", gb) }
        if gb >= 0.9995 { return String(format: "%.1f GB", gb) }
        return String(format: "%.0f MB", gb * 1000)
    }

    static func rate(_ value: Double) -> String {
        if value >= 1_048_576 { return String(format: "%.1f MB/s", value / 1_048_576) }
        if value >= 1024 { return String(format: "%.0f KB/s", value / 1024) }
        return String(format: "%.0f B/s", value)
    }

    /// A rate in at most four characters, for narrow places.
    static func shortRate(_ value: Double) -> String {
        if value >= 1_048_576 { return String(format: value >= 10_485_760 ? "%.0fM" : "%.1fM", value / 1_048_576) }
        if value >= 1024 { return String(format: "%.0fK", value / 1024) }
        return String(format: "%.0fB", value)
    }

    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Whether anyone can see the screen. Timers skip their work while this is false.
@MainActor
final class Power {
    static let shared = Power()
    private(set) var awake = true
    private var asleep = false
    private var locked = false

    private init() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(asleep: true) }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(asleep: false) }
        }
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(locked: true) }
        }
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(locked: false) }
        }
    }

    private func set(asleep: Bool? = nil, locked: Bool? = nil) {
        if let asleep { self.asleep = asleep }
        if let locked { self.locked = locked }
        awake = !self.asleep && !self.locked
    }
}

@MainActor
final class SystemStats: ObservableObject {
    static let shared = SystemStats()
    /// Samples kept for the graphs: one every two seconds, so about a minute.
    nonisolated static let historyLength = 30
    private static let interval = 2.0

    @Published private(set) var now = StatsSnapshot()
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var gpuHistory: [Double] = []
    @Published private(set) var memoryHistory: [Double] = []
    @Published private(set) var tempHistory: [Double] = []
    @Published private(set) var downHistory: [Double] = []
    @Published private(set) var upHistory: [Double] = []

    private let sampler = Sampler()
    private var timer: Timer?
    private var busy = false
    private var ticks = 0
    private var demo = false

    private init() {}

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.3
        tick()
    }

    private func tick() {
        let store = LayoutStore.shared
        // The menu bar panel, the readings beside the icon and the alerts need the readings too.
        guard !demo, !busy, Power.shared.awake, store.uses(TileKind.stats) || MenuPanel.shared.isOpen || Monitor.shared.watching else { return }
        ticks += 1
        // The per-app lists walk every process, so they run on every third sample only.
        var apps: [(name: String, path: String)] = []
        if store.uses([.topMemory, .topCPU]) || MenuPanel.shared.isOpen || ToolPrefs.shared.alerts, ticks % 3 == 1 {
            apps = NSWorkspace.shared.runningApplications.compactMap { app in
                guard app.activationPolicy == .regular, let url = app.bundleURL else { return nil }
                return (app.localizedName ?? url.deletingPathExtension().lastPathComponent, url.path)
            }
        }
        busy = true
        let sampler = sampler
        sampler.queue.async {
            let snapshot = sampler.sample(apps: apps)
            Task { @MainActor in self.apply(snapshot) }
        }
    }

    private func apply(_ snapshot: StatsSnapshot) {
        busy = false
        now = snapshot
        Self.push(snapshot.cpu, onto: &cpuHistory)
        Self.push(snapshot.gpu ?? 0, onto: &gpuHistory)
        Self.push(snapshot.memory, onto: &memoryHistory)
        Self.push(snapshot.temp ?? 0, onto: &tempHistory)
        Self.push(snapshot.down, onto: &downHistory)
        Self.push(snapshot.up, onto: &upHistory)
    }

    private static func push(_ value: Double, onto history: inout [Double]) {
        history.append(value)
        if history.count > historyLength { history.removeFirst(history.count - historyLength) }
    }

    /// One sample taken right now, for the --probe development aid.
    func probe() -> StatsSnapshot {
        _ = sampler.sample(apps: [])
        Thread.sleep(forTimeInterval: 1)
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> (name: String, path: String)? in
            guard app.activationPolicy == .regular, let url = app.bundleURL else { return nil }
            return (app.localizedName ?? "", url.path)
        }
        _ = sampler.sample(apps: apps)
        Thread.sleep(forTimeInterval: 1)
        return sampler.sample(apps: apps)
    }

    /// Fixed, plausible readings for the --snapshot development aid.
    func showDemo() {
        demo = true
        var snapshot = StatsSnapshot()
        snapshot.cpu = 0.27
        snapshot.cores = [0.62, 0.48, 0.31, 0.22, 0.4, 0.18, 0.09, 0.05]
        snapshot.memTotal = 16 * 1_073_741_824
        snapshot.memUsed = UInt64(11.4 * 1_073_741_824)
        snapshot.gpu = 0.14
        snapshot.temp = 58
        snapshot.fans = [1840]
        snapshot.fanMax = 5800
        snapshot.diskFree = 31_920_000_000
        snapshot.diskTotal = 494_380_000_000
        snapshot.battery = 0.84
        snapshot.charging = true
        snapshot.plugged = true
        snapshot.down = 992_000
        snapshot.up = 49_600
        snapshot.topMemory = [
            AppLoad(name: "Safari", path: "/Applications/Safari.app", value: 2.32 * 1_073_741_824),
            AppLoad(name: "Music", path: "/System/Applications/Music.app", value: 1.15 * 1_073_741_824),
            AppLoad(name: "Notes", path: "/System/Applications/Notes.app", value: 322 * 1_048_576),
        ]
        snapshot.topCPU = [
            AppLoad(name: "Safari", path: "/Applications/Safari.app", value: 0.42),
            AppLoad(name: "Music", path: "/System/Applications/Music.app", value: 0.08),
            AppLoad(name: "Notes", path: "/System/Applications/Notes.app", value: 0.02),
        ]
        now = snapshot
        func wave(_ base: Double, _ swing: Double, _ speed: Double) -> [Double] {
            (0..<Self.historyLength).map { index in
                let x = Double(index)
                return max(0, base + swing * sin(x * speed) + swing * 0.5 * sin(x * speed * 2.7 + 1))
            }
        }
        cpuHistory = wave(0.27, 0.12, 0.5)
        gpuHistory = wave(0.14, 0.08, 0.35)
        memoryHistory = wave(0.71, 0.03, 0.3)
        tempHistory = wave(58, 3, 0.2)
        downHistory = wave(700_000, 300_000, 0.45)
        upHistory = wave(60_000, 40_000, 0.6)
    }
}

/// Reads the numbers. Runs on its own queue; keeps the previous counters it needs for rates.
final class Sampler: @unchecked Sendable {
    let queue = DispatchQueue(label: "perch.stats", qos: .utility)

    private let host = mach_host_self()
    private var lastTicks: [[UInt32]] = []
    private var lastNet: [String: (UInt32, UInt32)] = [:]
    private var lastNetTime = Date()
    private var count = 0
    private var slow = StatsSnapshot()
    private var smc: SMC?
    private var smcTried = false
    private var tempKeys: [String] = []
    private var fanCount = 0
    private var lastAppTime: [pid_t: UInt64] = [:]
    private var lastAppSample = Date()
    private var timebase = mach_timebase_info_data_t()

    func sample(apps: [(name: String, path: String)]) -> StatsSnapshot {
        var snapshot = slow
        let cpu = cpuLoad()
        snapshot.cpu = cpu.total
        snapshot.cores = cpu.cores
        snapshot.memUsed = memoryUsed()
        snapshot.gpu = gpuLoad()
        snapshot.thermal = ProcessInfo.processInfo.thermalState
        let net = network()
        snapshot.down = net.down
        snapshot.up = net.up
        readSMC(into: &snapshot)
        // Disk and battery change slowly.
        if count % 8 == 0 {
            readDisk(into: &snapshot)
            readBattery(into: &snapshot)
        }
        if !apps.isEmpty { readApps(apps, into: &snapshot) }
        count += 1
        slow = snapshot
        return snapshot
    }

    // MARK: CPU and memory

    private func cpuLoad() -> (total: Double, cores: [Double]) {
        var processors: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &processors, &info, &infoCount) == KERN_SUCCESS, let info
        else { return (0, []) }
        var ticks: [[UInt32]] = []
        let states = Int(CPU_STATE_MAX)
        for processor in 0..<Int(processors) {
            ticks.append((0..<states).map { UInt32(bitPattern: info[processor * states + $0]) })
        }
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        let previous = lastTicks
        lastTicks = ticks
        guard previous.count == ticks.count else { return (0, Array(repeating: 0, count: ticks.count)) }
        var cores: [Double] = []
        var busy = 0.0
        var all = 0.0
        for (new, old) in zip(ticks, previous) {
            let delta = zip(new, old).map { Double($0 &- $1) }
            let total = delta.reduce(0, +)
            let idle = delta[Int(CPU_STATE_IDLE)]
            cores.append(total > 0 ? (total - idle) / total : 0)
            busy += total - idle
            all += total
        }
        return (all > 0 ? busy / all : 0, cores)
    }

    private func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        var pageSize: vm_size_t = 0
        host_page_size(host, &pageSize)
        // App memory, wired memory and compressed memory, as Activity Monitor counts "used".
        let app = UInt64(stats.internal_page_count) > UInt64(stats.purgeable_count)
            ? UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count) : 0
        let pages = app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return pages * UInt64(pageSize)
    }

    // MARK: GPU

    private func gpuLoad() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            guard
                let value = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0),
                let statistics = value.takeRetainedValue() as? [String: Any],
                let percent = (statistics["Device Utilization %"] as? NSNumber)?.doubleValue
            else { continue }
            best = max(best ?? 0, min(percent / 100, 1))
        }
        return best
    }

    // MARK: Network

    private func network() -> (down: Double, up: Double) {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return (0, 0) }
        defer { freeifaddrs(list) }
        var counters: [String: (UInt32, UInt32)] = [:]
        var cursor = list
        while let entry = cursor {
            cursor = entry.pointee.ifa_next
            guard
                let address = entry.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                let data = entry.pointee.ifa_data
            else { continue }
            let name = String(cString: entry.pointee.ifa_name)
            // Physical links only; a VPN tunnel would count the same bytes twice.
            guard name.hasPrefix("en") || name.hasPrefix("pdp_ip") else { continue }
            let stats = data.assumingMemoryBound(to: if_data.self).pointee
            counters[name] = (stats.ifi_ibytes, stats.ifi_obytes)
        }
        let time = Date()
        let elapsed = time.timeIntervalSince(lastNetTime)
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (name, new) in counters {
            guard let old = lastNet[name] else { continue }
            // The counters are 32 bits wide; wrapping subtraction survives the rollover.
            received += UInt64(new.0 &- old.0)
            sent += UInt64(new.1 &- old.1)
        }
        let first = lastNet.isEmpty
        lastNet = counters
        lastNetTime = time
        guard !first, elapsed > 0.2 else { return (0, 0) }
        return (Double(received) / elapsed, Double(sent) / elapsed)
    }

    // MARK: Disk and battery

    private func readDisk(into snapshot: inout StatsSnapshot) {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys) else { return }
        snapshot.diskFree = values.volumeAvailableCapacityForImportantUsage ?? 0
        snapshot.diskTotal = Int64(values.volumeTotalCapacity ?? 0)
    }

    private func readBattery(into snapshot: inout StatsSnapshot) {
        snapshot.battery = nil
        guard
            let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return }
        for source in sources {
            guard
                let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = info[kIOPSCurrentCapacityKey] as? Int,
                let capacity = info[kIOPSMaxCapacityKey] as? Int, capacity > 0
            else { continue }
            snapshot.battery = Double(current) / Double(capacity)
            snapshot.charging = info[kIOPSIsChargingKey] as? Bool ?? false
            snapshot.plugged = info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        }
    }

    // MARK: Temperature and fans

    private func readSMC(into snapshot: inout StatsSnapshot) {
        if !smcTried {
            smcTried = true
            smc = SMC()
            if let smc {
                tempKeys = smc.cpuTemperatureKeys()
                fanCount = Int(smc.value("FNum") ?? 0)
                if fanCount > 0 { snapshot.fanMax = smc.value("F0Mx") ?? 0 }
            }
        }
        guard let smc else { return }
        let temps = tempKeys.compactMap { smc.value($0) }.filter { $0 > 15 && $0 < 125 }
        snapshot.temp = temps.isEmpty ? nil : temps.reduce(0, +) / Double(temps.count)
        snapshot.fans = (0..<fanCount).compactMap { smc.value("F\($0)Ac") }
    }

    // MARK: Apps

    /// Adds up memory and processor time of every process that belongs to each app, so an app's
    /// helper processes count toward the app.
    private func readApps(_ apps: [(name: String, path: String)], into snapshot: inout StatsSnapshot) {
        var pids = [pid_t](repeating: 0, count: 4096)
        let bytes = proc_listallpids(&pids, Int32(MemoryLayout<pid_t>.stride * pids.count))
        guard bytes > 0 else { return }
        let found = min(Int(bytes), pids.count)
        var memory: [String: UInt64] = [:]
        var time: [pid_t: UInt64] = [:]
        // Processor time since the last look. Counted by process: a page that closed must not make
        // the sum of its app smaller than it was.
        var spent: [String: UInt64] = [:]
        let prefixes = apps.map { $0.path + "/" }
        for pid in pids.prefix(found) where pid > 0 {
            guard let index = ProcessOwner.find(pid, { path in prefixes.firstIndex { path.hasPrefix($0) } }) else { continue }
            var usage = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard result == 0 else { continue }
            let key = apps[index].path
            memory[key, default: 0] += usage.ri_phys_footprint
            let used = usage.ri_user_time + usage.ri_system_time
            time[pid] = used
            if let before = lastAppTime[pid], used >= before { spent[key, default: 0] += used - before }
        }
        if timebase.denom == 0 { mach_timebase_info(&timebase) }
        let clock = Date()
        let elapsed = clock.timeIntervalSince(lastAppSample)
        let names = Dictionary(apps.map { ($0.path, $0.name) }, uniquingKeysWith: { first, _ in first })
        snapshot.topMemory = memory.sorted { $0.value > $1.value }.prefix(3).map {
            AppLoad(name: names[$0.key] ?? "", path: $0.key, value: Double($0.value))
        }
        if !lastAppTime.isEmpty, elapsed > 0.5 {
            let scale = Double(timebase.numer) / Double(max(timebase.denom, 1)) / 1_000_000_000
            let loads = spent.map { key, value in
                AppLoad(name: names[key] ?? "", path: key, value: Double(value) * scale / elapsed)
            }
            snapshot.topCPU = Array(loads.sorted { $0.value > $1.value }.prefix(3))
        }
        lastAppTime = time
        lastAppSample = clock
    }
}

/// Which app a process belongs to. Asked for the memory and processor time of an app and for its sound.
enum ProcessOwner {
    private typealias Responsible = @convention(c) (pid_t) -> pid_t

    /// Answers which process another one works for. Not in the public headers, so it is looked up
    /// and may be missing.
    private static let responsible: Responsible? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: Responsible.self) }

    private static func path(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    /// The app whose bundle the process is in, or for a service of macOS the app it works for; `app` names
    /// the app a path lies in. The pages of Safari and their sound, and those of every app that shows web
    /// pages, are such services. What a person starts in Terminal is not, and stays out.
    static func find<App>(_ pid: pid_t, _ app: (String) -> App?) -> App? {
        guard let path = Self.path(of: pid) else { return nil }
        if let own = app(path) { return own }
        guard path.contains(".xpc/") else { return nil }
        if let boss = responsible?(pid), boss > 0, boss != pid, let home = Self.path(of: boss), let found = app(home) { return found }
        // Safari brings its own copy of what shows and plays its pages, beside itself and used by nothing else.
        guard let beside = path.range(of: "/System/Library/StagedFrameworks/Safari/") else { return nil }
        return app(path[..<beside.lowerBound] + "/System/Applications/Safari.app/Contents/MacOS/Safari")
    }
}

/// A read-only client of the System Management Controller, for temperature and fan sensors.
final class SMC {
    private var connection: io_connect_t = 0
    /// Size of the SMC parameter block. Fields are written at their offsets in that block.
    private static let blockSize = 80

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    private func call(key: UInt32, command: UInt8, dataSize: UInt32 = 0, index: UInt32 = 0) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Self.blockSize)
        var output = [UInt8](repeating: 0, count: Self.blockSize)
        input.withUnsafeMutableBytes { raw in
            raw.storeBytes(of: key, toByteOffset: 0, as: UInt32.self)
            raw.storeBytes(of: dataSize, toByteOffset: 28, as: UInt32.self)
            raw.storeBytes(of: command, toByteOffset: 42, as: UInt8.self)
            raw.storeBytes(of: index, toByteOffset: 44, as: UInt32.self)
        }
        var outputSize = Self.blockSize
        // Selector 2 is the SMC's one entry point; the command byte says what to do.
        let result = IOConnectCallStructMethod(connection, 2, input, Self.blockSize, &output, &outputSize)
        guard result == kIOReturnSuccess, output[40] == 0 else { return nil }
        return output
    }

    private static func code(_ text: String) -> UInt32 {
        text.utf8.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func text(_ code: UInt32) -> String {
        String(bytes: [UInt8(code >> 24 & 0xFF), UInt8(code >> 16 & 0xFF), UInt8(code >> 8 & 0xFF), UInt8(code & 0xFF)], encoding: .ascii) ?? ""
    }

    private func read(_ key: String) -> (type: String, bytes: [UInt8])? {
        let code = Self.code(key)
        guard let info = call(key: code, command: 9) else { return nil }
        let size = info.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 28, as: UInt32.self) }
        let type = info.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 32, as: UInt32.self) }
        guard size > 0, size <= 32, let data = call(key: code, command: 5, dataSize: size) else { return nil }
        return (Self.text(type), Array(data[48..<(48 + Int(size))]))
    }

    /// The value of a sensor as a number, for the encodings the sensors use.
    func value(_ key: String) -> Double? {
        guard let (type, bytes) = read(key) else { return nil }
        switch type {
        case "flt " where bytes.count >= 4:
            return Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float32.self) })
        case "sp78" where bytes.count >= 2:
            return Double(Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))) / 256
        case "fpe2" where bytes.count >= 2:
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1])) / 4
        case "ui8 " where bytes.count >= 1:
            return Double(bytes[0])
        case "ui16" where bytes.count >= 2:
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        case "ui32" where bytes.count >= 4:
            return Double(bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        default:
            return nil
        }
    }

    /// The names of the CPU temperature sensors this Mac has. Sensor names differ from chip to
    /// chip, so they are found by listing every key once.
    func cpuTemperatureKeys() -> [String] {
        let count = min(Int(value("#KEY") ?? 0), 6000)
        let intel: Set<String> = ["TC0P", "TC0D", "TC0E", "TC0F"]
        var keys: [String] = []
        for index in 0..<count {
            guard let block = call(key: 0, command: 8, index: UInt32(index)) else { continue }
            let key = Self.text(block.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) })
            guard key.hasPrefix("Tp") || key.hasPrefix("Te") || intel.contains(key) else { continue }
            if let reading = value(key), reading > 15, reading < 125 { keys.append(key) }
            if keys.count >= 32 { break }
        }
        return keys
    }
}
