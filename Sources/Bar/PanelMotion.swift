import AppKit

/// How a panel comes and goes. Only its window moves and fades, which the window
/// server does by itself. What is in it is drawn once and then left alone: glass
/// and a hundred icons can't be drawn anew for every frame.
final class PanelMotion: NSObject {
    enum Style {
        /// Fades in and settles a few points away from the bar.
        case lift(DockEdge)
        /// Slides up from behind a taskbar, this far, and back down.
        case rise(CGFloat)
        /// The content sees to it.
        case none
    }

    /// Everything about one way, as numbers that can be tested.
    struct Course {
        var offset = CGVector.zero
        var duration: TimeInterval
        /// The part of the way after which it is fully visible.
        var fade: CGFloat
        var curve: Curve

        /// - progress: 0 gone, 1 there.
        func place(_ home: CGRect, at progress: CGFloat) -> CGPoint {
            let left = 1 - progress
            return CGPoint(x: home.minX + offset.dx * left, y: home.minY + offset.dy * left)
        }
        func alpha(at progress: CGFloat) -> CGFloat { fade <= 0 ? 1 : min(1, max(0, progress / fade)) }
    }

    /// A cubic Bezier curve from 0 to 1, as design tools write it.
    struct Curve {
        var x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat
        static let settle = Curve(x1: 0.2, y1: 0.9, x2: 0.3, y2: 1)
        static let leave = Curve(x1: 0.4, y1: 0, x2: 1, y2: 1)
        /// What Windows uses for things that enter, and for things that leave.
        static let windowsIn = Curve(x1: 0, y1: 0, x2: 0, y2: 1)
        static let windowsOut = Curve(x1: 1, y1: 0, x2: 1, y2: 1)

        func at(_ time: CGFloat) -> CGFloat {
            guard time > 0 else { return 0 }
            guard time < 1 else { return 1 }
            func bend(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { 3 * a * t * (1 - t) * (1 - t) + 3 * b * t * t * (1 - t) + t * t * t }
            var low: CGFloat = 0, high: CGFloat = 1
            for _ in 0..<24 {
                let middle = (low + high) / 2
                if bend(x1, x2, middle) < time { low = middle } else { high = middle }
            }
            return bend(y1, y2, (low + high) / 2)
        }
    }

    #if DEBUG
    /// Nearly nothing, for trying it on a screen that somebody is using.
    static var strength: CGFloat = 1
    static var watched: ((CGFloat, CGPoint) -> Void)?
    #else
    private static let strength: CGFloat = 1
    #endif

    private let panel: NSPanel
    private let home: CGRect
    private let arrive: Course, leave: Course
    private let isStill: Bool
    private var link: CADisplayLink?
    private var course: Course
    private var from: CGFloat = 0, goal: CGFloat = 1, time: TimeInterval = 0
    private(set) var progress: CGFloat = 0
    private var last: CFTimeInterval?
    private var done: () -> Void = {}

    init(_ panel: NSPanel, home: CGRect, style: Style, on screen: NSScreen) {
        self.panel = panel
        self.home = home
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if case .none = style { isStill = true } else { isStill = false }
        (arrive, leave) = Self.courses(style, home: home, reduced: reduced, others: NSScreen.screens.map(\.frame).filter { $0 != screen.frame })
        course = arrive
    }

    static func courses(_ style: Style, home: CGRect, reduced: Bool, others: [CGRect]) -> (arrive: Course, leave: Course) {
        let fade = (Course(duration: 0.12, fade: 1, curve: .settle), Course(duration: 0.1, fade: 1, curve: .leave))
        guard !reduced else { return fade }
        switch style {
        case .none: return fade
        case .lift(let edge):
            let way: CGFloat = 8
            let offset = switch edge { case .bottom: CGVector(dx: 0, dy: -way); case .left: CGVector(dx: -way, dy: 0); case .right: CGVector(dx: way, dy: 0) }
            return (Course(offset: offset, duration: 0.16, fade: 0.7, curve: .settle), Course(duration: 0.1, fade: 1, curve: .leave))
        case .rise(let way):
            let offset = CGVector(dx: 0, dy: -way)
            // Another display below would show what is meant to be hidden.
            if others.contains(where: { $0.intersects(home.offsetBy(dx: 0, dy: -way)) }) { return fade }
            return (Course(offset: offset, duration: 0.25, fade: 0, curve: .windowsIn), Course(offset: offset, duration: 0.167, fade: 0, curve: .windowsOut))
        }
    }

    /// - show: puts the window on screen, when everything in it is ready.
    func open(_ show: () -> Void) {
        guard !isStill else { progress = 1; return show() }
        // Drawn in full before the first frame, so that nothing is left to do on the way.
        panel.contentView?.layoutSubtreeIfNeeded()
        put(0)
        show()
        panel.displayIfNeeded()
        CATransaction.flush()
        run(to: 1, arrive) {}
    }

    /// Turns round from wherever it is.
    func close(_ done: @escaping () -> Void) {
        guard !isStill else {
            DispatchQueue.main.asyncAfter(deadline: .now() + GlassPopover.duration, execute: done)
            return
        }
        run(to: 0, leave, done)
    }

    private func run(to goal: CGFloat, _ course: Course, _ done: @escaping () -> Void) {
        self.goal = goal
        self.course = course
        self.done = done
        from = progress
        time = 0
        last = nil
        guard link == nil, let view = panel.contentView else { return }
        let link = view.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        // A late frame doesn't make it jump.
        time += last.map { min(0.025, max(0, link.targetTimestamp - $0)) } ?? link.duration
        last = link.targetTimestamp
        let part = course.curve.at(CGFloat(time / course.duration))
        put(from + (goal - from) * part)
        guard time >= course.duration else { return }
        self.link?.invalidate()
        self.link = nil
        done()
        done = {}
    }

    private func put(_ progress: CGFloat) {
        self.progress = progress
        #if DEBUG
        Self.watched?(progress, course.place(home, at: progress))
        #endif
        panel.alphaValue = course.alpha(at: progress) * Self.strength
        panel.setFrameOrigin(course.place(home, at: progress))
    }
}
