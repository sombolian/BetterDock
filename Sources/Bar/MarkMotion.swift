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
}
