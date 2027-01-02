import SwiftUI

/// The widgets as they stand in the Dock. Click one for its options, drag it to
/// another place. The Dock follows while it is dragged.
struct WidgetStrip: View {
    @Binding var widgets: [DockWidget]
    var selected: DockWidget
    var style: WidgetStyle
    var select: (DockWidget) -> Void
    /// The one being dragged and where its centre is.
    @State private var dragged: (widget: DockWidget, x: CGFloat)?

    private static let height: CGFloat = 56

    var body: some View {
        GeometryReader { space in
            let row = Row(widgets, style, width: space.size.width)
            ZStack(alignment: .topLeading) {
                ForEach(widgets) { widget in card(widget, row) }
            }
            .frame(width: row.width, height: Self.height, alignment: .topLeading)
            .overlay { StripMouse(down: { press($0, row) }, drag: { drag(to: $0, row) }, up: { dragged = nil }).accessibilityHidden(true) }
            .frame(maxWidth: .infinity)
        }
        .frame(height: Self.height).padding(.horizontal, 12).padding(.vertical, 6)
    }

    /// Where the cards are: as wide as in the Dock, all of them smaller if the row is full.
    struct Row: Equatable {
        static let gap: CGFloat = 8
        private(set) var side: CGFloat
        private(set) var frames: [ClosedRange<CGFloat>] = []
        var width: CGFloat { (frames.last?.upperBound ?? 0) + Self.gap / 2 }

        init(_ widgets: [DockWidget], _ style: WidgetStyle, width: CGFloat) {
            let lengths = widgets.map { CardSize.length($0, .wide, style) }, room = width - Self.gap * CGFloat(widgets.count)
            side = min(style == .tiles ? 40 : 44, (room / max(1, lengths.reduce(0, +))).rounded(.down))
            var x = Self.gap / 2
            for length in lengths {
                let size = (length * side).rounded(.down)
                frames.append(x...(x + size))
                x += size + Self.gap
            }
        }

        func index(at x: CGFloat) -> Int? { frames.firstIndex { x >= $0.lowerBound - Self.gap / 2 && x < $0.upperBound + Self.gap / 2 } }
    }

    private func card(_ widget: DockWidget, _ row: Row) -> some View {
        let index = widgets.firstIndex(of: widget) ?? 0, isDragged = dragged?.widget == widget
        let place = row.frames[safe: index] ?? 0...0, width = place.upperBound - place.lowerBound
        return WidgetTile(widget: widget).frame(width: width, height: row.side)
            .overlay {
                if widget == selected {
                    RoundedRectangle(cornerRadius: row.side * CardSize.tileRadius + 3, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).padding(-3)
                }
            }
            .frame(height: Self.height)
            .offset(x: isDragged ? (dragged?.x ?? 0) - width / 2 : place.lowerBound)
            .zIndex(isDragged ? 1 : 0)
            .animation(isDragged ? nil : .easeOut(duration: 0.18), value: index)
            .accessibilityElement(children: .ignore).accessibilityLabel(widget.title)
            .accessibilityAddTraits(widget == selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { select(widget) }
            .accessibilityAction(named: "Move left") { widgets = Self.moved(widget, to: index - 1, in: widgets) }
            .accessibilityAction(named: "Move right") { widgets = Self.moved(widget, to: index + 1, in: widgets) }
    }

    private func press(_ x: CGFloat, _ row: Row) {
        if let widget = row.index(at: x).flatMap({ widgets[safe: $0] }) { select(widget) }
    }

    private func drag(to x: CGFloat, _ row: Row) {
        guard widgets.contains(selected) else { return }
        dragged = (selected, min(max(x, 0), row.width))
        let order = Self.order(moving: selected, to: x, in: widgets, style, width: row.width)
        if order != widgets { widgets = order }
    }

    /// The order in which the card comes to lie closest to where it is held. Cards differ
    /// in width, so a rule by the neighbours' places would let a wide one jump back and forth.
    static func order(moving widget: DockWidget, to x: CGFloat, in widgets: [DockWidget], _ style: WidgetStyle, width: CGFloat) -> [DockWidget] {
        func distance(_ order: [DockWidget]) -> CGFloat {
            let place = Row(order, style, width: width).frames[order.firstIndex(of: widget) ?? 0]
            return abs((place.lowerBound + place.upperBound) / 2 - x)
        }
        return widgets.indices.map { moved(widget, to: $0, in: widgets) }.min { distance($0) < distance($1) } ?? widgets
    }

    static func moved(_ widget: DockWidget, to index: Int, in widgets: [DockWidget]) -> [DockWidget] {
        var result = widgets.filter { $0 != widget }
        guard result.count < widgets.count else { return widgets }
        result.insert(widget, at: min(result.count, max(0, index)))
        return result
    }
}

/// The settings window moves when its background is dragged. Here the drag is ours.
private struct StripMouse: NSViewRepresentable {
    var down: (CGFloat) -> Void
    var drag: (CGFloat) -> Void
    var up: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.actions = self }

    final class Catcher: NSView {
        var actions: StripMouse?
        private var start: CGFloat?
        private var isDragging = false

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        private func x(_ event: NSEvent) -> CGFloat { convert(event.locationInWindow, from: nil).x }

        override func mouseDown(with event: NSEvent) {
            start = x(event)
            actions?.down(x(event))
        }
        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            // A click with a trembling hand is not a drag.
            if abs(x(event) - start) > 4 { isDragging = true }
            if isDragging { actions?.drag(x(event)) }
        }
        override func mouseUp(with event: NSEvent) {
            (start, isDragging) = (nil, false)
            actions?.up()
        }
    }
}
