import AppKit

/// What the owner of a grid does when the user moves a cell in it.
struct GridArranging {
    var canCombine: (_ dragged: ItemCell.ID, _ target: ItemCell.ID) -> Bool
    var combine: (_ dragged: ItemCell.ID, _ target: ItemCell.ID) -> Void
    /// nil: at the end.
    var move: (_ dragged: ItemCell.ID, _ next: ItemCell.ID?) -> Void
    /// The dragged cell was held outside this grid for a moment.
    var left: () -> Void = {}
    /// The drag that began in this grid is over.
    var ended: () -> Void = {}

    static let type = NSPasteboard.PasteboardType("com.sombolian.betterdock.cell")

    static func writer(for cell: ItemCell) -> NSPasteboardWriting {
        let item = NSPasteboardItem()
        item.setString(cell.id, forType: type)
        if let url = cell.url { item.setString(url.absoluteString, forType: url.isFileURL ? .fileURL : .URL) }
        return item
    }
}

/// A cell on its way through a grid: the empty place it would take, or the cell it would join.
struct GridDrop {
    let plate: CALayer = {
        let layer = CALayer()
        layer.cornerCurve = .continuous
        return layer
    }()
    private(set) var id: ItemCell.ID?
    fileprivate(set) var hole: Int?
    fileprivate(set) var mate: ItemCell.ID?
    fileprivate var pending: (hole: Int, work: DispatchWorkItem)?
    fileprivate var leaving: DispatchWorkItem?

    mutating func begin(_ id: ItemCell.ID, hole: Int?) {
        self.id = id
        self.hole = hole
    }

    mutating func end() {
        pending?.work.cancel()
        leaving?.cancel()
        (id, hole, mate, pending, leaving) = (nil, nil, nil, nil, nil)
        plate.opacity = 0
    }

    /// Places in the grid, with the empty one for a cell that comes from another grid.
    func slots(in cells: [ItemCell]) -> Int { cells.count + (hole != nil && !cells.contains { $0.id == id } ? 1 : 0) }

    /// The other cells close up around the empty place.
    func cell(at index: Int, in cells: [ItemCell]) -> ItemCell? {
        guard let id else { return index < cells.count ? cells[index] : nil }
        if index == hole { return cells.first { $0.id == id } }
        let others = cells.filter { $0.id != id }
        let place = hole.map { index > $0 ? index - 1 : index } ?? index
        return place < others.count ? others[place] : nil
    }

    /// Where a point leads: joining the cell in the middle of which it is, or taking a place beside it.
    static func target(_ point: CGPoint, geometry: GridGeometry, hole: Int?, others: Int, canCombine: (Int) -> Bool) -> (mate: Int?, hole: Int?) {
        var geometry = geometry
        geometry.count = others + (hole == nil ? 0 : 1)
        guard let slot = geometry.index(at: point) else { return (nil, point.y > geometry.inset.height ? others : 0) }
        if slot == hole { return (nil, hole) }
        let index = hole.map { slot > $0 ? slot - 1 : slot } ?? slot
        let frame = geometry.frame(slot), x = (point.x - frame.minX) / frame.width
        if (0.24...0.76).contains(x), canCombine(index) { return (index, hole) }
        return (nil, x < 0.5 ? index : index + 1)
    }
}

extension ItemGridView {
    private func update(_ info: NSDraggingInfo) -> NSDragOperation {
        guard let arranging, let id = info.draggingPasteboard.string(forType: GridArranging.type) else { return [] }
        drop.leaving?.cancel()
        if drop.id == nil {
            drop.begin(id, hole: nil)
            placePlate()
        }
        let point = convert(info.draggingLocation, from: nil)
        scrollNearEdge(point)
        let others = cells.filter { $0.id != id }
        let target = GridDrop.target(point, geometry: geometry, hole: drop.hole, others: others.count) { arranging.canCombine(id, others[$0].id) }
        if let mate = target.mate {
            drop.pending?.work.cancel()
            drop.pending = nil
            show(mate: others[mate].id)
        } else {
            show(mate: nil)
            if target.hole != drop.hole, let hole = target.hole { open(hole) }
        }
        return .private
    }

    /// After a short rest, so that cells do not run away from someone who aims at one.
    private func open(_ hole: Int) {
        guard drop.pending?.hole != hole else { return }
        drop.pending?.work.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.drop.id != nil else { return }
            self.drop.pending = nil
            self.drop.hole = hole
            self.arrange(animated: true)
        }
        drop.pending = (hole, work)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    func show(mate: ItemCell.ID?) {
        guard mate != drop.mate else { return }
        drop.mate = mate
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        if let mate, let slot = (0..<drop.slots(in: cells)).first(where: { drop.cell(at: $0, in: cells)?.id == mate }) {
            let icon = style.iconFrame(in: geometry.frame(slot)), side = icon.width * 0.98
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            drop.plate.frame = CGRect(x: icon.midX - side / 2, y: icon.midY - side / 2, width: side, height: side)
            drop.plate.cornerRadius = side * 0.25
            let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            drop.plate.backgroundColor = NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.24 : 0.16).cgColor
            CATransaction.commit()
            drop.plate.opacity = 1
        } else { drop.plate.opacity = 0 }
        CATransaction.commit()
    }

    func scrollNearEdge(_ point: CGPoint) {
        guard let clip = superview as? NSClipView else { return }
        let step: CGFloat = point.y < visibleRect.minY + 26 ? -9 : point.y > visibleRect.maxY - 26 ? 9 : 0
        let top = min(max(0, clip.bounds.minY + step), max(0, frame.height - clip.bounds.height))
        guard step != 0, top != clip.bounds.minY else { return }
        clip.scroll(to: CGPoint(x: 0, y: top))
        enclosingScrollView?.reflectScrolledClipView(clip)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { arranging == nil ? receive(sender) : update(sender) }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        guard arranging != nil else { return endReceiving() }
        show(mate: nil)
        drop.pending?.work.cancel()
        drop.pending = nil
        if dragged == nil {
            // From a group: this grid closes up again.
            drop.end()
            arrange(animated: true)
        } else {
            let work = DispatchWorkItem { [weak self] in
                // From here on the grid behind this one takes the drop.
                self?.unregisterDraggedTypes()
                self?.arranging?.left()
            }
            drop.leaving = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let arranging else { return take(sender) }
        guard let id = drop.id else { return false }
        let others = cells.filter { $0.id != id }
        let mate = drop.mate, hole = drop.pending?.hole ?? drop.hole
        drop.end()
        if let mate { arranging.combine(id, mate) } else if let hole { arranging.move(id, hole < others.count ? others[hole].id : nil) }
        return true
    }
}
