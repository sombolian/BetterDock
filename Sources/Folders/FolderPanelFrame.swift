import SwiftUI

/// Where a folder's panel is and how large it may get. All on screen, y upwards.
///
/// The window behind it takes the whole `area`, which is empty and lets clicks
/// through, so the panel can change its size without the window moving.
struct FolderPanelFrame: Equatable {
    static let tail = CGSize(width: 22, height: 8.5)
    static let radius: CGFloat = 26

    var edge: DockEdge
    /// The middle of the tile along the bar.
    var tile: CGFloat
    /// The outline a panel of the largest size would have, tail included.
    var area: CGRect

    /// - gap: between the bar and the tip of the tail, as `GlassPopover` leaves it.
    init(tile: CGRect, edge: DockEdge, on screen: CGRect, below top: CGFloat, largest: CGSize, gap: CGFloat = 10) {
        self.edge = edge
        self.tile = edge.isHorizontal ? tile.midX : tile.midY
        let limits = Self.limits(screen, top)
        var size = largest
        switch edge {
        case .bottom:
            size.height = min(size.height, limits.maxY - tile.maxY - gap - Self.tail.height)
            size.width = min(size.width, limits.width)
            area = CGRect(x: Self.fit(tile.midX, size.width, limits.minX, limits.maxX), y: tile.maxY + gap,
                          width: size.width, height: size.height + Self.tail.height)
        case .left, .right:
            size.height = min(size.height, limits.height)
            let room = edge == .left ? limits.maxX - tile.maxX : tile.minX - limits.minX
            size.width = min(size.width, room - gap - Self.tail.height)
            area = CGRect(x: edge == .left ? tile.maxX + gap : tile.minX - gap - size.width - Self.tail.height,
                          y: Self.fit(tile.midY, size.height, limits.minY, limits.maxY), width: size.width + Self.tail.height, height: size.height)
        }
    }

    static func limits(_ screen: CGRect, _ top: CGFloat) -> CGRect {
        CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: top - screen.minY).insetBy(dx: 8, dy: 8)
    }

    private static func fit(_ middle: CGFloat, _ length: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        min(max(middle - length / 2, low), high - length).rounded()
    }

    /// The largest panel, without its tail.
    var largest: CGSize {
        edge.isHorizontal ? CGSize(width: area.width, height: area.height - Self.tail.height)
            : CGSize(width: area.width - Self.tail.height, height: area.height)
    }

    /// Space before a panel of this length: on its left, or above it on a side bar.
    func lead(_ length: CGFloat) -> CGFloat {
        edge.isHorizontal ? Self.fit(tile, length, area.minX, area.maxX) - area.minX
            : area.maxY - Self.fit(tile, length, area.minY, area.maxY) - length
    }

    /// The tail's middle, measured from the panel's left or upper end.
    func tailPosition(_ length: CGFloat) -> CGFloat {
        let position = (edge.isHorizontal ? tile - area.minX : area.maxY - tile) - lead(length)
        let margin = Self.radius + Self.tail.width / 2 - 2
        return min(max(position, margin), length - margin)
    }
}

/// A rounded panel with the small tail that points at its tile, as one outline.
struct FolderPanelShape: Shape {
    var edge: DockEdge
    /// The tail's middle along the side it is on.
    var position: CGFloat
    var animatableData: CGFloat { get { position } set { position = newValue } }

    func path(in rect: CGRect) -> Path {
        let tail = FolderPanelFrame.tail
        var body = rect
        switch edge {
        case .bottom: body.size.height -= tail.height
        case .left: body.origin.x += tail.height; body.size.width -= tail.height
        case .right: body.size.width -= tail.height
        }
        // Drawn pointing down from the origin, then turned to its side.
        let half = tail.width / 2, tip = tail.height
        var point = Path()
        point.move(to: CGPoint(x: -half - 3, y: -1))
        point.addLine(to: CGPoint(x: -half - 3, y: 0))
        point.addCurve(to: CGPoint(x: -3, y: tip - 1.4), control1: CGPoint(x: -half + 2.5, y: 0), control2: CGPoint(x: -half + 4, y: tip * 0.5))
        point.addQuadCurve(to: CGPoint(x: 3, y: tip - 1.4), control: CGPoint(x: 0, y: tip + 1.4))
        point.addCurve(to: CGPoint(x: half + 3, y: 0), control1: CGPoint(x: half - 4, y: tip * 0.5), control2: CGPoint(x: half - 2.5, y: 0))
        point.addLine(to: CGPoint(x: half + 3, y: -1))
        point.closeSubpath()
        let (origin, angle): (CGPoint, CGFloat) = switch edge {
        case .bottom: (CGPoint(x: body.minX + position, y: body.maxY), 0)
        case .left: (CGPoint(x: body.minX, y: body.minY + position), .pi / 2)
        case .right: (CGPoint(x: body.maxX, y: body.minY + position), -.pi / 2)
        }
        return Path(roundedRect: body, cornerRadius: FolderPanelFrame.radius, style: .continuous)
            .union(point.applying(CGAffineTransform(translationX: origin.x, y: origin.y).rotated(by: angle)))
    }
}

/// The glass panel all folder views but the fan sit on.
struct FolderPanel<Content: View>: View {
    var frame: FolderPanelFrame
    var size: CGSize
    @ViewBuilder var content: Content

    /// Bare glass is a hole to macOS: clicks, scrolling and drops between two
    /// icons would go to the window behind. This much is invisible and enough.
    static var solid: Double { 0.001 }

    private var tailSide: Edge.Set {
        switch frame.edge {
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }

    var body: some View {
        let along = frame.edge.isHorizontal ? size.width : size.height
        let shape = FolderPanelShape(edge: frame.edge, position: frame.tailPosition(along))
        content
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: FolderPanelFrame.radius, style: .continuous))
            .padding(tailSide, FolderPanelFrame.tail.height)
            .background { shape.fill(Color.black.opacity(Self.solid)) }
            .modifier(Surface(shape: shape))
            .padding(frame.edge.isHorizontal ? .leading : .top, frame.lead(along))
            .frame(width: frame.area.width, height: frame.area.height, alignment: alignment)
    }

    private var alignment: Alignment {
        switch frame.edge {
        case .bottom: .bottomLeading
        case .left: .topLeading
        case .right: .topTrailing
        }
    }

    private struct Surface: ViewModifier {
        var shape: FolderPanelShape
        func body(content: Self.Content) -> some View {
            // The blur that stands in for glass can only be a rounded rectangle.
            if Glass.drawsOwnShadow { content.glassIsland(in: shape) } else { content.glassSlab(cornerRadius: FolderPanelFrame.radius) }
        }
    }
}

extension NSScreen {
    /// The lower end of the menu bar.
    var usableTop: CGFloat { visibleFrame.maxY }
}
