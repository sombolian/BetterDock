import AppKit

/// Menus of everything that isn't an app, in the words Apple's Dock uses.
extension DockController {
    func menu(for tile: DockTile?) -> NSMenu {
        guard let tile else { return barMenu() }
        if tile.isMissing { return missingMenu(tile) }
        let menu = NSMenu()
        switch tile.kind {
        case .trash:
            menu.addItem(ActionItem(AppleMenuText.open.text) { [weak self] in self?.openTrash() })
            menu.addItem(.separator())
            let empty = ActionItem(AppleMenuText.emptyTrash.text) { [weak self] in self?.emptyTrash() }
            menu.autoenablesItems = false
            empty.isEnabled = trashIsFull || Self.readsTrashIsFull() // something may have been deleted just now
            menu.addItem(empty)
        case .folder, .stack: folderMenu(tile, menu)
        case .file, .website:
            menu.addItem(options(tile))
            menu.addItem(.separator())
            menu.addItem(ActionItem(AppleMenuText.openNamed.text(tile.name)) { tile.url.map { _ = NSWorkspace.shared.open($0) } })
        case .widget(let widget): fill(menu, for: widget, tile: tile)
        case .launcher: return barMenu()
        case .spacer, .line: menu.addItem(ActionItem(AppleMenuText.remove.text) { [weak self] in self?.remove(tile) })
        default: break
        }
        return menu
    }

    /// All that can be done with a tile whose app or file no longer exists.
    func missingMenu(_ tile: DockTile) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "“\(tile.name)” can’t be found", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(ActionItem(AppleMenuText.remove.text) { [weak self] in self?.remove(tile) })
        return menu
    }

    private func options(_ tile: DockTile) -> NSMenuItem {
        var items = [ActionItem(AppleMenuText.remove.text) { [weak self] in self?.remove(tile) }]
        if let url = tile.url, url.isFileURL {
            items.append(ActionItem(AppleMenuText.showInFinder.text) { NSWorkspace.shared.activateFileViewerSelecting([url]) })
        }
        return NSMenu.submenu(AppleMenuText.options.text, items)
    }

    /// Changes one folder's look where it is stored.
    func setLook(of tile: DockTile, _ change: (inout FolderLook) -> Void) {
        guard let index = preferences.pins.firstIndex(where: { $0.id == tile.pin?.id }) else { return }
        change(&preferences.pins[index].look)
    }

    private func folderMenu(_ tile: DockTile, _ menu: NSMenu) {
        let look = tile.pin?.look ?? FolderLook(), icons = TileIcons.shared.custom
        if tile.kind == .folder {
            menu.addItem(.sectionHeader(title: AppleMenuText.sortBy.text))
            for sort in FolderLook.Sort.allCases {
                menu.addItem(ActionItem(sort.title, isOn: look.sort == sort) { [weak self] in self?.setLook(of: tile) { $0.sort = sort } })
            }
            menu.addItem(.separator())
        }
        menu.addItem(.sectionHeader(title: AppleMenuText.displayAs.text))
        for style in FolderLook.Tile.allCases {
            menu.addItem(ActionItem(style.title, isOn: look.tile == style && icons.entries[tile.iconKey] == nil) { [weak self] in
                icons.remove(tile.iconKey) // it would hide the choice
                self?.setLook(of: tile) { $0.tile = style }
            })
        }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: AppleMenuText.showAs.text))
        for view in FolderLook.View.allCases {
            menu.addItem(ActionItem(view.title, isOn: look.view == view) { [weak self] in self?.setLook(of: tile) { $0.view = view } })
        }
        menu.addItem(.separator())
        menu.addItem(options(tile))
        if let url = tile.url {
            menu.addItem(.separator())
            menu.addItem(ActionItem(AppleMenuText.openNamed.text(tile.name)) { NSWorkspace.shared.open(url) })
        }
    }

    /// On the bar itself, like a right-click on Apple's separator.
    private func barMenu() -> NSMenu {
        if taskbar != nil { return taskbarMenu() }
        let menu = NSMenu(), p = preferences
        menu.addItem(ActionItem((p.autoHide ? AppleMenuText.hidingOff : .hidingOn).text) { p.autoHide.toggle() })
        menu.addItem(NSMenu.submenu(AppleMenuText.position.text, [
            ActionItem(AppleMenuText.left.text, isOn: p.edge == .left) { p.edge = .left },
            ActionItem(AppleMenuText.bottom.text, isOn: p.edge == .bottom) { p.edge = .bottom },
            ActionItem(AppleMenuText.right.text, isOn: p.edge == .right) { p.edge = .right }
        ]))
        menu.addItem(.separator())
        menu.addItem(ActionItem(AppleMenuText.settings.text) { [weak self] in self?.openSettings(nil) })
        return menu
    }

    private func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }

    /// Finder does it, with its own question first.
    private func emptyTrash() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let script = NSAppleScript(source: "tell application id \"com.apple.finder\"\nactivate\nempty trash\nend tell")
            var problem: NSDictionary?
            let worked = script?.executeAndReturnError(&problem) != nil
            let cancelled = problem?[NSAppleScript.errorNumber] as? Int == -128
            DispatchQueue.main.async {
                if worked { self?.trashChanged(isFull: false) }
                // Not allowed to ask Finder. Its own window has the button too.
                else if !cancelled { self?.openTrash() }
            }
        }
    }
}

extension FolderLook.Sort {
    var title: String {
        switch self {
        case .name: AppleMenuText.name.text
        case .dateAdded: AppleMenuText.dateAdded.text
        case .dateModified: AppleMenuText.dateModified.text
        case .dateCreated: AppleMenuText.dateCreated.text
        case .kind: AppleMenuText.kind.text
        }
    }
}

extension FolderLook.Tile {
    var title: String {
        switch self {
        case .folder: AppleMenuText.folder.text
        case .stack: AppleMenuText.stack.text
        case .miniGrid: "Mini Grid"
        }
    }
}

extension FolderLook.View {
    var title: String {
        switch self {
        case .fan: AppleMenuText.fan.text
        case .grid: AppleMenuText.grid.text
        case .list: AppleMenuText.list.text
        case .apps: "Apps"
        }
    }
}
