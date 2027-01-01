import CoreGraphics

/// Decides whether a window has to make room for the bar. Pure, in Quartz
/// coordinates, y pointing down.
///
/// Apple's Dock takes its strip out of the usable screen for every app. While it
/// is hidden, zoomed and tiled windows fill that strip and end up under our bar.
/// They are recognised by their edge: it lies where the usable screen ends. A
/// window the user pushed halfway under the bar ends somewhere else.
enum WindowSpace {
    /// Tiled windows can keep a margin around them.
    static let tolerance: CGFloat = 12
    static let smallest = CGSize(width: 220, height: 160)

    /// One bar and the screen it is on.
    struct Zone: Equatable {
        var screen: CGRect
        /// What apps believe they can use.
        var full: CGRect
        /// What is left of it next to the bar.
        var free: CGRect
        var edge: DockEdge

        /// - usable: up to the line where apps' usable area ends once they know
        ///   about the bar. macOS answers "done" and does nothing when a window
        ///   that reaches past that line is asked to end exactly on it. One point
        ///   short of it works.
        init(screen: CGRect, full: CGRect, usable: CGRect, edge: DockEdge) {
            self.screen = screen
            self.full = full
            self.edge = edge
            free = usable
            switch edge {
            case .bottom: free.size.height -= 1
            case .left: free.origin.x += 1; free.size.width -= 1
            case .right: free.size.width -= 1
            }
        }
    }

    /// A window we made room with.
    struct Fitted: Equatable {
        var frame: CGRect
        /// The size it asked for.
        var asked: CGRect
        /// The size it had before it was zoomed.
        var before: CGRect?
    }

    struct Change: Equatable {
        /// The frame before, nil for a window seen for the first time.
        var previous: CGRect?
        /// The size changed while a mouse button was down.
        var isByHand = false
        var fitted: Fitted?
    }

    /// The frame the window should have, or nil to leave it alone.
    static func correction(for frame: CGRect, change: Change, in zone: Zone) -> CGRect? {
        guard zone.free.width >= smallest.width, zone.free.height >= smallest.height, isUnderBar(frame, zone) else { return nil }
        // Over the menu bar as well: a game or a film without its own Space.
        if zone.full.minY > zone.screen.minY, frame.minY < zone.full.minY - 1 { return nil }
        // Mostly on another screen.
        let here = frame.intersection(zone.screen)
        if here.width * here.height < frame.width * frame.height / 2 { return nil }
        if let previous = change.previous {
            // Only moved: the user put it there. A tile or zoom changes the size.
            if abs(previous.width - frame.width) < 1, abs(previous.height - frame.height) < 1, previous != frame { return nil }
            // Zooming a window we fitted means the user wants its old size back.
            if let fitted = change.fitted, let before = fitted.before, close(previous, fitted.frame), fills(frame, zone.full) { return before }
        }
        // Low windows can be low on purpose. Without having seen how this one
        // got there, only one from top to bottom was surely sized to the screen.
        if change.previous == nil || change.isByHand, !isFullHeight(frame, zone.full) { return nil }
        return trimmed(frame, zone)
    }

    /// The same window next to another bar: thicker, thinner or on another side.
    static func refit(_ asked: CGRect, in zone: Zone) -> CGRect { isUnderBar(asked, zone) ? trimmed(asked, zone) ?? asked : asked }

    /// What a window asked for that made room by itself, because its app already
    /// knew about the bar as it was.
    static func asked(by frame: CGRect, in old: Zone) -> CGRect? {
        var asked = frame
        switch old.edge {
        case .bottom:
            guard abs(frame.maxY - old.free.maxY) <= 3, abs(frame.minY - old.full.minY) <= tolerance else { return nil }
            asked.size.height = old.full.maxY - frame.minY
        case .left:
            guard abs(frame.minX - old.free.minX) <= 3, isFullHeight(frame, old.full) else { return nil }
            asked = CGRect(x: old.full.minX, y: frame.minY, width: frame.maxX - old.full.minX, height: frame.height)
        case .right:
            guard abs(frame.maxX - old.free.maxX) <= 3, isFullHeight(frame, old.full) else { return nil }
            asked.size.width = old.full.maxX - frame.minX
        }
        return asked
    }

    static func fills(_ frame: CGRect, _ area: CGRect) -> Bool {
        abs(frame.minX - area.minX) <= tolerance && abs(frame.maxX - area.maxX) <= tolerance && isFullHeight(frame, area)
    }

    /// From top to bottom, or one half of that, to the point. An app that gets
    /// there in steps of its own first passes sizes that only come close.
    static func isExact(_ frame: CGRect, _ area: CGRect) -> Bool {
        let top = abs(frame.minY - area.minY) < 1, bottom = abs(frame.maxY - area.maxY) < 1
        return top && bottom || (top || bottom) && abs(frame.height - area.height / 2) <= 1
    }

    static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
    }

    /// Its edge lies at the end of the usable screen, where the bar is.
    static func isUnderBar(_ frame: CGRect, _ zone: Zone) -> Bool {
        let full = zone.full, free = zone.free
        guard frame.intersects(full) else { return false }
        switch zone.edge {
        case .bottom: return frame.maxY > free.maxY + 0.5 && abs(frame.maxY - full.maxY) <= tolerance
        case .left: return frame.minX < free.minX - 0.5 && abs(frame.minX - full.minX) <= tolerance
        case .right: return frame.maxX > free.maxX + 0.5 && abs(frame.maxX - full.maxX) <= tolerance
        }
    }

    private static func isFullHeight(_ frame: CGRect, _ area: CGRect) -> Bool {
        abs(frame.minY - area.minY) <= tolerance && abs(frame.maxY - area.maxY) <= tolerance
    }

    private static func trimmed(_ frame: CGRect, _ zone: Zone) -> CGRect? {
        // Keeps a tile's margin next to the bar, but never adds one.
        func margin(_ value: CGFloat) -> CGFloat { min(tolerance, max(0, value)) }
        var result = frame
        switch zone.edge {
        case .bottom: result.size.height = zone.free.maxY - margin(zone.full.maxY - frame.maxY) - frame.minY
        case .left:
            result.origin.x = zone.free.minX + margin(frame.minX - zone.full.minX)
            result.size.width = frame.maxX - result.minX
        case .right: result.size.width = zone.free.maxX - margin(zone.full.maxX - frame.maxX) - frame.minX
        }
        return result.width >= smallest.width && result.height >= smallest.height ? result : nil
    }
}
