import SwiftUI

struct FolderPicture: View {
    var image: NSImage?
    var body: some View {
        if let image { Image(nsImage: image).resizable().interpolation(.high).scaledToFit() } else { Color.clear }
    }
}

/// A small picture of an open folder, with the folder's own items in it.
struct OpenPreview: View {
    var view: FolderLook.View
    var icons: [NSImage]

    var body: some View {
        switch view {
        case .fan: fan
        case .grid: plate(width: 88) { cells(4, 2, size: 17) }
        case .list: plate(width: 66) { list }
        case .apps:
            plate(width: 96) {
                VStack(spacing: 5) {
                    Capsule().fill(Color.primary.opacity(0.16)).frame(height: 7)
                    cells(5, 2, size: 14)
                }
            }
        }
    }

    private func icon(_ index: Int, _ size: CGFloat) -> some View {
        Group {
            if index < icons.count { Image(nsImage: icons[index]).resizable().interpolation(.high).scaledToFit() } else { Color.clear }
        }
        .frame(width: size, height: size)
    }

    private func bar(_ width: CGFloat) -> some View { Capsule().fill(Color.primary.opacity(0.3)).frame(width: width, height: 2.5) }

    private func plate(width: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        content().padding(7).frame(width: width)
            .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.09)) }
    }

    private func cells(_ columns: Int, _ rows: Int, size: CGFloat) -> some View {
        VStack(spacing: 5) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        VStack(spacing: 2) {
                            icon(index, size)
                            bar(size * 0.7).opacity(index < icons.count ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<4, id: \.self) { index in
                HStack(spacing: 5) {
                    icon(index, 12)
                    bar([30, 22, 34, 26][index]).opacity(index < icons.count ? 1 : 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fan: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                let up = CGFloat(index), lean = up * up * 1.8
                HStack(spacing: 4) {
                    bar([24, 32, 20, 28][index])
                    icon(index, 17)
                }
                .opacity(index < icons.count ? 1 : 0)
                .frame(width: 56, alignment: .trailing)
                .rotationEffect(.degrees(Double(up) * 3.5), anchor: .trailing)
                .offset(x: lean - 6, y: 27 - up * 18)
            }
        }
    }
}

/// The pictures on this page, drawn in the background from what is in the folders.
final class FolderPreviews: ObservableObject {
    /// Closed tiles by pin, as they are in the bar.
    @Published private(set) var tiles: [DockPin.ID: NSImage] = [:]
    /// The selected folder in every closed look.
    @Published private(set) var looks: [FolderLook.Tile: NSImage] = [:]
    /// Its first few items, and for a group all of them.
    @Published private(set) var icons: [NSImage] = []
    @Published private(set) var items: [URL: NSImage] = [:]
    private var shown: DockPin?
    private var drawn: [DockPin.ID: DockPin] = [:]

    func show(_ pin: DockPin?, all: [DockPin]) {
        for folder in all where drawn[folder.id] != folder { drawTile(folder) }
        let isNew = pin?.id != shown?.id || pin?.children != shown?.children || pin?.look.sort != shown?.look.sort
        shown = pin
        guard let pin, isNew else { return }
        let appearance = NSApp.effectiveAppearance
        FolderContents.load(pin) { [weak self] contents in
            guard let self, self.shown?.id == pin.id else { return }
            let urls = contents.map(\.url)
            self.looks = [.folder: FolderIcons.folder(pin)]
            for look in [FolderLook.Tile.stack, .miniGrid] {
                ClosedFolders.draw(urls, look) { [weak self] image in
                    if self?.shown?.id == pin.id { self?.looks[look] = image ?? FolderIcons.folder(pin) }
                }
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let wanted = pin.kind == .stack ? urls : Array(urls.prefix(10))
                let pictures = wanted.map { url in
                    (url, ItemPictures.best(url, side: 24, scale: 2, appearance: appearance).map { NSImage(cgImage: $0, size: NSSize(width: 24, height: 24)) })
                }
                DispatchQueue.main.async {
                    guard self.shown?.id == pin.id else { return }
                    self.icons = pictures.prefix(10).compactMap(\.1)
                    self.items = Dictionary(pictures.compactMap { url, image in image.map { (url, $0) } }, uniquingKeysWith: { a, _ in a })
                }
            }
        }
    }

    private func drawTile(_ pin: DockPin) {
        drawn[pin.id] = pin
        if tiles[pin.id] == nil { tiles[pin.id] = FolderIcons.folder(pin) }
        FolderContents.load(pin) { [weak self] items in
            ClosedFolders.draw(items.map(\.url), pin.look.tile) { image in
                if self?.drawn[pin.id] == pin { self?.tiles[pin.id] = image ?? FolderIcons.folder(pin) }
            }
        }
    }
}
