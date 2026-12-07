import AppKit
import CoreAudio
import SwiftUI

// What each tab of the menu bar panel shows.

struct PanelTabView: View {
    let tab: PanelTab

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch tab {
            case .awake: AwakeTab()
            case .mixer: MixerTab()
            case .system: SystemTab()
            case .network: NetworkTab()
            case .disks: DisksTab()
            case .power: PowerTab()
            case .tools: ToolsTab()
            case .controls: ControlsTab()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One switch of the feature list, as a card. It reads and writes the same switch Settings does.
struct FeatureCard: View {
    let id: String
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        if let feature = FeatureCatalog.feature(id) {
            PanelToggle(
                symbol: ToolCatalog.symbols[id] ?? "switch.2", title: feature.title,
                isOn: Binding(get: { feature.isOn() }, set: { feature.set($0) })
            )
            .disabled(feature.locked() || !FeatureCatalog.reachable(feature))
        }
    }
}

// MARK: Keep awake

/// Keep awake as one slider: off at the left, longer to the right, until turned off at the end.
struct AwakeSlider: View {
    @ObservedObject var awake: KeepAwake

    private var index: Int { awake.stopIndex }
    private var title: String { KeepAwake.stopTitle(KeepAwake.stops[index]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Stay awake for").font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                Spacer()
                Text(title).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(awake.on ? PanelStyle.text : PanelStyle.faint)
            }
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz.fill").font(.system(size: 11)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                Slider(
                    value: Binding(get: { Double(index) }, set: { awake.apply(stop: Int($0.rounded())) }),
                    in: 0...Double(KeepAwake.stops.count - 1), step: 1
                ) { Text("Stay awake for") }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(title)
                Image(systemName: "infinity").font(.system(size: 12, weight: .semibold)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
            }
        }
    }
}

struct AwakeTab: View {
    @ObservedObject private var awake = KeepAwake.shared
    @ObservedObject private var prefs = ToolPrefs.shared
    @State private var levels: [CGDirectDisplayID: Double] = [:]

    var body: some View {
        PanelSection(title: "Keep Awake", symbol: "slider.horizontal.3", help: "Keep Awake in Settings", action: { MenuPanel.shared.openSettings(.tools) }) {
            PanelToggle(
                symbol: "cup.and.saucer.fill", title: "Keep the Mac awake", caption: awake.summary,
                isOn: Binding(get: { awake.on }, set: { $0 ? awake.set(minutes: nil) : awake.release() })
            )
            PanelCard { AwakeSlider(awake: awake) }
            FeatureCard(id: "tool.awakeDisplay")
        }
        PanelSection(title: "Displays") {
            ForEach(DisplayControl.screens()) { screen in
                PanelCard {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: screen.builtIn ? "laptopcomputer" : "display").font(.system(size: 12)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                            Text(screen.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text)
                            Spacer()
                            Text(screen.detail).font(PanelStyle.caption).foregroundStyle(PanelStyle.faint)
                        }
                        if let level = levels[screen.id] ?? DisplayControl.brightness(screen.id) {
                            HStack(spacing: 8) {
                                Image(systemName: "sun.min.fill").font(.system(size: 11)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                                Slider(value: Binding(get: { level }, set: { value in
                                    levels[screen.id] = value
                                    DisplayControl.setBrightness(screen.id, value)
                                }), in: 0...1)
                                .controlSize(.small)
                                .accessibilityLabel("Brightness of " + screen.name)
                                Image(systemName: "sun.max.fill").font(.system(size: 12)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                            }
                        } else {
                            Text("Brightness can’t be set").font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                        }
                    }
                }
            }
            PanelRow(symbol: "moon.fill", title: "Sleep the displays now", chevron: false) {
                MenuPanel.shared.run { DisplayControl.sleepDisplays() }
            }
        }
        PanelSection(title: "While the Mac sleeps") {
            FeatureCard(id: "tool.bluetoothSleep")
        }
    }
}

// MARK: Mixer

struct MixerTab: View {
    @ObservedObject private var volumes = AppVolumes.shared
    @ObservedObject private var sound = SoundKeys.shared
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        PanelSection(title: "Volume Mixer", symbol: "slider.horizontal.3", help: "Sound in Settings", action: { MenuPanel.shared.openSettings(.sound) }) {
            if !(prefs.mixer || MenuPanel.shared.plain) {
                FeatureCard(id: "tool.mixer")
            } else if volumes.apps.isEmpty {
                PanelCard { PanelNote(text: "Nothing playing", symbol: "speaker.zzz.fill") }
            } else {
                if let note = volumes.note { PanelNote(text: note, symbol: "exclamationmark.triangle") }
                ForEach(volumes.apps) { app in row(app) }
            }
        }
        let outputs = sound.devices.filter(\.output)
        if !outputs.isEmpty {
            PanelSection(title: "Output") {
                PanelCard(padding: 4) {
                    VStack(spacing: 2) {
                        ForEach(outputs, id: \.id) { device in
                            deviceRow(device.name, chosen: device.id == sound.output, symbol: "hifispeaker.fill") { sound.use(output: device.id) }
                        }
                    }
                }
            }
        }
        PanelSection(title: "Microphone") {
            PanelToggle(
                symbol: sound.micMuted ? "mic.slash.fill" : "mic.fill", title: "Mute the microphone",
                isOn: Binding(get: { sound.micMuted }, set: { _ in sound.toggleMic() })
            )
            .onAppear { sound.read() }
            let inputs = sound.devices.filter(\.input)
            if inputs.count > 1 {
                PanelCard(padding: 4) {
                    VStack(spacing: 2) {
                        ForEach(inputs, id: \.id) { device in
                            deviceRow(device.name, chosen: device.id == sound.input, symbol: "mic.fill") { sound.use(input: device.id) }
                        }
                    }
                }
            }
        }
    }

    private func row(_ app: AppVolumes.App) -> some View {
        let level = volumes.level(app.id)
        let muted = volumes.muted.contains(app.id)
        return PanelCard {
            VStack(spacing: 7) {
                HStack(spacing: 8) {
                    AppIcon(path: app.id, size: 22)
                    Text(app.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                    if !app.playing { Text("quiet").font(PanelStyle.caption).foregroundStyle(PanelStyle.faint) }
                    Spacer(minLength: 4)
                    if level > 1.005 { Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(PanelStyle.warn).accessibilityHidden(true) }
                    Text(muted ? "Muted" : Fmt.percent(level))
                        .font(PanelStyle.number)
                        .foregroundStyle(muted ? PanelStyle.faint : level > 1.005 ? PanelStyle.warn : PanelStyle.text)
                        .frame(minWidth: 40, alignment: .trailing)
                }
                HStack(spacing: 6) {
                    Slider(value: Binding(get: { level }, set: { volumes.setLevel(app.id, $0) }), in: 0...2)
                        .controlSize(.small)
                        .disabled(muted)
                        .accessibilityLabel("Volume of " + app.name)
                        .accessibilityValue(Fmt.percent(level))
                    Button { volumes.setLevel(app.id, 1) } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .medium)).frame(width: 26, height: 24)
                    }
                    .buttonStyle(PanelButtonStyle(compact: true))
                    .disabled(abs(level - 1) < 0.005)
                    .help("Back to 100%")
                    .accessibilityLabel("Set " + app.name + " back to 100%")
                    Button { volumes.toggleMute(app.id) } label: {
                        Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 11, weight: .medium)).frame(width: 26, height: 24)
                    }
                    .buttonStyle(PanelButtonStyle(selected: muted, compact: true, tint: PanelStyle.bad.opacity(0.85)))
                    .help(muted ? "Unmute" : "Mute")
                    .accessibilityLabel((muted ? "Unmute " : "Mute ") + app.name)
                }
            }
        }
    }

    private func deviceRow(_ name: String, chosen: Bool, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(PanelStyle.dim).frame(width: 18).accessibilityHidden(true)
                Text(name).font(PanelStyle.title).lineLimit(1)
                Spacer(minLength: 4)
                if chosen { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(PanelStyle.accent).accessibilityHidden(true) }
            }
            .padding(.horizontal, 8)
            .frame(height: 30)
        }
        .buttonStyle(PanelButtonStyle(compact: true))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: System

struct SystemTab: View {
    @ObservedObject private var stats = SystemStats.shared
    @ObservedObject private var monitor = Monitor.shared

    private func degrees(_ value: Double?) -> String { value.map { String(Int($0.rounded())) + "°" } ?? "–" }

    var body: some View {
        let now = stats.now
        PanelSection(title: "System", symbol: "slider.horizontal.3", help: "Readings and alerts in Settings", action: { MenuPanel.shared.openSettings(.panel) }) {
            HStack(spacing: PanelStyle.gap) {
                PanelStat(title: "Processor", value: degrees(now.temp), symbol: "thermometer.medium", color: (now.temp ?? 0) >= 90 ? PanelStyle.bad : PanelStyle.text)
                PanelStat(title: "Battery", value: degrees(monitor.battery.temperature), symbol: "battery.75percent")
                PanelStat(title: "Fans", value: now.fan.map { String(Int($0.rounded())) + " rpm" } ?? "None", symbol: "fan.fill")
            }
            PanelCard {
                VStack(spacing: 10) {
                    usage("Processor", now.cpu, Fmt.percent(now.cpu), history: stats.cpuHistory)
                    if let gpu = now.gpu { usage("Graphics", gpu, Fmt.percent(gpu), history: stats.gpuHistory) }
                    usage("Memory", now.memory, Fmt.bytes(Double(now.memUsed)) + " of " + Fmt.bytes(Double(now.memTotal)), history: nil)
                }
            }
            PanelCard {
                VStack(spacing: 7) {
                    PanelLine(title: "Memory pressure", value: monitor.pressure >= 4 ? "Critical" : monitor.pressure >= 2 ? "High" : "Normal", color: monitor.pressure >= 4 ? PanelStyle.bad : monitor.pressure >= 2 ? PanelStyle.warn : PanelStyle.good)
                    PanelLine(title: "Running for", value: Monitor.duration(Date().timeIntervalSince(monitor.startedAt)))
                    PanelLine(title: "Heat", value: now.thermal == .nominal ? "Normal" : now.thermal == .fair ? "Warm" : now.thermal == .serious ? "Hot" : "Too hot", color: now.thermal == .nominal ? PanelStyle.text : PanelStyle.warn)
                }
            }
        }
        if !now.topCPU.isEmpty {
            PanelSection(title: "Using the most processor") {
                PanelCard { VStack(spacing: 7) { ForEach(now.topCPU) { load($0, Fmt.percent($0.value)) } } }
            }
        }
        if !now.topMemory.isEmpty {
            PanelSection(title: "Using the most memory") {
                PanelCard { VStack(spacing: 7) { ForEach(now.topMemory) { load($0, Fmt.bytes($0.value)) } } }
            }
        }
        PanelRow(symbol: "list.bullet.rectangle.fill", title: "Processes") { MenuPanel.shared.show(page: .processes) }
    }

    private func usage(_ title: String, _ value: Double, _ text: String, history: [Double]?) -> some View {
        VStack(spacing: 5) {
            HStack(alignment: .lastTextBaseline) {
                Text(title).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                Spacer(minLength: 8)
                if let history, history.count > 1 { PanelSpark(values: history, color: PanelStyle.level(value), top: 1).frame(width: 70, height: 16) }
                Text(text).font(PanelStyle.number).foregroundStyle(PanelStyle.text).frame(minWidth: 40, alignment: .trailing)
            }
            PanelMeter(value: value)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(text)
    }

    private func load(_ app: AppLoad, _ text: String) -> some View {
        HStack(spacing: 8) {
            AppIcon(path: app.path, size: 18)
            Text(app.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
            Spacer(minLength: 8)
            Text(text).font(PanelStyle.number).foregroundStyle(PanelStyle.dim)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityValue(text)
    }
}

// MARK: Network

struct NetworkTab: View {
    @ObservedObject private var stats = SystemStats.shared
    @ObservedObject private var monitor = Monitor.shared

    var body: some View {
        let now = stats.now
        PanelSection(title: "Network", symbol: "slider.horizontal.3", help: "Readings in Settings", action: { MenuPanel.shared.openSettings(.panel) }) {
            HStack(spacing: PanelStyle.gap) {
                flow("Download", "arrow.down", now.down, stats.downHistory, PanelStyle.good)
                flow("Upload", "arrow.up", now.up, stats.upHistory, PanelStyle.accent)
            }
            PanelCard {
                PanelLine(title: "This Mac on the network", value: monitor.address ?? "Not connected")
            }
        }
        PanelSection(title: "Speed test") {
            PanelCard {
                VStack(alignment: .leading, spacing: 8) {
                    if let speed = monitor.speed {
                        PanelLine(title: "Download", value: Monitor.megabits(speed.down))
                        PanelLine(title: "Upload", value: Monitor.megabits(speed.up))
                    }
                    if let note = monitor.speedNote { PanelNote(text: note, symbol: "exclamationmark.triangle") }
                    Button { monitor.testSpeed() } label: {
                        HStack(spacing: 6) {
                            if monitor.testing { ProgressView().controlSize(.small) }
                            Text(monitor.testing ? "Measuring…" : monitor.speed == nil ? "Measure the connection" : "Measure again")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                    }
                    .buttonStyle(PanelButtonStyle())
                    .disabled(monitor.testing)
                }
            }
        }
        PanelRow(symbol: "point.3.connected.trianglepath.dotted", title: "Ports") { MenuPanel.shared.show(page: .ports) }
    }

    private func flow(_ title: String, _ symbol: String, _ value: Double, _ history: [Double], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(color).accessibilityHidden(true)
                Text(title).font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
            }
            Text(Fmt.rate(value)).font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(PanelStyle.text).lineLimit(1).minimumScaleFactor(0.7)
            PanelSpark(values: history, color: color).frame(height: 26)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: PanelStyle.radius, style: .continuous).fill(PanelStyle.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Fmt.rate(value))
    }
}

// MARK: Disks

struct DisksTab: View {
    @ObservedObject private var monitor = Monitor.shared
    @ObservedObject private var images = DiskImages.shared

    var body: some View {
        PanelSection(title: "Disks", symbol: "slider.horizontal.3", help: "Alerts in Settings", action: { MenuPanel.shared.openSettings(.panel) }) {
            if monitor.volumes.isEmpty { PanelCard { PanelNote(text: "Reading the disks…") } }
            ForEach(monitor.volumes) { volume in
                PanelCard {
                    VStack(spacing: 7) {
                        HStack(spacing: 8) {
                            Image(systemName: volume.inside ? "internaldrive.fill" : "externaldrive.fill").font(.system(size: 13)).foregroundStyle(PanelStyle.dim).accessibilityHidden(true)
                            Text(volume.name).font(PanelStyle.title).foregroundStyle(PanelStyle.text).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(DiskSize.text(volume.free) + " free").font(PanelStyle.number).foregroundStyle(PanelStyle.text)
                            if volume.ejectable {
                                Button { monitor.eject(volume) } label: {
                                    Image(systemName: "eject.fill").font(.system(size: 10, weight: .medium)).frame(width: 24, height: 22)
                                }
                                .buttonStyle(PanelButtonStyle(compact: true))
                                .help("Eject " + volume.name)
                                .accessibilityLabel("Eject " + volume.name)
                            }
                        }
                        PanelMeter(value: volume.used)
                        HStack {
                            Text(Fmt.percent(volume.used) + " used").font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                            Spacer()
                            Text("of " + DiskSize.text(volume.total)).font(PanelStyle.caption).foregroundStyle(PanelStyle.faint)
                        }
                    }
                }
            }
        }
        PanelSection(title: "Make room") {
            PanelRow(symbol: "sparkles", title: "Cleaner") { MenuPanel.shared.show(page: .cleaner) }
            PanelRow(symbol: "trash.square.fill", title: "Uninstaller") { MenuPanel.shared.show(page: .uninstaller) }
            PanelRow(symbol: "shippingbox.fill", title: "Disk Images", caption: images.images.isEmpty ? "None in Downloads" : String(images.images.count) + " in Downloads") { MenuPanel.shared.show(page: .images) }
        }
    }
}

// MARK: Power

struct PowerTab: View {
    @ObservedObject private var stats = SystemStats.shared
    @ObservedObject private var monitor = Monitor.shared

    var body: some View {
        let now = stats.now
        let info = monitor.battery
        PanelSection(title: "Power", symbol: "slider.horizontal.3", help: "Alerts in Settings", action: { MenuPanel.shared.openSettings(.panel) }) {
            if let level = now.battery {
                PanelCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.percent(level)).font(PanelStyle.big).foregroundStyle(PanelStyle.text)
                            Text(now.charging ? "Charging" : now.plugged ? "Plugged in, not charging" : "On battery").font(PanelStyle.caption).foregroundStyle(PanelStyle.dim)
                            Spacer()
                            if let minutes = info.minutesLeft {
                                Text(Monitor.duration(Double(minutes) * 60) + (now.charging ? " until full" : " left")).font(PanelStyle.number).foregroundStyle(PanelStyle.dim)
                            }
                        }
                        PanelMeter(value: level, color: level <= 0.1 ? PanelStyle.bad : level <= 0.2 ? PanelStyle.warn : PanelStyle.good, height: 7)
                    }
                    .accessibilityElement(children: .combine)
                }
                PanelCard {
                    VStack(spacing: 7) {
                        if let health = info.health { PanelLine(title: "Battery health", value: Fmt.percent(health), color: health < 0.8 ? PanelStyle.warn : PanelStyle.text) }
                        if let cycles = info.cycles { PanelLine(title: "Charge cycles", value: String(cycles)) }
                        if let temp = info.temperature { PanelLine(title: "Battery temperature", value: String(format: "%.1f°", temp)) }
                        if let watts = info.watts, abs(watts) > 0.05 { PanelLine(title: watts > 0 ? "Charging at" : "Using", value: String(format: "%.1f W", abs(watts))) }
                    }
                }
                PanelRow(symbol: "leaf.fill", title: "Turn on Low Power Mode", chevron: false) { Hardware.turnOnLowPower() }
            } else {
                PanelCard { PanelNote(text: "No battery", symbol: "powerplug.fill") }
            }
        }
        if !monitor.accessories.isEmpty {
            PanelSection(title: "Connected devices") {
                PanelCard {
                    VStack(spacing: 9) {
                        ForEach(monitor.accessories) { device in
                            VStack(spacing: 5) {
                                PanelLine(title: device.name, value: String(device.percent) + "%", color: device.percent <= 15 ? PanelStyle.bad : PanelStyle.text)
                                PanelMeter(value: Double(device.percent) / 100, color: device.percent <= 15 ? PanelStyle.bad : device.percent <= 30 ? PanelStyle.warn : PanelStyle.good)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: Tools

struct ToolsTab: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @ObservedObject private var awake = KeepAwake.shared
    @ObservedObject private var sound = SoundKeys.shared

    var body: some View {
        ForEach(ToolBox.groups, id: \.self) { group in
            PanelSection(title: group, symbol: group == ToolBox.groups[0] ? "slider.horizontal.3" : nil, help: "Tools in Settings", action: { MenuPanel.shared.openSettings(.tools) }) {
                // Keep Awake and the sound keys have tabs of their own; here they would be said twice.
                ForEach(ToolBox.all.filter { $0.group == group && !["awake", "mic", "output"].contains($0.id) }) { tool in
                    PanelRow(
                        symbol: tool.symbol, title: tool.title,
                        hint: tool.key.map { ToolKeys.display($0) } ?? "",
                        on: (tool.id == "awake" && awake.on) || (tool.id == "mic" && sound.micMuted),
                        chevron: tool.page != nil
                    ) {
                        if let page = tool.page { MenuPanel.shared.page = page } else { MenuPanel.shared.run { tool.run() } }
                    }
                }
            }
        }
    }
}

// MARK: Controls

struct ControlsTab: View {
    @ObservedObject private var prefs = ToolPrefs.shared
    @AppStorage("panel.closedGroups") private var closed = "tool.mouse,tool.keyboard,tool.files,tool.sound,tool.energy,tool.keys"

    var body: some View {
        if InputTweaks.shared.waitingForPermission {
            PanelRow(symbol: "hand.raised.fill", title: "Allow Accessibility") { MenuPanel.shared.openSettings(.permissions) }
        }
        ForEach(ToolCatalog.controls) { group in
            ControlGroup(group: group, shut: ToolPrefs.list(closed).contains(group.id)) { toggle(group.id) }
        }
        PanelRow(symbol: "switch.2", title: "Every switch of Perch") { MenuPanel.shared.openSettings(.features) }
    }

    private func toggle(_ id: String) {
        var list = Set(ToolPrefs.list(closed))
        if list.contains(id) { list.remove(id) } else { list.insert(id) }
        closed = list.sorted().joined(separator: ",")
    }
}

/// One group of switches under a title that opens and closes it and counts what is on.
private struct ControlGroup: View {
    let group: FeatureGroup
    let shut: Bool
    let flip: () -> Void
    @ObservedObject private var prefs = ToolPrefs.shared

    var body: some View {
        let on: Int = group.switches.filter { $0.isOn() }.count
        let count: String = "\(on)/\(group.switches.count)"
        let spoken: String = "\(on) of \(group.switches.count) on, \(shut ? "closed" : "open")"
        VStack(alignment: .leading, spacing: PanelStyle.gap) {
            Button(action: flip) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(shut ? 0 : 90))
                        .accessibilityHidden(true)
                    Text(group.title.uppercased()).font(PanelStyle.label).tracking(0.7)
                    Spacer()
                    Text(count)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(on > 0 ? PanelStyle.accent : PanelStyle.faint)
                }
                .foregroundStyle(PanelStyle.dim)
                .padding(.horizontal, 6)
                .frame(height: 26)
            }
            .buttonStyle(PanelButtonStyle(compact: true))
            .accessibilityLabel(group.title)
            .accessibilityValue(spoken)
            if !shut {
                ForEach(group.switches) { feature in FeatureCard(id: feature.id) }
            }
        }
    }
}
