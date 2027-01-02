import AppKit
import SwiftUI

/// The live card: what it shows, what counts as news, and how it grows out of the bar.
@main struct LiveTests {
    typealias Snapshot = LiveCenter.Snapshot
    static let song = Track(title: "Paper Lanterns", artist: "The Night Ferries", album: "", length: 214)
    static let other = Track(title: "Salt", artist: "The Night Ferries", album: "", length: 180)

    static func main() {
        _ = NSApplication.shared
        order()
        moments()
        queue()
        clockTimers()
        timerLines()
        sources()
        clock()
        words()
        turning()
        places()
        stage()
        pointer()
        clicks()
        print("Live tests passed")
    }

    static func wait(_ seconds: Double, until done: () -> Bool = { false }) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, !done() { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
    }

    static func order() {
        precondition(LiveCenter.order(Snapshot()) == [.time], "there is always something")
        precondition(LiveCenter.order(Snapshot(track: song, isPlaying: true)) == [.music, .time])
        precondition(LiveCenter.order(Snapshot(track: song, isPlaying: true, timer: .active)) == [.music, .timer, .time])
        precondition(LiveCenter.order(Snapshot(track: song, isPlaying: true, timer: .done)) == [.timer, .music, .time], "a timer that is over comes first")
        precondition(LiveCenter.order(Snapshot(track: song)) == [.music, .time], "a song on hold is not gone")
        precondition(LiveCenter.order(Snapshot(track: song, timer: .active)) == [.timer, .music, .time])
        precondition(LiveCenter.second([.music, .timer, .time], main: .music) == .timer && LiveCenter.second([.music, .timer, .time], main: .timer) == .music)
        precondition(LiveCenter.second([.music, .time], main: .music) == nil && LiveCenter.second([.music, .time], main: .time) == .music, "the time never gets a bubble")
    }

    static let speakers = "MacBook Speakers"
    static func battery(_ percent: Int?, plugged: Bool = false, charging: Bool = false, saves: Bool = false) -> PowerState {
        PowerState(percent: percent, isCharging: charging, isPluggedIn: plugged, isLowPower: saves)
    }

    static func moments() {
        func told(_ old: Snapshot, _ new: Snapshot) -> LiveMoment? { LiveCenter.moment(from: old, to: new) }
        let quiet = Snapshot(power: battery(60), output: speakers, volume: 0.5)
        func with(_ change: (inout Snapshot) -> Void) -> Snapshot { var new = quiet; change(&new); return new }
        precondition(told(quiet, quiet) == nil)
        let charging = battery(60, plugged: true, charging: true)
        precondition(told(quiet, with { $0.power = charging }) == .charging(charging) && told(with { $0.power = charging }, quiet) == .unplugged(battery(60)))
        precondition(told(quiet, with { $0.power.percent = 59 }) == nil, "every percent would be a nuisance")
        for level in [20, 10, 5] {
            precondition(told(with { $0.power.percent = level + 1 }, with { $0.power.percent = level }) == .low(level) && told(with { $0.power.percent = level }, with { $0.power.percent = level - 1 }) == nil, "once, when it gets low")
        }
        precondition(told(with { $0.power = battery(15, plugged: true, charging: true) }, with { $0.power = battery(20, plugged: true, charging: true) }) == nil)
        precondition(told(with { $0.power = battery(99, plugged: true, charging: true) }, with { $0.power = battery(100, plugged: true) }) == .charged)
        precondition(told(quiet, with { $0.power.isLowPower = true }) == .saving(true, percent: 60) && told(with { $0.power.isLowPower = true }, quiet) == .saving(false, percent: 60))
        precondition(told(Snapshot(power: battery(nil, plugged: true)), Snapshot(power: battery(nil))) == nil, "a Mac without a battery")
        precondition(told(quiet, with { ($0.output, $0.isBuiltIn, $0.volume) = ("AirPods Pro", false, 0.3) }) == .output("AirPods Pro"), "and not their volume")
        precondition(told(with { ($0.output, $0.isBuiltIn) = ("AirPods Pro", false) }, quiet) == nil, "taking them off is no news")
        precondition(told(with { $0.output = "" }, with { ($0.output, $0.isBuiltIn) = ("AirPods Pro", false) }) == nil, "the first look at what was there already")
        precondition(told(quiet, with { $0.volume = 0.55 }) == .volume(0.55, isMuted: false) && told(quiet, with { $0.isMuted = true }) == .volume(0.5, isMuted: true))
        precondition(told(with { $0.volume = nil }, quiet) == nil)
        precondition(told(with { $0.timer = .active }, with { ($0.timer, $0.timerLength) = (.done, 1500) }) == .timer(length: 1500))
        let playing = with { ($0.track, $0.isPlaying) = (song, true) }, paused = with { $0.track = song }
        precondition(told(quiet, playing) == .song(title: song.title, artist: song.artist) && told(playing, with { ($0.track, $0.isPlaying) = (other, true) })?.kind == .song)
        precondition(told(paused, playing) == nil && told(playing, paused) == nil, "pausing and going on is the user's own doing")
    }

    /// It always ends, and it always goes back to what was there before.
    static func queue() {
        let center = LiveCenter(), charging = battery(60, plugged: true, charging: true)
        center.take(Snapshot(track: song, isPlaying: true, power: battery(60)))
        center.tell(.charging(charging))
        let first = center.shown!
        precondition(first.moment == .charging(charging) && center.main == .music)
        // A moment later macOS knows how long it takes. The animation goes on.
        var known = charging; known.minutes = 70
        center.take(Snapshot(track: song, isPlaying: true, power: known))
        center.take(Snapshot(track: song, isPlaying: true, power: known, output: "x"))
        precondition(center.shown == nil || center.shown!.id == first.id && center.shown!.start == first.start)
        // Something else waits, but not as long as it would have been alone.
        let begin = Date()
        center.tell(.disk(URL(fileURLWithPath: "/Volumes/Backup"), isThere: true))
        precondition(center.shown?.id == first.id, "it is not cut off at once")
        wait(3) { center.shown?.moment.kind == .disk }
        precondition(center.shown?.moment.kind == .disk && -begin.timeIntervalSinceNow < LiveCenter.least + 0.3, "after \(-begin.timeIntervalSinceNow) s")
        // The volume is an answer. It comes at once, and goes on as one.
        center.tell(.volume(0.4, isMuted: false))
        let loud = center.shown!
        for step in 1...5 { wait(0.05); center.tell(.volume(0.4 + Double(step) / 20, isMuted: false)) }
        precondition(center.shown?.id == loud.id && center.shown?.moment == .volume(0.65, isMuted: false), "one bar that grows")
        wait(1.3)
        precondition(center.shown != nil, "as long after the last change as after a single one")
        wait(1) { center.shown == nil }
        precondition(center.shown == nil && center.main == .music, "and then back to the song")
        // Held for a click.
        let file = URL(fileURLWithPath: "/tmp/a.zip")
        precondition(!center.hold(true), "nothing to click")
        center.tell(.download(file))
        precondition(center.hold(true) && center.isHeld && center.takeAction() == nil, "a click meant for what was there before")
        precondition(center.takeAction(at: Date().addingTimeInterval(1)) == .reveal(file) && center.shown == nil && !center.isHeld)
        for index in 1...9 { center.tell(index % 2 == 0 ? .online(true) : .microphone(true, app: nil)); center.tell(.disk(file, isThere: false)) }
        center.endMoments()
        precondition(center.shown == nil)
        wait(0.1)
        precondition(center.shown == nil, "nothing is left waiting")
    }

    /// Timers of Apple's Clock and of Siri, as its settings hold them.
    static func clockTimers() {
        let now = Date()
        func timer(_ state: Int, _ length: Double, left: Double? = nil, until end: Date? = nil, _ title: String? = nil) -> [String: Any] {
            var fires: [String: Any] = ["$MTTimerTimeInterval": ["MTTimerTimeInterval": left ?? length]]
            if let end { fires = ["$MTTimerDate": ["MTTimerTimeDate": end]] }
            var all: [String: Any] = ["MTTimerState": state, "MTTimerDuration": length, "MTTimerFireTime": fires]
            all["MTTimerTitle"] = title
            return ["$MTTimer": all]
        }
        func saved(_ timers: [[String: Any]]) -> [String: Any] { ["MTTimers": timers] }
        func read(_ timers: [[String: Any]]) -> ClockTimers.Entry? { ClockTimers.entry(in: saved(timers), at: now) }
        precondition(read([]) == nil && ClockTimers.entry(in: nil, at: now) == nil && ClockTimers.entry(in: "nonsense", at: now) == nil && read([["$MTTimer": ["MTTimerState": 3]]]) == nil)
        precondition(read([timer(1, 300), timer(1, 900, "CURRENT_TIMER")]) == nil, "most of them are only kept for the next time")
        precondition(read([timer(3, 120, until: now.addingTimeInterval(-3))]) == nil, "over, and the Clock hasn't said so yet")
        let tea = now.addingTimeInterval(200), eggs = now.addingTimeInterval(90)
        let running = read([timer(1, 300), timer(3, 300, until: tea, "Tea"), timer(3, 360, until: eggs, "CURRENT_TIMER"), timer(2, 60, left: 12)])!
        precondition(running.countdown.end == eggs && running.countdown.length == 360 && running.title.isEmpty, "the one that ends first, and nobody called it that")
        precondition(read([timer(3, 300, until: tea, "Tea")])!.title == "Tea")
        let paused = read([timer(2, 120, left: 42)])!
        precondition(paused.countdown.isPaused && paused.countdown.left(at: now.addingTimeInterval(99)) == 42)
        // Added to while it ran, as Siri can.
        precondition(read([timer(3, 60, until: now.addingTimeInterval(100))])!.countdown.share(at: now) <= 1)
        for (length, text) in [(5.0, "5 sec"), (60, "1 min"), (300, "5 min"), (5400, "90 min"), (7200, "2 h")] { precondition(Countdown(length: length, phase: .ready).span == text, "\(length)") }

        precondition(LiveCenter.order(Snapshot(track: song, isPlaying: true, hasClockTimer: true)) == [.music, .clockTimer, .time])
        precondition(LiveCenter.order(Snapshot(timer: .active, hasClockTimer: true)) == [.timer, .clockTimer, .time], "both kinds at once")
        precondition(LiveCenter.second([.music, .clockTimer, .time], main: .music) == .clockTimer)

        // The whole way: another program writes its settings, and the card knows without asking.
        let name = "betterdock.tests.\(UUID().uuidString)", store = UserDefaults(suiteName: name)!, source = ClockTimers(store: store)
        defer { store.removePersistentDomain(forName: name) }
        var rang: [TimeInterval] = []
        source.rang = { rang.append($0) }
        source.attach()
        precondition(source.entry == nil)
        store.set(saved([timer(3, 300, until: Date().addingTimeInterval(250))]), forKey: ClockTimers.key)
        wait(2) { source.entry != nil }
        precondition(source.entry?.countdown.isRunning == true, "a timer that was started")
        store.set(saved([timer(2, 300, left: 240)]), forKey: ClockTimers.key)
        wait(2) { source.entry?.countdown.isPaused == true }
        precondition(source.entry?.countdown.isPaused == true, "and paused")
        store.set(saved([timer(1, 300)]), forKey: ClockTimers.key)
        wait(2) { source.entry == nil }
        precondition(source.entry == nil && rang.isEmpty, "and stopped, which is no reason to ring")
        source.detach()
        store.set(saved([timer(3, 300, until: Date().addingTimeInterval(250))]), forKey: ClockTimers.key)
        wait(0.2)
        precondition(source.entry == nil, "nobody listens any more")
    }

    /// The line under a big timer says all it has to. It was "2…" once, beside a lot of free room.
    static func timerLines() {
        func end(of content: LiveContent) -> Int {
            let host = NSHostingView(rootView: LiveStageView(content: content).frame(width: content.size.width, height: content.size.height))
            host.frame = CGRect(origin: .zero, size: content.size)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.close() }
            wait(0.1); host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { preconditionFailure() }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / content.size.width
            // Between the ring and the buttons, below the digits.
            return (95..<236).last { x in (63..<74).contains { y in (bitmap.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))?.alphaComponent ?? 0) > 0.25 } } ?? 0
        }
        defer { TimerCenter.shared.pretend(Countdown(minutes: 25)); ClockTimers.shared.pretend(nil) }
        for phase in [Countdown.Phase.running(until: Date().addingTimeInterval(900)), .paused(left: 900)] {
            TimerCenter.shared.pretend(Countdown(length: 1500, phase: phase))
            let own = end(of: .open(.timer, isAlone: false))
            precondition(own > 150, "\(own)")
        }
        ClockTimers.shared.pretend(.init(countdown: Countdown(length: 300, phase: .running(until: Date().addingTimeInterval(190)))))
        let apple = end(of: .open(.clockTimer, isAlone: false))
        precondition(apple > 185, "\(apple)")
    }

    static func sources() {
        precondition(MomentSources.download("/tmp/Holiday.zip")?.lastPathComponent == "Holiday.zip" && MomentSources.download("/tmp/Holiday.zip.crdownload") == nil && MomentSources.download("") == nil)
        precondition(!MomentSources.deservesGreeting(away: 600) && MomentSources.deservesGreeting(away: 7200))
        precondition(KeyboardLanguage(code: "he", layout: "Hebrew").name == "עברית" && KeyboardLanguage(code: "he", layout: "Hebrew").letter == "ע" && KeyboardLanguage.english.name == "English")
        precondition(KeyboardLanguage(code: "", layout: "Dvorak").name == "Dvorak" && KeyboardLanguage.current != nil)
        let source = MomentSources()
        var heard: [LiveMoment] = []
        let sink = source.happened.sink { heard.append($0) }
        // From one network to the next.
        source.lookAtNetwork(false); wait(0.3); source.lookAtNetwork(true); wait(MomentSources.patience + 0.3)
        precondition(heard.isEmpty, "a gap is no news")
        source.lookAtNetwork(false); wait(MomentSources.patience + 0.3)
        precondition(heard == [.online(false)])
        source.lookAtNetwork(true); source.lookAtNetwork(true)
        precondition(heard == [.online(false), .online(true)])
        // The real way: what a browser sends when it is done.
        source.start()
        let name = "BetterDock test \(getpid()).zip"
        DistributedNotificationCenter.default().postNotificationName(.init("com.apple.DownloadFileFinished"), object: "/tmp/" + name, userInfo: nil, deliverImmediately: true)
        wait(3) { heard.count > 2 }
        precondition(heard.last == .download(URL(fileURLWithPath: "/tmp/" + name)), "\(heard)")
        source.stop(); sink.cancel()
    }

    /// Nothing is drawn any more once a moment has come to rest.
    static func clock() {
        let start = Date(), end = start.addingTimeInterval(2), schedule = MomentSchedule(start: start, end: end)
        let all = Array(schedule.entries(from: start, mode: .normal))
        precondition(all.count <= 122 && all.last == end && zip(all, all.dropFirst()).allSatisfy { $0 < $1 })
        precondition(Array(schedule.entries(from: end.addingTimeInterval(5), mode: .normal)) == [end])
        for bounce in [0.2, 0.5, 0.6] { precondition(MomentMotion.spring(0, bounce: bounce) == 0 && abs(MomentMotion.spring(60, bounce: bounce) - 1) < 0.0001) }
        for kind in LiveMoment.Kind.allCases { precondition(kind.sample.kind == kind && kind.sample.motion <= kind.sample.length, "\(kind)") }
    }

    /// Draws all of them, in all forms and at all times.
    static func words() {
        let all = LiveMoment.Kind.allCases.map(\.sample) + [.charged, .low(10), .saving(true, percent: 30), .saving(false, percent: 30), .unplugged(battery(50)), .online(false), .microphone(false, app: nil), .disk(URL(fileURLWithPath: "/Volumes/A"), isThere: false), .welcome(hour: 2), .welcome(hour: 20)]
        for moment in all {
            precondition(!moment.title.isEmpty && !moment.word.isEmpty || moment.kind == .volume, "\(moment)")
            for form in [CardForm.wide, .narrow, .tall] {
                for style in [WidgetStyle.tiles, .glass] { let size = CardSize.size(.live, form, style, side: 47)
                for time in [0, 0.3, 0.9, 60] {
                    MomentSamples.time = time
                    let host = NSHostingView(rootView: MomentFace(shown: .init(id: 1, moment: moment, start: Date()), side: 47 * LiveTile.share(form), form: form).frame(width: size.width, height: size.height))
                    host.frame = CGRect(origin: .zero, size: size)
                    let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                    host.cacheDisplay(in: host.bounds, to: image)
                    if time == 60 { precondition(isInside(image), "\(moment) in \(form) touches the edge") }
                } }
            }
        }
        MomentSamples.time = nil
        precondition(MomentFace.whole("AirPods Pro", size: 10, room: 45) == "AirPods" && MomentFace.whole("AirPods Pro", size: 10, room: 200) == "AirPods Pro", "whole words")
        precondition(MomentFace.whole("Supercalifragilistic", size: 10, room: 20) == "Supercalifragilistic" && MomentFace.whole("", size: 10, room: 20).isEmpty, "one that is too long alone fades")
    }

    /// Nothing may be cut off above or below.
    static func isInside(_ image: NSBitmapImageRep) -> Bool {
        var seen = false
        for x in 0..<image.pixelsWide {
            for y in [0, image.pixelsHigh - 1] where (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 { return false }
            if !seen { seen = (0..<image.pixelsHigh).contains { (image.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.3 } }
        }
        return seen
    }

    static func turning() {
        let center = LiveCenter()
        center.take(Snapshot(track: song, isPlaying: true, timer: .active))
        precondition(center.main == .music && center.second == .timer)
        center.turn(1)
        precondition(center.main == .timer && center.second == .music, "turned by hand")
        center.turn(1)
        precondition(center.main == .time)
        center.turn(1)
        precondition(center.main == .music, "round and round")
        center.turn(-1); center.turn(-1)
        precondition(center.main == .timer)
        center.take(Snapshot(track: song, isPlaying: true))
        precondition(center.main == .music, "what was chosen is over")
        precondition(center.shown == nil, "no news while nobody can see it")
    }

    static func home(_ edge: DockEdge, _ pill: CGRect, _ barEdge: CGFloat, _ screen: CGRect, _ hide: @escaping (Bool) -> Void = { _ in }) -> LiveStage.Home {
        .init(pill: pill, barEdge: barEdge, edge: edge, screen: screen, hide: hide)
    }

    static func moment(_ moment: LiveMoment) -> LiveContent { .news(.init(id: 7, moment: moment, start: Date())) }

    static func places() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 949), pill = CGRect(x: 900, y: 18, width: 137, height: 50)
        precondition(LiveContent.stack(.time, [.time]) == [.open(.time, isAlone: true)])
        precondition(LiveContent.stack(.time, [.time], hasHub: true) == [.hub] && LiveContent.stack(.music, [.music, .time], hasHub: true) == [.open(.music, isAlone: false), .hub], "the one live widget opens with everything")
        precondition(LiveContent.stack(.timer, [.music, .timer, .time]).map(\.activity) == [.timer, .music, .time], "what the small card shows is next to the bar")
        for contents in [LiveContent.biggest, LiveContent.biggestWithHub, LiveContent.stack(.time, [.time]), [moment(.charged)]] {
            for (edge, pill, barEdge) in [(DockEdge.bottom, pill, CGFloat(78)), (.bottom, pill.offsetBy(dx: 470, dy: 0), 78), (.bottom, pill.offsetBy(dx: -890, dy: 0), 78),
                                          (.left, CGRect(x: 12, y: 800, width: 50, height: 85), 78), (.left, CGRect(x: 12, y: 30, width: 50, height: 85), 78),
                                          (.right, CGRect(x: 1450, y: 400, width: 50, height: 85), 1434)] {
                let frames = LiveStage.frames(contents, home: home(edge, pill, barEdge, screen)), bar = edge == .bottom ? CGRect(x: 0, y: 0, width: 1512, height: 78)
                    : edge == .left ? CGRect(x: 0, y: 0, width: 78, height: 949) : CGRect(x: 1434, y: 0, width: 78, height: 949)
                precondition(frames.count == contents.count)
                for (index, frame) in frames.enumerated() {
                    precondition(screen.contains(frame) && !frame.intersects(bar), "\(edge): on the screen and not on the bar: \(frame)")
                    if index > 0 { precondition(frame.minY == frames[index - 1].maxY + LiveStage.between, "one above the other") }
                }
                if edge == .bottom { precondition(frames[0].minY == 78 + LiveStage.gap) }
            }
        }
    }

    static let far = CGRect(x: -9000, y: -9000, width: 1512, height: 949), pill = CGRect(x: -8100, y: -8982, width: 137, height: 50)

    /// The real window, far off every screen.
    static func stage() {
        let stage = LiveStage(), three = LiveContent.biggest
        var isHidden = false
        let home = home(.bottom, pill, -8922, far) { isHidden = $0 }
        stage.show(LiveContent.stack(.time, [.time]), from: home)
        precondition(stage.isVisible && isHidden && stage.frames.count == 1, "the small card is gone at once")
        wait(0.1)
        stage.show(three, from: home)
        stage.show(LiveContent.stack(.timer, [.timer, .time]), from: home)
        precondition(stage.contents.map(\.activity) == [.timer, .time] && isHidden, "it changes on the way, the small card stays hidden")
        stage.close()
        precondition(stage.isVisible && stage.contents.isEmpty, "still on its way back")
        wait(0.06)
        let news = moment(.song(title: "a", artist: "b"))
        stage.show([news], from: home)
        wait(1)
        precondition(stage.isVisible && isHidden && stage.contents == [news], "opened again on the way back, it stays")
        // Also when it is almost back and the small card can be seen again.
        stage.close(); wait(0.22); stage.show(three, from: home); wait(1)
        precondition(stage.isVisible && isHidden)
        for (point, holds) in [(CGPoint(x: pill.midX, y: pill.midY), true), (CGPoint(x: pill.midX, y: far.minY + 1), true), (CGPoint(x: pill.midX, y: -8917), true),
                               (CGPoint(x: stage.frames[0].midX, y: stage.frames[0].midY), true), (CGPoint(x: stage.frames[1].midX, y: stage.frames[1].maxY + 4), true),
                               (CGPoint(x: pill.minX - 60, y: pill.midY), false), (CGPoint(x: pill.midX, y: stage.frames.last!.maxY + 30), false)] {
            precondition(stage.holds(point) == holds, "\(point)")
        }
        stage.close()
        wait(2) { !stage.isVisible }
        precondition(!stage.isVisible && !isHidden, "the small card is back")
        stage.show(three, from: home)
        stage.close(animated: false)
        precondition(!stage.isVisible && !isHidden)
    }

    /// What went wrong at first: it closed under the pointer, or stayed open without one.
    static func pointer() {
        var isHidden = false, place = CGPoint(x: pill.midX, y: pill.midY)
        let control = LiveControl { _ in home(.bottom, pill, -8922, far) { isHidden = $0 } }, bar = BarView(frame: .zero)
        control.pointer = { place }
        LiveCenter.shared.pretend([.music, .timer, .time])
        // It only passes by.
        control.pointerEntered(bar); wait(0.08); control.pointerLeft(); wait(0.4)
        precondition(!control.isVisible, "a pointer on its way opens nothing")
        for round in 1...3 {
            place = CGPoint(x: pill.midX, y: pill.midY)
            control.pointerEntered(bar)
            wait(0.5) { control.isVisible }
            precondition(control.isVisible && isHidden)
            // The shape covers the small card for a moment, so the bar says the pointer has left.
            control.pointerLeft()
            wait(0.9)
            precondition(control.isVisible, "round \(round): it must not close under the pointer")
            // Up to the first panel, across the gap, and on to the next one while something changes.
            for y in stride(from: pill.midY, through: -8700, by: 14) { place.y = y; wait(0.012) }
            LiveCenter.shared.pretend(round % 2 == 0 ? [.music, .time] : [.timer, .time])
            wait(0.6)
            precondition(control.isVisible, "nor when its contents change")
            // Out for a blink and back.
            place = CGPoint(x: -8990, y: -8300); wait(0.1); place = CGPoint(x: pill.midX, y: -8850); wait(0.5)
            precondition(control.isVisible)
            place = CGPoint(x: -8990, y: -8300)
            // Without anybody telling it.
            wait(6) { !control.isVisible }
            precondition(!control.isVisible && !isHidden, "round \(round): it must close without the pointer")
            LiveCenter.shared.pretend([.music, .timer, .time])
        }
    }

    /// A moment in the small card: pointing at it keeps it, and a click does what it says.
    static func clicks() {
        let center = LiveCenter.shared, control = LiveControl { _ in home(.bottom, pill, -8922, far) }, bar = BarView(frame: .zero), file = URL(fileURLWithPath: "/tmp/a.zip")
        var done: [LiveMoment.Action] = []
        control.act = { done.append($0) }
        control.pointer = { CGPoint(x: -8990, y: -8300) }
        WidgetOptions.shared.growsForMoments = false
        center.play(.download(file)); wait(0.5)
        precondition(!control.isVisible, "it plays in the card")
        control.pointerEntered(bar); wait(0.4)
        precondition(center.isHeld && !control.isVisible, "nothing grows over what can be clicked")
        control.pointerLeft(); control.pointerEntered(bar); control.click(bar)
        precondition(done == [.reveal(file)] && center.shown == nil && !control.isVisible)
        control.click(bar); wait(0.1)
        precondition(control.isVisible && done.count == 1, "the next click opens it as ever")
        center.dismissed.send(); wait(2) { !control.isVisible }
        precondition(!control.isVisible, "a key that needs the screen closes it")
        WidgetOptions.shared.growsForMoments = true
        center.play(.charged); wait(0.3)
        precondition(control.isVisible, "grown out of the bar")
        center.endMoments(); wait(2) { !control.isVisible }
        precondition(!control.isVisible)
        WidgetOptions.shared.growsForMoments = false
    }
}
