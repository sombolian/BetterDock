import Foundation

enum DockWidget: String, Codable, CaseIterable, Identifiable {
    case live, media, clock, controls, calendar, weather, battery, timer, notes, activity, shortcuts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: "Live"
        case .clock: "Clock"
        case .calendar: "Calendar"
        case .weather: "Weather"
        case .battery: "Battery"
        case .media: "Now Playing"
        case .notes: "Note"
        case .timer: "Timer"
        case .activity: "Activity"
        case .shortcuts: "Shortcuts"
        case .controls: "Controls"
        }
    }

    /// Where there is only room for a symbol.
    var symbol: String {
        switch self {
        case .live: "capsule.portrait.fill"
        case .clock: "clock"
        case .calendar: "calendar"
        case .weather: "cloud.sun"
        case .battery: "battery.75percent"
        case .media: "music.note"
        case .notes: "square.and.pencil"
        case .timer: "timer"
        case .activity: "waveform.path.ecg"
        case .shortcuts: "square.stack.3d.up"
        case .controls: "switch.2"
        }
    }

    /// One line for the gallery.
    var summary: String {
        switch self {
        case .live: "Music, time and what just happened"
        case .clock: "Time and date, and other cities"
        case .calendar: "This week, the month and your events"
        case .weather: "Now and the next days in your city"
        case .battery: PowerState.hasBattery ? "Charge and time left" : PowerState.noBattery
        case .media: "Pause and skip in Music or Spotify"
        case .notes: "One page to write things down"
        case .timer: "A countdown that rings"
        case .activity: "How busy your Mac is, and with what"
        case .shortcuts: "Four shortcuts, one click away"
        case .controls: "Four switches, one click each"
        }
    }

    /// False when it would have nothing to show on this Mac.
    var isUseful: Bool { self != .battery || PowerState.hasBattery }
}
