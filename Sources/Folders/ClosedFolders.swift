import AppKit
import Combine

/// The tiles that show their contents while closed. Reads each folder in the
/// background, and again when the system reports a change in it. Watches only
/// folders whose tile is in the bar and needs it.
final class ClosedFolders {
    static let shared = ClosedFolders()

    private struct Tile {
        var pin: DockPin
        var image: NSImage?
        var watcher: FolderWatcher?
        /// Rises with every reading; an older one that comes in late is ignored.
        var reading = 0
    }

    private var tiles: [DockPin.ID: Tile] = [:]
    private var following: AnyCancellable?

    /// A group's picture depends on its items, a tile's place in the bar on the pins.
    func follow(_ pins: some Publisher<[DockPin], Never>) {
        following = pins.receive(on: DispatchQueue.main).sink { [weak self] in self?.pinsChanged($0) }
    }

    /// nil until the contents are read, when there are none, and for a plain folder.
    func image(for pin: DockPin) -> NSImage? {
        guard pin.look.tile != .folder else {
            tiles[pin.id] = nil
            return nil
        }
        if tiles[pin.id]?.pin != pin { read(pin) }
        return tiles[pin.id]?.image
    }

    private func read(_ pin: DockPin) {
        var tile = tiles[pin.id] ?? Tile(pin: pin)
        if tile.watcher == nil || tile.pin.url != pin.url {
            tile.watcher = pin.kind == .stack ? nil : pin.url.map { FolderWatcher([$0]) { [weak self] in
                if let pin = self?.tiles[pin.id]?.pin { self?.read(pin) }
            } }
        }
        tile.pin = pin
        tile.reading += 1
        let reading = tile.reading
        tiles[pin.id] = tile
        FolderContents.load(pin) { [self] items in
            Self.draw(items.map(\.url), pin.look.tile) { [self] image in
                guard tiles[pin.id]?.reading == reading else { return }
                tiles[pin.id]?.image = image
                TileIcons.shared.forget(pin.id)
                TileIcons.shared.changed.send()
            }
        }
    }

    /// Icons are decoded here, off the main thread. Drawing the result is then only scaling a few pictures.
    static func draw(_ urls: [URL], _ look: FolderLook.Tile, then done: @escaping (NSImage?) -> Void) {
        let urls = Array(urls.prefix(FolderIcons.count(look))), appearance = NSApp.effectiveAppearance
        DispatchQueue.global(qos: .userInitiated).async {
            // As large as they get at the largest size of the Dock, 96 points.
            let side: CGFloat = look == .stack ? 80 : urls.count == 1 ? 56 : urls.count <= 4 ? 34 : 24
            let icons = urls.compactMap { url in
                ItemPictures.best(url, side: side, scale: 2, appearance: appearance).map { NSImage(cgImage: $0, size: NSSize(width: side, height: side)) }
            }
            FolderContents.onMain { done(FolderIcons.image(look, of: icons)) }
        }
    }

    private func pinsChanged(_ pins: [DockPin]) {
        for (id, tile) in tiles {
            guard let pin = pins.first(where: { $0.id == id }), pin.look.tile != .folder else { tiles[id] = nil; continue }
            // A group's picture is cached by its look, not by its items.
            if pin.children != tile.pin.children { read(pin) }
        }
    }
}
