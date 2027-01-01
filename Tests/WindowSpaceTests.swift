import AppKit
import Combine

@main struct WindowSpaceTests {
    typealias Zone = WindowSpace.Zone
    typealias Change = WindowSpace.Change
    // A 1512 x 982 screen with a 33 point menu bar, as Quartz sees it.
    static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    static let full = CGRect(x: 0, y: 33, width: 1512, height: 949)
    /// Apple's usable area ends at 903, ours one point earlier: exactly on the line macOS ignores the request.
    static let line: CGFloat = 903
    static let below = CGRect(x: 0, y: 33, width: 1512, height: 869)
    static let native = CGRect(x: 0, y: 33, width: 1512, height: 870)
    static let bottom = Zone(screen: screen, full: full, usable: native, edge: .bottom)
    static let thick = Zone(screen: screen, full: full, usable: CGRect(x: 0, y: 33, width: 1512, height: 840), edge: .bottom)
    static let left = Zone(screen: screen, full: full, usable: CGRect(x: 79, y: 33, width: 1433, height: 949), edge: .left)
    static let right = Zone(screen: screen, full: full, usable: CGRect(x: 0, y: 33, width: 1433, height: 949), edge: .right)

    static func fix(_ frame: CGRect, _ change: Change = Change(previous: CGRect(x: 1, y: 40, width: 300, height: 200)), _ zone: Zone = bottom) -> CGRect? {
        WindowSpace.correction(for: frame, change: change, in: zone)
    }

    static func main() {
        rules()
        bars()
        fitter()
        atOnce()
        moving()
        commands()
        hand()
        print("Window space tests passed")
    }

    static func rules() {
        // Zoomed, half tiled, quarter tiled with macOS's margin.
        precondition(fix(full) == below && below.maxY < line)
        precondition(fix(CGRect(x: 756, y: 33, width: 756, height: 949)) == CGRect(x: 756, y: 33, width: 756, height: 869))
        precondition(fix(CGRect(x: 8, y: 511, width: 744, height: 463)) == CGRect(x: 8, y: 511, width: 744, height: 383))
        precondition(left.free.minX == 80 && right.free.maxX == 1432)
        precondition(fix(full, Change(previous: .zero), left) == left.free && fix(full, Change(previous: .zero), right) == right.free)
        precondition(fix(CGRect(x: 756, y: 33, width: 756, height: 949), Change(previous: .zero), left) == nil, "right half, bar on the left")

        // Clear already, ends in the middle of the bar, hangs over the screen's end, is on another screen.
        for frame in [below, native, CGRect(x: 100, y: 100, width: 800, height: 840), CGRect(x: 100, y: 500, width: 800, height: 700),
                      full.offsetBy(dx: 1512, dy: 0), CGRect(x: 100, y: 800, width: 400, height: 182)] { precondition(fix(frame) == nil, "\(frame)") }

        // Moved there: same size, new place.
        let low = CGRect(x: 200, y: 382, width: 900, height: 600)
        precondition(fix(low, Change(previous: low.offsetBy(dx: -50, dy: -200))) == nil)
        // Tiled there: the size changed at once. Pulled there with the mouse: the user's own size.
        precondition(fix(low, Change(previous: CGRect(x: 200, y: 300, width: 900, height: 500))) != nil)
        precondition(fix(low, Change(previous: CGRect(x: 200, y: 300, width: 900, height: 500), isByHand: true)) == nil)
        // Found at launch: only what fills the screen from top to bottom.
        precondition(fix(low, Change()) == nil && fix(full, Change()) == below)
        precondition(fix(CGRect(x: 756, y: 33, width: 756, height: 949), Change()) != nil)

        // Over the menu bar too: a borderless game, not a zoomed window.
        precondition(fix(screen) == nil && fix(screen, Change()) == nil)
        precondition(fix(CGRect(x: 0, y: 0, width: 1200, height: 982)) == nil)
        // Mostly on the next display, which has no bar.
        precondition(fix(CGRect(x: 1496, y: 33, width: 760, height: 949)) == nil && fix(CGRect(x: 1100, y: 33, width: 760, height: 949)) != nil)

        // Zoom, we fit it, zoom again: back to the size before.
        let small = CGRect(x: 300, y: 200, width: 700, height: 500)
        let fitted = WindowSpace.Fitted(frame: below, asked: full, before: small)
        precondition(fix(full, Change(previous: below, fitted: fitted)) == small)
        precondition(fix(full, Change(previous: small, fitted: fitted)) == below)
        // To the point: what a zoom or tile leaves, not a step on the way there.
        for frame in [full, CGRect(x: 756, y: 33, width: 756, height: 949), CGRect(x: 0, y: 508, width: 756, height: 474), CGRect(x: 0, y: 33, width: 1512, height: 474)] {
            precondition(WindowSpace.isExact(frame, full), "\(frame)")
        }
        for frame in [CGRect(x: 13, y: 38, width: 1486, height: 934), below, small, low, CGRect(x: 0, y: 36, width: 1512, height: 946)] {
            precondition(!WindowSpace.isExact(frame, full), "\(frame)")
        }
        // A bar so tall that no space is left changes nothing.
        precondition(fix(full, Change(previous: .zero), Zone(screen: screen, full: full, usable: CGRect(x: 0, y: 33, width: 1512, height: 100), edge: .bottom)) == nil)
    }

    static func bars() {
        // Thicker, thinner, another side: always from what the window asked for.
        precondition(WindowSpace.refit(full, in: thick) == thick.free && WindowSpace.refit(full, in: bottom) == below)
        precondition(WindowSpace.refit(full, in: left) == left.free)
        let half = CGRect(x: 756, y: 33, width: 756, height: 949)
        precondition(WindowSpace.refit(half, in: left) == half, "the bar moved away from it")
        // A window whose app made room by itself, and one that only happens to be high up.
        precondition(WindowSpace.asked(by: below, in: bottom) == full && WindowSpace.asked(by: native, in: bottom) == full && WindowSpace.asked(by: left.free, in: left) == full)
        precondition(WindowSpace.asked(by: CGRect(x: 100, y: 400, width: 500, height: 503), in: bottom) == nil)
        precondition(WindowSpace.asked(by: CGRect(x: 100, y: 33, width: 500, height: 600), in: bottom) == nil)
    }

    // MARK: The fitter with invented windows

    final class Desk {
        var windows: [WindowInfo] = []
        let changed = PassthroughSubject<Void, Never>()
        var asked: [(String, CGRect)] = []
        var mouseIsDown = false
        let resized = PassthroughSubject<(WindowInfo.ID, CGRect), Never>()
        /// Windows their app is still moving.
        var moving: Set<String> = []
        var followed: Set<pid_t> = []
        var sinceCommand = TimeInterval.infinity
        /// 0.05 is twenty times as fast as in the app.
        let pace: Double
        init(pace: Double = 0.05) { self.pace = pace }
        /// What an app makes of a new frame. nil: no answer.
        var answer: (WindowInfo, CGRect) -> CGRect? = { $1 }

        lazy var fitter = WindowFitter(source: .init(
            windows: { [unowned self] in windows }, changed: changed.eraseToAnyPublisher(),
            setFrame: { [unowned self] target, window, done in
                asked.append((window.id, target))
                let actual = answer(window, target)
                if let actual { put(window.id, actual, quietly: true) }
                DispatchQueue.main.async { done(actual) }
            }, isMouseDown: { [unowned self] in mouseIsDown }, resized: resized.eraseToAnyPublisher(),
            follow: { [unowned self] in followed = $0 }, isMoving: { [unowned self] in moving.contains($0.id) },
            sinceCommand: { [unowned self] in sinceCommand }), pace: pace)

        /// The app sets a size. Only the quick channel knows so far.
        func size(_ id: String, _ frame: CGRect) {
            put(id, frame, quietly: true)
            resized.send((id, frame))
        }

        func put(_ id: String, _ frame: CGRect, quietly: Bool = false) {
            if let index = windows.firstIndex(where: { $0.id == id }) { windows[index].frame = frame } else {
                var window = WindowInfo(id: id, pid: 1, windowID: 1, bundleID: "", appName: "", title: id, frame: frame)
                window.isResizable = true
                windows.append(window)
            }
            if !quietly { changed.send() }
        }
        func frame(_ id: String) -> CGRect { windows.first { $0.id == id }!.frame }
        func wait(_ seconds: Double = 0.06) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    }

    static func fitter() {
        let small = CGRect(x: 300, y: 200, width: 700, height: 500), low = CGRect(x: 200, y: 582, width: 600, height: 400)
        let desk = Desk()
        desk.put("zoomed", full)
        desk.put("low", low)
        desk.put("small", small)
        desk.fitter.zones = [bottom]
        desk.fitter.start()
        desk.wait()
        precondition(desk.frame("zoomed") == below && desk.frame("low") == low && desk.frame("small") == small)

        // A thicker bar: the fitted window follows, the low one is still the user's. And back.
        desk.put("native", native)
        desk.wait()
        desk.fitter.zones = [thick]
        desk.wait()
        precondition(desk.frame("zoomed") == thick.free && desk.frame("native") == thick.free && desk.frame("low") == low)
        desk.fitter.zones = [bottom]
        desk.wait()
        precondition(desk.frame("zoomed") == below && desk.frame("native") == below)
        // Switched off for a while, then another side.
        desk.fitter.zones = []
        desk.wait()
        desk.fitter.zones = [left]
        desk.wait()
        precondition(desk.frame("zoomed") == left.free && desk.frame("low") == low)
        desk.fitter.zones = [bottom]
        desk.wait()

        // Pulled to the bottom by hand: left alone. Tiled there on release: fitted.
        desk.mouseIsDown = true
        desk.put("small", CGRect(x: 300, y: 200, width: 700, height: 600))
        desk.put("small", CGRect(x: 300, y: 200, width: 700, height: 782))
        desk.mouseIsDown = false
        desk.changed.send()
        desk.wait()
        precondition(desk.frame("small").height == 782)
        desk.mouseIsDown = true
        desk.put("small", CGRect(x: 400, y: 300, width: 700, height: 782))
        desk.mouseIsDown = false
        desk.put("small", CGRect(x: 0, y: 508, width: 756, height: 474))
        desk.wait()
        precondition(desk.frame("small").maxY == below.maxY, "\(desk.frame("small"))")

        // No answer: asked again until there is one.
        var silent = 3
        desk.answer = { _, target in silent -= 1; return silent >= 0 ? nil : target }
        desk.put("slow", small)
        desk.wait()
        desk.put("slow", full)
        desk.wait(0.45)
        precondition(desk.frame("slow") == below, "an app that is busy at first still makes room")

        // A real no, twice: never asked again, whatever it does.
        desk.answer = { window, _ in window.frame }
        desk.put("stubborn", small)
        desk.wait()
        desk.asked = []
        desk.put("stubborn", full)
        desk.wait(0.2)
        desk.put("stubborn", small)
        desk.wait()
        desk.put("stubborn", full)
        desk.wait(0.2)
        precondition(desk.asked.count == 2, "\(desk.asked.count)")

        // Answers first, resizes later: not a refusal.
        desk.answer = { [unowned desk] window, target in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { desk.put(window.id, target) }
            return window.frame
        }
        desk.put("lazy", small)
        desk.wait()
        desk.put("lazy", full)
        desk.wait(0.2)
        precondition(desk.frame("lazy") == below)

        // Puts itself back every time: we stop. How soon it does that matters here,
        // so the clock runs slowly enough for a busy machine.
        let calm = Desk(pace: 0.3)
        calm.fitter.zones = [bottom]
        calm.fitter.start()
        calm.answer = { [unowned calm] window, target in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.005) { calm.put(window.id, full) }
            return target
        }
        calm.put("fighter", small)
        calm.wait(0.2)
        calm.asked = []
        calm.put("fighter", full)
        calm.wait(1.5)
        precondition((1...7).contains(calm.asked.count), "no endless fight: \(calm.asked.count)")
        precondition(calm.asked.allSatisfy { $0.1 == below }, "and it never jumps to an old size meanwhile")

        // The same, but slowly: long enough after each fit to look like a new zoom.
        desk.answer = { [unowned desk] window, target in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { desk.put(window.id, full) }
            return target
        }
        desk.put("slow fighter", small)
        desk.wait()
        desk.asked = []
        desk.put("slow fighter", full)
        desk.wait(1.2)
        let tries = desk.asked.count
        desk.wait(0.5)
        precondition(tries <= 6 && desk.asked.count == tries, "\(tries), then \(desk.asked.count)")
        // Resized by the user: another chance.
        desk.answer = { $1 }
        desk.put("slow fighter", CGRect(x: 200, y: 100, width: 640, height: 420))
        desk.wait()
        desk.put("slow fighter", full)
        desk.wait()
        precondition(desk.frame("slow fighter") == below)
    }

    // MARK: Before the screen shows it

    static let small = CGRect(x: 300, y: 200, width: 700, height: 500)

    /// A desk that knows one small window and has looked at it.
    static func desk(_ id: String, pace: Double = 0.05) -> Desk {
        let desk = Desk(pace: pace)
        desk.put(id, small)
        desk.fitter.zones = [bottom]
        desk.fitter.start()
        desk.wait(max(0.06, pace))
        precondition(desk.asked.isEmpty && desk.followed == [1])
        return desk
    }

    static func atOnce() {
        let desk = desk("a")
        // Answered in the same breath, without a look at the clock.
        desk.size("a", full)
        precondition(desk.asked.map(\.1) == [below] && desk.frame("a") == below)
        desk.wait()
        desk.changed.send()
        desk.wait()
        precondition(desk.asked.count == 1, "the calm look has nothing to add")
        // Zoomed again: back to the size before, at once too.
        desk.size("a", full)
        precondition(desk.frame("a") == small)
        desk.wait()

        // A step on the way, a size that is not the bar's business, a mere move, a window over the menu bar.
        let low = CGRect(x: 200, y: 382, width: 900, height: 600)
        for frame in [CGRect(x: 13, y: 38, width: 1486, height: 934), CGRect(x: 0, y: 33, width: 1512, height: 600), low, screen] {
            desk.asked = []
            desk.size("a", frame)
            precondition(desk.asked.isEmpty, "\(frame)")
        }
        desk.put("a", small)
        desk.wait()

        // The calm rules still stand: not under the mouse, not a fixed size, not in full screen or elsewhere.
        desk.asked = []
        desk.mouseIsDown = true
        desk.size("a", full)
        desk.mouseIsDown = false
        desk.put("a", small, quietly: true)
        for change in [{ $0.isResizable = false }, { $0.isFullscreen = true }, { $0.isMinimized = true }, { $0.isOnCurrentSpace = false }, { $0.isHidden = true }] as [(inout WindowInfo) -> Void] {
            let other = Self.desk("b")
            change(&other.windows[0])
            other.size("b", full)
            other.wait()
            precondition(other.asked.isEmpty)
        }
        desk.resized.send(("nobody", full))
        precondition(desk.asked.isEmpty)

        // An app that takes its size back gets one quick answer, then the calm ones, and is left alone in the end.
        let stubborn = Self.desk("c", pace: 0.3)
        stubborn.answer = { [unowned stubborn] window, target in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.002) { stubborn.size(window.id, full); stubborn.changed.send() }
            return target
        }
        stubborn.size("c", full)
        stubborn.wait(1.5)
        precondition(stubborn.asked.count <= 7, "no endless fight: \(stubborn.asked.count)")

        // One that only needed a second word still knows the size from before the zoom.
        let late = Self.desk("d", pace: 0.3)
        var takesBack = 1
        late.answer = { [unowned late] window, target in
            if takesBack > 0 { takesBack -= 1; DispatchQueue.main.asyncAfter(deadline: .now() + 0.002) { late.put(window.id, full) } }
            return target
        }
        late.size("d", full)
        late.wait(0.5)
        precondition(late.frame("d") == below && late.asked.count == 2)
        late.size("d", full)
        precondition(late.frame("d") == small)

        // The list lags behind and shows the full size once more: old news, twice over.
        // At full speed, because a timer that comes a few milliseconds late would spoil it.
        let behind = Self.desk("e", pace: 1)
        for (count, end) in [(1, below), (2, small)] {
            behind.size("e", full)
            precondition(behind.asked.count == count && behind.frame("e") == end)
            behind.put("e", full)
            behind.wait(0.2)
            behind.put("e", end)
            behind.wait(1.3)
            precondition(behind.asked.count == count && behind.frame("e") == end, "\(behind.asked)")
        }

        // Switched off: nobody is listened to.
        desk.fitter.zones = []
        precondition(desk.followed.isEmpty)
        desk.fitter.zones = [bottom]
        precondition(desk.followed == [1])
        desk.fitter.stop()
        precondition(desk.followed.isEmpty)
    }

    static func moving() {
        // An animated zoom: not a word until the app is done, then one, for the last size.
        let desk = desk("a", pace: 0.3)
        desk.moving = ["a"]
        for step in 0...10 {
            let part = CGFloat(step) / 10
            desk.size("a", CGRect(x: 300 * (1 - part), y: 200 - 167 * part, width: 700 + 812 * part, height: 500 + 449 * part))
            desk.changed.send()
            desk.wait(0.004)
        }
        desk.wait(0.1)
        precondition(desk.asked.isEmpty, "the app would undo it with its next step")
        desk.moving = []
        desk.wait(0.03)
        precondition(desk.asked.map(\.1) == [below])
        desk.wait(0.3)
        desk.moving = ["a"]
        desk.size("a", full)
        desk.moving = []
        desk.wait(0.03)
        precondition(desk.frame("a") == small, "and it still knows the size before")

        // Dragged off a tile, then dropped in a corner: the hand moved it, the tile sized it.
        desk.wait(0.3)
        desk.mouseIsDown = true
        desk.put("a", CGRect(x: 400, y: 300, width: 700, height: 400))
        desk.mouseIsDown = false
        desk.moving = ["a"]
        let corner = CGRect(x: 0, y: 508, width: 756, height: 474)
        desk.size("a", corner)
        desk.moving = []
        desk.wait(0.3)
        precondition(desk.frame("a").maxY == below.maxY)

        // It ends somewhere else, or the quick channel is silent: the calm look as before.
        let calm = Self.desk("b")
        calm.moving = ["b"]
        calm.put("b", full)
        calm.wait(0.02)
        precondition(calm.asked.isEmpty)
        calm.moving = []
        calm.wait()
        precondition(calm.frame("b") == below)

        // A mark that never goes away must not cost us the window, nor keep us asking for ever.
        let marked = Self.desk("c")
        marked.moving = ["c"]
        marked.put("c", full)
        marked.wait(0.5)
        precondition(marked.frame("c") == below && marked.asked.count == 1)
    }

    static func commands() {
        // Zooms by the user, there and back, ten in a "minute": each one gets the right size.
        for isAnimated in [false, true] {
            let desk = desk("a", pace: 0.3)
            for round in 0..<10 {
                desk.sinceCommand = 0
                if isAnimated { desk.moving = ["a"] }
                desk.size("a", full)
                // The click is long past when an animation ends.
                if isAnimated { desk.sinceCommand = .infinity; desk.moving = []; desk.wait(0.03) }
                precondition(desk.frame("a") == (round % 2 == 0 ? below : small), "\(isAnimated) \(round): \(desk.frame("a"))")
                desk.sinceCommand = .infinity
                desk.wait(0.25)
            }
        }
        // The app's own, as slow as that: after four it is left alone, though the user clicked at first.
        let desk = desk("b", pace: 0.3)
        desk.sinceCommand = 0
        desk.size("b", full)
        desk.sinceCommand = .infinity
        for _ in 0..<8 {
            desk.wait(0.25)
            desk.size("b", full)
            desk.wait(0.25)
        }
        precondition(desk.frame("b") == full && desk.asked.count == 5, "\(desk.asked.count)")
    }

    static func hand() {
        var gate = HandGate()
        precondition(gate.passes(isDown: false, now: 10))
        precondition(!gate.passes(isDown: true, now: 11) && !gate.passes(isDown: false, now: 11.1), "an app can lag behind the hand")
        precondition(gate.passes(isDown: false, now: 11 + HandGate.pause))
    }
}
