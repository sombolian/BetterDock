import CoreGraphics

/// A widget is no app, so it doesn't look like one: it is as high as an icon and
/// as wide as what it has to say.
enum CardForm: Equatable {
    case wide
    /// When the bar would not fit on the screen otherwise. Cards give way before icons do.
    case narrow
    /// In a bar at the side of the screen, which is only one icon wide.
    case tall
}

/// Sizes of the cards, in shares of a card's short side.
enum CardSize {
    /// The short side, in shares of an icon. What one sees of an app's icon is this much of its picture.
    static let visible = 0.805
    static func side(_ style: WidgetStyle) -> CGFloat { style == .tiles ? visible : 0.94 }
    /// Between two cards in a taskbar, in shares of an icon. A Dock goes by its icons.
    static let gap = 0.24
    static let radius = 0.22
    /// What lights up under the pointer, in shares of a free card's side: exactly as behind an icon.
    static let plate = 0.98 / 0.94, plateRadius = 0.25 / 0.94
    /// As round as an app's icon.
    static let tileRadius = 0.244
    /// Who gets shorter first when there is too little room: those that lose the least by it.
    static let yielding: [DockWidget] = [.controls, .activity, .timer, .battery, .notes, .calendar, .weather, .clock, .shortcuts, .media, .live]

    /// The side that depends on the contents.
    static func length(_ widget: DockWidget, _ form: CardForm, _ style: WidgetStyle) -> CGFloat {
        let (wide, narrow, tall) = style == .tiles ? tile(widget) : free(widget)
        return switch form { case .wide: wide; case .narrow: narrow; case .tall: tall }
    }

    private static func tile(_ widget: DockWidget) -> (CGFloat, CGFloat, CGFloat) {
        switch widget {
        case .live: (4.21, 2.1, 1.62)
        case .clock: (1.95, 1.95, 1)
        case .calendar: (3.5, 1, 1)
        case .weather: (3.75, 1.95, 1.2)
        case .battery: (2.85, 1, 1)
        case .media: (4.95, 1.9, 1.62)
        case .controls: (3.7, 2.8, 2.8)
        case .notes: (3, 2.2, 1.3)
        case .timer: (3.35, 2.75, 1.6)
        case .activity: (1, 1, 1)
        case .shortcuts: (3.9, 2.9, 1.9)
        }
    }

    private static func free(_ widget: DockWidget) -> (CGFloat, CGFloat, CGFloat) {
        switch widget {
        case .live: (3.01, 1.84, 1.75)
        case .clock: (1.32, 1.32, 0.84)
        case .calendar: (2.84, 0.86, 1)
        case .weather: (3.05, 1.5, 1.12)
        case .battery: (2.42, 1.75, 1)
        case .media: (3.74, 1.45, 1.42)
        case .controls: (3.2, 2.42, 2.42)
        case .notes: (2.4, 1.7, 1.1)
        case .timer: (2.82, 2.36, 1.42)
        case .activity: (0.8, 0.8, 0.94)
        case .shortcuts: (3.1, 2.3, 1.5)
        }
    }

    static func size(_ widget: DockWidget, _ form: CardForm, _ style: WidgetStyle, side: CGFloat) -> CGSize {
        let length = side * length(widget, form, style)
        return form == .tall ? CGSize(width: side, height: length) : CGSize(width: length, height: side)
    }
}

/// Something on a card that reacts on its own. The rest of the card opens its panel.
struct CardButton: Equatable {
    var action: CardAction
    /// From the card's upper left corner. Drawing and clicks both go by it.
    var frame: CGRect

    static func all(_ widget: DockWidget, _ form: CardForm, _ style: WidgetStyle, in size: CGSize) -> [CardButton] {
        let side = form == .tall ? size.width : size.height, isTile = style == .tiles
        /// All numbers in shares of the short side.
        func key(_ action: CardAction, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CardButton {
            CardButton(action: action, frame: CGRect(x: x * side, y: y * side, width: width * side, height: height * side))
        }
        switch widget {
        case .media:
            let commands: [PlayerLink.Command] = [.previous, .toggle, .next]
            switch form {
            case .wide:
                return commands.enumerated().map { isTile ? key(.player($1), 3.3 + CGFloat($0) * 0.51, 0.2, 0.51, 0.6) : key(.player($1), 2.58 + CGFloat($0) * 0.37, 0.25, 0.37, 0.5) }
            case .narrow: return [isTile ? key(.player(.toggle), 1.14, 0.19, 0.62, 0.62) : key(.player(.toggle), 0.97, 0.25, 0.44, 0.5)]
            case .tall: return commands.enumerated().map { key(.player($1), 0.08 + CGFloat($0) * 0.28, isTile ? 1.13 : 0.96, 0.28, 0.36) }
            }
        case .timer:
            switch form {
            case .wide: return [isTile ? key(.timer, 2.58, 0.18, 0.64, 0.64) : key(.timer, 2.17, 0.22, 0.56, 0.56)]
            case .narrow: return [isTile ? key(.timer, 2.0, 0.18, 0.64, 0.64) : key(.timer, 1.75, 0.22, 0.56, 0.56)]
            case .tall: return [key(.timer, 0.29, isTile ? 1.06 : 0.94, 0.42, 0.42)]
            }
        case .controls:
            // Always one row. Where there is less room it is the first three, never smaller ones.
            let round: CGFloat = isTile ? 0.9 : 0.74, step: CGFloat = isTile ? 0.9 : 0.78, across = (1 - round) / 2
            let along = (length(widget, form, style) - step * CGFloat(form == .wide ? 3 : 2) - round) / 2
            return (0..<(form == .wide ? 4 : 3)).map {
                let place = along + CGFloat($0) * step
                return form == .tall ? key(.control($0), across, place, round, round) : key(.control($0), place, across, round, round)
            }
        case .shortcuts:
            return grid(4, columns: form == .tall ? 1 : 2, in: size, side: side).enumerated().map { CardButton(action: .shortcut($0), frame: $1) }
        default: return []
        }
    }

    private static func length(_ widget: DockWidget, _ form: CardForm, _ style: WidgetStyle) -> CGFloat { CardSize.length(widget, form, style) }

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
