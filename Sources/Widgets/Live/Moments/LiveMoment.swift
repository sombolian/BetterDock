import Foundation

/// Something that has just happened. The live card shows it for a moment, moving,
/// and then goes back to what it showed before.
enum LiveMoment: Equatable {
    case charging(PowerState), unplugged(PowerState), charged, low(Int), saving(Bool, percent: Int)
    case volume(Double, isMuted: Bool)
    /// Sound goes somewhere new: headphones, a speaker.
    case output(String)
    case download(URL)
    case disk(URL, isThere: Bool)
    case language(KeyboardLanguage, before: KeyboardLanguage?)
    case online(Bool)
    /// - app: who listens, if macOS says.
    case microphone(Bool, app: String?)
    case timer(length: TimeInterval)
    /// After a longer time away.
    case welcome(hour: Int)
    case song(title: String, artist: String)

    /// What can be switched on and off.
    enum Kind: String, CaseIterable, Identifiable {
        case power, song, volume, output, download, disk, language, network, microphone, timer, welcome
        var id: String { rawValue }

        var title: String {
            switch self {
            case .power: "Charger and battery"
            case .song: "New song"
            case .volume: "Volume"
            case .output: "Headphones"
            case .download: "Downloads"
            case .disk: "Disks"
            case .language: "Keyboard language"
            case .network: "Internet"
            case .microphone: "Microphone"
            case .timer: "Timer"
            case .welcome: "Welcome back"
            }
        }

        /// For trying it out.
        var sample: LiveMoment {
            switch self {
            case .power: .charging(PowerState(percent: BatteryMonitor.shared.state.percent ?? 80, isCharging: true))
            case .song: .song(title: NowPlaying.shared.playback?.track.title ?? "A new song", artist: NowPlaying.shared.playback?.track.artist ?? "And who plays it")
            case .volume: .volume(VolumeMonitor.shared.state.level.map(Double.init) ?? 0.6, isMuted: false)
            case .output: .output("AirPods Pro")
            case .download: .download(URL(fileURLWithPath: NSHomeDirectory() + "/Downloads/Holiday.zip"))
            case .disk: .disk(URL(fileURLWithPath: "/Volumes/Backup"), isThere: true)
            case .language: .language(.current ?? .english, before: KeyboardLanguage.current == .english ? .init(code: "fr", layout: "French") : .english)
            case .network: .online(true)
            case .microphone: .microphone(true, app: "FaceTime")
            case .timer: .timer(length: Double(WidgetOptions.shared.timerMinutes) * 60)
            case .welcome: .welcome(hour: Calendar.current.component(.hour, from: Date()))
            }
        }
    }

    var kind: Kind {
        switch self {
        case .charging, .unplugged, .charged, .low, .saving: .power
        case .volume: .volume
        case .output: .output
        case .download: .download
        case .disk: .disk
        case .language: .language
        case .online: .network
        case .microphone: .microphone
        case .timer: .timer
        case .welcome: .welcome
        case .song: .song
        }
    }

    /// What goes on afterwards.
    var activity: LiveActivity? { switch self { case .song: .music; case .timer: .timer; default: nil } }

    /// How long it can be seen.
    var length: TimeInterval {
        switch self {
        case .volume, .language: 1.5
        case .microphone, .online: 2.6
        case .charging, .download, .welcome: 4
        default: 3.2
        }
    }

    /// From then on its picture stands still, and nothing is drawn any more.
    var motion: TimeInterval {
        switch self {
        case .charging, .unplugged, .low, .saving, .charged: 3
        case .volume: 0.5
        case .language: 0.9
        case .welcome: 2.4
        default: 2
        }
    }

    /// The answer to something the user does right now. It doesn't wait for others.
    var isAnswer: Bool { switch self { case .volume, .language: true; default: false } }

    /// The same thing going on, only with new numbers. It doesn't begin again.
    func continues(_ old: LiveMoment) -> Bool {
        switch (old, self) { case (.volume, .volume), (.charging, .charging), (.unplugged, .unplugged): true; default: false }
    }

    // MARK: Words

    /// For a card with two short lines. With a percentage, that is the first one.
    var title: String {
        switch self {
        case .charging(let state): state.isCharging || (state.percent ?? 0) >= 100 ? "Charging" : "Plugged in"
        case .unplugged: "On battery"
        case .charged: "Charged"
        case .low: "Low battery"
        case .saving: "Low Power"
        case .volume(_, let isMuted): isMuted ? "Muted" : "Volume"
        case .output(let name): name
        case .download(let file): file.lastPathComponent
        case .disk(let place, _): place.lastPathComponent
        case .language(let language, _): language.name
        case .online(let isOnline): isOnline ? "Online" : "Offline"
        case .microphone(_, let app): app ?? "Microphone"
        case .timer: "Done"
        case .welcome(let hour):
            switch hour { case 5..<12: "Good morning"; case 12..<18: "Good afternoon"; case 0..<5: "Still up?"; default: "Good evening" }
        case .song(let title, _): title
        }
    }

    var detail: String {
        switch self {
        case .charging(let state), .unplugged(let state): state.brief
        case .charged: "Ready to go"
        case .low: "Plug it in soon"
        case .saving(let isOn, _): isOn ? "On" : "Off"
        case .volume: ""
        case .output: "Connected"
        case .download: "Downloaded"
        case .disk(_, let isThere): isThere ? "Connected" : "Ejected"
        case .language(let language, _): language.layout == language.name ? "Keyboard" : language.layout
        case .online(let isOnline): isOnline ? "Connected again" : "No internet"
        case .microphone(let isOn, _): isOn ? "Microphone on" : "Microphone off"
        case .timer(let length): "\(Countdown(length: length, phase: .done).span) timer"
        case .welcome: Date().formatted(.dateTime.weekday(.wide).day(.defaultDigits))
        case .song(_, let artist): artist
        }
    }

    /// The second line where there is room for one word.
    var word: String {
        switch self {
        case .charging(let state): state.isCharging || (state.percent ?? 0) >= 100 ? "Charging" : "Plugged in"
        case .unplugged: "Battery"
        case .charged: "100%"
        case .low: "Low"
        case .download: "Saved"
        case .online(let isOnline): isOnline ? "Again" : "Internet"
        case .microphone(let isOn, _): isOn ? "Mic on" : "Mic off"
        case .timer: "Timer"
        case .welcome: Date().formatted(.dateTime.weekday(.abbreviated).day(.defaultDigits))
        default: detail
        }
    }

    var percent: Int? {
        switch self {
        case .charging(let state), .unplugged(let state): state.percent
        case .low(let percent): percent
        case .volume(let level, let isMuted): isMuted ? nil : Int((level * 100).rounded())
        default: nil
        }
    }

    // MARK: Clicks

    /// What a click does while it can be seen.
    enum Action: Equatable {
        case reveal(URL), open(URL)
        var name: String { switch self { case .reveal: "Show in Finder"; case .open: "Open" } }
        var word: String { switch self { case .reveal: "Show"; case .open: "Open" } }
    }

    var action: Action? {
        switch self {
        case .download(let file): .reveal(file)
        case .disk(let place, true): .open(place)
        default: nil
        }
    }
}

/// A language of the keyboard.
struct KeyboardLanguage: Equatable {
    var code: String
    /// What macOS calls the layout, such as "ABC".
    var layout: String
    static let english = KeyboardLanguage(code: "en", layout: "ABC")

    /// As the people who speak it call it.
    var name: String {
        guard !code.isEmpty, let name = Locale(identifier: code).localizedString(forLanguageCode: code) else { return layout }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// One letter for the key.
    var letter: String { String(name.prefix(1)) }
}
