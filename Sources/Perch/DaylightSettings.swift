import AppKit
import SwiftUI

// Settings, Daylight: the switch, a live preview, the ranges and their editor, the readout in the
// menu bar, the notice at the end, and the links and names other apps can use.

struct DaylightPane: View {
    @ObservedObject private var daylight = Daylight.shared
    @ObservedObject private var store = LayoutStore.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var selected: String?
    @State private var shortcuts: [String] = []

    var body: some View {
        SettingsForm {
            SettingsSection {
                ToggleRow(title: "Daylight", isOn: $daylight.settings.enabled)
                    .help("Turn Daylight on or off everywhere")
            }
            SettingsSection("Preview") {
                preview
            }
            SettingsSection {
                PickerRow("Show", selection: $daylight.settings.remaining) {
                    Text("Remaining").tag(true)
                    Text("Elapsed").tag(false)
                }
                .help("Show the time left or the time done")
            }
            SettingsSection("Ranges") {
                ForEach(daylight.settings.ranges) { range in
                    rangeRow(range)
                }
                HStack {
                    Button("Add Range") { add() }
                        .help("Add a range of hours")
                    Spacer(minLength: 0)
                }
            }
            if let id = selected, daylight.settings.ranges.contains(where: { $0.id == id }) {
                editor(id)
            }
            SettingsSection("Menu bar") {
                ToggleRow(title: "Readout in the menu bar", isOn: $daylight.settings.menuBar)
                    .help("Show the progress in the menu bar")
                LabeledContent {
                    stylePicker
                } label: {
                    Text("Style")
                }
                ToggleRow(title: "Graphic", isOn: $daylight.settings.menuGraphic)
                    .help("Draw the chosen style in the menu bar")
                PickerRow("Text", selection: $daylight.settings.menuText) {
                    Text("None").tag(DaylightText.none)
                    Text("Percentage").tag(DaylightText.percent)
                    Text("Time").tag(DaylightText.time)
                    Text("Minutes").tag(DaylightText.minutes)
                }
                .help("The words beside the drawing")
                ToggleRow(title: "Show while idle", isOn: $daylight.settings.showWhileIdle)
                    .help("Keep the item in the menu bar between ranges")
            }
            SettingsSection("When a range ends") {
                ToggleRow(title: "Notice when a range ends", isOn: $daylight.settings.noticeAtEnd)
                    .help("Show a notice at the notch when a range ends")
            }
            SettingsSection("Automation") {
                automation
            }
        }
        .onAppear {
            if selected == nil { selected = daylight.settings.ranges.first?.id }
        }
        .task {
            // Listing the shortcuts starts a process, so it runs off the main thread, once.
            guard shortcuts.isEmpty else { return }
            shortcuts = await Task.detached(priority: .utility) { ShortcutsRunner.list() }.value
        }
    }

    // MARK: Preview

    private var preview: some View {
        let look = DaylightBar.readout(daylight.settings, daylight.now)
        return HStack(spacing: 18) {
            DaylightTile(spec: TileSpec(.daylight, .medium))
                .environment(\.tile, TileStyle(h: 56, look: store.look, preview: true))
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            // The readout as the menu bar would show it.
            HStack(spacing: 4) {
                if let image = look.image {
                    Image(nsImage: image).renderingMode(.template)
                }
                if !look.text.isEmpty {
                    Text(look.text).font(.system(size: 11, weight: .medium)).monospacedDigit()
                }
            }
            .foregroundStyle(Film.ink)
            .opacity(daylight.now == nil ? 0.45 : 1)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .filmPane(Film.well, radius: Film.Radius.s)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Menu bar readout: " + DaylightBar.summary(daylight))
            .help(DaylightBar.summary(daylight))
        }
        .padding(.vertical, 4)
    }

    // MARK: Ranges

    /// A range by its id, safe to use after the list changes under it.
    private func binding(_ id: String) -> Binding<DayRange> {
        Binding(
            get: { daylight.settings.ranges.first { $0.id == id } ?? DayRange(id: id) },
            set: { range in
                if let index = daylight.settings.ranges.firstIndex(where: { $0.id == id }) { daylight.settings.ranges[index] = range }
            }
        )
    }

    private func rangeRow(_ range: DayRange) -> some View {
        let ranges = daylight.settings.ranges
        let name = range.name.isEmpty ? "Untitled" : range.name
        return HStack(spacing: 10) {
            Toggle(name, isOn: binding(range.id).enabled)
                .labelsHidden()
                .help(range.enabled ? "Turn " + name + " off" : "Turn " + name + " on")
            Button {
                selected = selected == range.id ? nil : range.id
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                        Text(summary(range)).font(.system(size: 11.5)).foregroundStyle(Film.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: selected == range.id ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Film.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel((selected == range.id ? "Close the editor of " : "Edit ") + name)
            .help(selected == range.id ? "Close the editor" : "Edit " + name)
            iconButton("arrow.up", "Move " + name + " up") { move(range.id, by: -1) }
                .disabled(ranges.first?.id == range.id)
            iconButton("arrow.down", "Move " + name + " down") { move(range.id, by: 1) }
                .disabled(ranges.last?.id == range.id)
        }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(PaneIconStyle())
        .accessibilityLabel(label)
        .help(label)
    }

    /// "09:00 – 17:00, every day", or the days it is on.
    private func summary(_ range: DayRange) -> String {
        func hours(_ span: DaySpan) -> String { DaylightFormat.clock(span.start) + " – " + DaylightFormat.clock(span.end) }
        if range.sameEveryDay { return range.everyDay.on ? hours(range.everyDay) + ", every day" : "Off" }
        let days = Weekday.week().filter { range.perDay[$0.rawValue]?.on == true }
        guard let first = days.first.flatMap({ range.perDay[$0.rawValue] }) else { return "No days" }
        let names = days.map { Calendar.current.shortWeekdaySymbols[$0.rawValue - 1] }.joined(separator: ", ")
        let same = days.allSatisfy { range.perDay[$0.rawValue]?.start == first.start && range.perDay[$0.rawValue]?.end == first.end }
        return names + (same ? " · " + hours(first) : "")
    }

    private func add() {
        var range = DayRange(name: daylight.settings.ranges.isEmpty ? "Workday" : "Range " + String(daylight.settings.ranges.count + 1))
        range.everyDay = DaySpan(start: ClockTime(hour: 9, minute: 0), end: ClockTime(hour: 17, minute: 0))
        daylight.settings.ranges.append(range)
        selected = range.id
    }

    private func move(_ id: String, by step: Int) {
        var ranges = daylight.settings.ranges
        guard let index = ranges.firstIndex(where: { $0.id == id }), ranges.indices.contains(index + step) else { return }
        ranges.swapAt(index, index + step)
        daylight.settings.ranges = ranges
    }

    private func remove(_ id: String) {
        daylight.settings.ranges.removeAll { $0.id == id }
        if selected == id { selected = daylight.settings.ranges.first?.id }
    }

    // MARK: Editor

    @ViewBuilder
    private func editor(_ id: String) -> some View {
        let range = binding(id)
        let value = range.wrappedValue
        SettingsSection(value.name.isEmpty ? "Untitled" : value.name, note: overlaps(id)) {
            TextField("Name", text: range.name, prompt: Text("Workday"))
                .textFieldStyle(PaneFieldStyle())
                .accessibilityLabel("Name of the range")
                .help("Name of the range")
            ToggleRow(title: "Same time every day", isOn: Binding(
                get: { value.sameEveryDay },
                set: { same in
                    var changed = range.wrappedValue
                    if !same {
                        // Each day starts from the shared hours.
                        for day in Weekday.allCases where changed.perDay[day.rawValue] == nil {
                            changed.perDay[day.rawValue] = changed.everyDay
                        }
                    }
                    changed.sameEveryDay = same
                    range.wrappedValue = changed
                }
            ))
            .help("Use one set of hours for every day, or set each day")
            if value.sameEveryDay {
                spanRow("Hours", span: range.everyDay, checkbox: false)
            } else {
                ForEach(Weekday.week()) { day in
                    spanRow(day.title, span: dayBinding(range, day), checkbox: true)
                }
            }
            PickerRow("When it ends, run shortcut", selection: range.shortcutAtEnd) {
                Text("None").tag("")
                ForEach(shortcutNames(keeping: value.shortcutAtEnd), id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .help("A shortcut from the Shortcuts app to run when this range ends")
            HStack {
                Spacer(minLength: 0)
                Button("Remove Range", role: .destructive) { remove(id) }
                    .help("Remove " + (value.name.isEmpty ? "this range" : value.name))
            }
        }
    }

    private func dayBinding(_ range: Binding<DayRange>, _ day: Weekday) -> Binding<DaySpan> {
        Binding(
            get: {
                range.wrappedValue.perDay[day.rawValue]
                    ?? DaySpan(on: false, start: range.wrappedValue.everyDay.start, end: range.wrappedValue.everyDay.end)
            },
            set: { range.wrappedValue.perDay[day.rawValue] = $0 }
        )
    }

    private func spanRow(_ title: String, span: Binding<DaySpan>, checkbox: Bool) -> some View {
        let value = span.wrappedValue
        return LabeledContent {
            HStack(spacing: 8) {
                timePicker(span.start, label: title + ", start")
                Text("to").foregroundStyle(Film.secondary)
                timePicker(span.end, label: title + ", end")
            }
            .disabled(!value.on)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                if checkbox {
                    Toggle(title, isOn: span.on)
                        .toggleStyle(PaneCheckStyle())
                        .help(value.on ? "Turn " + title + " off" : "Turn " + title + " on")
                } else {
                    Text(title)
                }
                if value.on, let note = Self.nextDay(value) {
                    Text(note).settingsCaption()
                }
            }
        }
    }

    /// "Ends the next day at 02:00." when the end is at or before the start.
    @MainActor
    static func nextDay(_ span: DaySpan) -> String? {
        if span.end == span.start { return "Runs a full day." }
        return span.end < span.start ? "Ends the next day at " + DaylightFormat.clock(span.end) + "." : nil
    }

    /// A field for hours and minutes, in the time format chosen in Settings, Widgets.
    private func timePicker(_ time: Binding<ClockTime>, label: String) -> some View {
        let picker = DatePicker(label, selection: Binding(
            get: {
                Calendar.current.date(bySettingHour: time.wrappedValue.hour, minute: time.wrappedValue.minute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                time.wrappedValue = ClockTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }
        ), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.field)
            .fixedSize()
            .accessibilityLabel(label)
            .help(label)
        return Group {
            switch prefs.clockFormat {
            case .system: picker
            case .twentyFour: picker.environment(\.locale, Locale(identifier: "en_GB"))
            case .twelve: picker.environment(\.locale, Locale(identifier: "en_US"))
            }
        }
    }

    /// The shortcuts on this Mac, with the chosen one kept even when it is gone from the list.
    private func shortcutNames(keeping chosen: String) -> [String] {
        chosen.isEmpty || shortcuts.contains(chosen) ? shortcuts : [chosen] + shortcuts
    }

    /// A warning when this range runs at the same time as another on some day of the week.
    private func overlaps(_ id: String) -> String? {
        let ranges = daylight.settings.ranges.filter(\.enabled)
        guard let mine = ranges.first(where: { $0.id == id }) else { return nil }
        let calendar = Calendar.current
        let week = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let own = Daylight.occurrences(of: [mine], around: week, days: 0...6, calendar: calendar)
        var found: [String] = []
        for other in ranges where other.id != id {
            let theirs = Daylight.occurrences(of: [other], around: week, days: -1...7, calendar: calendar)
            var days = Set<Int>()
            for a in own {
                for b in theirs where a.start < b.end && b.start < a.end {
                    days.insert(calendar.component(.weekday, from: max(a.start, b.start)))
                }
            }
            guard !days.isEmpty else { continue }
            let names = Weekday.week().filter { days.contains($0.rawValue) }.map { calendar.shortWeekdaySymbols[$0.rawValue - 1] }
            found.append((other.name.isEmpty ? "Untitled" : other.name) + " on " + names.joined(separator: ", "))
        }
        guard !found.isEmpty else { return nil }
        return "Overlaps " + found.joined(separator: "; ") + ". The one that started last is shown."
    }

    // MARK: Menu bar styles

    private var stylePicker: some View {
        HStack(spacing: 4) {
            ForEach(DaylightStyle.allCases, id: \.self) { style in
                let chosen = daylight.settings.menuStyle == style
                Button {
                    daylight.settings.menuStyle = style
                } label: {
                    Image(nsImage: DaylightGlyph.image(style, fill: 0.63, segments: 8))
                        .renderingMode(.template)
                        .foregroundStyle(chosen ? Film.ink : Film.secondary)
                        .frame(width: 44, height: 26)
                        .background(chosen ? Film.selected : Color.clear, in: Film.shape(Film.Radius.s))
                        .overlay(Film.shape(Film.Radius.s).strokeBorder(chosen ? Film.strong : Color.clear, lineWidth: 1))
                        .contentShape(Film.shape(Film.Radius.s))
                        .animation(Film.ease, value: chosen)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(DaylightGlyph.title(style))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .help(DaylightGlyph.title(style))
            }
        }
    }

    // MARK: Automation

    private var automation: some View {
        let sample = daylight.settings.ranges.first?.name ?? "Workday"
        let name = sample.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Workday"
        let rows: [(String, String)] = [
            ("perch://daylight/on?range=" + name, "Turns a range on"),
            ("perch://daylight/off?range=" + name, "Turns a range off"),
            ("perch://daylight/set?range=" + name + "&days=mon,tue,wed&start=09:00&end=17:30", "Sets its hours on those days, or days=all"),
            ("perch://daylight/add?name=Study&start=19:00&end=21:00", "Adds a range for today only"),
            (Daylight.endedName, "Distributed notification when a range ends, with its name, id and end"),
            ("~/Library/Application Support/Perch/daylight.json", "Progress now, for Get File in Shortcuts"),
        ]
        return ForEach(rows.indices, id: \.self) { index in
            let row = rows[index]
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.0)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(2)
                    Text(row.1).settingsCaption()
                }
                Spacer(minLength: 6)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(row.0, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc").frame(width: 22, height: 22)
                }
                .buttonStyle(PaneIconStyle())
                .accessibilityLabel("Copy " + row.1.lowercased())
                .help("Copy")
            }
        }
    }
}
