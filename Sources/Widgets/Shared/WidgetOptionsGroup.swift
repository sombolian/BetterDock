import SwiftUI

/// The settings of one widget, and the way to remove it.
struct WidgetOptionsGroup: View {
    var widget: DockWidget
    /// nil where it can't be taken out.
    var remove: (() -> Void)?
    @ObservedObject private var options = WidgetOptions.shared

    var body: some View {
        SettingsGroup(widget.title, footer: footer) {
            switch widget {
            case .live:
                ToggleRow("Show what happens", $options.showsMoments, detail: "A short animation, then back to what the card showed before")
                if options.showsMoments {
                    ChoiceRow("Where", $options.growsForMoments, [(false, "In the card"), (true, "Grown out of the Dock")])
                    MomentGallery(options: options)
                }
                SettingsDivider()
                MediaOptions()
            case .clock: ClockOptions(options: options)
            case .calendar: CalendarOptions()
            case .weather: WeatherOptions(options: options)
            case .media: MediaOptions()
            case .timer:
                ChoiceRow("Sound", Binding(get: { options.timerSound }, set: { options.timerSound = $0; TimerCenter.shared.play($0) }),
                          [("", "None")] + TimerCenter.sounds.map { ($0, $0) })
                SettingsDivider()
            case .activity:
                ChoiceRow("Shows", $options.activityFace, [(.cpu, "CPU"), (.memory, "Memory")])
                if remove != nil { SettingsDivider() }
            case .shortcuts: ShortcutsOptions(options: options)
            case .controls:
                ForEach(0..<4, id: \.self) { index in
                    ChoiceRow(["First key", "Second key", "Third key", "Fourth key"][index],
                              Binding(get: { options.controls[index] }, set: { options.setControl($0, at: index) }), CardControl.allCases.map { ($0, $0.title) })
                    if remove != nil || index < 3 { SettingsDivider() }
                }
            case .battery, .notes: EmptyView()
            }
            if let remove { ActionRow("Take it out of the Dock", button: "Remove", action: remove) }
        }
    }

    private var footer: String? {
        switch widget {
        case .live where options.showsMoments: "Click one to see it in the Dock."
        case .weather: "\(OpenMeteo.credit). Only the city’s position is sent."
        case .media: "Covers come from Music itself, or from Spotify’s server."
        case .notes: "The note is a file on this Mac. It’s still there when you add the widget again."
        default: nil
        }
    }
}

private struct ClockOptions: View {
    @ObservedObject var options: WidgetOptions

    var body: some View {
        ChoiceRow("Shows", $options.hasHands, [(false, "Digits"), (true, "Dial")])
        SettingsDivider()
        if options.hasHands {
            ToggleRow("Second hand", $options.hasSecondHand)
            SettingsDivider()
        }
        SettingsRow("Other cities") { AddCityMenu(zones: $options.zones) }
        ForEach(options.zones, id: \.self) { zone in
            SettingsRow(TimeZone(identifier: zone).map { ClockText.city($0) } ?? zone) {
                Button { options.zones.removeAll { $0 == zone } } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Remove")
            }
        }
        SettingsDivider()
    }
}

private struct CalendarOptions: View {
    @StateObject private var agenda = Agenda()

    var body: some View {
        switch agenda.access {
        case .allowed: EmptyView()
        case .unasked: SettingsRow("Your events", detail: Agenda.reason) { Button("Show…") { agenda.allow() }.systemGlassButton() }
        case .refused: SettingsRow("Your events", detail: Agenda.refusal) { Button("Open Settings…") { NSWorkspace.shared.open(.privacy("Calendars")) }.systemGlassButton() }
        }
        if agenda.access != .allowed { SettingsDivider() }
    }
}

private struct WeatherOptions: View {
    @ObservedObject var options: WidgetOptions
    @State private var isChoosing = false

    var body: some View {
        SettingsRow("City") {
            if let place = options.place {
                if !isChoosing { Text(place.name).font(.system(size: 13)).foregroundStyle(.secondary) }
                Button(isChoosing ? "Cancel" : "Change…") { isChoosing.toggle() }.systemGlassButton()
            }
        }
        // Without a city there is nothing to show, so it asks right away.
        if isChoosing || options.place == nil {
            CitySearch { options.place = $0; isChoosing = false }.padding(.horizontal, 16).padding(.bottom, 10)
        }
        SettingsDivider()
        ChoiceRow("Temperature", $options.usesFahrenheit, [(false, "Celsius"), (true, "Fahrenheit")])
        SettingsDivider()
    }
}

private struct MediaOptions: View {
    @ObservedObject private var media = NowPlaying.shared

    var body: some View {
        if let player = media.target {
            switch media.access {
            case .unasked:
                SettingsRow("Pause, skip and covers", detail: MediaPanel.reason(player)) { Button("Allow…") { media.allow() }.systemGlassButton() }
                SettingsDivider()
            case .denied:
                SettingsRow("Pause, skip and covers", detail: MediaPanel.refusal(player)) {
                    Button("Open Settings…") { NSWorkspace.shared.open(.privacy("Automation")) }.systemGlassButton()
                }
                SettingsDivider()
            case .granted, .gone: EmptyView()
            }
        }
    }
}

private struct ShortcutsOptions: View {
    @ObservedObject var options: WidgetOptions
    @ObservedObject private var library = ShortcutsLibrary.shared

    var body: some View {
        SettingsRow("Show") {
            Menu(options.shortcuts.isEmpty ? "All" : "\(options.shortcuts.count) chosen") {
                Toggle("All", isOn: Binding(get: { options.shortcuts.isEmpty }, set: { _ in options.shortcuts = [] }))
                Divider()
                ForEach(library.names ?? [], id: \.self) { name in
                    Toggle(name, isOn: Binding(get: { options.shortcuts.contains(name) }, set: { on in
                        if on { options.shortcuts.append(name) } else { options.shortcuts.removeAll { $0 == name } }
                    }))
                }
            }
            .systemGlassButton().fixedSize()
        }
        .onAppear { library.load() }
        SettingsDivider()
    }
}
