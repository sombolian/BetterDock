import AppKit

/// Panels glide. They never grow out of a corner, and never jump.
@main enum PanelMotionTests {
    static let home = CGRect(x: 300, y: 90, width: 700, height: 620), screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    static func main() {
        for curve in [PanelMotion.Curve.settle, .leave, .windowsIn, .windowsOut] {
            precondition(curve.at(0) == 0 && curve.at(1) == 1)
            var last: CGFloat = 0
            for step in 1...200 {
                let value = curve.at(CGFloat(step) / 200)
                precondition(value >= last - 0.0001 && value <= 1.0001, "always onwards, never beyond")
                last = value
            }
        }
        for edge in [DockEdge.bottom, .left, .right] {
            let (arrive, leave) = PanelMotion.courses(.lift(edge), home: home, reduced: false, others: [])
            let start = arrive.place(home, at: 0)
            precondition(hypot(start.x - home.minX, start.y - home.minY) == 8, "a small step away from the bar, no more")
            precondition(arrive.place(home, at: 1) == home.origin && arrive.alpha(at: 0) == 0 && arrive.alpha(at: 1) == 1)
            precondition(leave.place(home, at: 0) == home.origin && leave.alpha(at: 0) == 0, "it fades where it is")
            precondition(arrive.duration <= 0.18 && leave.duration <= 0.12, "quick")
        }
        // A taskbar's panel: all of it behind the bar at first, fully visible on the whole way.
        let (up, down) = PanelMotion.courses(.rise(home.height + 12), home: home, reduced: false, others: [])
        precondition(up.place(home, at: 0) == CGPoint(x: 300, y: 90 - 632) && up.place(home, at: 1) == home.origin)
        precondition(up.place(home, at: 0.5).x == home.minX, "straight up")
        precondition(up.alpha(at: 0) == 1 && down.alpha(at: 0.1) == 1 && down.place(home, at: 0) == up.place(home, at: 0))
        // Turned round halfway, it goes on from where it is.
        for progress in stride(from: CGFloat(0), through: 1, by: 0.1) { precondition(up.place(home, at: progress) == down.place(home, at: progress)) }
        // With another display below, nothing may show up there.
        let below = PanelMotion.courses(.rise(632), home: home, reduced: false, others: [screen.offsetBy(dx: 0, dy: -982)]).arrive
        precondition(below.offset == .zero && below.alpha(at: 0) == 0)
        // Reduce Motion: a short fade for everything.
        for style in [PanelMotion.Style.lift(.bottom), .rise(632)] {
            let (arrive, leave) = PanelMotion.courses(style, home: home, reduced: true, others: [])
            precondition(arrive.offset == .zero && leave.offset == .zero && arrive.alpha(at: 0) == 0)
        }
        print("PanelMotionTests: pass")
    }
}
