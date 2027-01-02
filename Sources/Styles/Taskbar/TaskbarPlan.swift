import AppKit

/// Where everything in a full-width bar goes. Pure geometry, like `BarLayout`,
/// which hands its work to this for a taskbar.
struct TaskbarPlan {
    struct PartSlot: Equatable {
        var part: Taskbar.Part
        var frame: CGRect
        /// Search shrinks to its symbol before any app has to go.
        var isCompact = false
    }

    private(set) var metrics: BarMetrics
    private(set) var bar: CGRect
    private(set) var slots: [BarLayout.Slot] = []
    private(set) var parts: [PartSlot] = []

    init(tiles: [(id: DockTile.ID, kind: DockTile.Kind)], screen: CGRect, area: CGRect, taskbar: Taskbar, options: BarLayout.Options) {
        metrics = taskbar.metrics(options.iconSize)
        let scale = options.iconSize / taskbar.icon
        metrics.ownCard = (metrics.thickness - 8 * scale).rounded()
        // Windows has no tiles there.
        (metrics.cardForm, metrics.cardStyle) = (.narrow, .glass)
        let metrics = metrics
        // Windows' bar has no lines in it.
        let tiles = tiles.filter { $0.id != DockTiles.widgetsEnd }
        bar = CGRect(x: area.minX, y: screen.minY, width: area.width, height: metrics.thickness)
        let bar = bar
        func width(_ part: Taskbar.Part, compact: Bool = false) -> CGFloat {
            taskbar.theme.width(of: part, isCompact: compact, scale: scale).rounded()
        }
        func frame(_ x: CGFloat, _ width: CGFloat) -> CGRect { CGRect(x: x, y: bar.minY, width: width, height: bar.height) }

        let divider = tiles.firstIndex { $0.kind == .separator } ?? tiles.count
        let apps = Array(tiles[..<divider]), others = Array(tiles[min(divider + 1, tiles.count)...])

        // From the right: the clock's side.
        var right = bar.maxX
        var trailing: [PartSlot] = []
        for part in taskbar.trailing.reversed() {
            let size = width(part)
            guard size > 0 else { continue }
            right -= size
            trailing.insert(PartSlot(part: part, frame: frame(right, size)), at: 0)
        }
        let room = right - (8 * scale).rounded() - bar.minX - metrics.padding

        // Folders, widgets and the Trash follow the apps, and never take the bar from
        // them. The Trash is last and stays.
        var shown = 0, othersWidth: CGFloat = 0
        for tile in others.reversed() {
            let size = metrics.slot(for: tile.kind)
            guard shown == 0 || othersWidth + size <= bar.width * 0.3 else { break }
            shown += 1
            othersWidth += size
        }
        let seam = apps.isEmpty || others.isEmpty ? 0 : (8 * scale).rounded()

        // First search shrinks, then titles, and only then do apps go to the overflow.
        let leading = taskbar.leading.filter { $0 != .search || options.showsSearch }
        func isTitled(_ tile: (id: DockTile.ID, kind: DockTile.Kind)) -> Bool { options.titled.contains(tile.id) }
        let fixed = apps.reduce(0) { $0 + (isTitled($1) ? 0 : metrics.slot(for: $1.kind)) }
        let titled = CGFloat(apps.count(where: isTitled)), titles = taskbar.titles
        let lead = taskbar.gap * scale
        func leadingWidth(_ compact: Bool) -> CGFloat { leading.reduce(lead) { $0 + width($1, compact: compact) } }
        // Titles stay readable for as long as search can still give something up.
        let readable = (titles.widest + titles.narrowest) / 2 * scale
        let isCompact = leadingWidth(false) + fixed + titled * readable + seam + othersWidth > room
        let forApps = room - leadingWidth(isCompact) - seam - othersWidth
        let titleWidth = titled == 0 ? 0 : max((titles.narrowest * scale).rounded(),
                                               min((titles.widest * scale).rounded(), ((forApps - fixed) / titled).rounded(.down)))
        func size(_ tile: (id: DockTile.ID, kind: DockTile.Kind)) -> CGFloat { isTitled(tile) ? titleWidth : metrics.slot(for: tile.kind) }

        var visible = apps.count, appsWidth = apps.reduce(0) { $0 + size($1) }
        let overflowWidth = width(.overflow), hidesOthers = shown < others.count
        if appsWidth > forApps || hidesOthers {
            while visible > 0, appsWidth + overflowWidth > forApps {
                visible -= 1
                appsWidth -= size(apps[visible])
            }
        }
        let overflows = visible < apps.count || hidesOthers

        let group = leadingWidth(isCompact) + appsWidth + (overflows ? overflowWidth : 0) + seam + othersWidth
        var x = bar.minX + metrics.padding
        if taskbar.centersApps, !options.startsLeft {
            x = max(x, min((bar.midX - group / 2).rounded(), bar.minX + metrics.padding + room - group))
        }
        for part in leading {
            let size = width(part, compact: isCompact)
            parts.append(PartSlot(part: part, frame: frame(x, size), isCompact: isCompact))
            x += size
        }
        x += lead
        let side = metrics.icon
        func add(_ tile: (id: DockTile.ID, kind: DockTile.Kind), _ place: CGRect) {
            let body = metrics.body(of: tile.kind)
            let left = isTitled(tile) ? place.minX + taskbar.titleInset * scale : place.midX - body.width / 2
            slots.append(.init(id: tile.id, kind: tile.kind, frame: place, icon: CGRect(
                x: Self.crisp(left), y: Self.crisp(place.midY - body.height / 2), width: body.width, height: body.height)))
        }
        for tile in apps[..<visible] {
            let width = size(tile)
            add(tile, frame(x, width))
            x += width
        }
        // Hidden tiles stay in the order and stand where the overflow button is, so
        // drops, previews and menus find them there.
        let overflow = frame(x, overflowWidth)
        func hide(_ tile: (id: DockTile.ID, kind: DockTile.Kind)) {
            slots.append(.init(id: tile.id, kind: tile.kind, frame: overflow, icon: overflow.insetBy(
                dx: (overflow.width - side) / 2, dy: (overflow.height - side) / 2), isHidden: true))
        }
        apps[visible...].forEach(hide)
        if overflows {
            parts.append(PartSlot(part: .overflow, frame: overflow))
            x += overflowWidth
        }
        // Nothing but a little air tells the folders from the apps, as in Windows.
        if divider < tiles.count {
            let place = frame(x, seam)
            slots.append(.init(id: tiles[divider].id, kind: .separator, frame: place, icon: CGRect(origin: place.origin, size: .zero)))
            x += seam
        }
        others.dropLast(shown).forEach(hide)
        for tile in others.suffix(shown) {
            let width = metrics.slot(for: tile.kind)
            add(tile, frame(x, width))
            x += width
        }
        parts += trailing
    }

    private static func crisp(_ value: CGFloat) -> CGFloat { (value * 2).rounded() / 2 }
}
