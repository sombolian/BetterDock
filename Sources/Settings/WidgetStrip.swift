import SwiftUI

/// The widgets as they stand in the Dock. Click one for its options, drag it to
/// another place. The Dock follows while it is dragged.
struct WidgetStrip: View {
    @Binding var widgets: [DockWidget]
    var selected: DockWidget
    var select: (DockWidget) -> Void
    /// The one being dragged and where its centre is.
    @State private var dragged: (widget: DockWidget, x: CGFloat)?

    private static let height: CGFloat = 56

    var body: some View {
        GeometryReader { space in
            let slot = Self.slot(count: widgets.count, width: space.size.width)
            ZStack(alignment: .topLeading) {
                ForEach(widgets) { widget in tile(widget, slot: slot) }
            }
            .frame(width: slot * CGFloat(widgets.count), height: Self.height, alignment: .topLeading)
            .overlay { StripMouse(down: { press($0, slot) }, drag: { drag(to: $0, slot) }, up: { dragged = nil }).accessibilityHidden(true) }
            .frame(maxWidth: .infinity)
        }
        .frame(height: Self.height).padding(.horizontal, 12).padding(.vertical, 6)
    }

    private func tile(_ widget: DockWidget, slot: CGFloat) -> some View {
        let index = widgets.firstIndex(of: widget) ?? 0, isDragged = dragged?.widget == widget
        return WidgetTile(widget: widget).padding(3).frame(width: slot, height: slot)
            .background {
                if widget == selected { RoundedRectangle(cornerRadius: slot * 0.26, style: .continuous).fill(Color.primary.opacity(0.13)) }
            }
            .frame(height: Self.height)
            .offset(x: isDragged ? (dragged?.x ?? 0) - slot / 2 : CGFloat(index) * slot)
            .zIndex(isDragged ? 1 : 0)
            .animation(isDragged ? nil : .easeOut(duration: 0.18), value: index)
            .accessibilityElement(children: .ignore).accessibilityLabel(widget.title)
            .accessibilityAddTraits(widget == selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { select(widget) }
            .accessibilityAction(named: "Move left") { widgets = Self.moved(widget, to: index - 1, in: widgets) }
            .accessibilityAction(named: "Move right") { widgets = Self.moved(widget, to: index + 1, in: widgets) }
    }

    private func press(_ x: CGFloat, _ slot: CGFloat) {
        let index = Int(x / slot)
        if widgets.indices.contains(index) { select(widgets[index]) }
    }

    private func drag(to x: CGFloat, _ slot: CGFloat) {
        guard widgets.contains(selected) else { return }
        let x = min(max(x, slot / 2), slot * (CGFloat(widgets.count) - 0.5))
        dragged = (selected, x)
        let order = Self.moved(selected, to: Int(x / slot), in: widgets)
        if order != widgets { widgets = order }
    }

    static func slot(count: Int, width: CGFloat) -> CGFloat { min(56, (width / CGFloat(max(1, count))).rounded(.down)) }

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
