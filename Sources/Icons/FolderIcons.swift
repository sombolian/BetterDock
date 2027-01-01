import AppKit
import UniformTypeIdentifiers

/// How folders, groups and links look while closed.
enum FolderIcons {
    static func image(for tile: DockTile) -> NSImage? {
        guard let pin = tile.pin else { return nil }
        // Until the contents are read, and for as long as there are none, a folder is a folder.
        return ClosedFolders.shared.image(for: pin) ?? folder(pin)
    }

    static func folder(_ pin: DockPin) -> NSImage {
        guard pin.kind != .stack, let url = pin.url else { return NSWorkspace.shared.icon(for: .folder) }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Drawn from the first few things in the folder. nil when there is nothing in it.
    static func image(_ look: FolderLook.Tile, of icons: [NSImage]) -> NSImage? {
        switch look {
        case .folder: nil
        case .stack: stack(icons)
        case .miniGrid: miniGrid(icons)
        }
    }

    static func count(_ look: FolderLook.Tile) -> Int {
        switch look {
        case .folder: 0
        case .stack: 3
        case .miniGrid: 9
        }
    }

    /// The contents behind each other, the first in front, together as large as an app icon's body.
    static func stack(_ icons: [NSImage]) -> NSImage? {
        let pictures = icons.prefix(3).compactMap(outline)
        guard let front = pictures.first else { return nil }
        // Icons have different margins and shapes. Everything goes by what can be seen of them.
        let step: CGFloat = 15, steps = step * CGFloat(pictures.count - 1), room = NSSize(width: 206, height: 206 - steps)
        let fit = min(room.width / front.size.width, room.height / front.size.height)
        let size = NSSize(width: front.size.width * fit, height: front.size.height * fit)
        let bottom = 128 - (size.height + steps) / 2
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return true }
            let scale = context.convertToDeviceSpace(CGSize(width: 1, height: 1)).width
            for (index, picture) in pictures.enumerated().reversed() {
                let depth = CGFloat(index), top = bottom + size.height + depth * step
                // Each one shows the same strip above the one before it, and none sticks out below or beside it.
                let widest = size.width * (1 - depth * 0.1)
                let fit = min(widest / picture.size.width, (top - bottom) / picture.size.height)
                let width = max(picture.size.width * fit, widest * 0.72), height = picture.size.height * width / picture.size.width
                context.saveGState()
                context.clip(to: CGRect(x: 0, y: index == 0 ? 0 : bottom, width: 256, height: 256))
                context.setShadow(offset: CGSize(width: 0, height: -1.5 * scale), blur: 7 * scale, color: CGColor(gray: 0, alpha: 0.34))
                picture.draw(in: NSRect(x: 128 - width / 2, y: top - height, width: width, height: height), from: .zero, operation: .sourceOver, fraction: 1)
                context.restoreGState()
            }
            return true
        }
    }

    /// The picture without its empty margin and shadow.
    private static func outline(_ image: NSImage) -> NSImage? {
        guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let side = 64
        var alpha = [UInt8](repeating: 0, count: side * side)
        guard let context = CGContext(data: &alpha, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return image }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        let solid = alpha.indices.filter { alpha[$0] > 128 }
        guard let top = solid.first.map({ $0 / side }), let bottom = solid.last.map({ $0 / side }),
              let left = solid.map({ $0 % side }).min(), let right = solid.map({ $0 % side }).max() else { return nil }
        let x = CGFloat(picture.width) / CGFloat(side), y = CGFloat(picture.height) / CGFloat(side)
        let box = CGRect(x: CGFloat(left) * x, y: CGFloat(top) * y, width: CGFloat(right - left + 1) * x, height: CGFloat(bottom - top + 1) * y)
        return picture.cropping(to: box.integral).map { NSImage(cgImage: $0, size: box.integral.size) }
    }

    /// The contents side by side on a plate, like a folder on an iPhone.
    static func miniGrid(_ icons: [NSImage]) -> NSImage? {
        guard !icons.isEmpty else { return nil }
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
            let body = NSRect(x: 25, y: 25, width: 206, height: 206)
            let plate = NSBezierPath(cgPath: .continuousRect(body, radius: 46))
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            (isDark ? NSColor(white: 1, alpha: 0.2) : NSColor(white: 1, alpha: 0.6)).setFill()
            plate.fill()
            // Keeps the plate visible on a bar as light as itself.
            NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.14 : 0.12).setStroke()
            plate.lineWidth = 2.5
            plate.stroke()
            let columns = icons.count == 1 ? 1 : icons.count <= 4 ? 2 : 3
            // Icons bring their own margin with them, so they nearly touch.
            let inset: CGFloat = columns == 1 ? 30 : columns == 2 ? 14 : 11, side = (body.width - inset * 2) / CGFloat(columns)
            // Two stand in the middle. More fill the plate from the top.
            let top = icons.count == 2 ? body.midY + side / 2 : body.maxY - inset
            for (index, icon) in icons.prefix(columns * columns).enumerated() {
                let x = body.minX + inset + CGFloat(index % columns) * side
                icon.draw(in: NSRect(x: x, y: top - side * CGFloat(index / columns + 1), width: side, height: side))
            }
            return true
        }
    }

    /// A link without a downloaded picture: the browser's own document icon.
    static func website(_ tile: DockTile) -> NSImage? {
        guard let url = tile.url, let browser = NSWorkspace.shared.urlForApplication(toOpen: url) else {
            return NSWorkspace.shared.icon(for: .internetLocation)
        }
        return NSWorkspace.shared.icon(forFile: browser.path)
    }
}
