import Foundation

/// Apple's fan: the items stand on a large circle that starts above the tile,
/// each tilted with it. Measured from Apple's: 64.5 points apart on a circle of
/// 2745 points for 64 point icons. All positions are on screen, y upwards.
struct FanGeometry: Equatable {
    struct Slot: Equatable {
        var center: CGPoint
        /// Clockwise.
        var angle: CGFloat
    }

    static let icons: ClosedRange<CGFloat> = 52...64
    static let labelHeight: CGFloat = 27
    /// Between an icon's edge and its label.
    static let labelGap: CGFloat = 4

    var icon: CGFloat
    var slots: [Slot]
    /// The labels are left of the icons, and the fan bends to the right.
    var bendsRight: Bool
    /// Everything there is to draw.
    var bounds: CGRect

    /// nil when there are too many items for a fan on this screen.
    init?(labels: [CGFloat], tile: CGRect, area: CGRect) {
        let base = tile.maxY
        guard !labels.isEmpty, let icon = stride(from: Self.icons.upperBound, through: Self.icons.lowerBound, by: -4).first(where: {
            labels.count <= Self.capacity(icon: $0, tile: tile, area: area)
        }) else { return nil }
        self.icon = icon
        let widest = (labels.max() ?? 0) + Self.labelGap + icon / 2
        bendsRight = tile.midX - widest >= area.minX || tile.midX < area.midX && tile.midX + widest > area.maxX
        let side: CGFloat = bendsRight ? 1 : -1
        let slots = labels.indices.map { Self.slot($0, icon: icon, x: tile.midX, base: base, side: side) }

        var bounds = CGRect.null
        for (slot, label) in zip(slots, labels) {
            // The icon and its label, turned together around the icon's centre.
            let near = icon * 0.5, far = near + Self.labelGap + label, half = icon * 0.5
            for x in [near * side, -far * side] {
                for y in [half, -half] {
                    let corner = CGPoint(x: slot.center.x + x * cos(slot.angle) + y * sin(slot.angle),
                                         y: slot.center.y + y * cos(slot.angle) - x * sin(slot.angle))
                    bounds = bounds.union(CGRect(origin: corner, size: .zero))
                }
            }
        }
        // A tile next to the screen's side: the whole fan moves in.
        let shift = max(area.minX - bounds.minX, 0) + min(area.maxX - bounds.maxX, 0)
        self.slots = slots.map { Slot(center: CGPoint(x: $0.center.x + shift, y: $0.center.y), angle: $0.angle) }
        self.bounds = bounds.offsetBy(dx: shift, dy: 0).integral
    }

    /// A longer fan leans too far to read, and its end is a long way from the tile.
    static let most = 12

    /// How many fit above a tile. The smallest icons make room for the most.
    static func capacity(icon: CGFloat = icons.lowerBound, tile: CGRect, area: CGRect) -> Int {
        (0..<most).first { slot($0, icon: icon, x: 0, base: tile.maxY, side: 1).center.y + icon * 0.58 > area.maxY } ?? most
    }

    private static func slot(_ index: Int, icon: CGFloat, x: CGFloat, base: CGFloat, side: CGFloat) -> Slot {
        let scale = icon / 64, radius = 2745 * scale, step = 64.5 * scale / radius
        let angle = CGFloat(index + 1) * step
        return Slot(center: CGPoint(x: x + side * radius * (1 - cos(angle)), y: base + icon / 2 + 10 + radius * (sin(angle) - sin(step))),
                    angle: side * angle)
    }
}
