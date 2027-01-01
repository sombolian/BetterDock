import CoreGraphics
import Foundation

/// Decides which clicks on a yellow button are ours. Pure, so that every case can be tested.
struct ButtonPress {
    /// A window that would fly into its tile, and where its button is.
    struct Target: Equatable {
        var window: WindowInfo.ID
        var pid: pid_t
        var windowID: CGWindowID
        /// In Quartz coordinates. Can be a moment old.
        var frame: CGRect
        /// From the window's top left corner.
        var button: CGRect
        var place: CGRect { button.offsetBy(dx: frame.minX, dy: frame.minY) }
    }
    /// The topmost window at a point, and the point as seen from its corner.
    typealias Top = (window: CGWindowID, point: CGPoint)

    enum Verdict: Equatable {
        /// Not ours. The app gets it.
        case pass
        /// Belongs to a press of ours, and nothing is to be done.
        case keep
        case pressed(Target)
        case clicked(Target)
        var isOurs: Bool { self != .pass }
    }

    /// With one of these the button does something else: ⌥ minimizes every window.
    static let modifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
    /// A window on its way is still on screen for a moment.
    static let pause = 1.0

    private var held: (target: Target, place: CGRect, counts: Bool)?
    private var sent: (window: CGWindowID, until: TimeInterval)?
    var isHeld: Bool { held != nil }

    mutating func down(at point: CGPoint, clicks: Int64, flags: CGEventFlags, now: TimeInterval, targets: [Target], top: (CGPoint) -> Top?) -> Verdict {
        held = nil
        // Nearly every click on the Mac ends here.
        let near = targets.filter { $0.place.contains(point) }
        guard !near.isEmpty, flags.isDisjoint(with: Self.modifiers), let top = top(point),
              let target = near.first(where: { $0.windowID == top.window }), target.button.contains(top.point) else { return .pass }
        let place = target.button.offsetBy(dx: point.x - top.point.x, dy: point.y - top.point.y)
        // The second half of a double-click would minimize it once more, the way macOS does.
        if let sent, sent.window == target.windowID, now < sent.until {
            held = (target, place, false)
            return .keep
        }
        guard clicks == 1 else { return .pass }
        held = (target, place, true)
        return .pressed(target)
    }

    /// Let go next to the button, nothing happens, as in macOS.
    mutating func up(at point: CGPoint, now: TimeInterval) -> Verdict {
        guard let held else { return .pass }
        self.held = nil
        guard held.counts, held.place.contains(point) else { return .keep }
        sent = (held.target.windowID, now + Self.pause)
        return .clicked(held.target)
    }

    /// The tap was off for a while. The release may have gone past us.
    mutating func forget() { held = nil }
}

/// When a tap that macOS has switched off may try again. It does that when it had
/// to wait too long, so somebody's click was late. That must not become a habit.
struct TapCare {
    static let limit = 3
    private var stops: [TimeInterval] = []

    /// How long to stay out of the way, or nil for good.
    mutating func pause(now: TimeInterval) -> TimeInterval? {
        stops = stops.filter { now - $0 < 600 } + [now]
        return stops.count > Self.limit ? nil : pow(5, Double(stops.count - 1))
    }
}
