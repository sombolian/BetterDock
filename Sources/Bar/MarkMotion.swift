import AppKit

/// How the mark under an app changes when another one comes to the front: the old
/// one shrinks to a dot while the new one widens. Both begin with the click and are
/// most of the way there after a few pictures, so nothing feels late.
enum MarkMotion {
    static let time: TimeInterval = 0.18
    private static let curve = CAMediaTimingFunction(controlPoints: 0.2, 0.75, 0.2, 1)

    /// - resizes: the mark is where it was and only its length changes.
    static func run(resizes: Bool, _ change: () -> Void) {
        guard resizes, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return change() }
        CATransaction.begin()
        // Whatever goes on around it. The bar itself is redrawn without moving.
        CATransaction.setDisableActions(false)
        CATransaction.setAnimationDuration(time)
        CATransaction.setAnimationTimingFunction(curve)
        change()
        CATransaction.commit()
    }

    /// The mark of an app that has just been opened: a dot that grows out of its own middle.
    static func appear(_ mark: CALayer) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity"), both = CAAnimationGroup()
        (grow.fromValue, grow.toValue) = (0.2, 1)
        (fade.fromValue, fade.toValue) = (0, 1)
        both.animations = [grow, fade]
        both.duration = 0.24
        both.timingFunction = curve
        mark.add(both, forKey: "appear")
    }
}
