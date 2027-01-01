import AppKit

/// Only the rules, with invented windows. No tap is made here: it would hold back
/// the clicks of whoever is using this Mac.
@main struct MinimizeButtonTests {
    typealias Target = ButtonPress.Target
    static let button = CGRect(x: 27, y: 6, width: 14, height: 16)
    static func target(_ id: CGWindowID, _ x: CGFloat, _ y: CGFloat) -> Target {
        Target(window: "1:\(id)", pid: 1, windowID: id, frame: CGRect(x: x, y: y, width: 800, height: 600), button: button)
    }
    static let front = target(1, 100, 50), other = target(2, 1000, 300)
    static let spot = CGPoint(x: 134, y: 64), beside = CGPoint(x: 160, y: 64)

    /// The windows front to back, as the window server sees them.
    final class Screen {
        var windows: [(id: CGWindowID, frame: CGRect)] = [(1, front.frame), (2, other.frame)]
        var questions = 0
        var isSilent = false
        func top(_ p: CGPoint) -> ButtonPress.Top? {
            questions += 1
            guard !isSilent, let window = windows.first(where: { $0.frame.contains(p) }) else { return nil }
            return (window.id, CGPoint(x: p.x - window.frame.minX, y: p.y - window.frame.minY))
        }
    }

    static func main() {
        clicks()
        notOurs()
        twice()
        moved()
        care()
        flag()
        speed()
        print("Minimize button tests passed")
    }

    static func press(_ press: inout ButtonPress, _ screen: Screen, _ point: CGPoint = spot, clicks: Int64 = 1, flags: CGEventFlags = [],
                      now: TimeInterval = 10, targets: [Target] = [front, other]) -> ButtonPress.Verdict {
        press.down(at: point, clicks: clicks, flags: flags, now: now, targets: targets, top: screen.top)
    }

    static func clicks() {
        let screen = Screen()
        var p = ButtonPress()
        precondition(press(&p, screen) == .pressed(front) && p.isHeld)
        precondition(p.up(at: CGPoint(x: 128, y: 57), now: 10.1) == .clicked(front) && !p.isHeld)
        // Let go elsewhere: nothing happens, but the app doesn't get half a click either.
        precondition(press(&p, screen, CGPoint(x: 1034, y: 314), now: 20) == .pressed(other))
        precondition(p.up(at: CGPoint(x: 1060, y: 314), now: 20.1) == .keep)
        // Every release belongs to its own press.
        precondition(p.up(at: spot, now: 20.2) == .pass)
        // Caps lock and what the hardware adds are no modifier keys.
        precondition(press(&p, screen, flags: [.maskAlphaShift, .maskNonCoalesced, .maskNumericPad], now: 30) == .pressed(front))
        // The release went past us while the tap was off.
        p.forget()
        precondition(p.up(at: spot, now: 30.1) == .pass)
        // Or never came: a new press starts afresh.
        precondition(press(&p, screen, now: 40) == .pressed(front))
        precondition(press(&p, screen, beside, now: 41) == .pass && p.up(at: beside, now: 41.1) == .pass)
    }

    static func notOurs() {
        let screen = Screen()
        var p = ButtonPress()
        // Not on a button: not even a question to the window server.
        for point in [beside, CGPoint(x: 120, y: 64), CGPoint(x: 134, y: 80), .zero] { precondition(press(&p, screen, point) == .pass) }
        precondition(press(&p, screen, targets: []) == .pass)
        for key in [CGEventFlags.maskShift, .maskControl, .maskAlternate, .maskCommand] { precondition(press(&p, screen, flags: key) == .pass) }
        precondition(screen.questions == 0)
        // The end of a double-click that began elsewhere.
        precondition(press(&p, screen, clicks: 2) == .pass)
        // Something lies on top: a menu, a panel, a window of an app we know nothing about.
        screen.windows.insert((9, CGRect(x: 0, y: 0, width: 400, height: 400)), at: 0)
        precondition(press(&p, screen) == .pass && !p.isHeld)
        // Nobody knows what is there.
        screen.isSilent = true
        precondition(press(&p, screen) == .pass)
        precondition(p.up(at: spot, now: 11) == .pass, "a press that wasn't ours has a release that isn't")
    }

    static func twice() {
        let screen = Screen()
        var p = ButtonPress()
        _ = press(&p, screen)
        precondition(p.up(at: spot, now: 10.1) == .clicked(front))
        // The window is still there for a moment. The second click must not minimize it macOS's way.
        precondition(press(&p, screen, clicks: 2, now: 10.25) == .keep)
        precondition(p.up(at: spot, now: 10.3) == .keep)
        // It has gone: the click is for whatever is there now.
        screen.windows.removeFirst()
        precondition(press(&p, screen, clicks: 2, now: 10.4) == .pass)
        // Back again later, it counts again.
        screen.windows.insert((1, front.frame), at: 0)
        precondition(press(&p, screen, now: 12) == .pressed(front))
    }

    static func moved() {
        let screen = Screen()
        var p = ButtonPress()
        // Two windows in the same place: the one in front.
        let twin = target(3, 100, 50)
        screen.windows.insert((3, twin.frame), at: 0)
        precondition(press(&p, screen, targets: [front, twin]) == .pressed(twin))
        _ = p.up(at: beside, now: 10.1)
        screen.windows.removeFirst()
        // It has moved since we last heard. The window server knows: this is no longer its button.
        screen.windows[0].frame.origin.x += 40
        precondition(press(&p, screen) == .pass)
        // A few points are still inside, and the release is measured from where it really is.
        screen.windows[0].frame.origin.x = front.frame.minX + 4
        precondition(press(&p, screen) == .pressed(front))
        precondition(p.up(at: CGPoint(x: 144, y: 64), now: 10.1) == .clicked(front))
    }

    static func care() {
        var care = TapCare()
        for (now, pause) in [(0.0, 1.0), (10.0, 5.0), (20.0, 25.0)] {
            let answer = care.pause(now: now)
            precondition(answer == pause, "more and more careful")
        }
        let last = care.pause(now: 60)
        precondition(last == nil, "then never again")
        var rare = TapCare()
        for n in 0..<10 {
            let answer: TimeInterval? = rare.pause(now: TimeInterval(n) * 700)
            precondition(answer == 1.0)
        }
    }

    static func flag() {
        let flag = Flag()
        precondition(!flag.isUp && flag.raise() && !flag.raise() && flag.isUp)
        // However many try at once, one of them does it.
        let once = Flag(), lock = NSLock()
        var winners = 0
        DispatchQueue.concurrentPerform(iterations: 64) { _ in if once.raise() { lock.lock(); winners += 1; lock.unlock() } }
        precondition(winners == 1)
    }

    /// What a click elsewhere costs, with far more windows than anyone has.
    static func speed() {
        var targets: [Target] = []
        for n in 0..<60 { targets.append(target(CGWindowID(n + 1), CGFloat(n * 7), CGFloat(n * 5))) }
        let screen = Screen()
        var p = ButtonPress(), passed = 0
        let start = ProcessInfo.processInfo.systemUptime
        for n in 0..<20_000 {
            let point = CGPoint(x: CGFloat(1200 + n % 100), y: 900)
            if press(&p, screen, point, targets: targets) == .pass { passed += 1 }
        }
        let each = (ProcessInfo.processInfo.systemUptime - start) / 20_000 * 1_000_000
        print(String(format: "   a click elsewhere takes %.2f µs to judge", each))
        precondition(passed == 20_000 && each < 200)
    }
}
