import CoreGraphics

// The effects that move the picture in one piece, never out of proportion.
extension FlightShape {
    /// The window's own shape, as large as it fits into the tile.
    private var seat: CGRect {
        let scale = min(tile.width / max(1, window.width), tile.height / max(1, window.height))
        return Self.rect(tile.center, CGSize(width: window.width * scale, height: window.height * scale))
    }

    func frame(at p: CGFloat) -> CGRect {
        switch effect {
        case .scale:
            let t = Self.ease(p), seat = seat
            return Self.rect(mix(window.center, seat.center, t), mix(window.size, seat.size, t))
        case .glide:
            // Small soon, so that it is seen to travel.
            return Self.rect(path(to: tile.center, across: Self.ease(p / 0.62), along: pow(Self.ease(p), 2.4)), mix(window.size, seat.size, Self.ease(p / 0.8)))
        case .windows:
            // Only the direction. The rest of the way it is invisible.
            let t = Self.ease(p)
            return Self.rect(mix(window.center, tile.center, 0.36 * t), mix(window.size, window.size * 0.68, t))
        case .morph: return morph(at: p).frame
        case .genie, .suck, .tilt, .fade: return window
        }
    }

    /// A curve that comes in straight at the Dock: ahead sideways, behind on the way to it.
    func path(to end: CGPoint, across: CGFloat, along: CGFloat) -> CGPoint {
        CGPoint(x: mix(window.midX, end.x, edge.isHorizontal ? across : along), y: mix(window.midY, end.y, edge.isHorizontal ? along : across))
    }

    /// Leans back on the edge next to the Dock, lies almost flat halfway, and
    /// stands up again as it arrives.
    func tilt(_ part: CGFloat, _ p: CGFloat) -> Row {
        let t = Self.ease(p), seat = seat
        let track = Track(Self.rect(mix(window.center, seat.center, t), mix(window.size, seat.size, t)), edge)
        let angle = 0.95 * sin(.pi * t), up = (1 - part) * track.length
        // Seen from a distance of two windows.
        let scale = 1 / (1 + up * sin(angle) / (2 * max(track.length, track.half * 2)))
        return place(along: track.at(1) - up * cos(angle) * scale, center: track.center, half: track.half * scale)
    }

    func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: mix(a.x, b.x, t), y: mix(a.y, b.y, t)) }
    func mix(_ a: CGSize, _ b: CGSize, _ t: CGFloat) -> CGSize { CGSize(width: mix(a.width, b.width, t), height: mix(a.height, b.height, t)) }

    static func rect(_ center: CGPoint, _ size: CGSize) -> CGRect {
        CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }
}

extension CGRect { var center: CGPoint { CGPoint(x: midX, y: midY) } }
private func * (size: CGSize, scale: CGFloat) -> CGSize { CGSize(width: size.width * scale, height: size.height * scale) }
