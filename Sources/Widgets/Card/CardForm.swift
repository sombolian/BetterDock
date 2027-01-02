import CoreGraphics

/// A widget is no app, so it doesn't look like one: it stands in the bar's glass,
/// about as high as an icon and as wide as what it has to say.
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
    /// Between two cards, in shares of an icon. Nothing else keeps them apart.
    static let gap = 0.24
    static let radius = 0.22
    /// Who gets shorter first when there is too little room: those that lose the least by it.
    static let yielding: [DockWidget] = [.controls, .activity, .timer, .battery, .notes, .calendar, .weather, .clock, .shortcuts, .media, .live]

    /// The side that depends on the contents.
    static func length(_ widget: DockWidget, _ form: CardForm) -> CGFloat {
        let (wide, narrow, tall): (CGFloat, CGFloat, CGFloat) = switch widget {
        case .live: (2.75, 2.1, 1.75)
        case .clock: (1.55, 1.45, 0.84)
        case .calendar: (2.9, 1, 1)
        case .weather: (3.05, 1.55, 1.12)
        case .battery: (2.5, 1.85, 1)
        case .media: (3.74, 2.45, 1.42)
        case .controls: (3.3, 1.08, 1)
        case .notes: (2.4, 1.7, 1.1)
        case .timer: (2.82, 2.36, 1.42)
        case .activity: (2.56, 1.04, 1)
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
            case .wide: return commands.enumerated().map { key(.player($1), 2.58 + CGFloat($0) * 0.37, 0.25, 0.37, 0.5) }
            case .narrow: return [key(.player(.toggle), 1.95, 0.25, 0.42, 0.5)]
            case .tall: return commands.enumerated().map { key(.player($1), 0.08 + CGFloat($0) * 0.28, 0.96, 0.28, 0.36) }
            }
        case .timer:
            switch form {
            case .wide: return [key(.timer, 2.17, 0.22, 0.56, 0.56)]
            case .narrow: return [key(.timer, 1.75, 0.22, 0.56, 0.56)]
            case .tall: return [key(.timer, 0.29, 0.94, 0.42, 0.42)]
            }
        case .controls:
            // In a row like the icons, and two by two where there is less room.
            let round: CGFloat = form == .wide ? 0.72 : 0.455, step: CGFloat = form == .wide ? 0.83 : 0.525, columns = form == .wide ? 4 : 2
            let left = (size.width / side - step * CGFloat(columns - 1) - round) / 2, top = (size.height / side - step * CGFloat(4 / columns - 1) - round) / 2
            return (0..<4).map { key(.control($0), left + CGFloat($0 % columns) * step, top + CGFloat($0 / columns) * step, round, round) }
        case .shortcuts:
            return grid(4, columns: form == .tall ? 1 : 2, in: size, side: side).enumerated().map { CardButton(action: .shortcut($0), frame: $1) }
        default: return []
        }
    }

    /// Keys that fill the card, row by row.
    private static func grid(_ count: Int, columns: Int, in size: CGSize, side: CGFloat) -> [CGRect] {
        let inset = side * 0.045, gap = side * 0.07, rows = (count + columns - 1) / columns
        let width = (size.width - inset * 2 - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let height = (size.height - inset * 2 - gap * CGFloat(rows - 1)) / CGFloat(rows)
        return (0..<count).map { index in
            CGRect(x: inset + CGFloat(index % columns) * (width + gap), y: inset + CGFloat(index / columns) * (height + gap), width: width, height: height)
        }
    }
}
