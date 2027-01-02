import Foundation
import os

/// Moves the real window along while its picture flies, out of the user's sight.
///
/// macOS animates every minimizing and restoring toward Apple's hidden Dock. A
/// visible window escapes that while its app is hidden for a moment. A window
/// that comes back doesn't, but it can be sent off the screen first, animated
/// there, and brought home when nothing is left to see.
///
/// Every step is read back from the app before it counts. Asking proves nothing.
final class RealWindow {
    enum Answer { case done, refused, gone }

    /// Everything around it. Tests bring their own clock.
    struct Surroundings {
        /// Runs one step after the other for all windows of an app: hiding it
        /// while another of its windows is on the way would mix the two up.
        var lane: (@escaping () -> Void) -> Void
        var main: (@escaping () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) }
        var later: (TimeInterval, @escaping () -> Void) -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1) }
        var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
        var pause: (TimeInterval) -> Void = { usleep(UInt32($0 * 1_000_000)) }
        /// Out of sight, for a window of this frame. nil when there is no such place.
        var spot: (CGRect) -> CGPoint? = OffStage.spot
        /// Where a window of this frame can be reached by the user.
        var reachable: (CGRect) -> CGRect = OffStage.reachable
        /// Remembers a window that is off screen, until nil says it is back.
        var remember: (CGRect?) -> Void = { _ in }
        /// Why something didn't work, for the log.
        var note: (String) -> Void = { _ in }
    }

    /// The place it always ends in.
    let home: CGRect
    private let body: WindowBody
    private let around: Surroundings
    /// Between asking the app to hide and showing it again.
    private let hiding = OSAllocatedUnfairLock(initialState: false)
    var isHiding: Bool { hiding.withLock { $0 } }
    /// Where it waits off the screen.
    private var spot: CGPoint?
    /// Written once, when BetterDock quits.
    private var isCancelled = false

    init(_ body: WindowBody, home: CGRect, around: Surroundings) {
        self.body = body
        self.home = home
        self.around = around
    }

    private func step(_ done: @escaping (Answer) -> Void, _ work: @escaping () -> Bool) {
        around.lane { [self] in
            let worked = !isClosed && work()
            let answer: Answer = isClosed ? .gone : worked ? .done : .refused
            around.main { done(answer) }
        }
    }

    /// Asked twice. On its way in or out of the Dock, a window can be missing for a moment.
    private var isClosed: Bool {
        guard body.isGone else { return false }
        around.pause(0.04)
        return body.isGone
    }

    private func wait(_ limit: TimeInterval, _ isSo: () -> Bool) -> Bool {
        let end = around.now() + limit
        while !isSo() {
            if around.now() >= end || isCancelled { return false }
            around.pause(0.003)
        }
        return true
    }

    // MARK: Into the tile

    /// `gone` comes as soon as it can't be seen any more. Off the screen it can't
    /// anyway, so an app that is still busy there may take its time.
    func putAway(isOffStage: Bool = false, gone: @escaping () -> Void, _ done: @escaping (Answer) -> Void) {
        hiding.withLock { $0 = true }
        step({ [hiding] in hiding.withLock { $0 = false }; done($0) }) { [self] in
            body.hideApp()
            // Meanwhile the picture covers it: a late start is all there is to notice.
            guard wait(isOffStage ? 1 : 0.15, { !body.isOnScreen }) else {
                showApp(isSure: false)
                return false
            }
            around.main(gone)
            // Its windows disappear a little before the app is done hiding.
            // What it is asked in between gets lost.
            let isHidden = wait(0.5) { body.isAppHidden == true } && wait(0.5) { body.isMinimized == false }
            if isHidden { body.minimize(true) }
            let worked = isHidden && wait(0.5) { body.isMinimized == true }
            showApp(isSure: isHidden)
            return worked
        }
    }

    /// Behind another window of its app, where Apple's animation can't be seen.
    /// `gone` comes as soon as it is there.
    func slipBehind(_ next: WindowBody, isBehind: @escaping () -> Bool, gone: @escaping () -> Void, _ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            if !isBehind() { next.raise() }
            guard wait(0.15, isBehind) else { return false }
            body.minimize(true)
            around.main(gone)
            return wait(1.5) { body.isMinimized == true }
        }
    }

    /// The usual way, with Apple's own animation. After a hide that came too late
    /// the app is still on its way back, and would undo a window minimized now.
    func minimizePlainly(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            _ = wait(2) { body.isAppHidden == false }
            for _ in 0..<2 {
                body.minimize(true)
                if wait(0.8, { body.isMinimized == true }) { return true }
            }
            return false
        }
    }

    /// Whatever happens, nobody loses an app. A busy one can carry out the
    /// request to hide long after we have given up on it. Then look for longer.
    private func showApp(isSure: Bool) {
        body.showApp()
        lookAgain(isSure ? 1 : 10)
    }

    private func lookAgain(_ times: Int) {
        guard times > 0 else { return }
        around.later(0.3) { [self] in
            around.lane { [self] in
                guard !body.isGone else { return }
                if body.isAppHidden == true { body.showApp() }
                lookAgain(times - 1)
            }
        }
    }

    // MARK: Out of the tile

    /// Minimized, from its place to one off the screen.
    ///
    /// An app that was put away a moment ago and is just being brought forward again gives a
    /// wrong answer now and then: two times out of twelve with Chrome. Taken at its word the
    /// window would be left to macOS, whose own animation plays then. The picture flies on
    /// meanwhile, so there is time to ask again.
    func leave(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            var place: CGPoint?, trouble = "", asked = 0
            let isReady = wait(0.4) {
                asked += 1
                // The picture flies to `home`. If the window belongs elsewhere, it would jump.
                guard let frame = body.frame else { trouble = "no frame"; return false }
                guard Self.close(frame, home) else { trouble = "is elsewhere, by \(Int(frame.minX - home.minX)) \(Int(frame.minY - home.minY)) \(Int(frame.width - home.width)) \(Int(frame.height - home.height))"; return false }
                guard body.isMinimized == true else { trouble = "says it isn't minimized"; return false }
                place = around.spot(home)
                if place == nil { trouble = "no room off the screen" }
                return place != nil
            }
            if asked > 1 { around.note("window \(isReady ? "ready after" : "not ready after") \(asked) questions: \(trouble)") }
            guard isReady, let spot = place else { return false }
            around.remember(home)
            self.spot = spot
            body.move(to: spot)
            if wait(0.25, { body.frame.map { Self.close($0, CGRect(origin: spot, size: home.size)) } ?? false }) { return true }
            around.note("didn't move off the screen")
            _ = goHome()
            return false
        }
    }

    /// Off the screen, where Apple's animation plays without an audience.
    ///
    /// Done as soon as the window server is. The app needs some 100 ms more, and
    /// then pulls a window it finds off the screen back to its edge. Sent home in
    /// that gap, this one is home right after. Until then the app answers no
    /// questions, so asking it would only lose the moment.
    func restore(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            guard let place = spot.map({ CGRect(origin: $0, size: home.size) }) else { return false }
            // Minimized again on its way, it may have been pulled to the edge before.
            if body.frame.map({ !Self.close($0, place) }) ?? true {
                body.move(to: place.origin)
                guard wait(0.25, { body.frame.map { Self.close($0, place) } ?? false }) else { return false }
            }
            body.minimize(false)
            return wait(1.4) { body.shown.map { Self.close($0, place) } ?? false } || wait(0.3) { body.isMinimized == false }
        }
    }

    /// Back into the tile from off the screen, when the app can't be hidden.
    func minimizeAgain(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            guard wait(0.5, { body.isMinimized == false }) else { return false }
            body.minimize(true)
            return wait(1.5) { body.isMinimized == true }
        }
    }

    func comeHome(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            let isRestored = body.shown != nil
            guard goHome() else { return false }
            guard isRestored else { return true }
            // Only now the app believes it is restored. It must not have second thoughts.
            around.remember(home)
            _ = wait(0.5) { body.isMinimized == false }
            return goHome()
        }
    }

    private func goHome() -> Bool {
        let home = around.reachable(home)
        for _ in 0..<3 {
            body.move(to: home.origin)
            if !Self.close(body.frame?.size ?? home.size, home.size) { body.setFrame(home) }
            if wait(0.3, { body.frame.map { Self.close($0, home) } ?? false }) {
                around.remember(nil)
                return true
            }
            if body.isGone || isCancelled { break }
        }
        if body.isGone { around.remember(nil) }
        return false
    }

    var isVisibleAtHome: Bool { body.isOnScreen }

    /// On top, but the keyboard stays where it is.
    func raise(_ done: @escaping (Answer) -> Void) {
        step(done) { [self] in
            body.raise()
            return true
        }
    }

    /// BetterDock is quitting. Blocks for half a second at most. What can't be
    /// done in that time stays noted for the next start.
    func finishNow(isWanted: Bool) {
        isCancelled = true
        let done = DispatchSemaphore(value: 0)
        around.lane { [self] in
            isCancelled = false
            if !body.isGone {
                if body.isAppHidden == true { body.showApp() }
                if let frame = body.frame, !Self.close(frame, home) { _ = goHome() }
                if body.isMinimized == isWanted { body.minimize(!isWanted) }
            }
            done.signal()
        }
        _ = done.wait(timeout: .now() + 0.5)
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool { abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && close(a.size, b.size) }
    private static func close(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2 }
}
