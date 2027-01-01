import CoreGraphics

/// Where every part of a window's picture is on its way into a tile. Pure
/// geometry in AppKit screen coordinates. Progress 0 is the window, 1 the tile.
/// It knows nothing of time or direction, so a flight can turn round anywhere.
struct FlightShape {
    enum Effect: String, Codable, CaseIterable { case genie, scale, morph, glide, tilt, suck, windows, fade }

    /// A line through the picture, across the way to the Dock.
    struct Row { var start: CGPoint; var end: CGPoint }

    let window: CGRect
    let tile: CGRect
    let edge: DockEdge
    let effect: Effect
    /// What the tile shows. Only Morph needs it.
    let icon: FlightIcon?

    init(window: CGRect, tile: CGRect, edge: DockEdge, effect: Effect, icon: FlightIcon? = nil) {
        self.window = window
        self.tile = tile
        self.edge = edge
        self.icon = effect == .morph ? icon : nil
        // A funnel needs some way to go. A window reaching down to the tile has none.
        let way = switch edge {
        case .bottom: window.maxY - tile.maxY
        case .left: window.maxX - tile.maxX
        case .right: tile.minX - window.minX
        }
        self.effect = (effect == .genie || effect == .suck) && way < 80 ? .scale : effect
    }

    /// Enough slices that no bend shows, not more.
    var slices: Int { effect == .genie || effect == .suck ? 56 : 1 }

    /// Morph turns into the icon, so it goes over it. Everything else disappears behind.
    var landsOnTop: Bool { icon != nil }

    /// - part: 0 is the side of the window away from the Dock, 1 the side next to it.
    func row(_ part: CGFloat, at progress: CGFloat) -> Row {
        let p = min(1, max(0, progress))
        switch effect {
        case .genie: return genie(part, p)
        case .suck: return suck(part, p)
        case .tilt: return tilt(part, p)
        case .scale, .glide, .windows, .fade, .morph:
            let track = Track(frame(at: p), edge)
            return place(along: track.at(part), center: track.center, half: track.half)
        }
    }

    /// The window's own shadow. In one piece it travels along, a funnel leaves it behind.
    func shadow(at progress: CGFloat) -> CGFloat {
        switch effect {
        case .genie, .suck: max(0, 1 - progress * 4)
        case .fade, .windows: 1
        case .morph: 1 - Self.ease((progress - 0.35) / 0.35)
        case .scale, .glide, .tilt: 1 - Self.ease((progress - 0.5) / 0.38)
        }
    }

    /// It vanishes where it is, not behind its icon.
    var fadesWhole: Bool { effect == .fade || effect == .windows }

    func opacity(at progress: CGFloat) -> CGFloat {
        switch effect {
        case .fade: return 1 - progress
        case .windows: return 1 - Self.ease((progress - 0.08) / 0.92)
        case .morph where landsOnTop:
            // It lies on the icon and looks the same. Only the icon's badge comes through.
            return progress < Self.landed ? 1 : max(0, (1 - progress) / (1 - Self.landed))
        default:
            // It ends behind the tile's icon. What sticks out of an odd-shaped one fades.
            return progress < 0.88 ? 1 : max(0, (1 - progress) / 0.12)
        }
    }

    /// Everything the picture passes over.
    var reach: CGRect {
        (0...24).reduce(window.union(tile)) { area, step in
            let p = CGFloat(step) / 24
            return (0..<slices).reduce(area) { $1 % 5 > 0 && $1 < slices - 1 ? $0 : $0.union(Self.bounds(corners($1, at: p))) }
        }
    }

    static func bounds(_ points: [CGPoint]) -> CGRect {
        points.dropFirst().reduce(CGRect(origin: points[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    // MARK: Slices

    /// The part of the picture one slice shows, in unit coordinates, y pointing down.
    func crop(_ index: Int) -> CGRect {
        let size = 1 / CGFloat(slices), start = CGFloat(index) * size
        return switch edge {
        case .bottom: CGRect(x: 0, y: start, width: 1, height: size)
        case .left: CGRect(x: 1 - start - size, y: 0, width: size, height: 1)
        case .right: CGRect(x: start, y: 0, width: size, height: 1)
        }
    }

    /// The slice's corners on screen, as the picture is read: top left, top
    /// right, bottom right, bottom left.
    func corners(_ index: Int, at progress: CGFloat) -> [CGPoint] {
        let size = 1 / CGFloat(slices)
        let far = row(CGFloat(index) * size, at: progress), near = row(CGFloat(index + 1) * size, at: progress)
        return switch edge {
        case .bottom: [far.start, far.end, near.end, near.start]
        case .left: [near.start, far.start, far.end, near.end]
        case .right: [far.start, near.start, near.end, far.end]
        }
    }

    // MARK: One direction for all three sides

    /// A rectangle seen from the Dock: along the way to it, and across.
    struct Track {
        /// Where it begins on the way to the Dock, and how far it reaches.
        var near: CGFloat, length: CGFloat
        var center: CGFloat, half: CGFloat

        init(_ rect: CGRect, _ edge: DockEdge) {
            switch edge {
            case .bottom: (near, length, center, half) = (-rect.maxY, rect.height, rect.midX, rect.width / 2)
            case .left: (near, length, center, half) = (-rect.maxX, rect.width, rect.midY, rect.height / 2)
            case .right: (near, length, center, half) = (rect.minX, rect.width, rect.midY, rect.height / 2)
            }
        }
        func at(_ part: CGFloat) -> CGFloat { near + part * length }
    }

    func place(along: CGFloat, center: CGFloat, half: CGFloat) -> Row {
        switch edge {
        case .bottom: Row(start: CGPoint(x: center - half, y: -along), end: CGPoint(x: center + half, y: -along))
        case .left: Row(start: CGPoint(x: -along, y: center + half), end: CGPoint(x: -along, y: center - half))
        case .right: Row(start: CGPoint(x: along, y: center + half), end: CGPoint(x: along, y: center - half))
        }
    }

    func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    static func ease(_ t: CGFloat) -> CGFloat {
        let t = min(1, max(0, t))
        return t * t * (3 - 2 * t)
    }
}
