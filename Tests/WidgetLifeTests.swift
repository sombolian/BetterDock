import AppKit
import SwiftUI

/// What widgets do over time: when they work, what they keep, what they ask for.
/// Everything outside this program is replaced, and nothing is shown on a screen.
@main struct WidgetLifeTests {
    static let name = "betterdock.widget-life-tests"
    static let store = UserDefaults(suiteName: name)!
    static let folder = URL.temporaryDirectory.appending(path: name + ".\(getpid())")

    static func main() throws {
        setenv("BETTERDOCK_VISIBLE", "1", 1)
        store.removePersistentDomain(forName: name)
        defer { store.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: folder) }
        events()
        agenda()
        try note()
        sources()
        timer()
        timerWords()
        weather()
        order()
        menus()
        print("Widget life tests passed")
    }

    static func wait(_ seconds: Double, until done: () -> Bool = { false }) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, !done() { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    }

    /// A window that is never ordered in, to give a widget's view a place to live.
    static func host(_ view: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: 80, height: 80), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.contentView?.layoutSubtreeIfNeeded()
        wait(0.05)
        return window
    }

    static func events() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }
        func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
            CalendarEvent(id: title, title: title, start: start, end: end, isAllDay: allDay)
        }
        // The night of 7 to 8 March has an hour less.
        let days = (6...9).map { at(3, $0) }
        let result = CalendarEvent.byDay([
            event("late", at(3, 7, 22), at(3, 8, 3, 30)), event("until midnight", at(3, 8, 20), at(3, 9)), event("moment", at(3, 8, 9), at(3, 8, 9)),
            event("trip", at(3, 7), at(3, 9), allDay: true), event("early", at(3, 8, 8), at(3, 8, 9))], days: days, calendar: calendar)
        precondition(result[days[0]] == nil)
        precondition(result[days[1]]?.map(\.title) == ["trip", "late"])
        precondition(result[days[2]]?.map(\.title) == ["trip", "late", "early", "moment", "until midnight"])
        precondition(result[days[3]] == nil, "what ends at midnight is over")
        let uk = Locale(identifier: "en_GB"), late = event("late", at(3, 7, 22), at(3, 8, 11, 30))
        precondition(late.time(on: days[1], calendar: calendar, locale: uk) == "22:00")
        precondition(late.time(on: days[2], calendar: calendar, locale: uk) == "Until 11:30")
        precondition(event("days", at(3, 6, 12), at(3, 9, 12)).time(on: days[2], calendar: calendar, locale: uk) == "All day")
    }

    static func agenda() {
        let book = FakeBook(), days = [Calendar.current.startOfDay(for: Date())]
        let agenda = Agenda(book: book)
        agenda.show(days, calendar: .current)
        wait(0.1)
        precondition(agenda.access == .unasked && book.asked == 0 && book.reads == 0, "looking at the month asks for nothing")
        agenda.allow()
        wait(1) { !agenda.days.isEmpty }
        precondition(book.asked == 1 && agenda.access == .allowed && agenda.days[days[0]]?.map(\.title) == ["Now"])
        book.access = .refused
        book.changed()
        wait(0.1)
        precondition(agenda.access == .refused && agenda.days.isEmpty, "nothing is left on display when the permission is gone")
    }

    static func note() throws {
        let file = folder.appending(path: "a/Note.txt")
        store.set("From version 1", forKey: "widget.note")
        var pad = NotePad(file: file, store: store)
        precondition(pad.text == "From version 1" && !FileManager.default.fileExists(atPath: file.path), "reading changes nothing")
        // Someone who never pauses: every key comes sooner than the save.
        for index in 0..<30 { pad.text = "\n  Line \(index) “quoted” 🙂"; wait(0.05) }
        let saved = try String(contentsOf: file, encoding: .utf8)
        precondition(saved.contains("Line"), "typing without a pause must not put off the saving")
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        pad = NotePad(file: file, store: store)
        precondition(pad.text == "\n  Line 29 “quoted” 🙂" && pad.beginning.hasPrefix("Line 29"), "quitting loses no letter")
        pad.text = ""
        pad.saveNow()
        precondition(NotePad(file: file, store: store).text.isEmpty, "an emptied note does not bring version 1's back")
        // A folder that can't be made, because a file has its name.
        try Data().write(to: folder.appending(path: "blocked"))
        let lost = NotePad(file: folder.appending(path: "blocked/Note.txt"), store: store)
        lost.text = "Keep me"
        lost.saveNow()
        precondition(lost.isUnsaved && lost.text == "Keep me", "a failed save is told, and the text stays")
    }

    final class Probe: LiveSource {
        var log: [String] = []
        override func attach() { log.append("attach") }
        override func detach() { log.append("detach") }
        override func start() { log.append("start") }
        override func stop() { log.append("stop") }
    }

    static func sources() {
        let probe = Probe()
        let first = host(Text("a").watches(probe)), second = host(Text("b").watches(probe))
        precondition(probe.log == ["attach", "start"], "two bars, one worker: \(probe.log)")
        first.contentView = nil
        wait(0.05)
        precondition(probe.isLive)
        second.contentView = nil
        wait(0.05)
        precondition(probe.log == ["attach", "start", "stop", "detach"], "\(probe.log)")
    }

    static func timer() {
        let options = WidgetOptions(store: store), alert = FakeAlert()
        options.timerSound = ""
        func stored(_ end: Date) { store.set(try! JSONEncoder().encode(running(until: end)), forKey: "widget.countdown") }
        // No view, no window, no bar: it still has to ring.
        stored(Date().addingTimeInterval(0.4))
        var center = TimerCenter(options: options, alert: alert)
        precondition(center.countdown.isRunning && !center.isLive && alert.shown.isEmpty, "goes on after a restart")
        wait(2) { !alert.shown.isEmpty }
        precondition(alert.shown.count == 1 && alert.shown[0].minutes == 25 && alert.shown[0].endedAt == nil && center.countdown.phase == .done)
        precondition(store.data(forKey: "widget.countdown") == nil, "it rings once, not again after the next start")
        alert.again()
        precondition(center.countdown.isRunning && alert.hides == 1 && center.countdown.length == 1500, "Repeat starts the same time again")
        // Paused and restarted.
        center.toggle()
        let left = center.countdown.left(at: Date())
        center = TimerCenter(options: options, alert: alert)
        precondition(center.countdown.isPaused && center.countdown.left(at: Date().addingTimeInterval(9000)) == left)
        // It ended while BetterDock was closed.
        let end = Date().addingTimeInterval(-600)
        stored(end)
        center = TimerCenter(options: options, alert: alert)
        precondition(alert.shown.count == 2 && abs(alert.shown[1].endedAt!.timeIntervalSince(end)) < 0.01 && center.countdown.phase == .done, "late is better than never")
        alert.stop()
        precondition(center.countdown.phase == .ready)
        // Nothing was running.
        store.removeObject(forKey: "widget.countdown")
        center = TimerCenter(options: options, alert: alert)
        precondition(center.countdown.phase == .ready && alert.shown.count == 2)
    }

    static func running(until end: Date) -> Countdown {
        var countdown = Countdown(minutes: 25)
        countdown.start(at: end.addingTimeInterval(-1500))
        return countdown
    }

    static func timerWords() {
        let utc = TimeZone(identifier: "UTC")!, uk = Locale(identifier: "en_GB"), now = Date(timeIntervalSince1970: 1_798_743_900) // 31 Dec 2026, 19:05
        func text(_ minutes: Int, _ end: Date?) -> String { TimerAlert.text(minutes: minutes, endedAt: end, now: now, locale: uk, zone: utc) }
        precondition(text(25, nil) == "25 minutes are up" && text(1, nil) == "1 minute is up")
        precondition(text(25, now.addingTimeInterval(-3600)) == "25 minutes ended at 18:05")
        precondition(text(25, now.addingTimeInterval(-86400)).contains("30 Dec 2026"), "yesterday's timer says so")
    }

    static func weather() {
        store.removeObject(forKey: "widget.place")
        let options = WidgetOptions(store: store)
        let center = WeatherCenter(options: options, protocols: [FakeService.self])
        var window = host(Text("tile").watches(center))
        wait(0.2)
        precondition(FakeService.requests.isEmpty, "no request before there is a city")
        window.contentView = nil
        wait(0.05)
        options.place = WeatherPlace(name: "Lisbon", region: "", latitude: 38.7, longitude: -9.1)
        wait(0.2)
        precondition(FakeService.requests.isEmpty, "no request without a tile that can be seen")
        window = host(Text("tile").watches(center))
        wait(2) { center.report != nil }
        precondition(center.report?.current.temperature == 11.4 && FakeService.requests.count == 1 && center.trouble == nil)
        for _ in 0..<3 {
            window.contentView = nil
            wait(0.05)
            window = host(Text("tile").watches(center))
        }
        precondition(FakeService.requests.count == 1, "hiding and showing the bar loads nothing again")
        let restarted = WeatherCenter(options: options, protocols: [FakeService.self])
        let other = host(Text("tile").watches(restarted))
        wait(0.2)
        precondition(restarted.report == center.report && FakeService.requests.count == 1, "a restart uses what was loaded")
        other.contentView = nil
        // Another city, and a service that is down.
        FakeService.status = 500
        options.place = WeatherPlace(name: "Oslo", region: "", latitude: 59.9, longitude: 10.7)
        wait(2) { center.trouble != nil }
        precondition(center.trouble == .noAnswer && center.report == nil && FakeService.requests.count == 2, "never Lisbon's weather under Oslo's name")
        wait(0.3)
        precondition(FakeService.requests.count == 2, "a failure is not repeated on its own")
        FakeService.status = 200
        center.load()
        wait(2) { center.report != nil }
        precondition(center.trouble == nil && FakeService.requests.count == 3)
        precondition(FakeService.requests.allSatisfy { $0.host() == "api.open-meteo.com" && !$0.absoluteString.contains("Oslo") })
        window.contentView = nil
        let now = Date()
        precondition(WeatherCenter.next(after: now.addingTimeInterval(-60), now: now) == now.addingTimeInterval(29 * 60))
        precondition(WeatherCenter.next(after: now.addingTimeInterval(-9999), now: now) == now)
        precondition(WeatherCenter.next(after: now.addingTimeInterval(9999), now: now) == now, "the clock was set back")
    }

    static func order() {
        let all: [DockWidget] = [.clock, .weather, .timer]
        precondition(WidgetStrip.moved(.clock, to: 2, in: all) == [.weather, .timer, .clock])
        precondition(WidgetStrip.moved(.timer, to: 0, in: all) == [.timer, .clock, .weather])
        precondition(WidgetStrip.moved(.timer, to: 99, in: all) == all && WidgetStrip.moved(.clock, to: -1, in: all) == all)
        precondition(WidgetStrip.moved(.notes, to: 0, in: all) == all, "one that is not there can't be moved")
        for widgets in [[DockWidget.clock], all, DockWidget.allCases] {
            let row = WidgetStrip.Row(widgets, .tiles, width: 460)
            precondition(row.width <= 460 && row.side <= 44 && row.frames.count == widgets.count, "the row fits: \(row.width)")
            for (index, frame) in row.frames.enumerated() { precondition(row.index(at: (frame.lowerBound + frame.upperBound) / 2) == index) }
        }
        // Dragged a little to either side, a card stays put: wide ones don't jump over small ones.
        let row = WidgetStrip.Row(all, .tiles, width: 460)
        for (index, widget) in all.enumerated() {
            let middle = (row.frames[index].lowerBound + row.frames[index].upperBound) / 2
            precondition(WidgetStrip.order(moving: widget, to: middle, in: all, .tiles, width: 460) == all, "\(widget) at its own place")
        }
        precondition(WidgetStrip.order(moving: .timer, to: 0, in: all, .tiles, width: 460) == [.timer, .clock, .weather])
        let preferences = DockPreferences(store: store)
        preferences.widgets = [.timer, .clock]
        precondition(DockPreferences(store: store).widgets == [.timer, .clock], "the order survives a restart")
        // A new Dock begins with the live card alone. Whoever took it out, or has had a Dock before, keeps what there is.
        func begun(_ prepare: (UserDefaults) -> Void) -> [DockWidget] {
            let name = "betterdock.tests.\(UUID().uuidString)", fresh = UserDefaults(suiteName: name)!
            defer { fresh.removePersistentDomain(forName: name) }
            prepare(fresh)
            let new = DockPreferences(store: fresh)
            new.adoptAppleLayoutIfNew()
            precondition(DockPreferences(store: fresh).widgets == new.widgets, "also after a restart")
            return new.widgets
        }
        precondition(begun { _ in } == [.live])
        precondition(begun { $0.set(Data("[]".utf8), forKey: "dock.widgets") }.isEmpty && begun { $0.set(Data("[]".utf8), forKey: "dock.layout") }.isEmpty)
        precondition(begun { $0.set(Data("[\"clock\"]".utf8), forKey: "dock.widgets") } == [.clock])
        precondition(Set(DockWidget.allCases.map(\.rawValue)) == ["live", "controls", "clock", "calendar", "weather", "battery", "media", "notes", "timer", "activity", "shortcuts"],
                     "saved names must not change")
    }

    static func menus() {
        let options = WidgetOptions(store: store)
        options.hasHands = true
        func titles(_ widget: DockWidget) -> [String] { WidgetMenu.items(for: widget, options: options).map(\.title) }
        precondition(titles(.clock) == ["Digits", "Dial", "Second Hand"])
        options.hasHands = false
        precondition(titles(.clock) == ["Digits", "Dial"], "digits have no hand")
        precondition(titles(.controls) == ["Dark Mode", "Mute", "Keep Awake", "Show Desktop"])
        let item = WidgetMenu.items(for: .weather, options: options)[1] as! ActionItem
        options.usesFahrenheit = false
        _ = item.target?.perform(item.action)
        precondition(options.usesFahrenheit && WidgetMenu.items(for: .weather, options: options)[1].state == .on)
    }
}

private final class FakeBook: EventBook {
    var access = CalendarAccess.unasked
    var changed: () -> Void = {}
    var asked = 0, reads = 0
    func ask(_ done: @escaping () -> Void) { asked += 1; access = .allowed; done() }
    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        reads += 1
        return [CalendarEvent(id: "1", title: "Now", start: start.addingTimeInterval(3600), end: start.addingTimeInterval(7200))]
    }
}

private final class FakeAlert: TimerAlerting {
    var shown: [(minutes: Int, endedAt: Date?)] = [], hides = 0
    var again: () -> Void = {}, stop: () -> Void = {}
    private var isOpen = false
    func show(minutes: Int, endedAt: Date?, again: @escaping () -> Void, stop: @escaping () -> Void) {
        shown.append((minutes, endedAt))
        (self.again, self.stop, isOpen) = (again, stop, true)
    }
    func hide() { if isOpen { hides += 1; isOpen = false } }
}

/// Answers instead of open-meteo.com.
private final class FakeService: URLProtocol {
    static var requests: [URL] = [], status = 200

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!, time = Date().timeIntervalSince1970
        DispatchQueue.main.sync { Self.requests.append(url) }
        let json = """
        {"timezone":"Europe/Lisbon","current":{"time":\(time),"temperature_2m":11.4,"weather_code":2,"is_day":0},
         "hourly":{"time":[\(time)],"temperature_2m":[11],"weather_code":[2],"is_day":[0]},
         "daily":{"time":[\(time)],"weather_code":[2],"temperature_2m_max":[15],"temperature_2m_min":[9]}}
        """
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
