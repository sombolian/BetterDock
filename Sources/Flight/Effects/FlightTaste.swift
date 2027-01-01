import AppKit

/// How the user wants windows to travel.
struct FlightTaste: Equatable {
    /// nil: like macOS, whatever is chosen there.
    var choice: FlightShape.Effect?
    /// From -1, half as fast, to 1, twice as fast.
    var speed = 0.0

    var effect: FlightShape.Effect {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .fade }
        return choice ?? Self.system
    }

    func duration(of effect: FlightShape.Effect) -> TimeInterval { effect.duration / pow(2, min(1, max(-1, speed))) }

    /// The user's own choice for Apple's Dock.
    static var system: FlightShape.Effect {
        let name = CFPreferencesCopyAppValue("mineffect" as CFString, "com.apple.dock" as CFString) as? String
        return name == "scale" ? .scale : .genie
    }
}

extension FlightShape.Effect {
    /// At normal speed.
    var duration: TimeInterval {
        switch self {
        case .genie, .glide, .tilt: 0.34
        case .morph: 0.38
        case .scale, .suck: 0.26
        case .windows: 0.25
        case .fade: 0.15
        }
    }

    var title: String {
        switch self {
        case .genie: "Genie"
        case .scale: "Scale"
        case .morph: "Morph"
        case .glide: "Glide"
        case .tilt: "Tilt"
        case .suck: "Suck"
        case .windows: "Windows"
        case .fade: "Fade"
        }
    }

    /// What it does, in a few words.
    var summary: String {
        switch self {
        case .genie: "Pours into the Dock"
        case .scale: "Shrinks into the Dock"
        case .morph: "Turns into the app’s icon"
        case .glide: "Sails into the Dock on a curve"
        case .tilt: "Leans back on its way"
        case .suck: "One quick pull"
        case .windows: "Sinks and fades, as on Windows 11"
        case .fade: "Fades away in place"
        }
    }
}
