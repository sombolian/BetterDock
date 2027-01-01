import AppKit

@main struct WidgetTests {
    static func main() throws {
        countdown()
        timerWords()
        monthGrid()
        clock()
        try weather()
        temperatures()
        processor()
        battery()
        try playerNotifications()
        options()
        playerEvents()
        print("Widget tests passed")
    }

    static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func countdown() {
        var timer = Countdown(minutes: 25)
        precondition(timer.left(at: start) == 1500 && !timer.isActive && timer.end == nil)
        timer.start(at: start)
        precondition(timer.end == start.addingTimeInterval(1500))
        precondition(timer.left(at: start.addingTimeInterval(60)) == 1440)
        timer.start(at: start.addingTimeInterval(100))
        precondition(timer.end == start.addingTimeInterval(1500), "starting twice changes nothing")
        timer.pause(at: start.addingTimeInterval(500))
        precondition(timer.isPaused && timer.left(at: start.addingTimeInterval(9999)) == 1000, "a pause keeps the time")
        timer.start(at: start.addingTimeInterval(2000))
        precondition(timer.end == start.addingTimeInterval(3000), "resuming goes on from there")
        precondition(timer.left(at: start.addingTimeInterval(4000)) == 0, "never below zero")
        precondition(timer.left(at: start.addingTimeInterval(-9000)) == 1500, "never above its length when the clock was set back")
        timer.finish()
        precondition(timer.phase == .done && timer.left(at: start) == 0 && !timer.isActive)
        timer.start(at: start)
        precondition(timer.end == start.addingTimeInterval(1500), "a finished timer starts afresh")
        timer.reset()
        precondition(timer.phase == .ready)
        precondition(Countdown(minutes: 0).length == 60 && Countdown(minutes: 9999).length == Double(Countdown.longest) * 60)
        let copy = try! JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        precondition(copy == timer, "survives a restart")
    }

    static func timerWords() {
        precondition(Countdown.text(1500) == "25:00" && Countdown.text(59.2) == "1:00" && Countdown.text(0) == "0:00")
        precondition(Countdown.text(3661) == "1:01:01")
        precondition(Countdown.brief(1500) == ("25", "min") && Countdown.brief(61) == ("2", "min") && Countdown.brief(60) == ("60", "sec"))
        // A tile is redrawn exactly when its words change, and rarely otherwise.
        var timer = Countdown(minutes: 25)
        precondition(timer.nextChange(at: start) == nil, "nothing to redraw before it starts")
        timer.start(at: start)
        var now = start, redraws = 0, shown = ""
        while let wait = timer.nextChange(at: now), timer.left(at: now) > 0 {
            let words = Countdown.brief(timer.left(at: now)).value
            precondition(Countdown.brief(timer.left(at: now.addingTimeInterval(wait * 0.9))).value == words, "\(words) became wrong before the redraw")
            shown = words
            now += wait + 0.001
            redraws += 1
        }
        precondition(shown == "1" && redraws < 320, "\(redraws) redraws in 25 minutes")
    }

    static func monthGrid() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
        calendar.firstWeekday = 1
        var grid = MonthGrid(month: day(2026, 12, 31), calendar: calendar)
        precondition(grid.weekdays == ["S", "M", "T", "W", "T", "F", "S"] && grid.days.count == 42)
        precondition(grid.days[0].number == 29 && !grid.days[0].isInMonth && grid.days[2].number == 1 && grid.days[2].isInMonth)
        precondition(grid.days[33].number == 1 && !grid.days[33].isInMonth)
        calendar.firstWeekday = 2
        grid = MonthGrid(month: day(2026, 11, 3), calendar: calendar)
        precondition(grid.weekdays.first == "M" && grid.days[6].number == 1 && grid.days[5].number == 31, "a Sunday first of the month")
        precondition(MonthGrid(month: day(2028, 2, 1), calendar: calendar).days.filter(\.isInMonth).count == 29, "leap year")
        // The clocks change in March and November. No day may be missing or double.
        for month in [3, 11] {
            let days = MonthGrid(month: day(2026, month, 1), calendar: calendar).days
            precondition(Set(days.map { calendar.startOfDay(for: $0.date) }).count == 42)
            precondition(days.filter(\.isInMonth).map(\.number) == Array(1...(month == 3 ? 31 : 30)))
        }
    }

    static func clock() {
        let utc = TimeZone(identifier: "UTC")!, date = Date(timeIntervalSince1970: 1_798_743_900) // 31 Dec 2026, 19:05
        let us = Locale(identifier: "en_US"), uk = Locale(identifier: "en_GB")
        precondition(ClockText.digits(date, locale: uk, zone: utc) == ("19", "05") && ClockText.digits(date, locale: us, zone: utc) == ("7", "05"))
        precondition(ClockText.digits(date.addingTimeInterval(5 * 3600), locale: us, zone: utc).hour == "12", "midnight is 12")
        precondition(ClockText.digits(date.addingTimeInterval(5 * 3600), locale: uk, zone: utc).hour == "00")
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!, kolkata = TimeZone(identifier: "Asia/Kolkata")!, lima = TimeZone(identifier: "America/Lima")!
        precondition(ClockText.difference(tokyo, from: utc, at: date) == "Tomorrow, +9 h")
        precondition(ClockText.difference(kolkata, from: utc, at: date) == "Tomorrow, +5:30 h")
        precondition(ClockText.difference(lima, from: utc, at: date) == "Today, −5 h")
        precondition(ClockText.difference(lima, from: tokyo, at: date) == "Yesterday, −14 h")
        precondition(ClockText.difference(utc, from: utc, at: date) == "Today")
        precondition(ClockText.city(TimeZone(identifier: "America/New_York")!, locale: us) == "New York")
        precondition(ClockText.regions.contains { $0.name == "Europe" && $0.zones.count > 30 })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let hands = ClockFace.angles(date, calendar: calendar)
        precondition(hands.hour == 212.5 && hands.minute == 30)
        precondition(MinuteTicker.nextMinute(after: date.addingTimeInterval(42.7)) == date.addingTimeInterval(60))
        precondition(MinuteTicker.nextMinute(after: date) == date.addingTimeInterval(60), "exactly on the minute waits for the next one")
    }

    static func weather() throws {
        let base = 1_798_743_600.0
        let json = """
        {"timezone":"Europe/Lisbon","current":{"time":\(base),"temperature_2m":11.4,"weather_code":2,"is_day":0},
         "hourly":{"time":[\(base),\(base + 3600),\(base + 7200),\(base + 10800)],"temperature_2m":[11,10.2,null,9],
                   "weather_code":[2,61,61,null],"is_day":[0,0,0,1]},
         "daily":{"time":[\(base - 68400),\(base + 18000),\(base + 104400)],"weather_code":[2,95,null],
                  "temperature_2m_max":[15,14.5,13],"temperature_2m_min":[9,-0.4,8]}}
        """
        let now = Date(timeIntervalSince1970: base + 300)
        let report = try OpenMeteo.report(from: Data(json.utf8), at: now)
        precondition(report.hours.count == 2 && report.days.count == 2, "incomplete hours and days are left out")
        precondition(report.moment(at: now) == report.current && report.current.temperature == 11.4 && !report.current.isDay)
        // Without a network the forecast takes over, and then there is nothing rather than something old.
        let later = Date(timeIntervalSince1970: base + 6000)
        precondition(report.moment(at: later)?.code == 61 && report.moment(at: Date(timeIntervalSince1970: base + 86400)) == nil)
        precondition(report.hours(after: now, count: 6).map(\.temperature) == [10.2])
        precondition(report.days(from: Date(timeIntervalSince1970: base + 18060), count: 7).map(\.code) == [95], "yesterday is gone after midnight")
        precondition((try? OpenMeteo.report(from: Data(#"{"error":true}"#.utf8), at: now)) == nil)
        precondition((try? OpenMeteo.report(from: Data(json.replacingOccurrences(of: "[2,95,null]", with: "[2]").utf8), at: now)) == nil,
                     "lists of different lengths are not a forecast")

        let places = try OpenMeteo.places(from: Data(#"{"results":[{"name":"Lisbon","latitude":38.7,"longitude":-9.1,"admin1":"Lisbon District","country":"Portugal"},{"name":"X","latitude":1,"longitude":2}]}"#.utf8))
        precondition(places.map(\.region) == ["Lisbon District, Portugal", ""])
        let none = try OpenMeteo.places(from: Data("{}".utf8))
        precondition(none.isEmpty, "no hit is an answer without results")
        let address = OpenMeteo.forecastURL(WeatherPlace(name: "Secret", region: "", latitude: 38.72509, longitude: -9.1498)).absoluteString
        precondition(address.contains("latitude=38.73") && address.contains("longitude=-9.15") && !address.contains("Secret"))
        precondition(OpenMeteo.searchURL("São Paulo & co", language: "en").absoluteString.contains("name=S%C3%A3o%20Paulo%20%26%20co"))
        precondition(Sky(code: 0) == .clear && Sky(code: 82) == .heavyRain && Sky(code: 77) == .snow && Sky(code: 1234) == .cloudy)
    }

    static func temperatures() {
        precondition(Temperature.text(-0.4, fahrenheit: false) == "0°" && Temperature.text(-3.6, fahrenheit: false) == "−4°")
        precondition(Temperature.text(20, fahrenheit: true) == "68°" && Temperature.text(-40, fahrenheit: true) == "−40°")
    }

    static func processor() {
        // user, system, idle, nice
        precondition(ProcessorTicks.load(from: [0, 0, 0, 0], to: [20, 10, 70, 0]) == 0.3)
        precondition(ProcessorTicks.load(from: [.max - 9, 0, 0, 0], to: [10, 0, 60, 0]) == 0.25, "the counters wrap around")
        precondition(ProcessorTicks.load(from: [1, 1, 1, 1], to: [1, 1, 1, 1]) == nil, "no time passed")
        precondition(ProcessorTicks.read()?.count == 4)
        let memory = MemoryUse.read()!
        precondition(memory.used > 0 && memory.share < 1)
        func isApp(_ path: String, dock: Bool = false) -> Bool { AppUsage.isApp(URL(fileURLWithPath: path), hasDockIcon: dock) }
        precondition(isApp("/System/Library/CoreServices/Finder.app", dock: true) && isApp("/Applications/Tray.app"))
        precondition(!isApp("/Applications/Web.app/Contents/Frameworks/Web Helper.app") && !isApp("/System/Library/CoreServices/Dock.app"))
        precondition(!isApp("/System/Volumes/Preboot/Cryptexes/OS/System/Library/Frameworks/WebKit.framework/XPCServices/WebContent.xpc"))
        precondition(!AppUsage.isApp(nil, hasDockIcon: false))
        // This program works hard for a moment. The reader has to see that.
        let reader = AppUsageReader(), me = getpid()
        precondition(reader.read([me: "Test"]) == nil, "nothing to compare with yet")
        let end = Date().addingTimeInterval(0.4)
        while Date() < end {}
        let usage = reader.read([me: "Test"])!
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        precondition(usage.count == 1 && usage[0].cpu * cores > 0.6 && usage[0].cpu * cores < 1.6 && usage[0].memory > 1_000_000, "\(usage)")
    }

    static func battery() {
        precondition(PowerState(percent: 80, isPluggedIn: false, minutes: 227).summary == "3 h 47 min left")
        precondition(PowerState(percent: 80, isPluggedIn: false).summary == "Working out the time left")
        precondition(PowerState(percent: 80, isCharging: true, minutes: 60).summary == "1 h until full")
        precondition(PowerState(percent: 100, isCharging: true, minutes: 1).summary == "Fully charged", "100 % is full, whatever macOS still counts")
        precondition(PowerState(percent: 100).summary == "Fully charged" && PowerState(percent: 80).summary == "Not charging")
        precondition(PowerState().summary == "This Mac has no battery" && PowerState.span(45) == "45 min")
    }

    static func playerNotifications() throws {
        let spotify = Playback(.spotify, info: ["Name": "Song", "Artist": "Band", "Album": "LP", "Player State": "Playing",
                                                "Duration": 200_000, "Playback Position": 30.5], at: start)!
        precondition(spotify.track == Track(title: "Song", artist: "Band", album: "LP", length: 200) && spotify.isPlaying)
        precondition(spotify.position(at: start.addingTimeInterval(10)) == 40.5 && spotify.position(at: start.addingTimeInterval(500)) == 200)
        let music = Playback(.music, info: ["Name": "Song", "Player State": "Paused", "Total Time": 90_000], at: start)!
        precondition(music.track.length == 90 && !music.isPlaying && music.position(at: start) == nil)
        precondition(Playback(.music, info: ["Player State": "Stopped", "Name": "Song"], at: start) == nil)
        precondition(Playback(.spotify, info: ["Player State": "Playing", "Name": ""], at: start) == nil)
        precondition(MediaPanel.time(83) == "1:23" && MediaPanel.time(3723) == "1:02:03")
        precondition(Artwork.download(URL(string: "https://example.com/a.jpg")!) == nil, "covers come from Spotify's server or not at all")
    }

    static func options() {
        let name = "betterdock.widget-tests", store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        store.removePersistentDomain(forName: name)
        precondition(WidgetOptions(store: store).zones.isEmpty && WidgetOptions(store: store).timerSound == "Glass")
        store.set("Asia/Tokyo", forKey: "widget.zone")
        store.set(false, forKey: "widget.timerSound")
        store.set("Old note", forKey: "widget.note")
        precondition(WidgetOptions(store: store).zones == ["Asia/Tokyo"] && WidgetOptions(store: store).timerSound.isEmpty, "version 1's choices")
        store.set(true, forKey: "widget.timerSound")
        precondition(WidgetOptions(store: store).timerSound == "Glass")
        let options = WidgetOptions(store: store)
        options.zones = []
        options.timerSound = "Ping"
        options.place = WeatherPlace(name: "Lisbon", region: "", latitude: 1, longitude: 2)
        let again = WidgetOptions(store: store)
        precondition(again.zones.isEmpty && again.timerSound == "Ping" && again.place == options.place)
        precondition(options.controls == CardControl.standard && options.showsMoments && !options.growsForMoments && options.mutedMoments.isEmpty && !options.hasHands)
        options.setControl(.lock, at: 1)
        precondition(options.controls == [.dark, .lock, .awake, .desktop] && WidgetOptions(store: store).controls == options.controls)
        options.setControl(.dark, at: 3)
        precondition(options.controls == [.desktop, .lock, .awake, .dark], "one that is there already trades places, so none is there twice")
        store.set(["dark", "gone", "lock", "sleep"], forKey: "widget.controls")
        precondition(WidgetOptions(store: store).controls == CardControl.standard, "unknown ones are no gap on the card")
        precondition(ShortcutsLibrary.names(in: "One\nTwo words\nOne\n") == ["One", "Two words"], "two of the same name are one button")
    }

    /// This program plays the part of the player and answers itself.
    static func playerEvents() {
        let double = FakePlayer()
        let manager = NSAppleEventManager.shared()
        manager.setEventHandler(double, andSelector: #selector(FakePlayer.get), forEventClass: PlayerLink.code("core"), andEventID: PlayerLink.code("getd"))
        for (suite, code) in [("hook", "PlPs"), ("hook", "Next"), ("hook", "Back"), ("spfy", "Prev")] {
            manager.setEventHandler(double, andSelector: #selector(FakePlayer.command), forEventClass: PlayerLink.code(suite), andEventID: PlayerLink.code(code))
        }
        var music: Playback?, spotify: Playback?, address: URL?, art: Data?
        let me = NSAppleEventDescriptor.currentProcess(), done = DispatchSemaphore(value: 0)
        func link(_ player: Player) -> PlayerLink { PlayerLink(player: player, target: me) }
        for player in Player.allCases {
            precondition(link(player).permission(asking: false) == .granted, "needs no permission to talk to itself")
        }
        DispatchQueue.global().async {
            music = try? link(.music).playback()
            spotify = try? link(.spotify).playback()
            address = link(.spotify).artworkAddress()
            art = link(.music).artwork()
            try? link(.music).send(.toggle)
            try? link(.music).send(.previous)
            try? link(.spotify).send(.previous)
            done.signal()
        }
        while done.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        precondition(music?.track == Track(title: "Song", artist: "Band", album: "LP", length: 200_000) && music?.position == 12.5 && music?.isPlaying == true,
                     "\(String(describing: music))")
        precondition(spotify?.track.length == 200, "Spotify counts in milliseconds")
        precondition(address?.absoluteString == "https://i.scdn.co/image/x" && art == Data([1, 2, 3]))
        precondition(double.commands == ["hookPlPs", "hookBack", "spfyPrev"], "\(double.commands)")
    }
}

private final class FakePlayer: NSObject {
    var commands: [String] = []

    @objc func command(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        commands.append(Self.text(event.eventClass) + Self.text(event.eventID))
    }

    /// Understands "property of current track", "property" and "raw data of artwork 1 of current track".
    @objc func get(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let object = event.paramDescriptor(forKeyword: keyDirectObject), let answer = answer(Self.path(object)) else { return }
        reply.setParam(answer, forKeyword: keyDirectObject)
    }

    private func answer(_ path: String) -> NSAppleEventDescriptor? {
        switch path {
        case "pPlS": NSAppleEventDescriptor(enumCode: PlayerLink.code("kPSP"))
        case "pPos": NSAppleEventDescriptor(double: 12.5)
        case "pTrk/pnam": NSAppleEventDescriptor(string: "Song")
        case "pTrk/pArt": NSAppleEventDescriptor(string: "Band")
        case "pTrk/pAlb": NSAppleEventDescriptor(string: "LP")
        case "pTrk/pDur": NSAppleEventDescriptor(double: 200_000)
        case "pTrk/aUrl": NSAppleEventDescriptor(string: "https://i.scdn.co/image/x")
        case "pTrk/cArt 1/pRaw": NSAppleEventDescriptor(descriptorType: PlayerLink.code("tdta"), data: Data([1, 2, 3]))
        default: nil
        }
    }

    /// An object specifier from the outside in, as "track/name".
    private static func path(_ object: NSAppleEventDescriptor) -> String {
        guard let record = object.coerce(toDescriptorType: DescType(typeAERecord)), let key = record.forKeyword(AEKeyword(keyAEKeyData)) else { return "" }
        let want = text(record.forKeyword(AEKeyword(keyAEDesiredClass))?.typeCodeValue ?? 0)
        let own = want == "prop" ? text(key.typeCodeValue) : "\(want) \(key.int32Value)"
        let owner = record.forKeyword(AEKeyword(keyAEContainer)).map(path) ?? ""
        return owner.isEmpty ? own : owner + "/" + own
    }

    private static func text(_ code: OSType) -> String { String(bytes: [24, 16, 8, 0].map { UInt8(code >> $0 & 255) }, encoding: .macOSRoman) ?? "" }
}
