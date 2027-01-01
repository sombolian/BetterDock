import AppKit
import Combine
import Collaboration

struct StartPerson: Equatable {
    var name: String
    var picture: NSImage?
    static var current: StartPerson {
        #if DEBUG
        if let sample = TaskbarSamples.person { return sample }
        #endif
        return StartPerson(name: NSFullUserName(), picture: CBUserIdentity(posixUID: getuid(), authority: .default())?.image)
    }
}

/// One thing in Start that can be opened.
enum StartItem: Identifiable, Equatable {
    /// - key: finds the user's own icon for it.
    case app(ItemCell, key: String?)
    case file(RecentFile)

    var id: String {
        switch self {
        case .app(let cell, _): "app:" + cell.id
        case .file(let file): "file:" + file.id
        }
    }
    var name: String {
        switch self {
        case .app(let cell, _): cell.name
        case .file(let file): file.name
        }
    }
    var url: URL? {
        switch self {
        case .app(let cell, _): cell.url
        case .file(let file): file.url
        }
    }
}

/// How a style's Start arranges its items, so the arrow keys follow what is seen.
struct StartShape {
    enum Group { case pinned, apps, recent }
    struct Block { var group: Group; var columns = 1; var limit = Int.max; var isBeside = false }
    /// The first page, from top to bottom. A block "beside" lies to the right of the one before it.
    var home: [Block]
    var recentCount = 6
}

/// What an open Start menu shows and does. Every style draws the same one.
final class StartModel: ObservableObject {
    enum Page { case home, allApps }

    @Published var query = "" { didSet { if query != oldValue { refresh() } } }
    @Published var page = Page.home { didSet { if page != oldValue { refresh() } } }
    @Published private(set) var pinned: [StartItem] = []
    @Published private(set) var apps: [StartItem] = []
    @Published private(set) var recent: [StartItem] = []
    @Published private(set) var results: [StartItem] = []
    /// The item Return opens. Set by the arrow keys and by searching, not by the pointer.
    @Published private(set) var selected: Selection?
    let person = StartPerson.current
    let shape: StartShape
    let pictures: ItemPictures
    /// An icon has been drawn.
    let arrived = PassthroughSubject<ItemCell.Picture, Never>()
    weak var field: NSTextField?

    /// The same app can be among the kept ones and in the full list.
    struct Selection: Equatable { var group: Int; var index: Int }

    private var catalog: [FolderItem] = []
    private var files: [RecentFile] = []
    private let actions: ItemActions
    private let sessions: SessionCommand.System
    private var watcher: FolderWatcher?

    init(pins: [DockPin], shape: StartShape, pictures: ItemPictures, close: @escaping () -> Void, sessions: SessionCommand.System = .live) {
        self.shape = shape
        self.pictures = pictures
        self.sessions = sessions
        actions = ItemActions(close: close)
        pinned = pins.filter { $0.kind == .app }.compactMap { pin in
            pin.url.map { .app(ItemCell(FolderItem(url: $0, name: FolderContents.plain(pin.name))), key: pin.appKey) }
        }
        pictures.listen(self) { [weak self] picture in
            if let image = pictures.picture(picture) { StartCache.keep(image, for: picture, like: pictures) }
            self?.arrived.send(picture)
        }
        take(apps: StartCache.apps)
        take(files: StartCache.files)
    }

    /// The menu is there at once. Apps and files follow a moment later.
    func load() {
        #if DEBUG
        if let apps = TaskbarSamples.apps {
            take(apps: apps)
            return RecentFiles.load(max(shape.recentCount, 24)) { [weak self] in self?.take(files: $0) }
        }
        #endif
        AppsCatalog.load(AppsCatalog.applications) { [weak self] in
            guard let self else { return }
            StartCache.apps = $0
            self.take(apps: $0)
            // Only now is it known which folders there are, such as Utilities.
            self.watcher = FolderWatcher(AppsCatalog.watched(AppsCatalog.applications)) { [weak self] in
                AppsCatalog.load(AppsCatalog.applications) { self?.take(apps: $0) }
            }
        }
        RecentFiles.load(max(shape.recentCount, 24)) { [weak self] in self?.take(files: $0) }
    }

    func take(apps items: [FolderItem]) {
        guard items != catalog else { return }
        catalog = items
        apps = items.map { .app(ItemCell($0), key: nil) }
        refresh()
    }

    func take(files items: [RecentFile]) {
        guard items != files else { return }
        StartCache.files = items
        files = items
        recent = items.prefix(shape.recentCount).map(StartItem.file)
        refresh()
    }

    // MARK: Searching

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private func refresh() {
        guard isSearching else {
            if !results.isEmpty { results = [] }
            selected = nil
            return
        }
        let apps = AppsSearch.find(query, in: catalog).prefix(7).map { StartItem.app(ItemCell($0), key: nil) }
        let known = files.map { FolderItem(url: $0.url, name: $0.name) }
        let found = AppsSearch.find(query, in: known).prefix(4).compactMap { hit in files.first { $0.url == hit.url }.map(StartItem.file) }
        results = apps + found
        selected = results.isEmpty ? nil : Selection(group: 0, index: 0)
    }

    // MARK: Arrow keys

    enum Direction { case up, down, left, right }

    /// What is on screen, block by block.
    var blocks: [(items: [StartItem], columns: Int, isBeside: Bool)] {
        if isSearching { return [(results, 1, false)] }
        if page == .allApps { return [(apps, 1, false)] }
        return shape.home.map { block in
            let all = switch block.group {
            case .pinned: pinned
            case .apps: apps
            case .recent: recent
            }
            return (Array(all.prefix(block.limit)), block.columns, block.isBeside)
        }
    }

    func isSelected(_ group: Int, _ index: Int) -> Bool { selected == Selection(group: group, index: index) }

    func move(_ direction: Direction) {
        let blocks = blocks
        guard let first = blocks.firstIndex(where: { !$0.items.isEmpty }) else { return }
        guard let now = selected, blocks.indices.contains(now.group), now.index < blocks[now.group].items.count else {
            selected = Selection(group: first, index: 0)
            return
        }
        let (items, columns, isBeside) = blocks[now.group]
        let column = now.index % columns
        func below(_ start: Int, _ step: Int) -> Int? {
            var group = start + step
            // A block beside this one is reached sideways.
            while blocks.indices.contains(group), blocks[group].items.isEmpty || blocks[group].isBeside || (step < 0 && isBeside) { group += step }
            return blocks.indices.contains(group) ? group : nil
        }
        switch direction {
        case .left where column > 0: selected?.index -= 1
        case .left where isBeside: if now.group > 0, !blocks[now.group - 1].items.isEmpty { selected = Selection(group: now.group - 1, index: 0) }
        case .right where column < columns - 1 && now.index + 1 < items.count: selected?.index += 1
        case .right: if blocks.indices.contains(now.group + 1), blocks[now.group + 1].isBeside, !blocks[now.group + 1].items.isEmpty { selected = Selection(group: now.group + 1, index: 0) }
        case .down where now.index + columns < items.count: selected?.index += columns
        // The last row can be shorter than the one above it.
        case .down where now.index / columns < (items.count - 1) / columns: selected?.index = items.count - 1
        case .down:
            if let next = below(now.group, 1) { selected = Selection(group: next, index: min(column * blocks[next].columns / columns, blocks[next].items.count - 1)) }
        case .up where now.index >= columns: selected?.index -= columns
        case .up:
            guard let next = below(now.group, -1) else { return }
            let count = blocks[next].items.count, wide = blocks[next].columns
            let lastRow = (count - 1) / wide * wide
            selected = Selection(group: next, index: min(count - 1, lastRow + column * wide / columns))
        case .left: break
        }
    }

    func openSelected(_ flags: NSEvent.ModifierFlags = []) {
        guard let selected, blocks.indices.contains(selected.group), blocks[selected.group].items.indices.contains(selected.index) else { return }
        open(blocks[selected.group].items[selected.index], flags)
    }

    // MARK: Acting

    func open(_ item: StartItem, _ flags: NSEvent.ModifierFlags = []) {
        guard let url = item.url else { return }
        guard TestPlacement.mayTouch(url) else { return actions.close() }
        actions.open(url, flags)
    }

    func open(_ url: URL) {
        guard TestPlacement.mayTouch(url) else { return actions.close() }
        actions.open(url)
    }

    func openSettings(_ page: String) { URL(string: "x-apple.systempreferences:" + page).map(open) }

    func menu(for item: StartItem) -> NSMenu? { item.url.map { actions.menu(for: $0) } }

    func run(_ command: SessionCommand) {
        actions.close()
        command.run(on: sessions)
    }

    var powerMenu: NSMenu {
        let menu = NSMenu()
        for command in SessionCommand.allCases {
            let item = ActionItem(command.title) { [weak self] in self?.run(command) }
            item.image = NSImage(systemSymbolName: command.symbol, accessibilityDescription: nil)
            menu.addItem(item)
            if command == .sleep { menu.addItem(.separator()) }
        }
        return menu
    }

    /// Esc: out of the search, back to the first page, out of the menu.
    func cancel() {
        if !query.isEmpty { query = "" } else if page != .home { page = .home } else { actions.close() }
    }
}
