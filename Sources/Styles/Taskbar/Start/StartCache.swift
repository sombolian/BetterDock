import AppKit

/// What Start showed last, so that the next one is complete in its first frame:
/// nothing may appear or move while it slides up. Brought up to date every time.
enum StartCache {
    static var apps: [FolderItem] = []
    static var files: [RecentFile] = []

    private final class Key: NSObject {
        let picture: ItemCell.Picture, isDark: Bool, scale: CGFloat
        init(_ picture: ItemCell.Picture, _ isDark: Bool, _ scale: CGFloat) { (self.picture, self.isDark, self.scale) = (picture, isDark, scale) }
        override var hash: Int { picture.hashValue ^ (isDark ? 1 : 0) }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key).map { $0.picture == picture && $0.isDark == isDark && $0.scale == scale } ?? false }
    }
    private static let pictures: NSCache<Key, CGImage> = {
        let cache = NSCache<Key, CGImage>()
        cache.totalCostLimit = 6 << 20
        return cache
    }()
    private static let queue = DispatchQueue(label: "start-cache", qos: .utility)
    private static var prepared: String?

    static let side: CGFloat = 40

    private static func isDark(_ appearance: NSAppearance) -> Bool { appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    static func picture(_ picture: ItemCell.Picture, like pictures: ItemPictures) -> CGImage? {
        Self.pictures.object(forKey: Key(picture, isDark(pictures.appearance), pictures.scale))
    }

    static func keep(_ image: CGImage, for picture: ItemCell.Picture, like pictures: ItemPictures) {
        Self.pictures.setObject(image, forKey: Key(picture, isDark(pictures.appearance), pictures.scale), cost: image.bytesPerRow * image.height)
    }

    /// Before the first click: when the bar appears, and again when the pointer
    /// comes to Start. In the background, and only what has changed.
    static func prepare(_ pins: [DockPin], scale: CGFloat, appearance: NSAppearance) {
        #if DEBUG
        if TaskbarSamples.apps != nil { return }
        #endif
        let kept = pins.filter { $0.kind == .app }.compactMap(\.url), dark = isDark(appearance)
        let state = kept.map(\.path).joined(separator: "|") + "\(dark)\(scale)"
        guard state != prepared else { return }
        prepared = state
        func draw(_ urls: [URL]) {
            queue.async {
                for url in urls {
                    let key = Key(.item(url), dark, scale)
                    guard pictures.object(forKey: key) == nil, let image = ItemPictures.draw(.item(url), side: side, scale: scale, appearance: appearance) else { continue }
                    pictures.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
                }
            }
        }
        draw(Array(kept.prefix(18)))
        AppsCatalog.load(AppsCatalog.applications) { items in
            apps = items
            // As many as the list of Windows 10 shows at first.
            draw(items.prefix(18).map(\.url))
        }
        RecentFiles.load(24) { files = $0 }
    }
}
