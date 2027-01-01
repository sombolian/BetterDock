import AppKit
import Combine

/// One open folder in the grid: its items, and the folders entered from it.
final class FolderBrowser: ObservableObject {
    struct Place: Equatable {
        /// nil for a group, which has no folder of its own.
        var folder: URL?
        var name: String
        var cells: [ItemCell]
        /// The folder in it that was entered last.
        var entered: ItemCell.ID?
    }

    @Published private(set) var places: [Place]
    /// Files are held over the open folder, which would take them.
    @Published private(set) var isTarget = false
    let pictures: ItemPictures
    let frame: FolderPanelFrame
    private let style: GridStyle
    private let sort: FolderLook.Sort
    private let actions: ItemActions
    private var watcher: FolderWatcher?
    private var following: AnyCancellable?

    static let header: CGFloat = 31.5
    /// Below the last row.
    static let footer: CGFloat = 12.5
    static let side: CGFloat = 17

    init(pin: DockPin, items: [FolderItem], frame: FolderPanelFrame, style: GridStyle, pictures: ItemPictures, actions: ItemActions,
         changes: AnyPublisher<DockPin, Never>) {
        self.frame = frame
        self.style = style
        self.pictures = pictures
        self.actions = actions
        sort = pin.look.sort
        let folder = pin.kind == .stack ? nil : pin.url
        places = [Place(folder: folder, name: pin.name, cells: Self.cells(items, folder: folder))]
        // Only a group can change its items while it is open.
        if folder == nil {
            following = changes.sink { [weak self] pin in self?.show(FolderContents.items(of: pin), at: 0) }
        }
        watch()
    }

    var place: Place { places[places.count - 1] }
    var columns: Int { GridGeometry.columns(for: place.cells.count, cell: style.cell, within: frame.largest.width - Self.side * 2) }

    /// The panel's size for what it shows now.
    var size: CGSize {
        if place.cells.isEmpty { return CGSize(width: 290, height: Self.header + 60 + Self.footer) }
        let full = CGFloat(rows) * style.cell.height + Self.header + Self.footer
        // Half a row shows that there is more.
        let most = ((frame.largest.height - Self.header) / style.cell.height - 0.5).rounded(.down) + 0.5
        return CGSize(width: max(CGFloat(columns) * style.cell.width + Self.side * 2, 220),
                      height: full <= frame.largest.height ? full : Self.header + most * style.cell.height)
    }

    private var rows: Int { (place.cells.count + columns - 1) / columns }

    /// Beside the cells. More than usual when the name is wider than they are.
    var inset: CGFloat { ((size.width - CGFloat(columns) * style.cell.width) / 2).rounded(.down) }

    var scrolls: Bool { CGFloat(rows) * style.cell.height + Self.header + Self.footer > size.height + 0.5 }

    /// The size of a panel with nothing left out, for the window around it.
    static func largest(on screen: CGRect, style: GridStyle) -> CGSize {
        let columns = min(8, ((screen.width * 0.9 - side * 2) / style.cell.width).rounded(.down))
        let rows = ((screen.height * 0.9 - header - footer) / style.cell.height).rounded(.down)
        return CGSize(width: columns * style.cell.width + side * 2, height: max(2, rows) * style.cell.height + header + footer)
    }

    private static func cells(_ items: [FolderItem], folder: URL?) -> [ItemCell] {
        var seen = Set<String>()
        let cells = items.map(ItemCell.init).filter { seen.insert($0.id).inserted }
        return folder == nil ? cells : cells + [.openInFinder]
    }

    // MARK: Moving around

    func open(_ cell: ItemCell, _ flags: NSEvent.ModifierFlags) {
        guard let url = cell.url else {
            if let folder = place.folder { actions.open(folder) }
            return
        }
        if cell.isFolder, !flags.contains(.command) { enter(url, name: cell.name) } else { actions.open(url, flags) }
    }

    private func enter(_ folder: URL, name: String) {
        let depth = places.count
        FolderContents.load(folder, sort: sort) { [weak self] items in
            // The user may have gone elsewhere in the meantime.
            guard let self, self.places.count == depth else { return }
            self.places[depth - 1].entered = ItemCell.id(folder)
            self.places.append(Place(folder: folder, name: name, cells: Self.cells(items, folder: folder)))
            self.watch()
        }
    }

    func back() {
        guard places.count > 1 else { return }
        places.removeLast()
        watch()
    }

    func menu(for cell: ItemCell) -> NSMenu? {
        guard let url = cell.url else { return nil }
        let isRoot = places.count == 1
        return ItemActions(close: actions.close, remove: isRoot ? actions.remove : nil).menu(for: url)
    }

    func droppedOutside() { actions.close() }

    // MARK: Files dropped in

    /// A group that is open has no folder: `actions.add` remembers what is dropped on it.
    var receiving: GridReceiving {
        GridReceiving(
            accepts: { [weak self] files, target in
                guard let self else { return false }
                if let folder = target?.url ?? self.place.folder { return FileTransfer.accepts(files, into: folder) }
                return self.actions.add != nil
            },
            take: { [weak self] files, target, copies in
                guard let self else { return }
                if let folder = target?.url ?? self.place.folder { FileTransfer.bring(files, into: folder, copies: copies) } else { self.actions.add?(files) }
            },
            isOver: { [weak self] isOver in if self?.isTarget != isOver { self?.isTarget = isOver } })
    }

    /// What is in a real folder can be moved elsewhere. A group only points at things.
    var allows: NSDragOperation { place.folder == nil ? [.copy, .link] : [.copy, .move, .link, .generic] }

    // MARK: Staying current

    private func watch() {
        guard let folder = place.folder else { watcher = nil; return }
        let index = places.count - 1
        watcher = FolderWatcher([folder]) { [weak self] in
            guard let self else { return }
            FolderContents.load(folder, sort: self.sort) { [weak self] items in
                if let self, index < self.places.count, self.places[index].folder == folder { self.show(items, at: index) }
            }
        }
    }

    private func show(_ items: [FolderItem], at index: Int) {
        let cells = Self.cells(items, folder: places[index].folder)
        if cells != places[index].cells { places[index].cells = cells }
    }
}
