import CoreGraphics

/// A widget is no app, so it doesn't look like one: it is a card in the bar's
/// glass, about as high as an icon and as wide as what it has to say.
enum CardForm: Equatable {
    case wide
    /// When the bar would not fit on the screen otherwise. Cards give way before icons do.
    case narrow
    /// In a bar at the side of the screen, which is only one icon wide.
    case tall
}

/// Sizes of the cards, in shares of a card's short side.
enum CardSize {
    /// The short side, in shares of an icon.
    static let side = 0.94
    /// Between two cards, in shares of an icon.
    static let gap = 0.2
    static func radius(_ widget: DockWidget) -> CGFloat { widget == .live ? 0.5 : radius }
    static let radius = 0.22

    /// The side that depends on the contents.
    static func length(_ widget: DockWidget, _ form: CardForm) -> CGFloat {
        let (wide, narrow, tall): (CGFloat, CGFloat, CGFloat) = switch widget {
        case .live: (2.95, 2.05, 1.7)
        case .clock: (1.72, 1.5, 0.84)
        case .calendar: (2.98, 1, 1)
        case .weather: (3.05, 1.62, 1.12)
        case .battery: (2.3, 1.72, 1)
        case .media: (3.53, 2.5, 1.42)
        case .controls: (1.56, 1.56, 1)
        case .notes: (2.5, 1.7, 1.1)
        case .timer: (2.45, 2.1, 1.42)
        case .activity: (2.6, 1.36, 1)
        case .shortcuts: (3.1, 2.3, 1.5)
        }
        return switch form { case .wide: wide; case .narrow: narrow; case .tall: tall }
    }

    static func size(_ widget: DockWidget, _ form: CardForm, side: CGFloat) -> CGSize {
        let length = side * length(widget, form)
        return form == .tall ? CGSize(width: side, height: length) : CGSize(width: length, height: side)
    }
}

/// Something on a card that reacts on its own. The rest of the card opens its panel.
struct CardButton: Equatable {
    var action: CardAction
    /// From the card's upper left corner. Drawing and clicks both go by it.
    var frame: CGRect

    static func all(_ widget: DockWidget, _ form: CardForm, in size: CGSize) -> [CardButton] {
        let side = form == .tall ? size.width : size.height
        /// All numbers in shares of the short side.
        func key(_ action: CardAction, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CardButton {
            CardButton(action: action, frame: CGRect(x: x * side, y: y * side, width: width * side, height: height * side))
        }
        switch widget {
        case .media:
            let commands: [PlayerLink.Command] = [.previous, .toggle, .next]
            switch form {
            case .wide: return commands.enumerated().map { key(.player($1), 2.42 + CGFloat($0) * 0.33, 0.25, 0.33, 0.5) }
            case .narrow: return [key(.player(.toggle), 2.02, 0.25, 0.36, 0.5)]
            case .tall: return commands.enumerated().map { key(.player($1), 0.08 + CGFloat($0) * 0.28, 0.96, 0.28, 0.36) }
            }
        case .timer:
            switch form {
            case .wide: return [key(.timer, 1.93, 0.28, 0.4, 0.44)]
            case .narrow: return [key(.timer, 1.58, 0.28, 0.4, 0.44)]
            case .tall: return [key(.timer, 0.3, 0.96, 0.4, 0.36)]
            }
        case .controls:
            return grid(4, columns: 2, in: size, side: side).enumerated().map { CardButton(action: .control($0), frame: $1) }
        case .shortcuts:
            return grid(4, columns: form == .tall ? 1 : 2, in: size, side: side).enumerated().map { CardButton(action: .shortcut($0), frame: $1) }
        default: return []
        }
    }

    /// Keys that fill the card, row by row.
    private static func grid(_ count: Int, columns: Int, in size: CGSize, side: CGFloat) -> [CGRect] {
        let inset = side * 0.145, gap = side * 0.07, rows = (count + columns - 1) / columns
        let width = (size.width - inset * 2 - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let height = (size.height - inset * 2 - gap * CGFloat(rows - 1)) / CGFloat(rows)
        return (0..<count).map { index in
            CGRect(x: inset + CGFloat(index % columns) * (width + gap), y: inset + CGFloat(index / columns) * (height + gap), width: width, height: height)
        }
    }
}
