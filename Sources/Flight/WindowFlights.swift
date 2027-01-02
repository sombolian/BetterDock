import AppKit
import os

/// Minimizes windows into their tile in our bar and brings them back out of it.
/// Whatever can't be done this way is left to macOS.
final class WindowFlights {
    struct Landing {
        var icon: CGRect
        var edge: DockEdge
        /// The icon itself, for an effect that turns into it.
        var face: FlightIcon?
    }
    enum Reports { case atStart, atEnd }

    /// Where a window's tile is on screen, or would be if the bar weren't hidden.
    var landing: (WindowInfo) -> Landing? = { _ in nil }
    var mayTouch: (NSRunningApplication) -> Bool = { _ in true }
    var taste: () -> FlightTaste = { FlightTaste() }
    /// A click during a flight turns it round. Otherwise it is ignored, as in Apple's Dock.
    var turnsRound: () -> Bool = { true }

    private struct Trip {
        var window: WindowInfo
        var number: Int
        var real: RealWindow
        var trip: FlightTrip
    }

    /// Where a window has just landed. The engine and the app in front catch up
    /// a moment later, and a click in between must not be misunderstood.
    private struct Landed { var window: WindowInfo; var goal: WindowFlight.Goal; var at: TimeInterval }

    /// Only why, never which window.
    private static let log = Logger(subsystem: "com.sombolian.betterdock", category: "flight")
    private let engine = WindowEngine.shared
    private let recovery = FlightRecovery()
    private let pictures = FlightPictures()
    private var trips: [WindowInfo.ID: Trip] = [:]
    private var last: Landed?
    private var count = 0
    private var lanes: [pid_t: DispatchQueue] = [:]
    private var covers: [CGWindowID: StripCover] = [:]
    /// Windows on their way out behind another one. Read while a strip's picture is taken.
    private let leaving = OSAllocatedUnfairLock(initialState: Set<CGWindowID>())
    /// Where Apple's hidden Dock is. Asking takes a moment, so this is from last time.
    private var dock: CGRect?
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// After a crash in the middle of a flight, a window may still be off the screen.
    func start() {
        repair(after: [0, 3, 15, 60])
        findDock()
        // The very first picture takes longer than all others. Better now than at the first click.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, let any = self.engine.windows.first(where: { !$0.isMinimized && $0.pid != getpid() }) else { return }
            self.pictures.get(any)
        }
    }

    private func findDock() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let dock = AppleDockReader.shared.frame()
            DispatchQueue.main.async { self?.dock = dock }
        }
    }

    // MARK: What the user asks for

    /// True when this is taken care of, whichever way. `completion` is called once in any case.
    func take(_ command: WindowCommand, _ window: WindowInfo, reports: Reports, completion: ((Bool) -> Void)?) -> Bool {
        guard command == .minimize || command == .focus else { return false }
        if let trip = trips[window.id]?.trip {
            let goal = command == .focus ? .window : trip.goal.other
            if goal != trip.goal, turnsRound() { trip.turn() }
            DispatchQueue.main.async { completion?(true) }
            return true
        }
        // What the caller holds can be a moment old.
        let window = engine.windows.first { $0.id == window.id } ?? window
        if command == .focus, !window.isMinimized { return false }
        return begin(window, window.isMinimized ? .window : .tile, reports, completion)
    }

    /// The mouse button is down, and this window will probably fly when it is released.
    func prepare(_ window: WindowInfo) {
        guard trips[window.id] == nil, let app = engine.app(window.pid),
              canFly(window, of: app, to: window.isMinimized ? .window : .tile, WindowServer.onScreen()) else { return }
        pictures.get(window)
    }

    /// A click on a tile while one of its windows is on its way, or has only just arrived.
    func clicked(_ pids: [pid_t]) -> Bool {
        if let trip = trips.values.filter({ pids.contains($0.window.pid) }).max(by: { $0.number < $1.number }) {
            if turnsRound() { trip.trip.turn() }
            return true
        }
        guard turnsRound(), let last, Self.now - last.at < 0.4, pids.contains(last.window.pid) else { return false }
        return begin(last.window, last.goal.other, .atEnd, nil)
    }

    /// Which of these would fly into their tile right now.
    func flyable(_ windows: [WindowInfo]) -> Set<WindowInfo.ID> {
        let surfaces = WindowServer.onScreen()
        return Set(windows.filter { window in
            guard trips[window.id] == nil, !window.isMinimized, let app = engine.app(window.pid) else { return false }
            return canFly(window, of: app, to: .tile, surfaces) && landing(window) != nil
        }.map(\.id))
    }

    /// Before quitting: every window where it belongs, no app left hidden.
    func finishAll() {
        for trip in trips.values {
            trip.trip.abort()
            trip.real.finishNow(isWanted: trip.trip.goal == .window)
        }
        covers.values.forEach { $0.stop() }
        trips = [:]
    }

    // MARK: Whether

    private func canFly(_ window: WindowInfo, of app: NSRunningApplication, to goal: WindowFlight.Goal,
                        _ surfaces: @autoclosure () -> [WindowServer.Surface]) -> Bool {
        guard canMove(window, of: app), window.frame.width > 40, window.frame.height > 40, CGPreflightScreenCaptureAccess() else { return false }
        return goal == .window || window.isOnCurrentSpace && way(window, surfaces()) != nil
    }

    private func canMove(_ window: WindowInfo, of app: NSRunningApplication) -> Bool {
        mayTouch(app) && window.pid != getpid() && !app.isTerminated && !app.isHidden && !window.isFullscreen
    }

    private func way(_ window: WindowInfo, _ surfaces: [WindowServer.Surface]) -> Curtain.Way? {
        let path = dock.flatMap { dock in
            landing(window).flatMap { Curtain.path(from: window.frame, dock: dock, displays: OffStage.displays(), strip: strip($0)) }
        }
        let windows = engine.windows(of: [window.pid])
        return Curtain.way(for: window.windowID, of: window.pid, recent: windows.map(\.windowID),
                           flying: Set(trips.values.filter { $0.trip.phase == .flying }.map(\.window.windowID)),
                           active: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                           hasElsewhere: windows.contains { !$0.isOnCurrentSpace && !$0.isMinimized && trips[$0.id] == nil }, path: path, surfaces)
    }

    /// How far our bar reaches into the screen, with a little to spare. Nothing while it is hidden.
    private func strip(_ landing: Landing) -> CGFloat {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(landing.icon) })?.frame else { return 4 }
        let reach = switch landing.edge {
        case .bottom: landing.icon.maxY - screen.minY
        case .left: landing.icon.maxX - screen.minX
        case .right: screen.maxX - landing.icon.minX
        }
        return max(4, reach + landing.icon.width * 0.6)
    }

    // MARK: The trip

    /// Flies if it can, and otherwise lets macOS do it. False when neither is ours to do.
    @discardableResult
    private func begin(_ window: WindowInfo, _ goal: WindowFlight.Goal, _ reports: Reports, _ completion: ((Bool) -> Void)?) -> Bool {
        guard let app = engine.app(window.pid), canMove(window, of: app), goal == .window || window.isOnCurrentSpace else { return false }
        let landing = canFly(window, of: app, to: goal, WindowServer.onScreen()) ? landing(window) : nil
        findDock()
        count += 1
        let real = real(window, of: app), pictures = pictures
        var picture: CGImage?
        weak var itself: FlightTrip?
        let trip = FlightTrip(to: goal, hands: .init(
            picture: { ready in pictures.get(window) { picture = $0; ready() } },
            fly: { [unowned self] goal in
                let shape = FlightShape(window: ScreenSpace.flip(window.frame), tile: landing!.icon, edge: landing!.edge, effect: taste().effect, icon: landing!.face)
                return flight(itself!, window, real, FlightStage(shape: shape, picture: picture!), to: goal, taste().duration(of: shape.effect))
            },
            plainly: { [weak self] goal, done in
                Self.log.notice("macOS \(goal == .tile ? "minimizes" : "restores", privacy: .public): \(landing == nil ? "can't fly" : picture == nil ? "no picture" : "refused", privacy: .public)")
                switch goal {
                case .tile: real.minimizePlainly { done($0 == .done) }
                case .window: self?.engine.performNow(.focus, on: window, completion: done)
                }
            },
            again: { [weak self] goal in self?.begin(window, goal, .atEnd, nil) },
            ended: { [weak self] in self?.ended(window, itself?.goal ?? goal) }), completion: completion)
        itself = trip
        trip.turnTaking = FlightTurn(window.pid, .init(isHiding: { real.isHiding }))
        if reports == .atStart { trip.onStart = { [weak trip] in trip?.reportEarly() } }
        trips[window.id] = Trip(window: window, number: count, real: real, trip: trip)
        trip.start(flies: landing != nil)
        return true
    }

    private func real(_ window: WindowInfo, of app: NSRunningApplication) -> RealWindow {
        let lane = lanes[window.pid] ?? DispatchQueue(label: "dock.flight", qos: .userInteractive)
        lanes[window.pid] = lane
        let recovery = recovery
        return RealWindow(AXBody(app, window.windowID), home: window.frame, around: .init(lane: { lane.async(execute: $0) }, remember: { home in
            if let home { recovery.note(window.pid, window.windowID, home: home) } else { recovery.forget(window.windowID) }
        }, note: { Self.log.notice("\($0, privacy: .public)") }))
    }

    private func flight(_ trip: FlightTrip, _ window: WindowInfo, _ real: RealWindow, _ stage: FlightStage,
                        to goal: WindowFlight.Goal, _ duration: TimeInterval) -> WindowFlight {
        let flight = WindowFlight(to: goal, duration: duration, hands: .init(
            // Hidden while it is active, macOS would pick who comes next. Put away again
            // on the way, the app from before gets its turn first.
            putAway: { [weak self] gone, done in
                trip.turnTaking?.afterwards { if let self { self.putAway(window, real, gone, done) } else { done(.refused) } }
            },
            leave: {
                // Hiding it a moment ago has given the focus to another app.
                trip.turnTaking?.wants(trip.goal)
                real.leave($0)
            },
            restore: { real.restore($0) },
            minimizeAgain: { [weak self] done in
                trip.turnTaking?.afterwards {
                    // Hiding is quicker than Apple's animation.
                    if self?.way(window, WindowServer.onScreen()) == .hideApp { real.putAway(isOffStage: true, gone: {}, done) } else { real.minimizeAgain(done) }
                }
            },
            comeHome: { real.comeHome($0) },
            isVisibleAtHome: { real.isVisibleAtHome },
            focus: { [weak self] done in
                trip.turnTaking?.mayFocus { if $0 { self?.focus(window, done) } else { real.raise { _ in done() } } }
            },
            plainly: { _ in trip.goPlainly() }))
        flight.draw = { [weak stage, weak flight] in
            stage?.show($0)
            stage?.catchesClicks = flight?.awaitsWindow == true
        }
        flight.onEnd = {
            stage.close()
            trip.flightEnded()
        }
        // Drawn where it begins before the panel is there.
        stage.show(flight.progress)
        stage.open { [weak flight] in flight?.tick($0) }
        return flight
    }

    private func putAway(_ window: WindowInfo, _ real: RealWindow, _ gone: @escaping () -> Void, _ done: @escaping (RealWindow.Answer) -> Void) {
        let id = window.windowID
        // Another window of the app may have opened in the meantime, or moved.
        switch way(window, WindowServer.onScreen()) {
        case .hideApp: real.putAway(gone: gone, done)
        case .behind(let next):
            guard let app = engine.app(window.pid) else { return done(.refused) }
            let cover = cover(window, next)
            real.slipBehind(AXBody(app, next), isBehind: { Curtain.isBehind(id, next, WindowServer.onScreen()) }, gone: {
                cover?.start()
                gone()
            }) {
                cover?.finish()
                done($0)
            }
        case nil: done(.refused)
        }
    }

    /// For the part of Apple's animation the next window doesn't hide.
    private func cover(_ window: WindowInfo, _ next: CGWindowID) -> StripCover? {
        let id = window.windowID
        guard covers[id] == nil, let dock, let frame = WindowServer.surfaces([next])[next]?.frame,
              let strip = Curtain.strip(beyond: frame, dock: dock, displays: OffStage.displays()) else { return nil }
        let panel = StripPanel(strip), leaving = leaving
        leaving.withLock { _ = $0.insert(id) }
        let cover = StripCover(.init(
            picture: { StripPicture.take(strip, without: leaving.withLock { $0 }) }, show: panel.show, hide: panel.hide,
            isGone: { WindowServer.surfaces([id])[id]?.isOnScreen != true },
            ended: { [weak self] in
                leaving.withLock { _ = $0.remove(id) }
                self?.covers[id] = nil
            }))
        covers[id] = cover
        return cover
    }

    /// Doesn't wait long for an app that won't come forward.
    private func focus(_ window: WindowInfo, _ done: @escaping () -> Void) {
        var isDone = false
        let finish = {
            guard !isDone else { return }
            isDone = true
            done()
        }
        engine.performNow(.focus, on: window) { _ in finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: finish)
    }

    private func ended(_ window: WindowInfo, _ goal: WindowFlight.Goal) {
        trips[window.id] = nil
        last = Landed(window: window, goal: goal, at: Self.now)
        guard trips.isEmpty else { return }
        lanes = [:]
        if !recovery.isEmpty { repair(after: [1, 3, 10, 30]) }
    }

    /// Never while a window is meant to be off the screen.
    private func repair(after delays: [TimeInterval]) {
        guard let delay = delays.first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.recovery.isEmpty else { return }
            guard self.trips.isEmpty else { return self.repair(after: delays) }
            let recovery = self.recovery
            DispatchQueue.global(qos: .userInitiated).async { recovery.repair() }
            self.repair(after: Array(delays.dropFirst()))
        }
    }
}

/// The clear panel a picture flies across, driven by the display it is on.
private final class FlightStage: NSObject {
    private let panel: FloatingPanel
    private let view: FlightView
    private let place: CGRect
    private var shield: FloatingPanel?
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private var tick: (TimeInterval) -> Void = { _ in }

    init(shape: FlightShape, picture: CGImage) {
        // Over every window, under the bar: the picture disappears behind its icon.
        // One that turns into the icon lands on it.
        panel = FloatingPanel(level: NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) + (shape.landsOnTop ? 1 : -1)))
        // Room for the shadow.
        let area = shape.reach.insetBy(dx: -60, dy: -60).integral
        view = FlightView(shape: shape, picture: picture, covering: area)
        place = shape.window
        super.init()
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        panel.contentView = view
        panel.setFrame(area, display: false)
    }

    func show(_ progress: CGFloat) { view.show(progress) }

    /// The picture looks like the window already. A click on it must not reach
    /// whatever lies behind.
    var catchesClicks = false {
        didSet {
            guard catchesClicks != oldValue else { return }
            guard catchesClicks else { shield?.orderOut(nil); shield = nil; return }
            let shield = FloatingPanel(level: panel.level)
            shield.hasShadow = false
            shield.ignoresMouseEvents = false
            shield.setFrame(place, display: false)
            shield.orderFrontRegardless()
            self.shield = shield
        }
    }

    func open(_ tick: @escaping (TimeInterval) -> Void) {
        self.tick = tick
        panel.orderFrontRegardless()
        let link = view.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        // A late frame doesn't make the picture jump.
        let elapsed = last.map { min(0.034, max(0, link.targetTimestamp - $0)) } ?? link.duration
        last = link.targetTimestamp
        tick(elapsed)
    }

    func close() {
        link?.invalidate()
        link = nil
        tick = { _ in }
        catchesClicks = false
        panel.orderOut(nil)
        panel.contentView = nil
    }
}
