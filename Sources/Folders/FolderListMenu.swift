import AppKit

/// Apple's list: an ordinary menu of the folder's items. Folders in it are
/// submenus, read when they open.
final class FolderListMenu: NSObject, NSMenuDelegate {
    private let actions: ItemActions
    private let sort: FolderLook.Sort
    private let pictures: ItemPictures
    /// The folders of submenus that have not been opened yet.
    private var unread: [ObjectIdentifier: URL] = [:]
    private var waiting: [ItemCell.Picture: [NSMenuItem]] = [:]
    let menu = NSMenu()

    init(pin: DockPin, items: [FolderItem], scale: CGFloat, appearance: NSAppearance, actions: ItemActions) {
        self.actions = actions
        sort = pin.look.sort
        // At this size a thumbnail says little more than the icon. Thousands of them cost seconds.
        pictures = ItemPictures(side: 16, scale: scale, appearance: appearance, showsThumbnails: items.count <= 100)
        super.init()
        pictures.listen(self) { [weak self] in self?.arrived($0) }
        fill(menu, items, folder: pin.kind == .stack ? nil : pin.url)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let folder = unread.removeValue(forKey: ObjectIdentifier(menu)) else { return }
        // A folder on this Mac is read before the menu shows. A slow disk fills the menu when it answers.
        let answer = DispatchSemaphore(value: 0)
        var items: [FolderItem]?
        var isLate = false
        DispatchQueue.global(qos: .userInteractive).async { [weak self, sort] in
            let read = FolderContents.items(in: folder, sort: sort)
            FolderContents.onMain { if isLate { self?.fill(menu, read, folder: folder) } }
            items = read
            answer.signal()
        }
        if answer.wait(timeout: .now() + 0.03) == .success, let items { fill(menu, items, folder: folder) } else { isLate = true }
    }

    private func fill(_ menu: NSMenu, _ items: [FolderItem], folder: URL?) {
        menu.removeAllItems()
        for item in items {
            let cell = ItemCell(item)
            let entry = ActionItem(Self.short(item.name)) { [actions] in
                actions.open(item.url, NSEvent.modifierFlags)
            }
            show(blank, on: entry)
            waiting[cell.picture, default: []].append(entry)
            if item.isFolder {
                let submenu = NSMenu()
                submenu.delegate = self
                unread[ObjectIdentifier(submenu)] = item.url
                entry.submenu = submenu
            }
            menu.addItem(entry)
        }
        // The latest request comes first, and the menu opens at its top.
        for item in items.reversed() where pictures.picture(ItemCell(item).picture) != nil { arrived(ItemCell(item).picture) }
        guard let folder else { return }
        if !items.isEmpty { menu.addItem(.separator()) }
        let finder = ActionItem(FolderText.openInFinder) { [actions] in actions.open(folder) }
        show(NSImage(systemSymbolName: "arrowshape.turn.up.right", accessibilityDescription: nil) ?? blank, on: finder)
        menu.addItem(finder)
    }

    /// Since macOS 27 menus leave their images out unless told otherwise.
    private func show(_ image: NSImage, on item: NSMenuItem) {
        item.image = image
        if #available(macOS 27.0, *) { item.preferredImageVisibility = .visible }
    }

    private lazy var blank = NSImage(size: NSSize(width: 16, height: 16))
    private func image(_ picture: CGImage) -> NSImage { NSImage(cgImage: picture, size: NSSize(width: 16, height: 16)) }

    private func arrived(_ picture: ItemCell.Picture) {
        guard let drawn = pictures.picture(picture) else { return }
        let image = self.image(drawn)
        waiting[picture]?.forEach { $0.image = image }
    }

    /// A menu is as wide as its longest name.
    private static func short(_ name: String) -> String {
        name.count <= 52 ? name : name.prefix(28) + "…" + name.suffix(20)
    }
}
