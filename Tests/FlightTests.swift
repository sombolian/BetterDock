import AppKit

@main struct FlightTests {
    static let window = CGRect(x: 200, y: 300, width: 800, height: 560)

    static func main() throws {
        places()
        minimizing()
        slippingBehind()
        lettingGo()
        covering()
        clickingWithoutFlight()
        restoring()
        clicking()
        turns()
        sideBySide()
        failing()
        asking()
        try recovering()
        print("Flight tests passed")
    }

    // MARK: An invented desk

    /// Time passes only when somebody waits. Everything runs on one thread, so
    /// every order of events can be repeated exactly. A step that waits takes the
    /// clock along: whatever belongs in the middle has to be planned with `after`.
    final class Desk {
        static let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        var time = 0.0
        var windows: [Window] = []
        private var events: [(at: Double, run: () -> Void)] = []
        private var lanes: [ObjectIdentifier: (jobs: [() -> Void], isBusy: Bool)] = [:]
        private var nextFrame = 0.0
        /// The line in which apps take turns. Its jobs are short, and on one thread a
        /// long one started in the middle of them would hold them up.
        let turns = App()

        func after(_ delay: Double, _ run: @escaping () -> Void) { events.append((time + delay, run)) }
        func enter(_ app: App, _ job: @escaping () -> Void) { lanes[ObjectIdentifier(app), default: ([], false)].jobs.append(job) }

        func pass(_ seconds: Double) {
            let end = time + seconds
            while time < end - 1e-9 {
                time += min(0.002, end - time)
                while let index = events.indices.filter({ events[$0].at <= time }).min(by: { events[$0].at < events[$1].at }) { events.remove(at: index).run() }
                for key in lanes.keys where lanes[key]!.isBusy == false && !lanes[key]!.jobs.isEmpty && lanes[ObjectIdentifier(turns)]?.isBusy != true {
                    lanes[key]!.isBusy = true
                    lanes[key]!.jobs.removeFirst()()
                    lanes[key]!.isBusy = false
                }
                if time >= nextFrame {
                    nextFrame += 1.0 / 120
                    windows.forEach { $0.frameOfTheDisplay() }
                }
            }
        }
    }

    final class App {
        var isHidden = false, hideTakes = 0.015, hides = true
        /// Its windows vanish first, and what is asked before it knows gets lost.
        var knowsHidden = false
    }

    /// Which app is in front, as far as macOS is concerned. It needs a moment for
    /// every change, and picks somebody itself when the active app is hidden.
    final class Workspace {
        static let user: pid_t = 50, somebody: pid_t = 99
        let desk: Desk
        var front: pid_t, takes = 0.005
        var changes: [pid_t] = [], recent: [pid_t] = [], picks = 0
        init(_ desk: Desk, front: pid_t) { (self.desk, self.front) = (desk, front) }
        func activate(_ pid: pid_t) { desk.after(takes) { [self] in set(pid) } }
        func set(_ pid: pid_t) {
            guard pid != front else { return }
            recent = [front] + recent.filter { $0 != front }
            front = pid
            changes.append(pid)
        }
        /// The active app is hidden: whoever was active before.
        func pick() {
            picks += 1
            activate(recent.first { $0 != front } ?? Self.somebody)
        }
        func turn(_ pid: pid_t, _ window: Window) -> FlightTurn {
            FlightTurn(pid, .init(queue: { [unowned self] in desk.enter(desk.turns, $0) }, main: { [unowned self] in desk.after(0, $0) },
                                  front: { [unowned self] in front }, activate: { [unowned self] in activate($0) },
                                  isHiding: { [unowned window] in window.real.isHiding },
                                  now: { [unowned self] in desk.time }, pause: { [unowned self] in desk.pass($0) }))
        }
    }

    /// A window, its tile, and a user who clicks.
    final class Window: WindowBody {
        let desk: Desk, app: App, home: CGRect
        // The app's side.
        var place: CGRect, minimized: Bool, isClosed = false
        var minimizeTakes = 0.012, restoreTakes = 0.64, animationTakes = 0.5
        var staysOnScreen = false, answers = true, resizesOnRestore = false, reportsFocus = true
        // What went wrong for the eye.
        var glimpses = 0, appleAnimations = 0, corner: CGFloat = 0
        /// On the screen again, but the app hasn't heard of it yet.
        private var isBack = false
        // BetterDock's side.
        var trip: FlightTrip?
        var flight: WindowFlight? { trip?.flight }
        var real: RealWindow!, noted: CGRect?, plain: [WindowFlight.Goal] = [], pictures: [CGFloat] = []
        var clicksCount = true, canFly = true
        /// nil: there never is one.
        var pictureTakes: Double? = 0
        var pid: pid_t = 1, workspace: Workspace, focused = 0, flights = 0, trips = 0, hides = 0, reports: [Bool] = []
        var otherWindows = false
        /// The app's next window, large enough to hide this one.
        var next: Window?, isBehind = false, onRaise: () -> Void = {}
        lazy var isAlone: () -> Bool = { [unowned self] in !otherWindows }
        /// For a moment after it was minimized, one of its answers is wrong. Seen with Chrome.
        enum Lapse: CaseIterable { case noFrame, elsewhere, notMinimized, noAnswer, seemsGone, noSpot }
        var lapse: Lapse?, lapseLasts = 0.1, lapseEnds = -1.0
        private func lapses(_ kind: Lapse) -> Bool { lapse == kind && desk.time < lapseEnds }

        init(_ desk: Desk, _ app: App = App(), minimized: Bool, home: CGRect = CGRect(x: 200, y: 120, width: 800, height: 560)) {
            (self.desk, self.app, self.home, self.minimized, place, workspace) = (desk, app, home, minimized, home, Workspace(desk, front: minimized ? Workspace.user : 1))
            desk.windows.append(self)
            real = RealWindow(self, home: home, around: .init(
                lane: { [unowned self] in desk.enter(app, $0) }, main: { [unowned self] in desk.after(0, $0) },
                later: { [unowned self] in desk.after($0, $1) }, now: { [unowned self] in self.desk.time }, pause: { [unowned self] in self.desk.pass($0) },
                spot: { [unowned self] in lapses(.noSpot) ? nil : OffStage.spot(for: $0, dock: CGRect(x: 108, y: 982, width: 1296, height: 73), displays: [Desk.display]) },
                reachable: { OffStage.reachable($0, displays: [Desk.display]) }, remember: { [unowned self] in noted = $0 }))
        }

        var isInSight: Bool { (!minimized || isBack) && !app.isHidden && !isClosed && OffStage.isInSight(place, [Desk.display]) }

        /// Between the end of the animation and the app's own view of it, the app
        /// answers nothing and does everything afterwards.
        private var isBusy: Bool { isBack }
        private var requests: [() -> Void] = []
        private func ask(_ request: @escaping () -> Void) { if isBusy { requests.append(request) } else { request() } }

        var frame: CGRect? { answers && !isBusy && !lapses(.noFrame) ? lapses(.elsewhere) ? place.offsetBy(dx: 30, dy: 0) : place : nil }
        var isMinimized: Bool? { answers && !isBusy && !lapses(.noAnswer) ? minimized && !lapses(.notMinimized) : nil }
        var isAppHidden: Bool? { answers && !isBusy ? app.knowsHidden : nil }
        var isOnScreen: Bool { shown != nil }
        var shown: CGRect? { (!minimized || isBack) && !app.isHidden && !isClosed ? place : nil }
        var isGone: Bool { isClosed || lapses(.seemsGone) }
        func move(to origin: CGPoint) {
            guard answers, !(staysOnScreen && origin.y > 900) else { return }
            ask { [self] in place.origin = origin }
        }
        func setFrame(_ frame: CGRect) { if answers { ask { [self] in place = frame } } }
        func minimize(_ on: Bool) { ask { [self] in carryOut(on) } }
        private func carryOut(_ on: Bool) {
            guard answers, minimized != on else { return }
            let wasInSight = isInSight, isSafe = app.knowsHidden || isBehind || !OffStage.isInSight(place, [Desk.display])
            if !on || wasInSight { if !isSafe || !on && OffStage.isInSight(place, [Desk.display]) { appleAnimations += 1 } }
            let hiddenHalfway = app.isHidden && !app.knowsHidden
            desk.after(on ? (app.isHidden ? minimizeTakes : animationTakes) : restoreTakes) { [self] in
                guard !hiddenHalfway else { return } // the app was not listening yet
                if on { minimized = true; isBack = false; lapseEnds = desk.time + 0.02 + lapseLasts; return }
                isBack = true
                if resizesOnRestore { place.size = CGSize(width: 640, height: 400) }
                desk.after(0.1) { [self] in
                    guard isBack else { return }
                    minimized = false
                    // What AppKit does with a window it finds below the screen, before anything else.
                    if place.minY > 950 {
                        place.origin = CGPoint(x: min(place.minX, 1472), y: 950)
                        let seen = Desk.display.intersection(place)
                        corner = max(corner, seen.width * seen.height)
                    }
                    desk.after(0.007) { [self] in
                        isBack = false
                        let waiting = requests
                        requests = []
                        waiting.forEach { $0() }
                    }
                }
            }
        }
        func raise() { onRaise() }
        func hideApp() {
            hides += 1
            guard app.hides else { return }
            ask { [self] in
                desk.after(app.hideTakes) { [self] in
                    app.isHidden = true
                    if workspace.front == pid { workspace.pick() }
                    desk.after(0.01) { if app.isHidden { app.knowsHidden = true } }
                }
            }
        }
        func showApp() { (app.isHidden, app.knowsHidden) = (false, false) }

        func flight(to goal: WindowFlight.Goal, for trip: FlightTrip) -> WindowFlight {
            let turnTaking = trip.turnTaking!
            let new = WindowFlight(to: goal, duration: 0.34, hands: .init(
                putAway: { [unowned self] gone, done in
                    turnTaking.afterwards { [self] in
                        if let next { return real.slipBehind(next, isBehind: { [unowned self] in isBehind }, gone: gone, done) }
                        isAlone() ? real.putAway(gone: gone, done) : done(.refused)
                    }
                },
                leave: { [unowned self] in
                    turnTaking.wants(trip.goal)
                    real.leave($0)
                },
                restore: { [unowned self] in real.restore($0) },
                minimizeAgain: { [unowned self] done in
                    turnTaking.afterwards { [self] in isAlone() ? real.putAway(isOffStage: true, gone: {}, done) : real.minimizeAgain(done) }
                },
                comeHome: { [unowned self] in real.comeHome($0) },
                isVisibleAtHome: { [unowned self] in real.isVisibleAtHome },
                focus: { [unowned self] done in
                    turnTaking.mayFocus { [self] may in
                        if may { focused += 1; workspace.activate(pid) }
                        desk.after(0.03, done)
                    }
                },
                plainly: { _ in trip.goPlainly() }))
            new.draw = { [unowned self] in pictures.append($0) }
            new.onEnd = { trip.flightEnded() }
            return new
        }

        func begin(_ goal: WindowFlight.Goal) {
            trips += 1
            let new = FlightTrip(to: goal, hands: .init(
                picture: { [unowned self] ready in if let pictureTakes { desk.after(pictureTakes, ready) } },
                fly: { [unowned self] in flights += 1; return flight(to: $0, for: trip!) },
                plainly: { [unowned self] goal, done in
                    plain.append(goal)
                    if goal == .tile { real.minimizePlainly { done($0 == .done) } }
                    else { desk.after(0.5) { [self] in minimized = false; workspace.activate(pid); done(true) } }
                },
                again: { [unowned self] in begin($0) },
                ended: { [unowned self] in trip = nil },
                after: { [unowned self] in desk.after($0, $1) }), completion: { [unowned self] in reports.append($0) })
            trip = new
            new.turnTaking = workspace.turn(pid, self)
            new.start(flies: canFly)
        }

        /// What a click on the tile does.
        func click() {
            guard let trip else { return begin(minimized ? .window : .tile) }
            if clicksCount { trip.turn() }
        }

        func frameOfTheDisplay() {
            guard let flight else { return }
            flight.tick(1.0 / 120)
            let seen = Desk.display.intersection(place)
            if self.flight != nil, isInSight, !isBehind, seen.width * seen.height > 40 * 32, flight.progress > 0.01 { glimpses += 1 }
        }

        /// Nothing left behind, whatever happened before.
        func check(isMinimized wanted: Bool, _ note: @autoclosure () -> String = "") {
            precondition(trip == nil, "still on its way, \(note())")
            precondition(minimized == wanted, "minimized \(minimized), \(note())")
            precondition(place == home, "\(place), \(note())")
            precondition(!app.isHidden && noted == nil, "hidden \(app.isHidden), noted \(String(describing: noted)), \(note())")
        }
        func checkSight(_ note: @autoclosure () -> String = "") {
            precondition(glimpses == 0 && appleAnimations == 0 && corner <= 40 * 32,
                         "seen twice \(glimpses), Apple's animation \(appleAnimations), corner \(corner), \(note())")
        }
    }

    static func minimizing() {
        let desk = Desk(), window = Window(desk, minimized: false)
        window.click()
        desk.after(0.008) { precondition(!window.app.isHidden && window.pictures.last == 0, "the picture is on screen before anything happens to the window") }
        desk.after(0.2) { precondition(window.flight!.progress > 0.3 && window.minimized && !window.app.isHidden, "done long before the picture arrives") }
        desk.pass(0.6)
        window.check(isMinimized: true)
        window.checkSight()
        precondition(window.pictures.last == 1 && zip(window.pictures, window.pictures.dropFirst()).allSatisfy { $0 <= $1 } && window.plain.isEmpty)
    }

    /// With a larger window of the same app to slip behind, nothing is hidden at all.
    static func slippingBehind() {
        for takes in [0.002, 0.05, nil] as [Double?] {
            let desk = Desk(), app = App(), window = Window(desk, app, minimized: false), next = Window(desk, app, minimized: false)
            window.next = next
            if let takes { next.onRaise = { desk.after(takes) { window.isBehind = true } } }
            window.click()
            desk.after(0.03) { precondition(!app.isHidden) }
            if let takes { desk.after(takes + 0.2) { precondition(window.flight!.progress > 0.2, "doesn't wait for Apple's animation") } }
            desk.pass(3)
            precondition(window.plain == (takes == nil ? [.tile] : []), "raised too late: macOS does it")
            window.check(isMinimized: true)
            if takes != nil { window.checkSight() }
        }
        // And back, in the middle of it.
        let desk = Desk(), window = Window(desk, minimized: false), next = Window(desk, window.app, minimized: false)
        window.next = next
        next.onRaise = { window.isBehind = true }
        window.click()
        desk.after(0.15) { window.click() }
        desk.pass(4)
        window.check(isMinimized: false)
        precondition(window.plain.isEmpty)
    }

    /// The strip behind the bar, covered while Apple's animation ends there.
    static func covering() {
        final class Screen { var pictures = 0, shown = 0, isCovered = false, isGone = false, ended = 0, log: [String] = [] }
        let image = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        func cover(_ desk: Desk, _ screen: Screen, takes: @escaping (Int) -> Double? = { _ in 0.011 }) -> StripCover {
            StripCover(.init(
                picture: { takes(screen.pictures) == nil ? nil : image }, show: { _ in screen.shown += 1; screen.isCovered = true }, hide: { screen.isCovered = false },
                isGone: { screen.isGone }, ended: { screen.ended += 1 },
                background: { job in screen.pictures += 1; desk.after(takes(screen.pictures) ?? 0.011, job) }, main: { desk.after(0, $0) },
                after: { desk.after($0, $1) }, now: { desk.time }))
        }
        // As it goes: covered before the animation gets there, and until nothing is left of it.
        do {
            let desk = Desk(), screen = Screen(), cover = cover(desk, screen)
            cover.start()
            desk.after(0.05) { precondition(screen.isCovered, "the animation needs 180 ms to get there") }
            desk.after(0.52) { cover.finish() }
            desk.after(0.58) { precondition(screen.isCovered, "minimized, but still on the glass") }
            desk.after(0.6) { screen.isGone = true }
            desk.after(0.61) { precondition(screen.isCovered) }
            desk.pass(0.75)
            precondition(!screen.isCovered && screen.ended == 1 && screen.shown > 12, "\(screen.shown) pictures: what moves there goes on moving")
            let pictures = screen.pictures
            desk.pass(1)
            precondition(screen.pictures == pictures && screen.ended == 1, "and then it is quiet")
        }
        // The first picture comes very late, or never. Nobody waits, and it doesn't turn up afterwards.
        for takes in [0.9, nil] as [Double?] {
            let desk = Desk(), screen = Screen(), cover = cover(desk, screen, takes: { _ in takes })
            cover.start()
            desk.after(0.5) { screen.isGone = true; cover.finish() }
            desk.pass(3)
            precondition(!screen.isCovered && screen.ended == 1 && screen.shown <= 2)
        }
        // One missing in the middle leaves the last one where it is.
        do {
            let desk = Desk(), screen = Screen(), cover = cover(desk, screen, takes: { $0 == 4 ? nil : 0.011 })
            cover.start()
            desk.after(0.3) { precondition(screen.isCovered) }
            desk.after(0.4) { screen.isGone = true; cover.finish() }
            desk.pass(1)
            precondition(!screen.isCovered && screen.ended == 1)
        }
        // macOS never says that the window has gone. It doesn't stay for ever.
        do {
            let desk = Desk(), screen = Screen(), cover = cover(desk, screen)
            cover.start()
            desk.after(0.5) { cover.finish() }
            desk.pass(StripCover.limit + 0.1)
            precondition(!screen.isCovered && screen.ended == 1)
        }
        // Quitting, with a picture on its way. Refused before it began. Finished twice.
        do {
            let desk = Desk(), screen = Screen(), cover = cover(desk, screen)
            cover.start()
            desk.after(0.105) { cover.stop(); precondition(!screen.isCovered) }
            desk.pass(1)
            precondition(!screen.isCovered && screen.ended == 1)
            let refused = Screen(), never = cover_(desk, refused)
            never.finish()
            never.finish()
            never.start()
            desk.pass(0.5)
            precondition(refused.ended == 1 && refused.pictures == 0)
            func cover_(_ desk: Desk, _ screen: Screen) -> StripCover { StripCover(.init(picture: { image }, show: { _ in }, hide: {}, isGone: { true }, ended: { screen.ended += 1 })) }
        }
        // Afterwards nothing holds on to the pictures.
        weak var held: Screen?
        let desk = Desk()
        var last: StripCover?
        autoreleasepool {
            let screen = Screen()
            held = screen
            last = cover(desk, screen)
            last!.start()
            desk.after(0.2) { [weak screen] in screen?.isGone = true; last!.finish() }
            desk.pass(1)
        }
        precondition(held == nil && last != nil)
    }

    /// Without a picture, or where nothing can fly, macOS moves the window. That
    /// can't be stopped halfway, but a click in the meantime counts all the same.
    static func clickingWithoutFlight() {
        enum Case: CaseIterable { case late, never, cannotFly, refused }
        for startsMinimized in [false, true] {
            for kind in Case.allCases {
                for second in [nil, 0.05, 0.13, 0.2, 0.4, 0.7] as [Double?] {
                    let desk = Desk(), window = Window(desk, minimized: startsMinimized), note = "\(kind), second click at \(String(describing: second)), minimized before \(startsMinimized)"
                    switch kind {
                    case .late: window.pictureTakes = 0.26 // while macOS is at it already
                    case .never: window.pictureTakes = nil
                    case .cannotFly: window.canFly = false
                    case .refused: if startsMinimized { window.staysOnScreen = true } else { window.app.hides = false }
                    }
                    window.click()
                    if let second { desk.after(second) { window.click() } }
                    desk.pass(8)
                    window.check(isMinimized: startsMinimized == (second != nil), note)
                    precondition(window.reports.first == true && window.reports.count <= window.trips, "\(window.reports), \(note)")
                    // Nothing flies over what macOS is doing.
                    if kind == .late, second == nil { precondition(window.flights == 0 && window.plain.count == 1, note) }
                    let wanted = window.minimized ? nil : window.pid as pid_t?
                    if let wanted { precondition(window.workspace.front == wanted, "\(window.workspace.changes), \(note)") }
                }
            }
        }
        // Many of them, at any moment.
        var random = Seeded(state: 3)
        for count in [2, 3, 4, 7, 10] {
            for round in 0..<60 {
                let desk = Desk(), window = Window(desk, minimized: round % 2 == 0)
                window.pictureTakes = [0.02, 0.15, 0.19, 0.21, 0.3, nil][round % 6]
                window.canFly = round % 5 != 0
                var time = 0.0, times: [Double] = []
                for _ in 0..<count {
                    times.append(time)
                    desk.after(time) { window.click() }
                    time += Double.random(in: 0.02...0.25, using: &random)
                }
                desk.pass(time + 9)
                window.check(isMinimized: (round % 2 == 0) == (count % 2 == 0), "\(times), picture after \(String(describing: window.pictureTakes))")
            }
        }
        // Switched off: the first click decides, also when macOS does it.
        let desk = Desk(), window = Window(desk, minimized: false)
        (window.canFly, window.clicksCount) = (false, false)
        window.click()
        desk.after(0.2) { window.click() }
        desk.pass(3)
        window.check(isMinimized: true)
    }

    /// Whoever holds a flight is usually held by it as well. When it is over, both go.
    static func lettingGo() {
        final class Holder { var flight: WindowFlight? }
        for way in ["lands", "is refused", "is aborted"] {
            weak var gone: Holder?
            weak var flight: WindowFlight?
            autoreleasepool {
                let holder = Holder()
                let hands = WindowFlight.Hands(
                    putAway: { [holder] out, done in _ = holder; out(); done(way == "is refused" ? .refused : .done) }, leave: { [holder] in _ = holder; $0(.done) },
                    restore: { $0(.done) }, minimizeAgain: { $0(.done) }, comeHome: { $0(.done) }, isVisibleAtHome: { true }, focus: { $0() },
                    plainly: { [holder] _ in _ = holder })
                holder.flight = WindowFlight(to: .tile, duration: 0.1, hands: hands)
                holder.flight!.onEnd = { [holder] in _ = holder }
                holder.flight!.start()
                for _ in 0..<(way == "is aborted" ? 4 : 30) { holder.flight!.tick(1.0 / 120) }
                if way == "is aborted" { holder.flight!.abort() }
                precondition(holder.flight!.isOver)
                (gone, flight) = (holder, holder.flight)
            }
            precondition(gone == nil && flight == nil, "still in memory after it \(way)")
        }
    }

    static func restoring() {
        for takes in [0.5, 0.64, 1.2] {
            let desk = Desk(), window = Window(desk, minimized: true)
            window.restoreTakes = takes
            window.click()
            desk.after(0.04) { precondition(window.noted == window.home, "written down while it is off the screen") }
            desk.after(0.4) { if takes > 0.5 { precondition(window.flight?.awaitsWindow == true, "arrived, and waits for the real window") } }
            desk.pass(2)
            window.check(isMinimized: false, "\(takes)")
            window.checkSight("\(takes)")
            precondition(window.pictures.last == 0 && window.plain.isEmpty)
        }
        // An app that gives its window another size when it comes back.
        let desk = Desk(), window = Window(desk, minimized: true)
        window.resizesOnRestore = true
        window.click()
        desk.pass(2)
        window.check(isMinimized: false)
        // Another window of the same app is no obstacle on the way back.
        let second = Window(desk, minimized: true)
        second.otherWindows = true
        second.click()
        desk.pass(2)
        second.check(isMinimized: false)
        precondition(second.plain.isEmpty)
    }

    /// The last click decides, whenever the clicks come.
    static func clicking() {
        var random = Seeded(state: 7), turned = 0
        for count in [1, 2, 3, 10] {
            for startsMinimized in [false, true] {
                for hideTakes in [0.01, 0.04] {
                    for round in 0..<40 {
                        let desk = Desk(), window = Window(desk, minimized: startsMinimized)
                        window.app.hideTakes = hideTakes
                        window.restoreTakes = Double.random(in: 0.5...1.2, using: &random)
                        var times: [Double] = [], time = 0.0
                        for _ in 0..<count {
                            times.append(time)
                            desk.after(time) {
                                if window.flight != nil { turned += 1 }
                                window.click()
                            }
                            time += Double.random(in: 0.002...(round % 2 == 0 ? 0.12 : 0.6), using: &random)
                        }
                        desk.pass(time + 6)
                        window.check(isMinimized: startsMinimized != (count % 2 == 1), "\(count) clicks at \(times)")
                        window.checkSight("\(count) clicks at \(times)")
                        precondition(window.plain.isEmpty, "\(times)")
                    }
                }
            }
        }
        precondition(turned > 1000, "most of them came during a flight: \(turned)")
        // A click is seen in the very next frame, from where the picture is.
        let desk = Desk(), window = Window(desk, minimized: false)
        var before: CGFloat = 0
        window.click()
        desk.after(0.2) { before = window.flight!.progress; window.click() }
        desk.after(0.22) { precondition(window.flight!.progress < before && window.flight!.progress > before - 0.1) }
        desk.pass(4)
        window.check(isMinimized: false)
        // Switched off, as in Apple's Dock: whoever clicks too early has not clicked.
        let slow = Window(desk, minimized: false)
        slow.clicksCount = false
        for time in [0, 0.05, 0.12, 0.3] { desk.after(time) { slow.click() } }
        desk.pass(3)
        slow.check(isMinimized: true)
    }

    /// The app is in front when its window is wanted, from the click on. Otherwise
    /// the one from before.
    static func turns() {
        var random = Seeded(state: 5), atOnce = 0, waited = 0, single = 0
        for count in [1, 2, 3, 4, 10] {
            for isAlone in [true, false] {
                for round in 0..<60 {
                    let desk = Desk(), window = Window(desk, minimized: true), workspace = Workspace(desk, front: Workspace.user)
                    window.workspace = workspace
                    if !isAlone {
                        // The app's other window is large enough to slip behind.
                        let next = Window(desk, window.app, minimized: false)
                        next.onRaise = { window.isBehind = true }
                        (window.next, window.otherWindows) = (next, true)
                    }
                    workspace.takes = Double.random(in: 0.002...0.03, using: &random)
                    window.restoreTakes = Double.random(in: 0.5...0.8, using: &random)
                    var time = 0.0, times: [Double] = []
                    for index in 1...count {
                        let gap = Double.random(in: 0.002...(round % 2 == 0 ? 0.08 : 0.4), using: &random), wanted = index % 2 == 1 ? window.pid : Workspace.user
                        times.append(time)
                        var mustWait = false, hides = 0
                        desk.after(time) { window.click(); mustWait = window.real.isHiding; hides = window.hides }
                        // The last click, or one with enough time to see it. Only an app that
                        // is hidden right now can't be activated yet.
                        if gap > 0.2 || index == count {
                            desk.after(time + 0.19) {
                                mustWait = mustWait || window.real.isHiding || window.hides > hides
                                // Landed and minimized anew, an app with another window stays in front.
                                if !isAlone, window.flights > 1 { return }
                                if mustWait { waited += 1; return }
                                atOnce += 1
                                precondition(workspace.front == wanted, "click \(index) of \(count) at \(times): \(workspace.front) in front, \(workspace.changes)")
                            }
                        }
                        time += gap
                    }
                    desk.pass(time + 7)
                    let note = "\(count) clicks at \(times), \(workspace.changes)"
                    window.check(isMinimized: count % 2 == 0, note)
                    if isAlone || window.flights == 1 { precondition(workspace.front == (count % 2 == 1 ? window.pid : Workspace.user), note) }
                    precondition(window.flights > 1 || workspace.picks == 0, "macOS had to pick: \(note)")
                    single += window.flights == 1 && count > 1 ? 1 : 0
                }
            }
        }

        precondition(atOnce > 800 && waited < atOnce / 10 && single > 200, "\(atOnce) at once, \(waited) had to wait, \(single) in one flight")

        // Minimized from the front, and wanted back while it is being hidden: macOS has picked somebody by then.
        for delay in [0.02, 0.03, 0.05, 0.1, 0.3] {
            let desk = Desk(), window = Window(desk, minimized: false), workspace = Workspace(desk, front: 1)
            window.workspace = workspace
            window.click()
            desk.after(delay) { window.click() }
            desk.pass(5)
            window.check(isMinimized: false, "\(delay)")
            window.checkSight("\(delay)")
            precondition(workspace.front == window.pid, "\(delay) \(workspace.changes)")
        }

        // The user goes on to a third app while the window is on its way: it arrives, but the keyboard stays.
        let desk = Desk(), window = Window(desk, minimized: true), workspace = Workspace(desk, front: Workspace.user)
        window.workspace = workspace
        window.click()
        desk.after(0.3) { workspace.set(77) }
        desk.pass(4)
        window.check(isMinimized: false)
        precondition(workspace.front == 77 && window.focused == 0)
        // And putting a window away doesn't bring the first app back then.
        let second = Window(desk, minimized: true)
        second.workspace = workspace
        second.click()
        desk.after(0.2) { workspace.set(78); second.click() }
        desk.pass(4)
        second.check(isMinimized: true)
        precondition(workspace.front == 78)

        // Two apps, one click each. The second is the one the user wants.
        let one = Window(desk, minimized: true), two = Window(desk, minimized: true)
        (one.workspace, two.workspace, two.pid) = (workspace, workspace, 2)
        one.click()
        desk.after(0.15) { two.click() }
        desk.pass(5)
        one.check(isMinimized: false)
        two.check(isMinimized: false)
        precondition(workspace.front == 2 && workspace.changes.suffix(2) == [1, 2], "no going back and forth: \(workspace.changes)")
    }

    static func sideBySide() {
        var random = Seeded(state: 11)
        for sharesApp in [true, false] {
            for _ in 0..<60 {
                let desk = Desk(), app = App()
                let one = Window(desk, app, minimized: true), two = Window(desk, sharesApp ? app : App(), minimized: true, home: CGRect(x: 60, y: 80, width: 500, height: 400))
                var clicks = [0, 0], time = 0.0
                for _ in 0..<6 {
                    let index = Int.random(in: 0...1, using: &random)
                    clicks[index] += 1
                    desk.after(time) { [one, two][index].click() }
                    time += Double.random(in: 0.002...0.3, using: &random)
                }
                // The app may only be hidden while its other window is flying or minimized.
                one.isAlone = { !sharesApp || two.flight != nil || two.minimized }
                two.isAlone = { !sharesApp || one.flight != nil || one.minimized }
                desk.pass(time + 14)
                one.check(isMinimized: clicks[0] % 2 == 0, "\(sharesApp) \(clicks)")
                two.check(isMinimized: clicks[1] % 2 == 0, "\(sharesApp) \(clicks)")
            }
        }
    }

    static func failing() {
        // The app doesn't hide, or not in time: the usual way, at once.
        for takes in [nil, 0.3, 0.8] as [Double?] {
            let desk = Desk(), window = Window(desk, minimized: false)
            if let takes { window.app.hideTakes = takes } else { window.app.hides = false }
            window.click()
            desk.after(0.19) { precondition(window.flight == nil && window.plain == [.tile] && window.pictures.allSatisfy { $0 == 0 }) }
            desk.pass(5)
            window.check(isMinimized: true, "\(String(describing: takes))")
        }
        // A window that insists on staying on the screen: macOS does it, and nothing was seen before.
        let desk = Desk(), stubborn = Window(desk, minimized: true)
        stubborn.staysOnScreen = true
        stubborn.click()
        desk.pass(3)
        precondition(stubborn.plain == [.window] && stubborn.pictures.allSatisfy { $0 == 1 })
        stubborn.check(isMinimized: false)
        // It never comes back from there: home first, then the usual way.
        let stuck = Window(desk, minimized: true)
        stuck.restoreTakes = 60
        stuck.click()
        desk.pass(4)
        precondition(stuck.plain == [.window] && stuck.place == stuck.home && stuck.noted == nil && !stuck.app.isHidden)
        // Closed on the way.
        let closed = Window(desk, minimized: true)
        closed.click()
        desk.after(0.3) { closed.isClosed = true }
        desk.pass(3)
        precondition(closed.flight == nil && closed.plain.isEmpty)
        // The app stops answering while its window is away: that stays written down.
        let silent = Window(desk, minimized: true)
        silent.click()
        desk.after(0.3) { silent.answers = false }
        desk.pass(8)
        precondition(silent.flight == nil && silent.noted == silent.home && silent.place != silent.home)
    }

    /// One wrong answer is no reason to leave it to macOS, whose own animation would play.
    /// The app is asked again, and meanwhile the picture flies on.
    static func asking() {
        for lapse in Window.Lapse.allCases {
            // A window that is gone for longer really is.
            for (lasts, second) in [(0.03, 0.08), (0.03, 0.1), (0.1, 0.09), (0.1, 0.14), (0.25, 0.1), (0.25, 0.2), (0.25, 0.3)] where lapse != .seemsGone || lasts < 0.05 {
                // Minimized, and clicked again on the way.
                let desk = Desk(), window = Window(desk, minimized: false)
                window.app.hideTakes = 0.01
                (window.lapse, window.lapseLasts) = (lapse, lasts)
                window.click()
                desk.after(second) { window.click() }
                desk.pass(5)
                window.check(isMinimized: false, "\(lapse) for \(lasts), clicked after \(second)")
                window.checkSight("\(lapse) for \(lasts), clicked after \(second)")
                precondition(window.plain.isEmpty, "\(lapse) for \(lasts), clicked after \(second): macOS did it")
            }
        }
    }

    static func places() {
        let home = CGRect(x: 200, y: 120, width: 800, height: 560), main = Desk.display
        let below = CGRect(x: 108, y: 982, width: 1296, height: 73), leftDock = CGRect(x: -73, y: 100, width: 73, height: 700), rightDock = CGRect(x: 1512, y: 100, width: 73, height: 700)
        func spot(_ dock: CGRect, _ others: [CGRect] = [], _ frame: CGRect? = nil) -> CGPoint? { OffStage.spot(for: frame ?? home, dock: dock, displays: [main] + others) }
        for dock in [below, leftDock, rightDock] {
            let place = CGRect(origin: spot(dock)!, size: home.size)
            precondition(!OffStage.isInSight(place, [main]) && !place.insetBy(dx: -40, dy: -40).intersects(main), "\(place)")
        }
        precondition(spot(CGRect(x: 108, y: 900, width: 1296, height: 73)) == nil, "Apple's Dock can be seen, and its animation with it")
        // A second display where the window would wait.
        precondition(spot(below, [CGRect(x: 0, y: 982, width: 1920, height: 1080)]) == nil)
        precondition(spot(leftDock, [CGRect(x: -1920, y: 0, width: 1920, height: 1080)]) == nil)
        // Beside the screen too, where being pulled up doesn't show. On the free side if there is one.
        precondition(spot(below)!.x > main.maxX)
        let right = CGRect(x: 1512, y: 0, width: 1920, height: 1300), left = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        precondition(spot(below, [right])!.x + home.width < main.minX && spot(below, [left])!.x > main.maxX)
        // Taken on both sides: straight below, if the two reach no lower there.
        let middle = spot(below, [right, left])!
        precondition(middle.x > main.minX && middle.x + home.width < main.maxX && middle.y > main.maxY)
        precondition(spot(below, [right, left], CGRect(x: 0, y: 33, width: 1700, height: 800)) == nil)
        // On the other display, with Apple's Dock on the main one: still behind the main one's edge.
        precondition(spot(below, [right], CGRect(x: 1700, y: 200, width: 600, height: 400))!.x + 600 < main.minX)
        // A display that is gone when the window comes home.
        let lost = OffStage.reachable(CGRect(x: 2000, y: 200, width: 600, height: 400), displays: [main])
        precondition(OffStage.isInSight(lost, [main]) && lost.size == CGSize(width: 600, height: 400) && OffStage.reachable(home, displays: [main]) == home)
    }

    /// BetterDock ended while a window was off the screen.
    static func recovering() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("flights-\(getpid()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let desk = Desk(), window = Window(desk, minimized: false)
        FlightRecovery(file: file).note(getpid(), 7, home: window.home)
        window.place.origin = CGPoint(x: 200, y: 1042)
        func next() -> FlightRecovery { FlightRecovery(file: file) }
        window.answers = false
        next().repair(displays: [Desk.display], body: { _ in window })
        precondition(!next().isEmpty, "it didn't answer: try again later")
        window.answers = true
        next().repair(displays: [Desk.display], body: { _ in window })
        precondition(window.place == window.home && next().isEmpty && !FileManager.default.fileExists(atPath: file.path))
        // Another process with the same number is none of our business.
        next().note(getpid(), 7, home: window.home)
        window.place.origin.y = 1042
        next().repair(displays: [Desk.display], started: { _ in 1 }, body: { _ in window })
        precondition(window.place.minY == 1042 && next().isEmpty)
        // Back in sight already: left where the user has it.
        next().note(getpid(), 7, home: window.home)
        window.place.origin = CGPoint(x: 5, y: 40)
        next().repair(displays: [Desk.display], body: { _ in window })
        precondition(window.place.minX == 5 && next().isEmpty)
        precondition(FlightRecovery.started(getpid()).map { abs($0 - Date().timeIntervalSince1970) < 3600 } == true)
    }

    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}
