import AppKit
import SwiftUI

/// A small bar in a given look, with the user's own icons, on an invented
/// desktop. The same surfaces and tiles as the real one, without its mouse.
struct LookPicture: NSViewRepresentable {
    var look: DockLook
    var tiles: [DockTile]

    func makeNSView(context: Context) -> LookView { LookView() }
    func updateNSView(_ view: LookView, context: Context) { view.show(look, tiles) }

    /// A few of the user's apps, their Trash, and whatever the style adds.
    static func sample(_ tiles: [DockTile]) -> [DockTile] {
        let apps = tiles.filter { $0.kind == .app && $0.pin != nil }.prefix(4), end = tiles.filter { $0.kind == .separator || $0.kind == .trash }
        return apps.map { tile in
            var tile = tile
            tile.badge = nil
            return tile
        } + end
    }
}

final class LookView: NSView {
    private static let icon: CGFloat = 15

    private let canvas = NSView()
    private var surface: BarSurface = BarGlass()
    private var dress: BarDress?
    private var taskbar: TaskbarView?
    private var layers: [TileLayer] = []
    private var shown: (look: DockLook, tiles: [DockTile])?
    private var drawn: CGSize?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        canvas.wantsLayer = true
        layer?.contentsGravity = .resize
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ look: DockLook, _ tiles: [DockTile]) {
        guard shown?.look != look || shown?.tiles != tiles else { return }
        if shown?.look.style != look.style || subviews.isEmpty {
            dress = BarStyle.with(look.style).dress?()
            surface.removeFromSuperview()
            surface = dress?.makeSurface() ?? BarGlass()
            Self.stayInside(surface)
            addSubview(surface)
            taskbar?.removeFromSuperview()
            taskbar = dress?.makeTaskbar(in: nil)
            if let taskbar { addSubview(taskbar) }
            addSubview(canvas)
        }
        shown = (look, tiles)
        build()
    }

    override func layout() {
        super.layout()
        if drawn != bounds.size { build() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        build()
    }

    /// A blur in the bar shows what is behind the window. In a picture it has to show the picture.
    private static func stayInside(_ view: NSView) {
        (view as? NSVisualEffectView)?.blendingMode = .withinWindow
        view.subviews.forEach(stayInside)
    }

    private func build() {
        guard let (look, tiles) = shown, bounds.width > 20 else { return }
        drawn = bounds.size
        var style = BarStyle.with(look.style), side = Self.icon, area = bounds.insetBy(dx: -4, dy: -4)
        let scale = window?.backingScaleFactor ?? 2, small = Self.icon / (look.iconSize ?? 53)
        if style.taskbar != nil {
            // A picture is too narrow for more than Start and the apps.
            style.taskbar?.leading = [.start]
            style.taskbar?.trailing = []
            side = Self.icon * 0.76
            area = bounds
        }
        let hasMaterial = style.options.contains(.material)
        // The picture is Apple's idea of an evening or a morning, whatever the bar's own colour.
        let isEvening = superview?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        layer?.contents = isEvening ? Self.evening : Self.morning
        appearance = hasMaterial ? BarGlass.appearance(for: look.material, tint: look.tint) : nil
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let arranged = style.arrange(tiles)
        let layout = BarLayout(tiles: arranged.map { ($0.id, $0.kind) }, screen: bounds, area: area, edge: look.edge ?? .bottom, style: style,
                               options: .init(iconSize: side, spacing: look.spacing * small, edgeGap: max(2, look.edgeGap * small), padding: look.padding * small))
        // The bar never draws marks this small, a picture of it has to.
        var metrics = layout.metrics
        metrics.markSize = min(metrics.markSize, metrics.icon * 0.11)
        metrics.activeMarkLength = min(metrics.activeMarkLength, metrics.icon * 0.32)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvas.frame = bounds
        surface.frame = layout.bar
        surface.show(SurfaceLook(material: look.material, tint: look.tint, radius: min(layout.bar.width, layout.bar.height) / 2 * look.roundness,
                                 edge: layout.edge, icon: layout.metrics.icon, isDark: isDark))
        taskbar?.show(arranged, layout: layout, origin: .zero, showsMarks: look.mark != .none, dragged: nil, duration: 0)
        layers.forEach { $0.removeFromSuperlayer() }
        layers = zip(arranged, layout.slots).filter { taskbar == nil || $0.1.kind != .separator && !$0.1.isHidden }.map { tile, slot in
            let layer = TileLayer()
            canvas.layer?.addSublayer(layer.mark)
            canvas.layer?.addSublayer(layer)

            let picture = dress?.picture(for: tile, among: arranged, side: layout.metrics.icon, scale: scale, appearance: effectiveAppearance)
                ?? TileIcons.shared.picture(for: tile, side: layout.metrics.icon, scale: scale, trashIsFull: false, appearance: effectiveAppearance)
            layer.show(tile, slot: slot, bar: layout.bar, metrics: metrics, edge: layout.edge, look: .init(
                picture: picture, isDark: isDark, mark: look.mark, badge: nil, scale: scale, isClear: look.material == .clear && hasMaterial, dress: dress))
            return layer
        }
        CATransaction.commit()
    }

    // MARK: The desktop

    static let morning = desktop(sky: (0.86, 0.90, 0.94), hills: [(0.70, 0.79, 0.84), (0.52, 0.66, 0.70), (0.36, 0.52, 0.55)])
    static let evening = desktop(sky: (0.20, 0.23, 0.33), hills: [(0.27, 0.29, 0.42), (0.20, 0.23, 0.35), (0.13, 0.16, 0.25)])

    /// Hills behind each other in flat colours.
    private static func desktop(sky: (CGFloat, CGFloat, CGFloat), hills: [(CGFloat, CGFloat, CGFloat)]) -> CGImage? {
        let width = 320, height = 200
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(srgbRed: sky.0, green: sky.1, blue: sky.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (index, color) in hills.enumerated() {
            let base = 118 - CGFloat(index) * 38, phase = CGFloat(index) * 2.1
            let path = CGMutablePath()
            path.move(to: .zero)
            for x in stride(from: CGFloat(0), through: CGFloat(width), by: 4) {
                path.addLine(to: CGPoint(x: x, y: base + sin(x / 62 + phase) * 17 + sin(x / 27 + phase * 1.7) * 5))
            }
            path.addLine(to: CGPoint(x: width, y: 0))
            path.closeSubpath()
            context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            context.addPath(path)
            context.fillPath()
        }
        return context.makeImage()
    }
}
