import SwiftUI

extension DockController {
    /// What a click on a folder or a group does. The folder is read first, in
    /// the background, so its view opens complete and at its final size.
    func openFolder(_ tile: DockTile, in bar: BarView) {
        guard let pin = tile.pin, !FolderListClick.closedMenu(of: tile.id) else { return }
        FolderOpening.latest = tile.id
        if pin.look.view == .apps {
            return AppsCatalog.load(pin) { [weak self, weak bar] items in
                guard let self, let bar, FolderOpening.take(tile.id) else { return }
                if items.isEmpty { self.showGrid(pin, items, tile, bar) } else { self.showApps(pin, items, tile, bar) }
            }
        }
        FolderContents.load(pin) { [weak self, weak bar] items in
            guard let self, let bar, FolderOpening.take(tile.id) else { return }
            switch pin.look.view {
            case .list where !(items.isEmpty && pin.kind == .stack): self.showList(pin, items, tile, bar)
            case .fan where self.edge == .bottom: if !self.showFan(pin, items, tile, bar) { self.showGrid(pin, items, tile, bar) }
            default: self.showGrid(pin, items, tile, bar)
            }
        }
    }

    private func itemActions(_ pin: DockPin) -> ItemActions {
        let remove: ((URL) -> Void)? = pin.kind != .stack ? nil : { [weak self] url in
            guard let self, let index = self.preferences.pins.firstIndex(where: { $0.id == pin.id }) else { return }
            self.preferences.pins[index].children.removeAll { $0.url == url }
        }
        let add: (([URL]) -> Void)? = pin.kind != .stack ? nil : { [weak self] urls in
            guard let self, let index = self.preferences.pins.firstIndex(where: { $0.id == pin.id }) else { return }
            let known = self.preferences.pins[index].children
            self.preferences.pins[index].children += urls.compactMap(DockPin.make).filter { new in !known.contains { $0.isSame(as: new) } }
        }
        return ItemActions(close: { [weak self] in self?.popover.close() }, remove: remove, add: add)
    }

    /// - anchor: what the content stands on, if not the tile itself.
    private func present(_ content: some View, for tile: DockTile, in bar: BarView, anchor: CGRect, movesItself: Bool = false) {
        popover.show(content, for: tile.id, from: anchor, edge: edge, on: screen(of: bar), radius: nil, appearance: bar.appearance,
                     movesItself: movesItself)
        updateHeld()
    }

    private func showGrid(_ pin: DockPin, _ items: [FolderItem], _ tile: DockTile, _ bar: BarView) {
        guard let anchor = bar.anchor(of: tile.id) else { return }
        let screen = screen(of: bar)
        func frame(_ style: GridStyle) -> FolderPanelFrame {
            FolderPanelFrame(tile: anchor, edge: edge, on: screen.frame, below: screen.usableTop,
                             largest: FolderBrowser.largest(on: screen.frame, style: style))
        }
        let style = frame(.grid).largest.height < 3 * GridStyle.grid.cell.height ? GridStyle.small : .grid
        let changes = preferences.$pins.dropFirst().compactMap { $0.first { $0.id == pin.id } }.removeDuplicates().eraseToAnyPublisher()
        let browser = FolderBrowser(
            pin: pin, items: items, frame: frame(style), style: style,
            pictures: ItemPictures(side: style.icon, scale: screen.backingScaleFactor, appearance: bar.effectiveAppearance),
            actions: itemActions(pin), changes: changes)
        present(FolderGridPanel(browser: browser, style: style), for: tile, in: bar, anchor: anchor)
    }

    /// What does not fit is left to Finder. false when there is no Finder folder to leave it to, or nothing to show.
    private func showFan(_ pin: DockPin, _ items: [FolderItem], _ tile: DockTile, _ bar: BarView) -> Bool {
        guard let anchor = bar.anchor(of: tile.id) else { return true }
        let screen = screen(of: bar), folder = pin.kind == .stack ? nil : pin.url
        let area = FolderPanelFrame.limits(screen.frame, screen.usableTop), room = FanGeometry.capacity(tile: anchor, area: area)
        var cells = items.prefix(room).map(ItemCell.init)
        if folder != nil {
            cells = Array(cells.prefix(room - 1))
            cells.append(items.count > cells.count ? .moreInFinder(items.count - cells.count) : .openInFinder)
        } else if items.count > room { return false }
        guard !cells.isEmpty else { return false }
        let actions = itemActions(pin)
        let input = ItemSurface.Actions(
            open: { cell, flags in if let url = cell.url ?? folder { actions.open(url, flags) } },
            menu: { cell in cell.url.map { actions.menu(for: $0) } },
            droppedOutside: actions.close,
            allows: folder == nil ? [.copy, .link] : [.copy, .move, .link, .generic])
        guard let fan = FanModel(cells: cells, tile: anchor, area: area,
                                 scale: screen.backingScaleFactor, appearance: bar.effectiveAppearance, actions: input) else { return false }
        // The popover centres its content on the anchor and leaves a gap of 10. The fan knows its own place.
        let bounds = fan.geometry.bounds
        present(FanPanel(model: fan), for: tile, in: bar, anchor: CGRect(x: bounds.minX, y: bounds.minY - 10, width: bounds.width, height: 0), movesItself: true)
        return true
    }

    private func showList(_ pin: DockPin, _ items: [FolderItem], _ tile: DockTile, _ bar: BarView) {
        guard let anchor = bar.anchor(of: tile.id) else { return }
        let list = FolderListMenu(pin: pin, items: items, scale: screen(of: bar).backingScaleFactor, appearance: bar.effectiveAppearance,
                                  actions: ItemActions(close: {}))
        menuTile = (tile.id, bar)
        list.menu.open(from: anchor, in: bar, edge: edge)
        FolderListClick.menuClosed(tile.id, anchor)
        menuTile = nil
        recheckHiding()
        bar.refreshHover()
    }

    private func showApps(_ pin: DockPin, _ items: [FolderItem], _ tile: DockTile, _ bar: BarView) {
        guard let anchor = bar.anchor(of: tile.id) else { return }
        let screen = screen(of: bar)
        let frame = FolderPanelFrame(tile: anchor, edge: edge, on: screen.frame, below: screen.usableTop, largest: AppsLayout.panel.size(for: items.count, on: screen.frame))
        let changes = preferences.$pins.dropFirst().compactMap { $0.first { $0.id == pin.id } }.removeDuplicates().eraseToAnyPublisher()
        let model = AppsModel(pin: pin, items: items,
                              pictures: ItemPictures(side: GridStyle.apps.icon, scale: screen.backingScaleFactor, appearance: bar.effectiveAppearance),
                              actions: itemActions(pin), changes: changes)
        present(AppsPanel(model: model, frame: frame), for: tile, in: bar, anchor: anchor)
    }
}

/// Only the folder clicked last opens, however long the others take to read.
private enum FolderOpening {
    static var latest: DockTile.ID?
    static func take(_ id: DockTile.ID) -> Bool {
        defer { if latest == id { latest = nil } }
        return latest == id
    }
}

/// The click on the tile that closes its menu must not open it again.
private enum FolderListClick {
    private static var closed: (id: DockTile.ID, time: TimeInterval)?

    static func menuClosed(_ id: DockTile.ID, _ tile: CGRect) {
        let isOnTile = NSEvent.pressedMouseButtons & 1 == 1 && tile.contains(NSEvent.mouseLocation)
        closed = isOnTile ? (id, ProcessInfo.processInfo.systemUptime) : nil
    }

    static func closedMenu(of id: DockTile.ID) -> Bool {
        defer { closed = nil }
        return closed.map { $0.id == id && ProcessInfo.processInfo.systemUptime - $0.time < 0.6 } ?? false
    }
}
