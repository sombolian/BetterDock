import SwiftUI

/// What all cards share: their colours, and the tile behind them if the style has tiles.
struct CardPlate<Content: View>: View {
    /// A tile of another colour. It always has white words on it.
    var fill: [Color]?
    /// Keys that fill the whole card are tiles themselves.
    var isBare = false
    /// Gets the card's size and its short side, which everything is measured by.
    @ViewBuilder var content: (CGSize, CGFloat) -> Content
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hasTile = look.hasTiles && !isBare, isDark = look.isClear && !hasTile || scheme == .dark || hasTile && fill != nil
        GeometryReader { space in
            let side = look.form == .tall ? space.size.width : space.size.height
            content(space.size, side)
                .frame(width: space.size.width, height: space.size.height)
                .background { if hasTile { TileBack(fill: fill, side: side) } }
        }
        .foregroundStyle(isDark ? Color.white : Color(white: 0.07))
        .environment(\.colorScheme, isDark ? .dark : .light)
        // On clear glass anything can be behind it.
        .shadow(color: .black.opacity(look.isClear && !hasTile ? 0.55 : 0), radius: 2, y: 0.5)
    }
}

/// Sizes of what is on the cards, in shares of the short side. The same on all of them,
/// so that they look like one set wherever they stand.
enum CardText {
    /// A number or a time.
    static let figure: CGFloat = 0.36
    static let title: CGFloat = 0.235
    static let detail: CGFloat = 0.205
    /// A cover, a ring, a round key.
    static let picture: CGFloat = 0.86
    /// Between a picture and the words next to it.
    static let gap: CGFloat = 0.19
}

/// A button on a card, drawn exactly where clicks on it count.
struct CardKey<Label: View>: View {
    enum Plate {
        /// Only under the pointer.
        case none
        case round, capsule
        /// One of several in a shared pill. White while it is on.
        case segment
    }

    var button: CardButton
    var plate = Plate.none
    /// The colour it has while it is on.
    var tint: Color?
    @ViewBuilder var label: Label
    @Environment(\.cardTouch) private var touch

    var body: some View {
        Face(button: button, plate: plate, tint: tint, label: label, touch: touch)
            .frame(width: button.frame.width, height: button.frame.height)
            .position(x: button.frame.midX, y: button.frame.midY)
    }

    private struct Face: View {
        var button: CardButton
        var plate: Plate
        var tint: Color?
        var label: Label
        @ObservedObject var touch: CardTouch
        @Environment(\.colorScheme) private var scheme
        @Environment(\.cardLook) private var look
        @Environment(\.accessibilityReduceMotion) private var reducesMotion

        var body: some View {
            let isPressed = touch.pressed == button.action, isHovered = touch.hovered == button.action
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(tint.map { AnyShapeStyle(hasOwnPlate ? .white : $0) } ?? AnyShapeStyle(.primary))
                .background { surface(isPressed, isHovered) }
                .scaleEffect(isPressed && !reducesMotion ? 0.9 : 1)
                .animation(.spring(duration: 0.22, bounce: 0.35), value: isPressed)
                .animation(.easeOut(duration: 0.2), value: tint)
        }

        private var hasOwnPlate: Bool { plate == .round || plate == .capsule }

        /// A little glass of its own, lit from above. Plain colours on purpose: a second layer
        /// of live glass would cost the graphics chip as much as the bar does.
        @ViewBuilder private func surface(_ isPressed: Bool, _ isHovered: Bool) -> some View {
            let shape = RoundedRectangle(cornerRadius: min(button.frame.width, button.frame.height) * (plate == .none ? 0.34 : 0.5), style: plate == .none ? .continuous : .circular)
            let isDark = scheme == .dark, light = isPressed ? 0.1 : isHovered ? 0.07 : 0
            if plate == .segment {
                shape.fill(tint != nil ? Color.white : Color.primary.opacity(isPressed ? 0.2 : isHovered ? 0.1 : 0))
                    .shadow(color: .black.opacity(tint != nil && !isDark ? 0.18 : 0), radius: 2, y: 1)
                    .overlay { if tint != nil { shape.fill(.black.opacity(light)) } }
            } else if plate == .none { shape.fill(Color.primary.opacity(isPressed ? 0.2 : isHovered ? 0.1 : 0)) } else {
                shape.fill(tint.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(isDark ? Color.white.opacity(0.13) : look.hasTiles && plate == .round ? Color.black.opacity(0.07) : Color.white.opacity(0.5)))
                    .overlay { shape.fill((isDark || tint != nil ? Color.white : Color.black).opacity(light)) }
                    .overlay {
                        shape.strokeBorder(LinearGradient(colors: isDark || tint != nil ? [.white.opacity(0.3), .white.opacity(0.05)] : [.white.opacity(0.9), .white.opacity(0.35)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
                    }
            }
        }
    }
}

/// Two lines beside a picture: what it is, and the details in a quieter tone.
struct CardWords: View {
    var title: String
    var detail: String?
    var side: CGFloat
    /// In shares of the short side.
    var size: CGFloat = CardText.title
    var detailSize: CGFloat = CardText.detail

    var body: some View {
        VStack(alignment: .leading, spacing: side * 0.02) {
            Text(title).font(.system(size: side * size, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.82)
            if let detail, !detail.isEmpty {
                Text(detail).font(.system(size: side * detailSize, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}
