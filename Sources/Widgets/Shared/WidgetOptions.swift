import Combine
import Foundation

/// What the user chose for single widgets, saved as "widget.<name>".
final class WidgetOptions: ObservableObject {
    static let shared = WidgetOptions()

    @Published var isDigital: Bool { didSet { store.set(isDigital, forKey: "widget.digital") } }
    @Published var hasSecondHand: Bool { didSet { store.set(hasSecondHand, forKey: "widget.secondHand") } }
    /// Time zone identifiers of the world clocks.
    @Published var zones: [String] { didSet { store.set(zones, forKey: "widget.zones") } }
    @Published var place: WeatherPlace? { didSet { store.set(place.flatMap { try? JSONEncoder().encode($0) }, forKey: "widget.place") } }
    @Published var usesFahrenheit: Bool { didSet { store.set(usesFahrenheit, forKey: "widget.fahrenheit") } }
    @Published var timerMinutes: Int { didSet { store.set(timerMinutes, forKey: "widget.timerMinutes") } }
    /// Name of a system sound. Empty for none.
    @Published var timerSound: String { didSet { store.set(timerSound, forKey: "widget.timerSound") } }
    @Published var activityFace: ActivityFace { didSet { store.set(activityFace.rawValue, forKey: "widget.activityFace") } }
    /// Names of the shortcuts to show. Empty for all.
    @Published var shortcuts: [String] { didSet { store.set(shortcuts, forKey: "widget.favorites") } }

    let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        isDigital = store.bool(forKey: "widget.digital")
        hasSecondHand = store.bool(forKey: "widget.secondHand")
        // Version 1 had one extra clock.
        zones = store.stringArray(forKey: "widget.zones") ?? store.string(forKey: "widget.zone").map { [$0] } ?? []
        place = store.data(forKey: "widget.place").flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) }
        usesFahrenheit = store.object(forKey: "widget.fahrenheit") as? Bool ?? (Locale.current.measurementSystem == .us)
        timerMinutes = min(Countdown.longest, max(1, store.object(forKey: "widget.timerMinutes") as? Int ?? 25))
        // Version 1 only knew on and off.
        timerSound = store.string(forKey: "widget.timerSound").flatMap { ["0", "1"].contains($0) ? nil : $0 }
            ?? (store.object(forKey: "widget.timerSound") as? Bool == false ? "" : "Glass")
        activityFace = store.string(forKey: "widget.activityFace").flatMap(ActivityFace.init) ?? .cpu
        shortcuts = store.stringArray(forKey: "widget.favorites") ?? []
    }
}

enum ActivityFace: String { case cpu, memory }
