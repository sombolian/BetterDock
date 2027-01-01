import Foundation

/// Where the cells of a grid are and where the arrow keys lead. y grows downwards.
struct GridGeometry: Equatable {
    enum Move { case left, right, up, down, first, last }

    var count = 0
    var columns = 1
    var cell = CGSize(width: 128, height: 128)
    var inset = CGSize.zero
    /// More room below the last row, where the grid runs to the end of its panel.
    var bottom: CGFloat = 0

    var rows: Int { (count + columns - 1) / columns }
    var size: CGSize {
        CGSize(width: CGFloat(columns) * cell.width + inset.width * 2, height: CGFloat(rows) * cell.height + inset.height * 2 + bottom)
    }

    func frame(_ index: Int) -> CGRect {
        CGRect(x: inset.width + CGFloat(index % columns) * cell.width, y: inset.height + CGFloat(index / columns) * cell.height,
               width: cell.width, height: cell.height)
    }

    func index(at point: CGPoint) -> Int? {
        let x = point.x - inset.width, y = point.y - inset.height
        guard x >= 0, y >= 0, x < CGFloat(columns) * cell.width else { return nil }
        let index = Int(y / cell.height) * columns + Int(x / cell.width)
        return index < count ? index : nil
    }

    /// The cells that touch a stretch of the grid.
    func indexes(from top: CGFloat, to bottom: CGFloat) -> Range<Int> {
        let first = max(0, Int(((top - inset.height) / cell.height).rounded(.down))) * columns
        let last = max(0, Int(((bottom - inset.height) / cell.height).rounded(.up))) * columns
        return min(first, count)..<min(max(first, last), count)
    }

    /// Left and right follow the reading order. Up and down stay in their column.
    func index(from index: Int?, _ move: Move) -> Int? {
        guard count > 0 else { return nil }
        guard let index, index < count else { return move == .last || move == .up ? count - 1 : 0 }
        switch move {
        case .first: return 0
        case .last: return count - 1
        case .left: return max(0, index - 1)
        case .right: return min(count - 1, index + 1)
        case .up: return index >= columns ? index - columns : index
        case .down:
            if index + columns < count { return index + columns }
            // The last row may be shorter than this column.
            return index / columns < rows - 1 ? count - 1 : index
        }
    }

    /// Wide rather than tall, like Apple's, and never larger than there is room for.
    static func columns(for count: Int, cell: CGSize, within width: CGFloat) -> Int {
        let most = max(1, Int(width / cell.width))
        guard count > 3 else { return max(1, min(count, most)) }
        return min(most, max(3, Int((Double(count) * 1.4).squareRoot().rounded(.up))))
    }
}
