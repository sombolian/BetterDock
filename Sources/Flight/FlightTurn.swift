import AppKit

/// Whose turn it is while a window flies.
///
/// A click on a tile asks for an app, so that app is the active one from the
/// click on, not only when its window has arrived. Put away again on the way,
/// the app from before has its turn back.
///
/// Clicks can come faster than macOS carries out one change. So the changes wait
/// for each other, across all flights, and only the last wish counts.
final class FlightTurn {
    /// Tests bring their own macOS.
    struct Hands {
        /// One after the other, for every flight.
        var queue: (@escaping () -> Void) -> Void = { FlightTurn.queue.async(execute: $0) }
        var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
        /// macOS only updates its answer on the main thread.
        var front: () -> pid_t? = { DispatchQueue.main.sync { NSWorkspace.shared.frontmostApplication?.processIdentifier } }
        var activate: (pid_t) -> Void = FlightTurn.activate
        /// The app is hidden for a moment. Activated now it would come back too early.
        var isHiding: () -> Bool
        var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
        var pause: (TimeInterval) -> Void = { usleep(UInt32($0 * 1_000_000)) }
    }

    private static let queue = DispatchQueue(label: "dock.flight.turn", qos: .userInteractive)

    private let pid: pid_t
    private let hands: Hands
    private let lock = NSLock()
    private var wish = WindowFlight.Goal.tile
    // Only on the queue.
    private var before: pid_t?
    private var hadTurn = false

    init(_ pid: pid_t, _ hands: Hands) {
        self.pid = pid
        self.hands = hands
    }

    /// Where the window is meant to go from now on.
    func wants(_ goal: WindowFlight.Goal) {
        lock.withLock { wish = goal }
        hands.queue { [self] in settle() }
    }

    /// Once everything asked for so far is done.
    func afterwards(_ next: @escaping () -> Void) { hands.queue { [hands] in hands.main(next) } }

    /// Whether the window may take the keyboard when it arrives. Not when the user
    /// has gone on to another app in the meantime.
    func mayFocus(_ answer: @escaping (Bool) -> Void) {
        hands.queue { [self] in
            let may = !hadTurn || hands.front() == pid
            hands.main { answer(may) }
        }
    }

    private func settle() {
        _ = wait(0.5) { !hands.isHiding() }
        let front = hands.front()
        switch lock.withLock({ wish }) {
        case .window:
            guard front != pid else { return }
            before = front
            hadTurn = take(pid)
        case .tile:
            // Gone on to a third app, the user stays there.
            guard let before, front == pid else { return }
            self.before = nil
            _ = take(before)
        }
    }

    private func take(_ next: pid_t) -> Bool {
        hands.activate(next)
        return wait(0.1) { hands.front() == next }
    }

    private func wait(_ limit: TimeInterval, _ isSo: () -> Bool) -> Bool {
        let end = hands.now() + limit
        while !isSo() {
            if hands.now() >= end { return false }
            hands.pause(0.002)
        }
        return true
    }

    private static func activate(_ pid: pid_t) {
        // Ourselves only on the main thread, and never through the window server.
        if pid == getpid() { return DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) } }
        WindowActions.makeActive(pid: pid)
    }
}
