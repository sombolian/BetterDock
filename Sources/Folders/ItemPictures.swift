import AppKit
import QuickLookThumbnailing

/// The icons of one open folder. Drawn in the background at the size they are
/// shown, newest request first, and gone when the folder closes.
final class ItemPictures {
    typealias Picture = ItemCell.Picture

    let side: CGFloat
    let scale: CGFloat
    var appearance: NSAppearance { didSet { if appearance.name != oldValue.name { forgetAll() } } }
    private let showsThumbnails: Bool

    private struct Listener {
        weak var owner: AnyObject?
        var arrived: (Picture) -> Void
    }
    /// The Apps view and the group open in it share their pictures.
    private var listeners: [Listener] = []

    private let cache = NSCache<Key, CGImage>()
    private var waiting: [Picture] = []
    private var isWaiting: Set<Picture> = []
    private var running: Set<Picture> = []
    private var thumbnails: [Picture: QLThumbnailGenerator.Request] = [:]
    private var generation = 0

    private final class Key: NSObject {
        let picture: Picture
        init(_ picture: Picture) { self.picture = picture }
        override var hash: Int { picture.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? Key)?.picture == picture }
    }

    private static let queue = DispatchQueue(label: "item-pictures", qos: .userInitiated, attributes: .concurrent, autoreleaseFrequency: .workItem)
    private static let limit = 4

    init(side: CGFloat, scale: CGFloat, appearance: NSAppearance, showsThumbnails: Bool = true) {
        self.showsThumbnails = showsThumbnails
        self.side = side
        self.scale = scale
        self.appearance = appearance
        cache.totalCostLimit = 24 << 20
    }

    deinit { thumbnails.values.forEach(QLThumbnailGenerator.shared.cancel) }

    /// Calls when a picture has arrived or got better, for as long as the owner lives.
    func listen(_ owner: AnyObject, _ arrived: @escaping (Picture) -> Void) {
        listeners.removeAll { $0.owner == nil || $0.owner === owner }
        listeners.append(Listener(owner: owner, arrived: arrived))
    }

    /// The picture if it is there. Otherwise it is on its way.
    func picture(_ picture: Picture) -> CGImage? {
        if let hit = cache.object(forKey: Key(picture)) { return hit }
        if !running.contains(picture), isWaiting.insert(picture).inserted {
            waiting.append(picture)
            work()
        }
        return nil
    }

    /// It was scrolled away before its turn came.
    func forget(_ picture: Picture) {
        if isWaiting.remove(picture) != nil { waiting.removeAll { $0 == picture } }
        if let request = thumbnails.removeValue(forKey: picture) { QLThumbnailGenerator.shared.cancel(request) }
    }

    private func forgetAll() {
        generation += 1
        cache.removeAllObjects()
        waiting = []
        isWaiting = []
        running = []
    }

    private func work() {
        while running.count < Self.limit, let next = waiting.popLast() {
            isWaiting.remove(next)
            running.insert(next)
            Self.queue.async { [weak self, side, scale, appearance, generation] in
                let image = Self.draw(next, side: side, scale: scale, appearance: appearance)
                FolderContents.onMain {
                    guard let self, self.generation == generation else { return }
                    self.running.remove(next)
                    if let image {
                        self.keep(image, for: next)
                        self.improve(next)
                    }
                    self.work()
                }
            }
        }
    }

    private func keep(_ image: CGImage, for picture: Picture) {
        cache.setObject(image, forKey: Key(picture), cost: image.bytesPerRow * image.height)
        for listener in listeners where listener.owner != nil { listener.arrived(picture) }
    }

    /// A photo or a PDF shows itself instead of an icon of its kind.
    private func improve(_ picture: Picture) {
        guard showsThumbnails, case .item(let url) = picture, let request = Self.thumbnail(url, side: side, scale: scale) else { return }
        thumbnails[picture] = request
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self, side, scale, appearance, generation] result, _ in
            guard let result, let image = TileIcons.render(result.nsImage, side: side, scale: scale, appearance: appearance) else { return }
            FolderContents.onMain {
                guard let self, self.generation == generation, self.thumbnails.removeValue(forKey: picture) != nil else { return }
                self.keep(image, for: picture)
            }
        }
    }

    /// nil for apps, folders and links, which have an icon and nothing else.
    private static func thumbnail(_ url: URL, side: CGFloat, scale: CGFloat) -> QLThumbnailGenerator.Request? {
        guard url.isFileURL, !url.hasDirectoryPath, url.pathExtension != "app" else { return nil }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: scale, representationTypes: .thumbnail)
        request.iconMode = true
        return request
    }

    /// The best picture there is, for places that are drawn once. Off the main thread only: waits for the thumbnail.
    static func best(_ url: URL, side: CGFloat, scale: CGFloat, appearance: NSAppearance) -> CGImage? {
        if let request = thumbnail(url, side: side, scale: scale) {
            let answer = DispatchSemaphore(value: 0)
            var found: NSImage?
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { result, _ in
                found = result?.nsImage
                answer.signal()
            }
            if answer.wait(timeout: .now() + 2) == .timedOut { QLThumbnailGenerator.shared.cancel(request) } else if let found {
                return TileIcons.render(found, side: side, scale: scale, appearance: appearance)
            }
        }
        return draw(.item(url), side: side, scale: scale, appearance: appearance)
    }

    // MARK: Drawing

    static func draw(_ picture: Picture, side: CGFloat, scale: CGFloat, appearance: NSAppearance) -> CGImage? {
        let image: NSImage? = switch picture {
        case .item(let url): icon(url)
        case .group(let urls): FolderIcons.miniGrid(urls.prefix(9).map(icon))
        case .finder: openInFinder
        }
        return image.flatMap { TileIcons.render($0, side: side, scale: scale, appearance: appearance) }
    }

    static func icon(_ url: URL) -> NSImage {
        if url.isFileURL { return NSWorkspace.shared.icon(forFile: url.path) }
        let browser = NSWorkspace.shared.urlForApplication(toOpen: url)
        return browser.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .internetLocation)
    }

    /// Apple's arrow in a circle as large as an app icon's body.
    private static var openInFinder: NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.16 : 0.1).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 13, dy: 13)).fill()
            let look = NSImage.SymbolConfiguration(pointSize: 44, weight: .semibold)
                .applying(.init(paletteColors: [NSColor(white: isDark ? 1 : 0, alpha: 0.75)]))
            guard let arrow = NSImage(systemSymbolName: "arrowshape.turn.up.right.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(look) else { return true }
            arrow.draw(in: NSRect(x: 64 - arrow.size.width / 2, y: 65 - arrow.size.height / 2, width: arrow.size.width, height: arrow.size.height))
            return true
        }
    }
}
