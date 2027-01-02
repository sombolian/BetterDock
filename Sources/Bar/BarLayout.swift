import AppKit

/// Where everything is, in AppKit screen coordinates. Pure geometry.
struct BarLayout: Equatable {
    struct Slot: Equatable {
        var id: DockTile.ID
        var kind: DockTile.Kind
        /// The tile's share of the bar. Neighbours touch, so there is no dead gap.
        var frame: CGRect
        /// The icon, or a widget's card.
        var icon: CGRect
        /// In a full taskbar's overflow. The frame is that of the overflow button.
        var isHidden = false
    }
    /// The user's adjustments on top of the style.
    struct Options: Equatable {
        var iconSize: CGFloat = 53
        var spacing: CGFloat = 0
        var edgeGap: CGFloat?
        var padding: CGFloat = 0
        var widgetStyle = WidgetStyle.tiles
        var live: LiveNeed?
        // Only for taskbars.
        var titled: Set<DockTile.ID> = []
        var showsSearch = true
        var startsLeft = false
    }

    private(set) var edge: DockEdge
    private(set) var screen: CGRect
    private(set) var metrics: BarMetrics
    private(set) var bar: CGRect
    private(set) var slots: [Slot]
    /// Start, the clock and so on. Empty in a Dock.
    private(set) var parts: [TaskbarPlan.PartSlot] = []
    private let inputs: Inputs

    private struct Inputs: Equatable {
        var area: CGRect
        var style: BarStyle.ID
        var options: Options
    }

    /// - area: the screen without the menu bar. Icons shrink when they would not fit.
    init(tiles: [(id: DockTile.ID, kind: DockTile.Kind)], screen: CGRect, area: CGRect, edge: DockEdge,
         style: BarStyle, options: Options = .init()) {
        // A taskbar lies at the bottom.
        self.edge = style.taskbar == nil ? edge : .bottom
        self.screen = screen
        inputs = Inputs(area: area, style: style.id, options: options)
        if let taskbar = style.taskbar {
            let plan = TaskbarPlan(tiles: tiles, screen: screen, area: area, taskbar: taskbar, options: options)
            (metrics, bar, slots, parts) = (plan.metrics, plan.bar, plan.slots, plan.parts)
            return
        }
        let available = edge.isHorizontal ? area.width : area.height
        let form = edge.isHorizontal ? CardForm.wide : .tall
        var short: Set<DockWidget> = form == .wide && options.live?.isSong == false ? [.live] : []
        func measure(_ icon: CGFloat) -> (BarMetrics, CGFloat) {
            var metrics = style.metrics(icon)
            (metrics.cardForm, metrics.cardStyle, metrics.short, metrics.live) = (form, options.widgetStyle, short, options.live)
            metrics.pitch += options.spacing
            if let gap = options.edgeGap, style.options.contains(.edgeGap) { metrics.edgeGap = gap }
            metrics = metrics.padded(options.padding)
            return (metrics, tiles.reduce(metrics.padding * 2) { $0 + metrics.slot(for: $1.kind) })
        }
        var icon = options.iconSize
        var (metrics, length) = measure(icon)
        let room = available - 10
        // What a card says can be shorter: one after the other, as far as it takes. Icons only
        // get smaller when that isn't enough.
        let widgets = Set(tiles.compactMap { if case .widget(let widget) = $0.kind { widget } else { nil } })
        for widget in CardSize.yielding where form == .wide && length > room && widgets.contains(widget) && !short.contains(widget)
            && CardSize.length(widget, .narrow, options.widgetStyle) < CardSize.length(widget, .wide, options.widgetStyle) {
            short.insert(widget)
            (metrics, length) = measure(icon)
        }
        for _ in 0..<6 where length > room {
            icon = max(12, (icon * room / length * 2).rounded(.down) / 2)
            (metrics, length) = measure(icon)
        }
        self.metrics = metrics

        let barLength = style.extent == .wholeEdge ? available : length
        let start = (edge.isHorizontal ? area.minX : area.minY) + (available - barLength) / 2
        switch edge {
        case .bottom: bar = CGRect(x: start, y: screen.minY + metrics.edgeGap, width: barLength, height: metrics.thickness)
        case .left: bar = CGRect(x: screen.minX + metrics.edgeGap, y: start, width: metrics.thickness, height: barLength)
        case .right: bar = CGRect(x: screen.maxX - metrics.edgeGap - metrics.thickness, y: start,
                                  width: metrics.thickness, height: barLength)
        }

        var cursor = metrics.padding + (style.alignment == .center ? (barLength - length) / 2 : 0)
        slots = []
        for tile in tiles {
            let size = metrics.slot(for: tile.kind)
            // A vertical bar reads from top to bottom.
            let frame = edge.isHorizontal
                ? CGRect(x: bar.minX + cursor, y: bar.minY, width: size, height: bar.height)
                : CGRect(x: bar.minX, y: bar.maxY - cursor - size, width: bar.width, height: size)
            let rise = switch edge {
            case .bottom: CGPoint(x: 0, y: metrics.rise)
            case .left: CGPoint(x: metrics.rise, y: 0)
            case .right: CGPoint(x: -metrics.rise, y: 0)
            }
            let body = metrics.body(of: tile.kind)
            let icon = CGRect(x: Self.crisp(frame.midX + rise.x - body.width / 2), y: Self.crisp(frame.midY + rise.y - body.height / 2),
                              width: body.width, height: body.height)
            slots.append(Slot(id: tile.id, kind: tile.kind, frame: frame, icon: icon))
            cursor += size
        }
    }

    /// The same bar with other tiles, or in another order.
    func with(_ tiles: [(id: DockTile.ID, kind: DockTile.Kind)]) -> BarLayout {
        BarLayout(tiles: tiles, screen: screen, area: inputs.area, edge: edge, style: .with(inputs.style), options: inputs.options)
    }

    /// Icons on whole pixels stay sharp.
    private static func crisp(_ value: CGFloat) -> CGFloat { (value * 2).rounded() / 2 }

    func isTitled(_ id: DockTile.ID) -> Bool { inputs.options.titled.contains(id) }

    func slot(_ id: DockTile.ID?) -> Slot? { slots.first { $0.id == id } }

    /// The bar and the strip between it and the screen edge, where a fast
    /// pointer comes to rest.
    var reach: CGRect {
        switch edge {
        case .bottom: CGRect(x: bar.minX, y: screen.minY, width: bar.width, height: bar.maxY - screen.minY)
        case .left: CGRect(x: screen.minX, y: bar.minY, width: bar.maxX - screen.minX, height: bar.height)
        case .right: CGRect(x: bar.minX, y: bar.minY, width: screen.maxX - bar.minX, height: bar.height)
        }
    }

    /// What the window server is told is the Dock. It adds Apple's one point of air by itself.
    var claim: CGRect {
        var rect = bar
        if metrics.air == 0 { rect.size.height -= 1 }
        return rect
    }

    func slot(at point: CGPoint) -> Slot? {
        guard reach.insetBy(dx: -1, dy: -1).contains(point) else { return nil }
        return slots.first {
            !$0.isHidden && (edge.isHorizontal ? point.x >= $0.frame.minX && point.x < $0.frame.maxX
                : point.y > $0.frame.minY && point.y <= $0.frame.maxY)
        }
    }

    func part(at point: CGPoint) -> TaskbarPlan.PartSlot? {
        guard !parts.isEmpty, reach.insetBy(dx: -1, dy: -1).contains(point) else { return nil }
        // The corner of the screen belongs to whatever is there.
        let x = min(max(point.x, bar.minX), bar.maxX - 1)
        return parts.first { x >= $0.frame.minX && x < $0.frame.maxX }
    }

    /// Between which tiles something dropped at a point goes: the index it gets.
    /// A gap already open there is not a tile.
    func insertion(at point: CGPoint, ignoring gap: DockTile.ID? = nil) -> Int {
        slots.count { $0.id != gap && (edge.isHorizontal ? point.x >= $0.frame.midX : point.y <= $0.frame.midY) }
    }

    /// The part of the screen windows may use while the bar is there, leaving
    /// Apple's one point of air.
    func usable(in visible: CGRect) -> CGRect {
        var area = visible
        switch edge {
        case .bottom:
            let bottom = max(area.minY, bar.maxY + metrics.air)
            area.size.height = area.maxY - bottom
            area.origin.y = bottom
        case .left:
            let left = max(area.minX, bar.maxX + metrics.air)
            area.size.width = area.maxX - left
            area.origin.x = left
        case .right: area.size.width = min(area.maxX, bar.minX - metrics.air) - area.minX
        }
        return area
    }
}
