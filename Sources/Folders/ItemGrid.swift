import SwiftUI

/// An `ItemGridView` that scrolls when it is taller than its place.
struct ItemGrid: NSViewRepresentable {
    var cells: [ItemCell]
    var style: GridStyle
    var columns: Int
    /// Around the cells, inside the scrolling area.
    var inset = CGSize.zero
    /// Below the last row, in addition.
    var bottom: CGFloat = 0
    var pictures: ItemPictures
    var actions: ItemSurface.Actions
    var arranging: GridArranging?
    var receiving: GridReceiving?
    /// Lets a search field steer the grid. nil: the grid has the keyboard itself.
    var remote: GridRemote?
    var isCovered = false
    /// Choose the first cell as soon as it changes, for search results.
    var focusesFirst = false
    /// The cell to start on when the cells are new ones: the folder the user came back from.
    var start: ItemCell.ID?

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.hasVerticalScroller = true
        scroll.verticalScrollElasticity = .automatic
        scroll.horizontalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        let grid = ItemGridView(frame: .zero)
        grid.takesKeyboard = remote == nil
        scroll.documentView = grid
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let grid = scroll.documentView as? ItemGridView else { return }
        grid.actions = actions
        grid.arranging = arranging
        grid.receiving = receiving
        grid.isCovered = isCovered
        remote?.grid = grid
        let first = grid.cells.first?.id
        // "Open in Finder" is in every folder and says nothing.
        let isNew = grid.cells != cells && !grid.cells.isEmpty
            && Set(grid.cells.map(\.id)).subtracting([ItemCell.finderID]).isDisjoint(with: cells.map(\.id))
        grid.show(cells, style: style, columns: columns, inset: inset, bottom: bottom, pictures: pictures, animated: !isNew && !focusesFirst)
        if isNew || (focusesFirst && first != cells.first?.id) { grid.scroll(.zero) }
        if isNew { grid.setFocus(start, fromKeyboard: true) }
        if focusesFirst, first != cells.first?.id || grid.focus == nil { grid.setFocus(cells.first?.id, fromKeyboard: true) }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) { scroll.documentView = nil }
}

/// The grid that a search field moves the focus in.
final class GridRemote {
    weak var grid: ItemGridView?
}
