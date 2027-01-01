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
        news()
        turning()
        places()
        stage()
        pointer()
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

    static func news() {
        func told(_ old: Snapshot, _ new: Snapshot) -> LiveActivity? { LiveCenter.news(from: old, to: new) }
        let quiet = Snapshot(isPluggedIn: false, percent: 60, output: "MacBook Speakers")
        func with(_ change: (inout Snapshot) -> Void) -> Snapshot { var new = quiet; change(&new); return new }
        precondition(told(quiet, quiet) == nil)
        precondition(told(quiet, with { $0.isPluggedIn = true }) == .power)
        precondition(told(quiet, with { $0.percent = 59 }) == nil, "every percent would be a nuisance")
        precondition(told(with { $0.percent = 21 }, with { $0.percent = 20 }) == .power && told(with { $0.percent = 20 }, with { $0.percent = 19 }) == nil, "once, when it gets low")
        precondition(told(Snapshot(output: "a"), Snapshot(isPluggedIn: false, output: "a")) == nil, "a Mac without a battery")
        precondition(told(quiet, with { ($0.output, $0.isBuiltIn) = ("AirPods Pro", false) }) == .sound)
        precondition(told(with { ($0.output, $0.isBuiltIn) = ("AirPods Pro", false) }, quiet) == nil, "taking them off is no news")
        precondition(told(with { $0.output = "" }, with { ($0.output, $0.isBuiltIn) = ("AirPods Pro", false) }) == nil, "the first look at what was there already")
        let playing = with { ($0.track, $0.isPlaying) = (song, true) }, paused = with { $0.track = song }
        precondition(told(quiet, playing) == .music && told(playing, with { ($0.track, $0.isPlaying) = (other, true) }) == .music)
        precondition(told(paused, playing) == nil && told(playing, paused) == nil, "pausing and going on is the user's own doing")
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
        precondition(center.news == nil, "no news while nobody can see it")
    }

    static func home(_ edge: DockEdge, _ pill: CGRect, _ barEdge: CGFloat, _ screen: CGRect, _ hide: @escaping (Bool) -> Void = { _ in }) -> LiveStage.Home {
        .init(pill: pill, barEdge: barEdge, edge: edge, screen: screen, hide: hide)
    }

    static func places() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 949), pill = CGRect(x: 900, y: 18, width: 137, height: 50)
        precondition(LiveContent.stack(.time, [.time]) == [.open(.time, isAlone: true)])
        precondition(LiveContent.stack(.timer, [.music, .timer, .time]).map(\.activity) == [.timer, .music, .time], "what the small card shows is next to the bar")
        for contents in [LiveContent.biggest, LiveContent.stack(.time, [.time]), [.news(.power)]] {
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
        stage.show([.news(.music)], from: home)
        wait(1)
        precondition(stage.isVisible && isHidden && stage.contents == [.news(.music)], "opened again on the way back, it stays")
        // Also when it is almost back and the small card can be seen again.
        stage.close(); wait(0.22); stage.show(three, from: home); wait(1)
        precondition(stage.isVisible && isHidden)
        for (point, holds) in [(CGPoint(x: pill.midX, y: pill.midY), true), (CGPoint(x: pill.midX, y: far.minY + 1), true), (CGPoint(x: pill.midX, y: -8917), true),
                               (CGPoint(x: stage.frames[0].midX, y: stage.frames[0].midY), true), (CGPoint(x: stage.frames[1].midX, y: stage.frames[1].maxY + 4), true),
                               (CGPoint(x: pill.minX - 60, y: pill.midY), false), (CGPoint(x: pill.midX, y: stage.frames[2].maxY + 30), false)] {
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
}
