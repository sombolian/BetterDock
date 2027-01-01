import AppKit

/// What lies behind the tiles.
protocol BarSurface: NSView {
    func show(_ look: SurfaceLook)
}

struct SurfaceLook: Equatable {
    var material: BarMaterial
    var tint: String
    var radius: CGFloat
    var edge: DockEdge
    var icon: CGFloat
    var isDark: Bool
}

/// The parts of a bar that a style draws in its own way. Every bar has its own,
/// so it can keep what it drew. Whatever a style doesn't override is the Mac's.
class BarDress {
    func makeSurface() -> BarSurface { BarGlass() }

    /// Start, the clock and the rest of a full-width bar, between the surface and the tiles.
    func makeTaskbar(in bar: BarView?) -> TaskbarView? { nil }

    /// For tiles only this style has.
    func picture(for tile: DockTile, among tiles: [DockTile], side: CGFloat, scale: CGFloat, appearance: NSAppearance) -> CGImage? { nil }

    /// Paints the mark of an app or a separator into `layer.mark`. False leaves it to the bar.
    func paintMark(_ layer: TileLayer, _ spot: TileSpot) -> Bool { false }

    func badge(_ text: String, height: CGFloat) -> NSImage? { nil }

    /// At the icon's lower corner instead of the upper one.
    var badgeIsLow: Bool { false }

    /// The last word on a tile that is otherwise complete.
    func finish(_ layer: TileLayer, _ spot: TileSpot) {}
}

/// One tile with everything needed to draw it.
struct TileSpot {
    var tile: DockTile
    /// In the coordinates of the layer the tile lies in.
    var slot: BarLayout.Slot
    var bar: CGRect
    var metrics: BarMetrics
    var edge: DockEdge
    var look: TileLayer.Look
}
