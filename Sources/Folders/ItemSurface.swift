import AppKit

/// Turns mouse, keyboard and Accessibility into actions on a set of items.
/// Subclasses say where the items are and show which one has the focus.
class ItemSurface: NSView, NSDraggingSource {
    struct Actions {
        var open: (ItemCell, NSEvent.ModifierFlags) -> Void = { _, _ in }
        var menu: (ItemCell) -> NSMenu? = { _ in nil }
        /// Delete or Command-Up: one folder up.
        var back: () -> Void = {}
        /// Something was dropped outside this view.
        var droppedOutside: () -> Void = {}
        /// What another app may do with an item. The files of a folder can be moved, as from a Finder window.
        var allows: NSDragOperation = [.copy, .link]
    }

    var cells: [ItemCell] = []
    var actions = Actions()
    /// False while a search field has the keyboard and passes the arrow keys on.
    var takesKeyboard = true

    /// Something lies on top. Tracking areas report the pointer all the same.
    var isCovered = false { didSet { if isCovered, !oldValue { setFocus(nil, fromKeyboard: false) } } }

    /// The cell under the pointer or chosen with the keyboard.
    private(set) var focus: ItemCell.ID? { didSet { if focus != oldValue { focusChanged() } } }
    private(set) var pressed: ItemCell.ID? { didSet { if pressed != oldValue { pressChanged() } } }
    /// The keyboard's choice stays when the pointer leaves.
    private(set) var focusIsFromKeyboard = false
    private(set) var dragged: ItemCell?
    /// The dragged item was dropped into this very view.
    var tookOwnDrop = false
    private var down: (cell: ItemCell, event: NSEvent)?
    private var typed = (text: "", time: TimeInterval(0))
    private var lastPointer = CGPoint.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        focusRingType = .none
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: For subclasses

    func index(at point: CGPoint) -> Int? { nil }
    /// In this view's coordinates.
    func frame(of index: Int) -> CGRect { .zero }
    /// Where the keyboard goes from here.
    func next(from index: Int?, _ move: GridGeometry.Move) -> Int? { nil }
    func focusChanged() {}
    func pressChanged() {}
    func reveal(_ index: Int) {}
    /// The picture under the pointer while dragging, and where it is now.
    func dragImage(_ index: Int) -> (image: NSImage, frame: CGRect)? { nil }
    func dragBegan() {}
    func dragEnded() {}

    func index(of id: ItemCell.ID?) -> Int? { id.flatMap { id in cells.firstIndex { $0.id == id } } }

    func setFocus(_ id: ItemCell.ID?, fromKeyboard: Bool) {
        focusIsFromKeyboard = fromKeyboard && id != nil
        focus = id
        if fromKeyboard, let index = index(of: id) { reveal(index) }
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { takesKeyboard }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if takesKeyboard { window?.makeFirstResponder(self) }
    }

    func move(_ move: GridGeometry.Move) {
        guard let index = next(from: index(of: focus), move) else { return }
        setFocus(cells[index].id, fromKeyboard: true)
    }

    func openFocused(_ flags: NSEvent.ModifierFlags = []) {
        if let index = index(of: focus) { actions.open(cells[index], flags) }
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) {
            switch event.specialKey {
            case .upArrow: return actions.back()
            case .downArrow: return openFocused()
            default: return super.keyDown(with: event)
            }
        }
        interpretKeyEvents([event])
    }

    override func moveLeft(_ sender: Any?) { move(userInterfaceLayoutDirection == .rightToLeft ? .right : .left) }
    override func moveRight(_ sender: Any?) { move(userInterfaceLayoutDirection == .rightToLeft ? .left : .right) }
    override func moveUp(_ sender: Any?) { move(.up) }
    override func moveDown(_ sender: Any?) { move(.down) }
    override func insertTab(_ sender: Any?) { move(.right) }
    override func insertBacktab(_ sender: Any?) { move(.left) }
    override func pageUp(_ sender: Any?) { page(.up) }
    override func pageDown(_ sender: Any?) { page(.down) }
    override func scrollPageUp(_ sender: Any?) { page(.up) }
    override func scrollPageDown(_ sender: Any?) { page(.down) }

    /// The focus moves by as many rows as can be seen.
    private func page(_ direction: GridGeometry.Move) {
        guard var index = index(of: focus) else { return move(direction == .down ? .first : .last) }
        for _ in 0..<max(1, Int(visibleRect.height / max(1, frame(of: index).height)) - 1) { index = next(from: index, direction) ?? index }
        setFocus(cells[index].id, fromKeyboard: true)
    }

    override func scrollToBeginningOfDocument(_ sender: Any?) { move(.first) }
    override func scrollToEndOfDocument(_ sender: Any?) { move(.last) }
    override func insertNewline(_ sender: Any?) { openFocused() }
    override func deleteBackward(_ sender: Any?) { actions.back() }

    /// Typing jumps to a name, as in Finder.
    override func insertText(_ insertString: Any) {
        guard let text = insertString as? String else { return }
        let now = ProcessInfo.processInfo.systemUptime
        typed = (now - typed.time < 1 ? typed.text + text : text, now)
        let wanted = typed.text
        if let hit = cells.first(where: { $0.name.range(of: wanted, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }) {
            setFocus(hit.id, fromKeyboard: true)
        }
    }

    // MARK: Pointer

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseMoved(with event: NSEvent) {
        // Content that moves under a resting pointer must not take the keyboard's choice away.
        guard !isCovered, event.locationInWindow != lastPointer else { return }
        lastPointer = event.locationInWindow
        setFocus(index(at: convert(event.locationInWindow, from: nil)).map { cells[$0].id }, fromKeyboard: false)
    }
    override func mouseExited(with event: NSEvent) { if !focusIsFromKeyboard { setFocus(nil, fromKeyboard: false) } }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        guard let index = index(at: convert(event.locationInWindow, from: nil)) else { return super.mouseDown(with: event) }
        down = (cells[index], event)
        pressed = cells[index].id
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down, dragged == nil else { return }
        let start = down.event.locationInWindow
        if hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4, let item = draggingItem(for: down.cell) {
            pressed = nil
            dragged = down.cell
            let session = beginDraggingSession(with: [item], event: down.event, source: self)
            session.animatesToStartingPositionsOnCancelOrFail = true
            session.draggingFormation = .none
            dragBegan()
        } else if dragged == nil {
            pressed = index(at: convert(event.locationInWindow, from: nil)) == index(of: down.cell.id) ? down.cell.id : nil
        }
    }

    override func mouseUp(with event: NSEvent) {
        let cell = cells.first { $0.id == pressed }
        pressed = nil
        down = nil
        if let cell { actions.open(cell, event.modifierFlags) }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let index = index(at: convert(event.locationInWindow, from: nil)) else { return }
        showMenu(index, event)
    }

    private func showMenu(_ index: Int, _ event: NSEvent?) {
        setFocus(cells[index].id, fromKeyboard: false)
        guard let menu = actions.menu(cells[index]) else { return }
        if let event { NSMenu.popUpContextMenu(menu, with: event, for: self) } else {
            menu.popUp(positioning: nil, at: CGPoint(x: frame(of: index).midX, y: frame(of: index).midY), in: self)
        }
    }

    // MARK: Dragging out

    /// Groups and the way to Finder stay. A subclass that rearranges its cells lets groups move, too.
    func pasteboardWriter(for cell: ItemCell) -> NSPasteboardWriting? { cell.url.map { $0 as NSURL } }

    private func draggingItem(for cell: ItemCell) -> NSDraggingItem? {
        guard let writer = pasteboardWriter(for: cell), let index = index(of: cell.id), let picture = dragImage(index) else { return nil }
        let item = NSDraggingItem(pasteboardWriter: writer)
        item.setDraggingFrame(picture.frame, contents: picture.image)
        return item
    }

    /// On the bar, an item can go to an app, a folder or a group. Only files that may be moved can go to the Trash.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // An app is never moved out of its folder by accident.
        let allowed = dragged?.url?.pathExtension == "app" ? actions.allows.subtracting([.move, .generic]) : actions.allows
        guard context == .withinApplication else { return allowed }
        return allowed.union(allowed.contains(.move) ? [.generic, .private, .delete] : [.generic, .private])
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragged = nil
        down = nil
        dragEnded()
        if !operation.isEmpty, operation != .private, !tookOwnDrop { actions.droppedOutside() }
        tookOwnDrop = false
    }

    // MARK: Accessibility

    override func accessibilityChildren() -> [Any]? {
        cells.indices.map { index in
            let cell = cells[index], element = CellElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(cell.name)
            element.setAccessibilityIdentifier(cell.id)
            element.setAccessibilityFrame(window?.convertToScreen(convert(frame(of: index), to: nil)) ?? .zero)
            element.setAccessibilityFocused(cell.id == focus)
            element.press = { [weak self] in self?.actions.open(cell, []) }
            element.menu = { [weak self] in self?.showMenu(index, nil) }
            return element
        }
    }
}

private final class CellElement: NSAccessibilityElement {
    var press: () -> Void = {}
    var menu: () -> Void = {}
    override func accessibilityPerformPress() -> Bool { DispatchQueue.main.async(execute: press); return true }
    override func accessibilityPerformShowMenu() -> Bool { DispatchQueue.main.async(execute: menu); return true }
}
