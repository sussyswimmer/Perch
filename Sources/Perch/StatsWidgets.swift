import AppKit
import SwiftUI

// The system tiles. Each reads the shared sampler and draws with the gauges from TileChrome.

/// A ring with the reading in its middle: the compact form of most gauges.
struct RingStat: View {
    let label: String
    let value: Double
    let text: String
    let color: Color
    /// A glyph in place of the word under the reading, such as a bolt while charging.
    var symbol: String? = nil
    @Environment(\.tile) private var t

    var body: some View {
        ZStack {
            RingGauge(value: value, color: color, width: 4 * t.u, animated: false).padding(5 * t.u)
            VStack(spacing: 0) {
                Text(text)
                    .font(t.mono(11.5, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 8 * t.u, weight: .semibold))
                        .foregroundStyle(t.dim)
                } else {
                    Text(label)
                        .font(t.text(8, .semibold))
                        .foregroundStyle(t.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(width: 31 * t.u)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + " " + text)
    }
}

/// A label, a reading and a graph of the last minute.
struct GraphStat: View {
    let label: String
    let text: String
    let values: [Double]
    var ceiling: Double? = 1
    let color: Color
    @Environment(\.tile) private var t

    var body: some View {
        VStack(alignment: .leading, spacing: 3 * t.u) {
            HStack(spacing: 2) {
                TileLabel(label)
                Spacer(minLength: 2)
                Text(text).font(t.mono(11, .bold)).lineLimit(1)
            }
            Sparkline(values: values, ceiling: ceiling, color: color)
        }
        .padding(.horizontal, 9 * t.u)
        .padding(.vertical, 7 * t.u)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + " " + text)
    }
}

private func thermalWord(_ state: ProcessInfo.ThermalState) -> String {
    switch state {
    case .nominal: return "OK"
    case .fair: return "WARM"
    case .serious: return "HOT"
    case .critical: return "MAX"
    @unknown default: return "OK"
    }
}

private func thermalLevel(_ state: ProcessInfo.ThermalState) -> Double {
    switch state {
    case .nominal: return 0.25
    case .fair: return 0.5
    case .serious: return 0.8
    case .critical: return 1
    @unknown default: return 0.25
    }
}

private func degrees(_ value: Double) -> String { String(Int(value.rounded())) + "°" }

struct CPUTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let text = Fmt.percent(stats.now.cpu)
        let color = t.signal(.cpu)
        TileShell(spec.size) {
            switch spec.size {
            case .compact:
                RingStat(label: "CPU", value: stats.now.cpu, text: text, color: color)
            case .medium:
                GraphStat(label: "CPU", text: text, values: stats.cpuHistory, color: color)
            case .wide:
                HStack(spacing: 0) {
                    GraphStat(label: "CPU", text: text, values: stats.cpuHistory, color: color)
                    VStack(alignment: .leading, spacing: 3 * t.u) {
                        TileLabel(String(stats.now.cores.count) + " cores")
                        HStack(spacing: 2 * t.u) {
                            ForEach(Array(stats.now.cores.enumerated()), id: \.offset) { _, load in
                                SegMeter(value: load, color: color, segments: 7, vertical: true)
                            }
                        }
                    }
                    .frame(width: 84 * t.u)
                    .padding(.trailing, 9 * t.u)
                    .padding(.vertical, 7 * t.u)
                }
            }
        }
        .help("Processor load")
    }
}

struct GPUTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let text = stats.now.gpu.map(Fmt.percent) ?? "--"
        TileShell(spec.size) {
            if spec.size == .compact {
                RingStat(label: "GPU", value: stats.now.gpu ?? 0, text: text, color: t.signal(.gpu))
            } else {
                GraphStat(label: "GPU", text: text, values: stats.gpuHistory, color: t.signal(.gpu))
            }
        }
        .help(stats.now.gpu == nil ? "This Mac does not report graphics load" : "Graphics load")
    }
}

struct MemoryTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        TileShell(spec.size) {
            if spec.size == .compact {
                RingStat(label: "RAM", value: now.memory, text: Fmt.percent(now.memory), color: t.signal(.ram))
            } else {
                VStack(alignment: .leading, spacing: 4 * t.u) {
                    HStack(spacing: 2) {
                        TileLabel("Memory")
                        Spacer(minLength: 2)
                        Text(Fmt.percent(now.memory)).font(t.mono(11, .bold))
                    }
                    SegMeter(value: now.memory, color: t.signal(.ram), segments: 22).frame(height: 8 * t.u)
                    Text(Fmt.bytes(Double(now.memUsed)) + " of " + Fmt.bytes(Double(now.memTotal)))
                        .font(t.mono(8))
                        .foregroundStyle(t.dim)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9 * t.u)
            }
        }
        .help("Memory in use")
    }
}

struct ThermalTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        let color = t.signal(.temp)
        TileShell(spec.size) {
            if spec.size == .compact {
                if let temp = now.temp {
                    RingStat(label: "Temp", value: temp / 110, text: degrees(temp), color: color)
                } else {
                    RingStat(label: "Heat", value: thermalLevel(now.thermal), text: thermalWord(now.thermal), color: color)
                }
            } else {
                HStack(spacing: 0) {
                    half("Temp", now.temp.map { degrees($0) + "C" } ?? thermalWord(now.thermal)) {
                        if now.temp != nil {
                            Sparkline(values: stats.tempHistory, ceiling: 110, color: color)
                        } else {
                            SegMeter(value: thermalLevel(now.thermal), color: color, segments: 8)
                        }
                    }
                    Rectangle().fill(t.faint).frame(width: 1).padding(.vertical, 9 * t.u)
                    half("Fan", now.fan.map { String(Int($0.rounded())) } ?? "NONE") {
                        if let fan = now.fan {
                            SegMeter(value: now.fanMax > 0 ? fan / now.fanMax : 0, color: color, segments: 8)
                        } else {
                            SegMeter(value: 0, color: color, segments: 8)
                        }
                    }
                }
            }
        }
        .help(now.temp == nil ? "This Mac does not report a CPU temperature; showing its thermal state" : "CPU temperature and fan speed")
    }

    private func half<Gauge: View>(_ label: String, _ text: String, @ViewBuilder gauge: () -> Gauge) -> some View {
        VStack(alignment: .leading, spacing: 2 * t.u) {
            TileLabel(label)
            Text(text).font(t.mono(13, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            gauge().frame(height: 11 * t.u)
        }
        .padding(.horizontal, 8 * t.u)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NetworkTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        TileShell(spec.size) {
            if spec.size == .compact {
                VStack(alignment: .leading, spacing: 4 * t.u) {
                    row("arrow.down", Fmt.shortRate(now.down), t.signal(.down))
                    row("arrow.up", Fmt.shortRate(now.up), t.signal(.up))
                }
            } else {
                VStack(alignment: .leading, spacing: 3 * t.u) {
                    HStack(spacing: 6 * t.u) {
                        row("arrow.down", Fmt.rate(now.down), t.signal(.down))
                        Spacer(minLength: 0)
                        row("arrow.up", Fmt.rate(now.up), t.signal(.up))
                    }
                    Sparkline(values: stats.downHistory, ceiling: nil, color: t.signal(.down),
                              second: stats.upHistory, secondColor: t.signal(.up))
                }
                .padding(.horizontal, 9 * t.u)
                .padding(.vertical, 7 * t.u)
            }
        }
        .help("Network speed: download and upload")
    }

    private func row(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 2 * t.u) {
            Image(systemName: symbol)
                .font(.system(size: 8 * t.u, weight: .heavy))
                .foregroundStyle(color)
            Text(text).font(t.mono(9.5, .bold)).lineLimit(1).fixedSize()
        }
    }
}

struct DiskTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        let used = now.diskTotal > 0 ? 1 - Double(now.diskFree) / Double(now.diskTotal) : 0
        let free = Fmt.bytes(Double(now.diskFree))
        TileShell(spec.size) {
            if spec.size == .compact {
                VStack(spacing: 1) {
                    Text(free.replacingOccurrences(of: " GB", with: "").replacingOccurrences(of: " MB", with: ""))
                        .font(t.mono(13, .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    TileLabel(free.hasSuffix("MB") ? "MB free" : "GB free")
                }
                .padding(.horizontal, 4 * t.u)
            } else {
                VStack(alignment: .leading, spacing: 4 * t.u) {
                    HStack(spacing: 2) {
                        TileLabel("Disk")
                        Spacer(minLength: 2)
                        Text(free + " free").font(t.mono(10, .bold)).lineLimit(1)
                    }
                    SegMeter(value: used, color: t.signal(.disk), segments: 22).frame(height: 8 * t.u)
                    Text("of " + Fmt.bytes(Double(now.diskTotal)))
                        .font(t.mono(8))
                        .foregroundStyle(t.dim)
                }
                .padding(.horizontal, 9 * t.u)
            }
        }
        .help("Free space on the startup disk")
    }
}

struct BatteryTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        let color = t.signal(.battery)
        let state = now.battery == nil ? "AC power" : now.charging ? "Charging" : now.plugged ? "Plugged in" : "On battery"
        TileShell(spec.size) {
            if spec.size == .compact {
                if let level = now.battery {
                    RingStat(label: now.charging ? "Charging" : "Battery", value: level, text: Fmt.percent(level), color: color, symbol: now.charging ? "bolt.fill" : "battery.75percent")
                } else {
                    RingStat(label: "Power adapter", value: 1, text: "AC", color: color, symbol: "powerplug.fill")
                }
            } else {
                HStack(spacing: 9 * t.u) {
                    ZStack {
                        RingGauge(value: now.battery ?? 1, color: color, width: 4 * t.u)
                        Image(systemName: now.charging || now.battery == nil ? "bolt.fill" : "battery.50")
                            .font(.system(size: 11 * t.u, weight: .semibold))
                    }
                    .frame(width: 38 * t.u, height: 38 * t.u)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(now.battery.map(Fmt.percent) ?? "AC").font(t.mono(16, .bold))
                        TileLabel(state)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9 * t.u)
            }
        }
        .help("Battery: " + state)
    }
}

struct TopAppsTile: View {
    let spec: TileSpec
    let byMemory: Bool
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let apps = byMemory ? stats.now.topMemory : stats.now.topCPU
        TileShell(spec.size) {
            if apps.isEmpty {
                VStack(spacing: 2) {
                    TileLabel(byMemory ? "Memory by app" : "CPU by app")
                    Text("Measuring…").font(t.text(10)).foregroundStyle(t.dim)
                }
            } else {
                VStack(spacing: 3 * t.u) {
                    ForEach(apps) { app in
                        HStack(spacing: 4 * t.u) {
                            Image(nsImage: DockModel.shared.icon(for: app.path))
                                .resizable()
                                .frame(width: 11 * t.u, height: 11 * t.u)
                            Text(app.name).font(t.text(9.5, .semibold)).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(byMemory ? Fmt.bytes(app.value) : Fmt.percent(app.value))
                                .font(t.mono(9, .semibold))
                                .foregroundStyle(t.dim)
                                .fixedSize()
                        }
                    }
                }
                .padding(.horizontal, 9 * t.u)
            }
        }
        .help(byMemory ? "Apps using the most memory" : "Apps using the most processor time. 100% is one whole core.")
    }
}

/// CPU, GPU, memory, temperature and fan side by side: the instrument panel.
struct MonitorTile: View {
    let spec: TileSpec
    @ObservedObject private var stats = SystemStats.shared
    @Environment(\.tile) private var t

    var body: some View {
        let now = stats.now
        TileShell(spec.size) {
            HStack(spacing: 0) {
                column("CPU", Fmt.percent(now.cpu)) {
                    Sparkline(values: stats.cpuHistory, color: t.signal(.cpu))
                }
                rule
                column("GPU", now.gpu.map(Fmt.percent) ?? "--") {
                    Sparkline(values: stats.gpuHistory, color: t.signal(.gpu))
                }
                rule
                column("MEM", Fmt.percent(now.memory)) {
                    SegMeter(value: now.memory, color: t.signal(.ram), segments: 8)
                }
                rule
                column("TEMP", now.temp.map(degrees) ?? thermalWord(now.thermal)) {
                    if now.temp != nil {
                        Sparkline(values: stats.tempHistory, ceiling: 110, color: t.signal(.temp))
                    } else {
                        SegMeter(value: thermalLevel(now.thermal), color: t.signal(.temp), segments: 8)
                    }
                }
                rule
                if let fan = now.fan {
                    column("FAN", String(Int(fan.rounded()))) {
                        SegMeter(value: now.fanMax > 0 ? fan / now.fanMax : 0, color: t.signal(.down), segments: 8)
                    }
                } else {
                    column("NET", Fmt.shortRate(now.down)) {
                        Sparkline(values: stats.downHistory, ceiling: nil, color: t.signal(.down))
                    }
                }
            }
            .padding(.horizontal, 3 * t.u)
        }
        .help("System monitor")
    }

    private var rule: some View {
        Rectangle().fill(t.faint).frame(width: 1).padding(.vertical, 9 * t.u)
    }

    private func column<Gauge: View>(_ label: String, _ text: String, @ViewBuilder gauge: () -> Gauge) -> some View {
        VStack(alignment: .leading, spacing: 2 * t.u) {
            TileLabel(label)
            Text(text).font(t.mono(12, .bold)).lineLimit(1).minimumScaleFactor(0.65)
            gauge().frame(height: 11 * t.u)
        }
        .padding(.horizontal, 5 * t.u)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + " " + text)
    }
}
