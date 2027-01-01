import AppKit

/// Draws a grid of items with one layer per visible cell.
final class ItemGridView: ItemSurface, NSViewToolTipOwner {
    private(set) var style = GridStyle.grid
    private(set) var geometry = GridGeometry()
    private var pictures: ItemPictures?
    private var layers: [ItemCell.ID: GridCellLayer] = [:]
    private let plate = CALayer()
    /// Darkens the icon under the mouse button, as in the Dock.
    private let shade = CALayer()

    /// Set to let the user rearrange the cells.
    var arranging: GridArranging? { didSet { if (oldValue == nil) != (arranging == nil) { registerDrops() } } }
    /// Set to take files from anywhere.
    var receiving: GridReceiving? { didSet { if (oldValue == nil) != (receiving == nil) { registerDrops() } } }
    private func registerDrops() {
        unregisterDraggedTypes()
        if arranging != nil { registerForDraggedTypes([GridArranging.type]) } else if receiving != nil { registerForDraggedTypes([.fileURL]) }
    }
    var drop = GridDrop()

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        layerContentsRedrawPolicy = .never
        plate.cornerCurve = .continuous
        plate.cornerRadius = 18
        plate.opacity = 0
        shade.backgroundColor = .black
        shade.opacity = 0
        shade.mask = CALayer()
        shade.actions = ["position": NSNull(), "bounds": NSNull()]
        layer?.addSublayer(plate)
        layer?.addSublayer(shade)
        addToolTip(NSRect(x: 0, y: 0, width: 1e6, height: 1e7), owner: self, userData: nil)
        drop.plate.opacity = 0
        layer?.insertSublayer(drop.plate, above: plate)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Contents

    func show(_ cells: [ItemCell], style: GridStyle, columns: Int, inset: CGSize, bottom: CGFloat = 0, pictures: ItemPictures, animated: Bool) {
        let next = GridGeometry(count: cells.count, columns: columns, cell: style.cell, inset: inset, bottom: bottom)
        guard cells != self.cells || next != geometry || style != self.style || self.pictures !== pictures else { return }
        self.cells = cells
        self.style = style
        self.pictures = pictures
        geometry = next
        drop.end()
        pictures.listen(self) { [weak self] in self?.arrived($0) }
        if focus != nil, index(of: focus) == nil { setFocus(nil, fromKeyboard: false) }
        arrange(animated: animated)
        placePlate()
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }

    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }
    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    /// Puts the visible cells where they belong. Cells out of sight have no layer.
    func arrange(animated: Bool) {
        guard let pictures, !visibleRect.isEmpty || !cells.isEmpty else { return }
        let visible = visibleRect.isEmpty ? CGRect(origin: .zero, size: CGSize(width: geometry.size.width, height: 800)) : visibleRect
        let color = NSColor(white: isDark ? 1 : 0, alpha: 0.85).cgColor
        var unused = Set(layers.keys)
        // An app that comes in from a group needs a place of its own.
        var geometry = geometry
        geometry.count = drop.slots(in: cells)
        if frame.size != geometry.size { setFrameSize(geometry.size) }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        if !animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { CATransaction.setDisableActions(true) }
        for index in geometry.indexes(from: visible.minY - style.cell.height, to: visible.maxY + style.cell.height) {
            guard let cell = drop.cell(at: index, in: cells) else { continue }
            unused.remove(cell.id)
            let frame = geometry.frame(index)
            let layer = layers[cell.id] ?? add(cell, at: frame)
            layer.frame = frame
            layer.opacity = dragged?.id == cell.id ? 0 : 1
            layer.show(cell, picture: pictures.picture(cell.picture), style: style, color: color, scale: scale)
        }
        for id in unused {
            guard let layer = layers.removeValue(forKey: id) else { continue }
            layer.removeFromSuperlayer()
            layer.picture.map(pictures.forget)
        }
        CATransaction.commit()
    }

    private func add(_ cell: ItemCell, at frame: CGRect) -> GridCellLayer {
        let new = GridCellLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        new.frame = frame
        layer?.insertSublayer(new, below: shade)
        CATransaction.commit()
        layers[cell.id] = new
        return new
    }

    private func arrived(_ picture: ItemCell.Picture) {
        for cell in cells where cell.picture == picture { layers[cell.id]?.icon.contents = pictures?.picture(picture) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        pictures?.appearance = effectiveAppearance
        arrange(animated: false)
        placePlate()
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        NotificationCenter.default.removeObserver(self)
        guard let clip = superview as? NSClipView else { return }
        clip.postsBoundsChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: name, object: clip)
        }
    }

    @objc private func scrolled() { arrange(animated: false) }

    // MARK: Focus and press

    override func index(at point: CGPoint) -> Int? { visibleRect.contains(point) ? geometry.index(at: point) : nil }
    override func frame(of index: Int) -> CGRect { geometry.frame(index) }
    override func next(from index: Int?, _ move: GridGeometry.Move) -> Int? { geometry.index(from: index, move) }

    func iconFrame(of id: ItemCell.ID?) -> CGRect? { index(of: id).map { style.iconFrame(in: frame(of: $0)) } }

    override func reveal(_ index: Int) {
        // The first and last row bring the edge of the grid with them.
        var rect = frame(of: index)
        if index < geometry.columns { rect = rect.union(CGRect(x: rect.minX, y: 0, width: 1, height: 1)) }
        if index / geometry.columns == geometry.rows - 1 { rect = rect.union(CGRect(x: rect.minX, y: bounds.maxY - 1, width: 1, height: 1)) }
        scrollToVisible(rect)
    }

    override func focusChanged() { placePlate() }

    func placePlate() {
        CATransaction.begin()
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        CATransaction.setAnimationDuration(0.1)
        if let index = index(of: focus), dragged == nil, drop.id == nil {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            plate.frame = style.plateFrame(in: frame(of: index))
            plate.backgroundColor = NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.13 : 0.08).cgColor
            CATransaction.commit()
            plate.opacity = 1
        } else { plate.opacity = 0 }
        CATransaction.commit()
    }

    override func pressChanged() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(pressed == nil ? 0.14 : 0.04)
        if let index = index(of: pressed), let picture = layers[cells[index].id]?.icon.contents {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shade.frame = style.iconFrame(in: frame(of: index))
            shade.mask?.frame = shade.bounds
            shade.mask?.contents = picture
            CATransaction.commit()
            shade.opacity = 0.42
        } else { shade.opacity = 0 }
        CATransaction.commit()
    }

    // MARK: Dragging

    override func dragImage(_ index: Int) -> (image: NSImage, frame: CGRect)? {
        guard let picture = pictures?.picture(cells[index].picture) else { return nil }
        let frame = style.iconFrame(in: frame(of: index))
        return (NSImage(cgImage: picture, size: frame.size), frame)
    }

    override func pasteboardWriter(for cell: ItemCell) -> NSPasteboardWriting? {
        arranging.map { _ in GridArranging.writer(for: cell) } ?? super.pasteboardWriter(for: cell)
    }

    override func dragBegan() {
        guard arranging != nil, let dragged, let index = index(of: dragged.id) else { return }
        drop.begin(dragged.id, hole: index)
        placePlate()
        arrange(animated: false)
    }

    override func dragEnded() {
        drop.end()
        arrange(animated: false)
        arranging?.ended()
    }

    // MARK: Names that don't fit

    /// Asked for the place under a resting pointer.
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
        guard !isCovered, let index = index(at: point), layers[cells[index].id]?.isShortened == true else { return "" }
        return cells[index].name
    }
}
