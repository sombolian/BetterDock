import AppKit
import Combine

/// The picture of a tile, sharp at the size it is shown.
final class TileIcons {
    static let shared = TileIcons()

    private var cache: [String: CGImage] = [:]
    /// Which version of an app its cached pictures belong to.
    private var versions: [String: Date] = [:]

    /// An update replaces this file. Asking for its date takes a few microseconds.
    static func version(of tile: DockTile) -> Date? {
        guard tile.kind == .app, let url = tile.url else { return nil }
        var info = stat()
        guard stat(url.appendingPathComponent("Contents/Info.plist").path, &info) == 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1e9)
    }
    let custom: CustomIcons
    private let calendar = CalendarIcon()
    /// A picture that was drawn in the background is ready.
    let changed = PassthroughSubject<Void, Never>()

    init(custom: CustomIcons = CustomIcons()) { self.custom = custom }

    func clear() { cache.removeAll() }
    func forget(_ key: String) { cache = cache.filter { !$0.key.hasPrefix(key + "|") } }

    /// A new day on Calendar, or another icon style in System Settings.
    func refresh() {
        clear()
        calendar.forget()
        changed.send()
    }

    private func datedCalendar(_ appearance: NSAppearance) -> NSImage? {
        calendar.image(in: appearance) { [weak self] in
            self?.forget(CalendarIcon.key)
            self?.changed.send()
        }
    }

    func picture(for tile: DockTile, side: CGFloat, scale: CGFloat, trashIsFull: Bool, appearance: NSAppearance) -> CGImage? {
        guard side > 0 else { return nil }
        let variant = (tile.kind == .trash ? "\(trashIsFull)" : tile.pin.map { "\($0.look.tile)\($0.look.sort)" } ?? "") + (tile.isMissing ? "?" : "")
        let key = "\(tile.iconKey)|\(side)|\(scale)|\(variant)|\(appearance.name.rawValue)"
        let version = Self.version(of: tile)
        if let hit = cache[key], versions[tile.iconKey] == version { return hit }
        if versions[tile.iconKey] != version { forget(tile.iconKey); versions[tile.iconKey] = version }
        guard let image = current(for: tile, trashIsFull: trashIsFull, appearance: appearance),
              let picture = Self.render(image, side: side, scale: scale, appearance: appearance) else { return nil }
        if cache.count > 400 { cache.removeAll() }
        cache[key] = picture
        return picture
    }

    /// The plain icon of its kind, faded, with the system's own question mark on it.
    static func missing(_ tile: DockTile) -> NSImage {
        let kind = NSWorkspace.shared.icon(for: tile.kind == .app ? .applicationBundle : tile.kind == .folder ? .folder : .data)
        let mark = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericQuestionMarkIcon.icns")
        return NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            kind.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.5)
            mark?.draw(in: rect.insetBy(dx: 30, dy: 30))
            return true
        }
    }

    /// As it is right now: with today's date on Calendar, or a question mark on what is gone.
    func current(for tile: DockTile, trashIsFull: Bool, appearance: NSAppearance) -> NSImage? {
        if tile.isMissing { return Self.missing(tile) }
        let dated = tile.kind == .app && tile.iconKey == CalendarIcon.key ? datedCalendar(appearance) : nil
        return dated ?? image(for: tile, trashIsFull: trashIsFull)
    }

    /// The bin has two pictures, each with its own replacement.
    static func key(for tile: DockTile, trashIsFull: Bool) -> String {
        tile.kind == .trash && trashIsFull ? "trash.full" : tile.iconKey
    }

    func image(for tile: DockTile, trashIsFull: Bool = false) -> NSImage? {
        (tile.takesOwnIcon ? custom.image(for: Self.key(for: tile, trashIsFull: trashIsFull)) : nil) ?? original(of: tile, trashIsFull: trashIsFull)
    }

    /// What the tile shows without a custom icon.
    func original(of tile: DockTile, trashIsFull: Bool = false) -> NSImage? {
        switch tile.kind {
        case .trash:
            guard let bin = NSImage(named: trashIsFull ? NSImage.trashFullName : NSImage.trashEmptyName) else { return nil }
            // Apple's Dock shows the light bin in dark mode too.
            return NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
                NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance { bin.draw(in: rect) }
                return true
            }
        case .app:
            if let url = tile.url, FileManager.default.fileExists(atPath: url.path) { return NSWorkspace.shared.icon(forFile: url.path) }
            if let icon = tile.pids.lazy.compactMap({ WindowEngine.shared.app($0)?.icon }).first { return icon }
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: tile.bundleID) {
                return NSWorkspace.shared.icon(forFile: url.path)
            }
            return NSWorkspace.shared.icon(for: .applicationBundle)
        case .folder, .stack: return FolderIcons.image(for: tile)
        case .file: return tile.url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        case .website: return FolderIcons.website(tile)
        default: return nil
        }
    }

    static func render(_ image: NSImage, side: CGFloat, scale: CGFloat, appearance: NSAppearance) -> CGImage? {
        let pixels = Int((side * scale).rounded())
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?
            .retagging(with: .displayP3) else { return nil }
        bitmap.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        let fit = min(side / max(image.size.width, 1), side / max(image.size.height, 1))
        let size = NSSize(width: image.size.width * fit, height: image.size.height * fit)
        appearance.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        return bitmap.cgImage
    }
}
