import AppKit
import Combine

/// Keeps zoomed and tiled windows clear of the bar. Works only when a window has
/// changed, and never while a mouse button is down.
///
/// A plain zoom is answered before the screen shows it, an animated one the
/// moment its app is done. Everything less clear waits until things are still.
final class WindowFitter {
    /// Where windows come from and how they are moved. Tests bring their own.
    struct Source {
        var windows: () -> [WindowInfo]
        var changed: AnyPublisher<Void, Never>
        var setFrame: (CGRect, WindowInfo, @escaping (CGRect?) -> Void) -> Void
        var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
        /// A window and the size its app has just given it, well before `changed`.
        var resized: AnyPublisher<(WindowInfo.ID, CGRect), Never> = Empty().eraseToAnyPublisher()
        /// Whose windows `resized` is about.
        var follow: (Set<pid_t>) -> Void = { _ in }
        /// The app is still moving it, and would undo what anyone else sets.
        var isMoving: (WindowInfo) -> Bool = { _ in false }
        /// Seconds since the user could have asked for a new size, with a click or a shortcut.
        var sinceCommand: () -> TimeInterval = { .infinity }

        static let engine: Source = {
            let watch = FrameWatch()
            return Source(
                windows: { WindowEngine.shared.windows }, changed: WindowEngine.shared.changed.eraseToAnyPublisher(),
                setFrame: { WindowEngine.shared.setFrame($0, of: $1, completion: $2) },
                resized: watch.resized.map { (WindowInfo.key($0.pid, $0.windowID), $0.frame) }.eraseToAnyPublisher(),
                follow: { watch.follow($0) },
                isMoving: { LiveResize.isOn($0.windowID) },
                sinceCommand: {
                    // Plain typing is no command. The keys of a shortcut are still down when the window starts to move.
                    CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: [.maskControl, .maskCommand])
                        ? CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseUp) : 0
                })
        }()
    }

    /// Empty switches it off.
    var zones: [WindowSpace.Zone] = [] {
        didSet { if zones != oldValue { zonesChanged() } }
    }

    private struct Known {
        var change = WindowSpace.Change()
        /// When we resized it.
        var attempts: [TimeInterval] = []
        /// It answered and kept its size.
        var refusals = 0
        /// It didn't answer at all.
        var silences = 0
        /// The frame we gave it last, and when its app took it back.
        var ours: CGRect?
        var undone: [TimeInterval] = []
        /// Its app puts it back every time.
        var fights = false
        /// When it last began to grow at the user's command.
        var commanded: TimeInterval?
        /// Our last word came at once, maybe while the app was still at it.
        var wasQuick = false
    }

    private let source: Source
    /// Shortens every wait in tests.
    private let pace: Double
    private var known: [WindowInfo.ID: Known] = [:]
    /// Windows that made room for the bar as it was, waiting to be fitted to the new one.
    private var refits: [WindowInfo.ID: WindowSpace.Fitted] = [:]
    private var lastZones: [WindowSpace.Zone] = []
    /// Windows whose app is still moving them, with the last size it gave them.
    private var moving: [WindowInfo.ID: CGRect] = [:]
    private var subscriptions: [AnyCancellable] = []
    private var pending: DispatchWorkItem?
    private var waitingSince: TimeInterval?
    private var mouseUp: [Any] = []
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init(source: Source = .engine, pace: Double = 1) {
        self.source = source
        self.pace = pace
    }

    func start() {
        subscriptions = [
            source.changed.sink { [weak self] in
                self?.noteHand()
                self?.follow()
                self?.schedule()
            },
            source.resized.sink { [weak self] in self?.answer($0, $1) }
        ]
        follow()
        schedule()
    }

    func stop() {
        subscriptions = []
        moving = [:]
        follow()
        pending?.cancel()
        stopWaitingForMouse()
    }

    private var isRunning: Bool { !subscriptions.isEmpty }

    private func after(_ seconds: Double, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds * pace, execute: work)
    }

    private func follow() { source.follow(isRunning && !zones.isEmpty ? Set(source.windows().map(\.pid)) : []) }

    // MARK: When to look

    /// Zoom animations report frames on the way. Look once things are still.
    private func schedule() {
        guard isRunning, !zones.isEmpty else { return }
        let first = waitingSince ?? now
        waitingSince = first
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.check() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (now - first > 0.8 * pace ? 0 : 0.18 * pace), execute: work)
    }

    /// A size that changes under a pressed mouse button is the user's own.
    private func noteHand() {
        guard !zones.isEmpty, source.isMouseDown() else { return }
        for window in source.windows() {
            guard let previous = known[window.id]?.change.previous,
                  abs(previous.width - window.frame.width) >= 1 || abs(previous.height - window.frame.height) >= 1 else { continue }
            known[window.id]?.change.isByHand = true
        }
    }

    private func zonesChanged() {
        follow()
        guard !zones.isEmpty else { return }
        for window in source.windows() {
            known[window.id]?.refusals = 0
            known[window.id]?.silences = 0
            known[window.id]?.fights = false
            known[window.id]?.undone = []
            guard let old = zone(of: window.frame, in: lastZones) else { continue }
            if let fitted = known[window.id]?.change.fitted, WindowSpace.close(fitted.frame, window.frame) {
                refits[window.id] = fitted
            } else if refits[window.id] == nil, let asked = WindowSpace.asked(by: window.frame, in: old) {
                refits[window.id] = WindowSpace.Fitted(frame: window.frame, asked: asked)
            }
        }
        lastZones = zones
        schedule()
    }

    private func check() {
        waitingSince = nil
        guard !source.isMouseDown() else { return waitForMouse() }
        let windows = source.windows(), ids = Set(windows.map(\.id))
        known = known.filter { ids.contains($0.key) }
        var isEarly = false
        for window in windows where isInPlay(window) && moving[window.id] == nil {
            // For a moment the list still shows what we have just put right.
            if let last = known[window.id]?.attempts.last, now - last < 0.25 * pace { isEarly = true } else { look(at: window) }
        }
        refits = refits.filter { ids.contains($0.key) }
        if isEarly { schedule() }
    }

    private func look(at window: WindowInfo) {
        // What we set now would be gone, and what we see now is only on the way.
        if refits[window.id] != nil || known[window.id]?.change.previous != window.frame, source.isMoving(window) { return waitForEnd(of: window.id) }
        fit(window)
    }

    private func fit(_ window: WindowInfo, quickly: Bool = false) {
        if let fitted = refits.removeValue(forKey: window.id) { refit(window, fitted) } else { consider(window, quickly: quickly) }
    }

    /// An app has just sized a window. When that is plainly a zoom or a tile, it
    /// gets the right size before the wrong one is ever drawn.
    private func answer(_ id: WindowInfo.ID, _ frame: CGRect) {
        guard !source.isMouseDown() else { return }
        if moving[id] != nil { moving[id] = frame; return }
        guard let zone = zone(of: frame, in: zones), WindowSpace.isUnderBar(frame, zone),
              var window = source.windows().first(where: { $0.id == id }), isInPlay(window) else { return }
        noteCommand(id)
        if source.isMoving(window) {
            waitForEnd(of: id)
            moving[id] = frame
            return
        }
        // One try. If the app takes it back, the calm look decides what to do.
        if let last = known[id]?.attempts.last, now - last < 0.6 * pace { return }
        guard WindowSpace.isExact(frame, zone.full) else { return }
        window.frame = frame
        fit(window, quickly: true)
    }

    /// An animation ends long after the click that began it.
    private func noteCommand(_ id: WindowInfo.ID) {
        if source.sinceCommand() < pace { known[id]?.commanded = now }
    }

    /// Nothing announces it, so ask, for as long as that one window moves.
    private func waitForEnd(of id: WindowInfo.ID) {
        guard moving[id] == nil else { return }
        moving[id] = .null
        let start = now
        func ask() {
            after(0.008) { [weak self] in
                guard let self, let last = self.moving[id] else { return }
                let window = self.source.windows().first { $0.id == id && self.isInPlay($0) }
                let isLate = self.now - start > 2 * self.pace
                if let window, !isLate, !self.source.isMouseDown(), self.source.isMoving(window) { return ask() }
                self.moving[id] = nil
                guard var window, !self.source.isMouseDown(), isLate || !last.isNull else { return self.schedule() }
                if !last.isNull {
                    window.frame = last
                    // It went there with the button up, whatever the hand did before.
                    self.known[id]?.change.isByHand = false
                }
                self.fit(window)
            }
        }
        ask()
    }

    /// A window on no screen at all is flying. It comes back as it was.
    private func isInPlay(_ window: WindowInfo) -> Bool {
        isAllowed(window) && zone(of: window.frame, in: zones) != nil && !window.isMinimized && !window.isHidden && !window.isFullscreen && window.isOnCurrentSpace
    }

    private func isAllowed(_ window: WindowInfo) -> Bool {
        #if DEBUG
        let app = WindowEngine.shared.app(window.pid)
        return TestPlacement.mayTouch(app?.bundleURL ?? app?.executableURL)
        #else
        return true
        #endif
    }

    // MARK: Fitting

    private func consider(_ window: WindowInfo, quickly: Bool = false) {
        var entry = known[window.id] ?? Known()
        guard entry.change.previous != window.frame else { return }
        var change = entry.change
        // Full size again right after we changed it is the app's doing, not a second zoom.
        // If we were too quick for it, the size from before the zoom still counts.
        var kept: CGRect?
        if let last = entry.attempts.last, now - last < 0.6 * pace {
            if entry.wasQuick { kept = change.fitted?.before }
            change.fitted?.before = nil
        }
        entry.wasQuick = quickly
        defer { known[window.id]?.commanded = nil }
        entry.change.previous = window.frame
        entry.change.isByHand = false
        entry.silences = 0
        if isUnderBar(window.frame) {
            // Straight from the frame we gave it, and not because the user zoomed it.
            // After four times in a minute it is left alone until the user resizes
            // it, or it closes.
            let isCommanded = source.sinceCommand() < pace || entry.commanded.map { now - $0 < 1.5 * pace } ?? false
            if let ours = entry.ours, let previous = change.previous, WindowSpace.close(ours, previous), !change.isByHand, !isCommanded {
                entry.undone = entry.undone.filter { now - $0 < 60 * pace } + [now]
                if entry.undone.count > 4 { entry.fights = true }
            }
        } else if entry.ours.map({ !WindowSpace.close($0, window.frame) }) ?? true {
            entry.undone = []
            entry.fights = false
        }
        known[window.id] = entry
        guard window.isResizable, entry.refusals < 2, !entry.fights, let zone = zone(of: window.frame, in: zones),
              let target = WindowSpace.correction(for: window.frame, change: change, in: zone) else { return }

        let restores = change.fitted?.before == target
        let before = kept ?? change.previous.flatMap { WindowSpace.fills(window.frame, zone.full) ? $0 : nil }
        known[window.id]?.change.fitted = restores ? nil : WindowSpace.Fitted(frame: target, asked: window.frame, before: before)
        apply(target, to: window)
    }

    private func refit(_ window: WindowInfo, _ old: WindowSpace.Fitted) {
        guard WindowSpace.close(window.frame, old.frame) else { return consider(window) }
        guard window.isResizable, let zone = zone(of: window.frame, in: zones) else { return }
        let target = WindowSpace.refit(old.asked, in: zone)
        var entry = known[window.id] ?? Known()
        entry.change.previous = window.frame
        entry.change.fitted = WindowSpace.Fitted(frame: target, asked: old.asked, before: old.before)
        known[window.id] = entry
        if !WindowSpace.close(target, window.frame) { apply(target, to: window) }
    }

    private func apply(_ target: CGRect, to window: WindowInfo) {
        guard var entry = known[window.id] else { return }
        entry.attempts = entry.attempts.filter { now - $0 < 5 * pace } + [now]
        // Putting it back again and again means the app fights for that size.
        if entry.attempts.count > 6 { entry.fights = true }
        known[window.id] = entry
        guard !entry.fights else { return }

        source.setFrame(target, window) { [weak self] actual in
            guard let self, self.known[window.id] != nil else { return }
            guard let actual else {
                // No answer is not a no. The app may be starting or busy.
                self.known[window.id]?.silences += 1
                let silences = self.known[window.id]?.silences ?? 0
                if silences <= 5 { self.tryAgain(target, window, after: [0.5, 1, 2, 4, 8][silences - 1]) }
                return
            }
            self.known[window.id]?.change.previous = actual
            self.known[window.id]?.ours = actual
            self.known[window.id]?.silences = 0
            if WindowSpace.close(actual, target) || !self.isUnderBar(actual) {
                self.known[window.id]?.refusals = 0
            } else {
                // Some apps answer first and resize later. Only the second no counts.
                self.known[window.id]?.refusals += 1
                if self.known[window.id]?.refusals == 1 { self.tryAgain(target, window, after: 0.7) }
            }
        }
    }

    /// Unless the window has changed in the meantime, or the bar has.
    private func tryAgain(_ target: CGRect, _ window: WindowInfo, after delay: Double) {
        let zones = zones
        after(delay) { [weak self] in
            guard let self, self.isRunning, self.zones == zones, !self.source.isMouseDown(),
                  let current = self.source.windows().first(where: { $0.id == window.id }), self.isUnderBar(current.frame),
                  !current.isFullscreen, !current.isMinimized else { return }
            self.apply(target, to: current)
        }
    }

    private func isUnderBar(_ frame: CGRect) -> Bool { zone(of: frame, in: zones).map { WindowSpace.isUnderBar(frame, $0) } ?? false }

    private func zone(of frame: CGRect, in zones: [WindowSpace.Zone]) -> WindowSpace.Zone? {
        func share(_ zone: WindowSpace.Zone) -> CGFloat {
            let common = zone.screen.intersection(frame)
            return common.isNull ? 0 : common.width * common.height
        }
        return zones.max { share($0) < share($1) }.flatMap { share($0) > 0 ? $0 : nil }
    }

    // MARK: Mouse

    private func waitForMouse() {
        guard mouseUp.isEmpty else { return }
        let done: () -> Void = { [weak self] in
            self?.stopWaitingForMouse()
            self?.schedule()
        }
        // The global one doesn't hear our own windows, where the size slider is.
        mouseUp = [NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { _ in done() },
                   NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { done(); return $0 }].compactMap { $0 }
    }

    private func stopWaitingForMouse() {
        mouseUp.forEach(NSEvent.removeMonitor)
        mouseUp = []
    }
}
