import AppKit

/// Everything about how the bar looks and is laid out. What the bar is, its
/// items, clicks, menus, previews and window handling, never depends on it.
///
/// A new style is one more `ID` case and one more value in `all`. Layout,
/// hit-testing, preview anchors, drops and the space kept free for the bar all
/// take their numbers from here.
struct BarStyle {
    enum ID: String, Codable, CaseIterable { case mac, shelf, pad, windows11, windows10 }
    enum Extent { case fitsContents, wholeEdge }
    enum Alignment { case leading, center }
    /// How the frontmost app is told apart from one that is only running.
    enum Mark { case dotAndPill }

    var id: ID
    var name: String
    var extent = Extent.fitsContents
    var alignment = Alignment.center
    var mark = Mark.dotAndPill
    var hasPreviews = true
    /// Set for a full-width bar with Start, clock and the like.
    var taskbar: Taskbar?
    /// All measures for an icon of this size.
    var metrics: (CGFloat) -> BarMetrics
    /// What the style draws in its own way. nil: everything as on the Mac.
    var dress: (() -> BarDress)?
    /// Adds the style's own buttons and puts its groups in order.
    var arrange: ([DockTile]) -> [DockTile] = { $0 }
    /// The parts of the appearance that can be changed without breaking the style.
    var options = Set(Option.allCases)
    var marks = RunningMark.allCases
    var showsRecentApps = false

    enum Option: CaseIterable { case material, corners, edgeGap }

    static let iconSizes: ClosedRange<Double> = 24...96
    /// Apple's corner radius is 0.32 of the bar's thickness.
    static let appleRoundness = 0.64

    static let all: [ID: BarStyle] = [.mac: mac, .shelf: ShelfStyle.style, .pad: PadStyle.style].merging(Taskbar.styles) { own, _ in own }
    static func with(_ id: ID) -> BarStyle { all[id] ?? mac }

    /// Measured from Apple's Dock on macOS 27 at tile size 53: tiles 57 apart,
    /// 73 thick, 5 from the edge, 8.17 of padding, 25.65 for the separator.
    static let mac = BarStyle(id: .mac, name: "Mac") { icon in
        BarMetrics(icon: icon, pitch: icon * 1.0755, thickness: (icon * 1.3774).rounded(), padding: icon * 0.1542,
                   separatorSlot: icon * 0.484, spacerSlot: icon * 0.6, edgeGap: 5,
                   separatorLength: icon, markSize: max(3, (icon * 0.0755).rounded()), markInset: icon * 0.113,
                   activeMarkLength: (icon * 0.3).rounded(), plate: icon * 0.98, plateRadius: icon * 0.25)
    }
}

struct BarMetrics: Equatable {
    var icon: CGFloat
    /// Distance from one tile to the next.
    var pitch: CGFloat
    /// Height of a horizontal bar, width of a vertical one.
    var thickness: CGFloat
    /// Before the first and after the last tile.
    var padding: CGFloat
    var separatorSlot: CGFloat
    var spacerSlot: CGFloat
    /// Between the bar and the edge of the screen.
    var edgeGap: CGFloat
    var separatorLength: CGFloat
    /// Diameter of the running dot, and its centre's distance from the bar's outer side.
    var markSize: CGFloat
    var markInset: CGFloat
    var activeMarkLength: CGFloat
    /// The highlight behind the tile under the pointer.
    var plate: CGFloat
    var plateRadius: CGFloat
    /// How far icons stand from the middle of the bar, away from the screen's edge.
    var rise: CGFloat = 0
    /// Kept free between the bar and a window that ends at it. Apple leaves one point.
    var air: CGFloat = 1
    /// Height of an unread count. nil: Apple's share of the icon.
    var badge: CGFloat?
    /// The short side of a widget's card. nil: a little less than an icon.
    var ownCard: CGFloat?
    var cardForm = CardForm.wide
    var cardStyle = WidgetStyle.tiles
    /// Those that had to get shorter in a bar of wide ones.
    var short = Set<DockWidget>()
    func form(of widget: DockWidget) -> CardForm { cardForm == .wide && short.contains(widget) ? .narrow : cardForm }
    /// What the live card has to say. nil: as much room as it can ever need.
    var live: LiveNeed?
    private func length(of widget: DockWidget) -> CGFloat {
        let form = form(of: widget)
        if widget == .live, form != .tall, let live { return live.length(form, cardStyle) }
        return CardSize.length(widget, form, cardStyle)
    }
    /// Between two widgets, and between one and a line: as much as one sees between two icons.
    /// A hair less, because words and rings are not as solid as icons and seem further apart.
    var gap: CGFloat { ownCard == nil ? max(4, pitch - icon * CardSize.visible - 1.5) : icon * CardSize.gap }
    var card: CGFloat { ownCard ?? icon * CardSize.side(cardStyle) }

    /// The same bar with `extra` points more on every side of the icons.
    func padded(_ extra: CGFloat) -> BarMetrics {
        guard extra != 0 else { return self }
        var metrics = self
        let side = (thickness - icon) / 2, room = max(3, side + extra)
        metrics.thickness = icon + room * 2
        metrics.padding = max(3, padding + extra)
        // Marks stay in the middle between the icons and the bar's side.
        metrics.markInset = markInset * room / side
        return metrics
    }

    /// What a tile shows: an icon, or a widget's card in whole points.
    func body(of kind: DockTile.Kind) -> CGSize {
        guard case .widget(let widget) = kind else { return CGSize(width: icon, height: icon) }
        let length = (card * length(of: widget)).rounded(), side = card.rounded()
        return cardForm == .tall ? CGSize(width: side, height: length) : CGSize(width: length, height: side)
    }

    func slot(for kind: DockTile.Kind) -> CGFloat {
        switch kind {
        case .separator, .line: separatorSlot
        case .spacer: spacerSlot
        case .widget(let widget): card * length(of: widget) + gap
        default: pitch
        }
    }
}

/// The glass the bar is made of.
enum BarMaterial: String, Codable, CaseIterable {
    case glass, clear, light, dark, tinted
    var title: String { rawValue.capitalized }
}
