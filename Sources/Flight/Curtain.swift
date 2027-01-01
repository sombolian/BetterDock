import CoreGraphics

/// How a window can leave without anybody seeing Apple's animation of it.
///
/// Alone, its app is hidden for a moment. With other windows of the app in sight
/// that would be a blink, and the menu bar would change twice. But the animation
/// keeps its place in the pile: behind the app's next window it can't be seen, if
/// that one is as good as full size. And the next window comes forward anyway.
enum Curtain {
    enum Way: Equatable {
        case hideApp
        case behind(CGWindowID)
    }

    /// - recent: the app's windows, the one used last first.
    /// - flying: windows that are on their way. They have a picture of their own.
    /// - active: the app in front.
    /// - hasElsewhere: the app has windows on other desktops. Hiding it would reach those too.
    /// - path: what Apple's animation may touch. nil when nobody knows.
    /// - surfaces: everything on screen, front to back.
    /// - Returns: nil when it has to be macOS's way.
    static func way(for window: CGWindowID, of pid: pid_t, recent: [CGWindowID], flying: Set<CGWindowID>, active: pid_t?, hasElsewhere: Bool,
                    path: CGRect?, _ surfaces: [WindowServer.Surface]) -> Way? {
        let pile = surfaces.filter { $0.isWindowLevel && $0.alpha > 0 }
        let others = pile.filter { $0.pid == pid && $0.id != window && !flying.contains($0.id) && $0.frame.width > 30 && $0.frame.height > 30 }
        if others.isEmpty { return hasElsewhere ? nil : .hideApp }
        guard let path, let leaving = pile.first(where: { $0.id == window }),
              let next = recent.lazy.compactMap({ id in others.first { $0.id == id } }).first,
              next.layer == leaving.layer, next.alpha > 0.99, next.frame.insetBy(dx: -1, dy: -1).contains(path.union(leaving.frame)) else { return nil }
        // A background app's window only rises up to those of the active app. On
        // the way it may not pass anybody else's, nor sink below the active app's.
        if active != pid {
            let index = pile.firstIndex { $0.id == next.id } ?? 0
            let passes = pile.enumerated().contains { place, other in
                other.pid != pid && other.layer == next.layer && other.frame.intersects(next.frame) && (place < index) != (other.pid == active)
            }
            if passes { return nil }
        }
        return .behind(next.id)
    }

    /// From the window to Apple's hidden Dock. There it could go to any place.
    /// - strip: what our own bar takes of that edge. The next window doesn't reach
    ///   there. A `StripCover` hides the animation in that part.
    static func path(from window: CGRect, dock: CGRect, displays: [CGRect], strip: CGFloat) -> CGRect? {
        guard let screen = OffStage.display(of: dock, displays), screen.contains(CGPoint(x: window.midX, y: window.midY)) else { return nil }
        let reach = window.union(dock.intersection(screen.insetBy(dx: -dock.width, dy: -dock.height))).intersection(screen)
        if dock.minY >= screen.maxY - 2 { return reach.intersection(CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: screen.height - strip)) }
        if dock.maxX <= screen.minX + 2 { return reach.intersection(CGRect(x: screen.minX + strip, y: screen.minY, width: screen.width - strip, height: screen.height)) }
        if dock.minX >= screen.maxX - 2 { return reach.intersection(CGRect(x: screen.minX, y: screen.minY, width: screen.width - strip, height: screen.height)) }
        // Elsewhere, or in plain sight.
        return nil
    }

    /// What lies between the next window and the edge Apple's hidden Dock waits behind.
    static func strip(beyond next: CGRect, dock: CGRect, displays: [CGRect]) -> CGRect? {
        guard let screen = OffStage.display(of: dock, displays) else { return nil }
        let strip: CGRect
        if dock.minY >= screen.maxY - 2 {
            strip = CGRect(x: screen.minX, y: next.maxY, width: screen.width, height: screen.maxY - next.maxY)
        } else if dock.maxX <= screen.minX + 2 {
            strip = CGRect(x: screen.minX, y: screen.minY, width: next.minX - screen.minX, height: screen.height)
        } else if dock.minX >= screen.maxX - 2 {
            strip = CGRect(x: next.maxX, y: screen.minY, width: screen.maxX - next.maxX, height: screen.height)
        } else { return nil }
        // Whole points: the picture must not be stretched.
        let whole = strip.integral.intersection(screen)
        return !whole.isNull && whole.width >= 1 && whole.height >= 1 && strip.width > 0 && strip.height > 0 ? whole : nil
    }

    /// Front to back.
    static func isBehind(_ window: CGWindowID, _ next: CGWindowID, _ surfaces: [WindowServer.Surface]) -> Bool {
        guard let first = surfaces.firstIndex(where: { $0.id == next }), let second = surfaces.firstIndex(where: { $0.id == window }) else { return false }
        return first < second
    }
}
