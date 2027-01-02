import AppKit

/// What the live card has to say at the moment, and so how much room it takes in the bar.
/// It is only as wide as that: otherwise the time would stand in the gap a song needs.
enum LiveNeed: Equatable {
    case time
    case timer
    /// hasCompany: something else stands next to it as a small picture.
    case song(title: String, artist: String, hasCompany: Bool)

    init(_ activities: [LiveActivity], _ track: Track?) {
        if activities.contains(.music) { self = .song(title: track?.title ?? "", artist: track?.artist ?? "", hasCompany: LiveCenter.second(activities, main: .music) != nil) }
        else { self = activities.contains(.timer) || activities.contains(.clockTimer) ? .timer : .time }
    }

    var isSong: Bool { if case .song = self { true } else { false } }

    /// Shares of a card's short side, as everywhere on the cards.
    enum Share {
        static let cover = CardText.picture, gap: CGFloat = 0.2, company: CGFloat = 0.84
        /// After the words of a tile: the wave, and the tile's edge.
        static let tail: CGFloat = 0.86
        static func title(_ style: WidgetStyle) -> CGFloat { style == .tiles ? 0.28 : 0.25 }
        static func artist(_ style: WidgetStyle) -> CGFloat { style == .tiles ? 0.235 : 0.215 }
    }

    func length(_ form: CardForm, _ style: WidgetStyle) -> CGFloat {
        let isTile = style == .tiles
        switch self {
        case .time: return isTile ? 1.95 : 1.32
        case .timer: return isTile ? 2.1 : 1.78
        case .song where form != .wide: return isTile ? 1.9 : 1.52
        case .song(let title, let artist, let hasCompany):
            let words = max(Self.width(title, Share.title(style), .semibold), Self.width(artist, Share.artist(style), .medium)) + 0.02
            let room = min(isTile ? 2.15 : 1.95, max(0.44, words))
            return (isTile ? 1 : Share.cover) + Share.gap + room + (isTile ? Share.tail : hasCompany ? Share.company : 0)
        }
    }

    private static func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size * 100, weight: weight)]).width / 100
    }
}
