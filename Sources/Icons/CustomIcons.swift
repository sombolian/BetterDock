import AppKit

/// Pictures the user chose for Finder, folders and the Trash. BetterDock keeps its
/// own copies, so they survive the original being moved, updates and restarts.
/// Entries for other apps, from version 2.0, are no longer shown.
final class CustomIcons: ObservableObject {
    struct Entry: Codable, Equatable {
        var file: String
        /// Cut to the shape and size of a macOS icon.
        var isShaped: Bool
        /// The ID of a ready-made icon, to show which one is chosen. Version 2.0 stored its file name.
        var preset: String?
    }

    @Published private(set) var entries: [String: Entry] = [:]
    private let folder: URL
    private var loaded: [String: NSImage] = [:]
    /// Rises with every change of a tile's icon.
    private var turns: [String: Int] = [:]
    private var index: URL { folder.appendingPathComponent("icons.json") }

    init(folder: URL = CustomIcons.standardFolder) {
        self.folder = folder
        if let data = try? Data(contentsOf: index), let saved = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = saved
        }
    }

    static var standardFolder: URL {
        let isDev = Bundle.main.bundleIdentifier?.hasSuffix(".dev") ?? true
        return NativeAppleDockStore.folder.appendingPathComponent(isDev ? "Icons Dev" : "Icons", isDirectory: true)
    }

    /// nil means the tile's own icon: nothing chosen, or the copy is missing or broken.
    func image(for key: String) -> NSImage? {
        guard let entry = entries[key] else { return nil }
        if let image = loaded[key] { return image }
        guard let image = Self.load(folder.appendingPathComponent(entry.file)) else { return nil }
        let result = entry.isShaped ? Self.shaped(image) : image
        loaded[key] = result
        return result
    }

    func set(_ preset: IconPreset, for key: String) {
        let turn = (turns[key] ?? 0) + 1
        turns[key] = turn
        // The first HEIC an app reads takes 150 ms, and each one more than a PNG. The copy is a PNG, so the bar never waits for that.
        DispatchQueue.global(qos: .userInitiated).async {
            let png = Self.load(preset.url).flatMap(Self.png)
            DispatchQueue.main.async {
                // Something else was chosen in the meantime.
                guard let png, self.turns[key] == turn else { return }
                self.store(png, for: key, isShaped: false, preset: preset.id)
            }
        }
    }

    @discardableResult
    func set(_ image: NSImage, for key: String, isShaped: Bool) -> Bool {
        guard image.isValid, image.size.width > 0, let png = Self.png(image) else { return false }
        return store(png, for: key, isShaped: isShaped)
    }

    @discardableResult
    private func store(_ png: Data, for key: String, isShaped: Bool, preset: String? = nil) -> Bool {
        let old = entries[key]?.file
        let file = UUID().uuidString + ".png"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent(file), options: .atomic)
        } catch { return false }
        change(key, to: Entry(file: file, isShaped: isShaped, preset: preset))
        if let old { try? FileManager.default.removeItem(at: folder.appendingPathComponent(old)) }
        return true
    }

    func setShaped(_ isShaped: Bool, for key: String) {
        guard var entry = entries[key], entry.isShaped != isShaped else { return }
        entry.isShaped = isShaped
        change(key, to: entry)
    }

    func remove(_ key: String) {
        turns[key, default: 0] += 1 // also for one that is still being read
        guard let entry = entries[key] else { return }
        change(key, to: nil)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(entry.file))
    }

    func removeAll() { Array(entries.keys).forEach(remove) }

    /// Version 2.0 had other pictures for Finder. A chosen one becomes the new one
    /// with the same motif. Without a successor the tile gets its own icon back.
    func renew(from set: IconSet = .finder) {
        guard !set.icons.isEmpty else { return }
        for (key, entry) in entries {
            guard let old = entry.preset, !old.contains("/") else { continue }
            if let new = set.icons.first(where: { $0.id.hasSuffix("/" + IconPreset.motif(of: old)) }) { self.set(new, for: key) } else { remove(key) }
        }
    }

    /// Version 1 only remembered where a picture was. Finder's is copied if it is still there.
    func adopt(oldPins data: Data?) {
        struct OldPin: Decodable { var kind: String; var url: URL?; var bundleID: String?; var iconURL: URL? }
        guard let data, let pins = try? JSONDecoder().decode([Lossy<OldPin>].self, from: data) else { return }
        for pin in pins.compactMap(\.value) where pin.kind == "app" {
            let key = AppIdentity.key(bundleID: pin.bundleID ?? "", url: pin.url, fallback: "")
            guard key == AppIdentity.finder, entries[key] == nil, let picture = pin.iconURL.flatMap(Self.load) else { continue }
            set(picture, for: key, isShaped: false)
        }
    }

    private func change(_ key: String, to entry: Entry?) {
        loaded[key] = nil
        turns[key, default: 0] += 1
        TileIcons.shared.forget(key.hasPrefix("trash") ? "trash" : key)
        entries[key] = entry
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: index, options: .atomic) }
    }

    // MARK: Pictures

    static func load(_ url: URL) -> NSImage? {
        guard let image = NSImage(contentsOf: url), image.isValid, image.size.width > 0, image.size.height > 0 else { return nil }
        return image
    }

    /// Whether a picture fills its whole rectangle, like a photo.
    static func isPlain(_ image: NSImage) -> Bool {
        guard let small = TileIcons.render(image, side: 32, scale: 1, appearance: .currentDrawing()),
              let data = small.dataProvider?.data as Data? else { return false }
        let aspect = image.size.width / image.size.height
        // Letterboxed pictures leave empty bands. Look at the picture's own corners.
        let w = Int(min(32, 32 * aspect)), h = Int(min(32, 32 / aspect))
        let x0 = (32 - w) / 2, y0 = (32 - h) / 2
        return [(x0 + 1, y0 + 1), (x0 + w - 2, y0 + 1), (x0 + 1, y0 + h - 2), (x0 + w - 2, y0 + h - 2)].allSatisfy { x, y in
            data[y * small.bytesPerRow + x * small.bitsPerPixel / 8 + 3] > 200
        }
    }

    private static func png(_ image: NSImage) -> Data? {
        let side = min(1024, max(256, image.representations.map { CGFloat(max($0.pixelsWide, $0.pixelsHigh)) }.max() ?? 1024))
        guard let picture = TileIcons.render(image, side: side, scale: 1, appearance: .currentDrawing()) else { return nil }
        return NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])
    }

    /// Apple's grid: a rounded square of 824 on a canvas of 1024, with a soft shadow.
    static func shaped(_ image: NSImage) -> NSImage {
        NSImage(size: NSSize(width: 1024, height: 1024), flipped: false) { _ in
            let body = NSRect(x: 100, y: 100, width: 824, height: 824)
            let path = NSBezierPath(cgPath: CGPath.continuousRect(body, radius: 186))
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = 20
            shadow.shadowOffset = NSSize(width: 0, height: -10)
            shadow.set()
            NSColor.white.setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
            path.addClip()
            // Fill the shape. What sticks out of a wide or tall picture is cut off.
            let scale = max(body.width / image.size.width, body.height / image.size.height)
            let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: NSRect(x: body.midX - size.width / 2, y: body.midY - size.height / 2, width: size.width, height: size.height))
            return true
        }
    }
}

extension CGPath {
    /// The rounded rectangle with Apple's smooth corners.
    static func continuousRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
        RoundedRectanglePath.make(rect, radius: radius)
    }
}
