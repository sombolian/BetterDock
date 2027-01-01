import Combine
import Foundation

/// What the user chose for single widgets, saved as "widget.<name>".
final class WidgetOptions: ObservableObject {
    static let shared = WidgetOptions()

    /// A dial instead of digits.
    @Published var hasHands: Bool { didSet { store.set(hasHands, forKey: "widget.hands") } }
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
    /// The live card shows what has just happened.
    @Published var showsMoments: Bool { didSet { store.set(showsMoments, forKey: "widget.news") } }
    /// In a shape that grows out of the bar, instead of in the card itself.
    @Published var growsForMoments: Bool { didSet { store.set(growsForMoments, forKey: "widget.moments.grow") } }
    /// Those the user doesn't want to see.
    @Published var mutedMoments: Set<LiveMoment.Kind> { didSet { store.set(mutedMoments.map(\.rawValue).sorted(), forKey: "widget.moments.off") } }
    /// Always four.
    @Published var controls: [CardControl] { didSet { store.set(controls.map(\.rawValue), forKey: "widget.controls") } }

    let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        hasHands = store.bool(forKey: "widget.hands")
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
        showsMoments = store.object(forKey: "widget.news") as? Bool ?? true
        growsForMoments = store.bool(forKey: "widget.moments.grow")
        mutedMoments = Set((store.stringArray(forKey: "widget.moments.off") ?? []).compactMap(LiveMoment.Kind.init))
        let saved = (store.stringArray(forKey: "widget.controls") ?? []).compactMap(CardControl.init)
        controls = saved.count == 4 && Set(saved).count == 4 ? saved : CardControl.standard
    }
}

extension WidgetOptions {
    /// Puts a control on one of the four keys. The one that is there already trades places.
    func setControl(_ control: CardControl, at index: Int) {
        guard controls.indices.contains(index) else { return }
        var new = controls
        if let old = new.firstIndex(of: control) { new.swapAt(old, index) } else { new[index] = control }
        controls = new
    }
}

enum ActivityFace: String { case cpu, memory }
