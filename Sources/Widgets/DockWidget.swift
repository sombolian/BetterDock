import Foundation

enum DockWidget: String, Codable, CaseIterable, Identifiable {
    case clock, calendar, weather, battery, media, notes, timer, activity, shortcuts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: "Clock"
        case .calendar: "Calendar"
        case .weather: "Weather"
        case .battery: "Battery"
        case .media: "Now Playing"
        case .notes: "Note"
        case .timer: "Timer"
        case .activity: "Activity"
        case .shortcuts: "Shortcuts"
        }
    }

    /// One line for the gallery.
    var summary: String {
        switch self {
        case .clock: "The time, here and in other cities"
        case .calendar: "The date, the month and your events"
        case .weather: "Now and the next days in your city"
        case .battery: PowerState.hasBattery ? "Charge and time left" : PowerState.noBattery
        case .media: "What plays in Music or Spotify"
        case .notes: "One page to write things down"
        case .timer: "A countdown that rings"
        case .activity: "How busy your Mac is, and with what"
        case .shortcuts: "Your shortcuts, one click away"
        }
    }

    /// False when it would have nothing to show on this Mac.
    var isUseful: Bool { self != .battery || PowerState.hasBattery }
}
