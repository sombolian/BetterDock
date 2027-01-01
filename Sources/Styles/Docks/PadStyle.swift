import AppKit

/// Like an iPad's: large icons on a round glass bar, then a line, the apps used
/// last, and a tile that holds all the others.
enum PadStyle {
    static let look = DockLook(style: .pad, edgeGap: 10, roundness: 0.74, mark: .none, hover: .lift)

    static let style = BarStyle(id: .pad, name: "iPad", metrics: { icon in
        BarMetrics(icon: icon, pitch: icon * 1.14, thickness: (icon * 1.3).rounded(), padding: icon * 0.12,
                   separatorSlot: icon * 0.4, spacerSlot: icon * 0.6, edgeGap: 10,
                   separatorLength: icon * 0.76, markSize: max(3, (icon * 0.07).rounded()), markInset: icon * 0.1,
                   activeMarkLength: (icon * 0.24).rounded(), plate: icon, plateRadius: icon * 0.25)
    }, dress: { PadDress() }, arrange: arrange, showsRecentApps: true)

    /// What the user put there, a line, and what is open or was a moment ago.
    static func arrange(_ tiles: [DockTile]) -> [DockTile] {
        let recent = tiles.filter { $0.kind == .app && $0.pin == nil }
        let own = tiles.filter { $0.kind != .separator && !($0.kind == .app && $0.pin == nil) }
        return own + tiles.filter { $0.kind == .separator } + recent + [.launcher]
    }
}

extension DockTile {
    static let launcher: DockTile = {
        let pin = DockPin(id: "launcher", kind: .folder, name: "Apps", url: URL(fileURLWithPath: "/Applications", isDirectory: true), look: FolderLook(view: .apps))
        return DockTile(id: "launcher", kind: .launcher, name: "Apps", pin: pin, url: pin.url)
    }()
}

private final class PadDress: BarDress {
    private var library: (key: String, picture: CGImage?)?

    /// Small icons side by side, the last four of them smaller still.
    override func picture(for tile: DockTile, among tiles: [DockTile], side: CGFloat, scale: CGFloat, appearance: NSAppearance) -> CGImage? {
        guard tile.kind == .launcher else { return nil }
        let apps = tiles.filter { $0.kind == .app }.prefix(7)
        let key = apps.map(\.id).joined(separator: "|") + "|\(side)|\(scale)|\(appearance.name.rawValue)"
        if library?.key != key {
            let icons = apps.compactMap { TileIcons.shared.image(for: $0) }
            library = (key, TileIcons.render(Self.draw(icons), side: side, scale: scale, appearance: appearance))
        }
        return library?.picture
    }

    private static func draw(_ icons: [NSImage]) -> NSImage {
        NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
            let body = NSRect(x: 25, y: 25, width: 206, height: 206)
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            (isDark ? NSColor(white: 1, alpha: 0.22) : NSColor(white: 1, alpha: 0.62)).setFill()
            NSBezierPath(cgPath: .continuousRect(body, radius: 46)).fill()
            let cell = (body.width - 28) / 2
            func place(_ index: Int, _ rect: NSRect) { if index < icons.count { icons[index].draw(in: rect) } }
            for index in 0..<3 {
                place(index, NSRect(x: body.minX + 14 + CGFloat(index % 2) * cell, y: body.maxY - 14 - cell * CGFloat(index / 2 + 1), width: cell, height: cell))
            }
            let corner = NSRect(x: body.minX + 14 + cell, y: body.minY + 14, width: cell, height: cell).insetBy(dx: 7, dy: 7), half = corner.width / 2
            for index in 0..<4 {
                place(index + 3, NSRect(x: corner.minX + CGFloat(index % 2) * half, y: corner.maxY - half * CGFloat(index / 2 + 1), width: half, height: half))
            }
            return true
        }
    }
}
