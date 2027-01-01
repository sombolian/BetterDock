import CoreGraphics
import Foundation

/// Finds a place where neither a window nor Apple's animation of it can be seen.
/// The animation runs between the window and Apple's hidden Dock, so the window
/// waits just behind the same edge. All in Quartz coordinates.
enum OffStage {
    private static let margin: CGFloat = 60

    static func spot(for home: CGRect) -> CGPoint? {
        guard let dock = AppleDockReader.shared.frame() else { return nil }
        return spot(for: home, dock: dock, displays: displays())
    }

    /// nil where another display begins behind that edge, or while Apple's Dock can be seen.
    static func spot(for home: CGRect, dock: CGRect, displays: [CGRect]) -> CGPoint? {
        guard let screen = display(of: dock, displays) else { return nil }
        let right = screen.maxX + margin, left = screen.minX - margin - home.width
        let level = max(screen.minY + margin, min(home.minY, screen.maxY - margin))
        var spots: [CGPoint]
        if dock.minY >= screen.maxY - 2 {
            // Apps pull a window up again whose title bar is below the screen. Beside
            // it as well, that can't be seen. Straight below is the last resort.
            let below = screen.maxY + margin
            spots = [right, left, max(screen.minX + margin, min(home.minX, screen.maxX - margin - home.width))].map { CGPoint(x: $0, y: below) }
        } else if dock.maxX <= screen.minX + 2 {
            spots = [CGPoint(x: left, y: level)]
        } else if dock.minX >= screen.maxX - 2 {
            spots = [CGPoint(x: right, y: level)]
        } else { return nil }
        return spots.first { spot in
            // Everything the animation can touch, and the window's shadow.
            let place = CGRect(origin: spot, size: home.size).insetBy(dx: -margin / 2, dy: -margin / 2)
            let pulledUp = spot.x < screen.minX || spot.x > screen.maxX ? place.offsetBy(dx: 0, dy: -margin - 120) : place
            let stage = place.union(dock.insetBy(dx: 2, dy: 2))
            return !displays.contains { $0.intersects(stage) || $0.intersects(pulledUp) }
        }
    }

    /// The same frame, as long as some display still shows enough of it to grab.
    static func reachable(_ frame: CGRect) -> CGRect { reachable(frame, displays: displays()) }
    static func reachable(_ frame: CGRect, displays: [CGRect]) -> CGRect {
        guard !isInSight(frame, displays), let main = displays.first else { return frame }
        return CGRect(origin: CGPoint(x: main.minX + 40, y: main.minY + 60), size: frame.size)
    }

    static func isInSight(_ frame: CGRect, _ displays: [CGRect]) -> Bool {
        displays.contains {
            let common = $0.intersection(frame)
            return !common.isNull && common.width >= 20 && common.height >= 10
        }
    }

    /// The main one first.
    static func displays() -> [CGRect] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        return ids.prefix(Int(count)).map(CGDisplayBounds)
    }

    /// The display a hidden Dock waits beside.
    static func display(of dock: CGRect, _ displays: [CGRect]) -> CGRect? { displays.min { distance($0, dock) < distance($1, dock) } }

    private static func distance(_ screen: CGRect, _ dock: CGRect) -> CGFloat {
        let dx = max(screen.minX - dock.midX, 0, dock.midX - screen.maxX), dy = max(screen.minY - dock.midY, 0, dock.midY - screen.maxY)
        return hypot(dx, dy)
    }
}
