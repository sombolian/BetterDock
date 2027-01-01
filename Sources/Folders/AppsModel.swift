import AppKit
import Combine

/// The Apps view of one folder: search, the user's order and groups, and the open group.
final class AppsModel: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { if !query.isEmpty { group = nil }; refresh() } } }
    @Published private(set) var cells: [ItemCell] = []
    @Published private(set) var group: AppsArrangement.Group?
    /// An app is being dragged out of the open group, which makes way.
    @Published private(set) var isGroupAside = false
    @Published var isRenaming = false

    let name: String
    let pictures: ItemPictures
    /// The grid the search field steers: the open group's or the whole one.
    let mainGrid = GridRemote(), groupGrid = GridRemote()
    weak var searchField: NSTextField?

    private let pin: DockPin
    private let actions: ItemActions
    private let store: AppsArrangementStore
    private let key: String
    private var items: [FolderItem] { didSet { byID = Self.index(items) } }
    private var byID: [ItemCell.ID: FolderItem]
    /// When each app was last opened, for the order of search results.
    private var used: [String: Date] = [:]
    private var watcher: FolderWatcher?
    private var following: AnyCancellable?
    private static let queue = DispatchQueue(label: "apps-details", qos: .utility, autoreleaseFrequency: .workItem)

    /// - items: from `AppsCatalog.load` with the same pin.
    /// - changes: a group's own changes. Folders are watched here.
    init(pin: DockPin, items: [FolderItem], pictures: ItemPictures, actions: ItemActions, store: AppsArrangementStore = .shared,
         changes: AnyPublisher<DockPin, Never> = Empty().eraseToAnyPublisher()) {
        self.pin = pin
        self.items = items
        self.pictures = pictures
        self.actions = actions
        self.store = store
        byID = Self.index(items)
        name = pin.name
        key = AppsCatalog.isApplications(pin) ? "applications" : pin.id
        refresh()
        watch()
        readDetails()
        if pin.kind == .stack { following = changes.sink { [weak self] in self?.reload($0) } }
    }

    private static func index(_ items: [FolderItem]) -> [ItemCell.ID: FolderItem] {
        Dictionary(items.map { (ItemCell.id($0.url), $0) }, uniquingKeysWith: { a, _ in a })
    }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    var remote: GridRemote { group != nil && !isGroupAside ? groupGrid : mainGrid }

    // MARK: Contents

    private var installed: AppsArrangement.Installed { items.map { (ItemCell.id($0.url), $0.name) } }
    private var arrangement: AppsArrangement {
        get { store[key] }
        set {
            store[key] = newValue
            refresh()
        }
    }

    /// What takes too long to wait for: which apps were used last, and which ones got a new name.
    private func readDetails() {
        let urls = items.map(\.url), wantsBundleIDs = arrangement.wantsBundleIDs(Set(byID.keys))
        Self.queue.async { [weak self] in
            let used = AppsCatalog.lastUsed(urls), bundleIDs = wantsBundleIDs ? AppsCatalog.bundleIDs(of: urls) : [:]
            FolderContents.onMain {
                guard let self else { return }
                self.used = used
                if wantsBundleIDs { self.arrangement.follow(bundleIDs) }
            }
        }
    }

    private func refresh() {
        let next: [ItemCell]
        if isSearching { next = AppsSearch.find(query, in: items, used: used).map(ItemCell.init) } else {
            let entries = arrangement.visible(installed)
            next = entries.compactMap { entry in
                switch entry {
                case .app(let id): return byID[id].map(ItemCell.init)
                case .group(let group):
                    return ItemCell(id: group.id, name: group.name, picture: .group(group.apps.prefix(9).compactMap { byID[$0]?.url }))
                }
            }
            if let open = group {
                let now = entries.lazy.compactMap { if case .group(let group) = $0, group.id == open.id { group } else { nil } }.first
                if now != group { group = now }
            }
        }
        if next != cells { cells = next }
    }

    var groupCells: [ItemCell] {
        guard let group else { return [] }
        return group.apps.compactMap { byID[$0].map(ItemCell.init) }
    }

    /// Apps come and go while this is open.
    private func watch() {
        let folders = AppsCatalog.watched(pin)
        guard !folders.isEmpty else { return }
        watcher = FolderWatcher(folders) { [weak self] in
            guard let self else { return }
            self.reload(self.pin)
        }
    }

    private func reload(_ pin: DockPin) {
        AppsCatalog.load(pin) { [weak self] items in
            guard let self, items != self.items else { return }
            self.items = items
            self.refresh()
            self.readDetails()
        }
    }

    // MARK: Opening

    func open(_ cell: ItemCell, _ flags: NSEvent.ModifierFlags) {
        if let url = cell.url { return actions.open(url, flags) }
        openGroup(cell.id)
    }

    func openGroup(_ id: String?, renaming: Bool = false) {
        group = arrangement.group(id)
        isGroupAside = false
        isRenaming = renaming && group != nil
        refresh()
        if !isRenaming { searchField.map { _ = $0.window?.makeFirstResponder($0) } }
    }

    func menu(for cell: ItemCell) -> NSMenu? {
        guard let url = cell.url else {
            let menu = NSMenu()
            menu.addItem(ActionItem(AppleMenuText.open.text) { [weak self] in self?.openGroup(cell.id) })
            menu.addItem(ActionItem("Rename…") { [weak self] in self?.openGroup(cell.id, renaming: true) })
            menu.addItem(.separator())
            menu.addItem(ActionItem("Ungroup") { [weak self] in self?.arrangement.ungroup(cell.id) })
            return menu
        }
        let extra = group == nil ? [] : [ActionItem("Remove from Group") { [weak self] in
            guard let self, let group = self.group else { return }
            // Next to the group it came from.
            let next = self.cells.firstIndex { $0.id == group.id }.flatMap { $0 + 1 < self.cells.count ? self.cells[$0 + 1].id : nil }
            self.arrangement.move(cell.id, before: next, self.installed)
        }]
        return actions.menu(for: url, extra: extra)
    }

    func close() { actions.close() }

    /// Esc: out of the search, out of the group, out of the view.
    func cancel() {
        if !query.isEmpty { query = "" } else if group != nil { openGroup(nil) } else { close() }
    }

    // MARK: Arranging

    func rename(_ name: String) {
        if let group { arrangement.rename(group.id, to: name) }
        isRenaming = false
        searchField.map { _ = $0.window?.makeFirstResponder($0) }
    }

    /// Moving things around in search results would mean nothing.
    var arranging: GridArranging? {
        guard !isSearching else { return nil }
        return GridArranging(
            canCombine: { [weak self] dragged, _ in self?.arrangement.group(dragged) == nil },
            combine: { [weak self] dragged, target in
                guard let self else { return }
                let urls = [target, dragged].compactMap { self.byID[$0]?.url }
                self.arrangement.combine(dragged, with: target, named: AppCategory.name(for: urls), self.installed)
                self.readDetails()
            },
            move: { [weak self] dragged, next in
                guard let self else { return }
                self.arrangement.move(dragged, before: next, self.installed)
                self.readDetails()
            })
    }

    var arrangingGroup: GridArranging? {
        GridArranging(
            canCombine: { _, _ in false }, combine: { _, _ in },
            move: { [weak self] dragged, next in
                guard let self, let group = self.group else { return }
                self.arrangement.reorder(dragged, in: group.id, before: next)
            },
            left: { [weak self] in self?.isGroupAside = true },
            ended: { [weak self] in if self?.isGroupAside == true { self?.openGroup(nil) } })
    }
}

/// A name for a new group, from what its apps are for.
enum AppCategory {
    private static let names = [
        "business": "Business", "developer-tools": "Developer", "education": "Education", "entertainment": "Entertainment",
        "finance": "Finance", "games": "Games", "graphics-design": "Design", "healthcare-fitness": "Health", "lifestyle": "Lifestyle",
        "medical": "Medical", "music": "Music", "news": "News", "photography": "Photo", "productivity": "Productivity",
        "reference": "Reference", "social-networking": "Social", "sports": "Sports", "travel": "Travel", "utilities": "Utilities",
        "video": "Video", "weather": "Weather"]

    static func name(for apps: [URL]) -> String {
        apps.lazy.compactMap { url -> String? in
            guard let category = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String else { return nil }
            let short = category.replacingOccurrences(of: "public.app-category.", with: "")
            return names[short] ?? (short.hasSuffix("-games") ? "Games" : nil)
        }.first ?? "Group"
    }
}
