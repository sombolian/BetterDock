import SwiftUI

/// The card itself: a darker or lighter pane in the bar's glass with a fine edge.
/// Plain colours on purpose. A second layer of live glass would cost the graphics
/// chip as much as the bar does.
struct CardPlate<Content: View>: View {
    /// Gets the card's size and its short side, which everything is measured by.
    @ViewBuilder var content: (CGSize, CGFloat) -> Content
    @Environment(\.cardLook) private var look
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isDark = look.isClear || scheme == .dark
        GeometryReader { space in
            let side = look.form == .tall ? space.size.width : space.size.height
            let shape = RoundedRectangle(cornerRadius: side * CardSize.radius, style: .continuous)
            content(space.size, side)
                .frame(width: space.size.width, height: space.size.height)
                .background {
                    if !look.isFlat {
                        shape.fill(isDark ? Color.black.opacity(look.isClear ? 0.45 : 0.3) : Color.white.opacity(0.42))
                            .overlay { shape.strokeBorder(Color.white.opacity(isDark ? 0.2 : 0.65), lineWidth: 1) }
                    }
                }
                .clipShape(shape)
        }
        .foregroundStyle(isDark ? Color.white : Color(white: 0.07))
        .environment(\.colorScheme, isDark ? .dark : .light)
    }
}

/// A button on a card, drawn exactly where clicks on it count.
struct CardKey<Label: View>: View {
    var button: CardButton
    /// Has a plate of its own, as in Control Centre. Otherwise one appears under the pointer.
    var isKey = false
    var isOn = false
    @ViewBuilder var label: Label
    @Environment(\.cardTouch) private var touch

    var body: some View {
        Face(button: button, isKey: isKey, isOn: isOn, label: label, touch: touch)
            .frame(width: button.frame.width, height: button.frame.height)
            .position(x: button.frame.midX, y: button.frame.midY)
    }

    private struct Face: View {
        var button: CardButton
        var isKey: Bool
        var isOn: Bool
        var label: Label
        @ObservedObject var touch: CardTouch
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            let isPressed = touch.pressed == button.action, isHovered = touch.hovered == button.action
            let shape = RoundedRectangle(cornerRadius: min(button.frame.width, button.frame.height) * 0.34, style: .continuous)
            let rest = isKey ? 0.1 : 0
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background {
                    if isOn { shape.fill(Color.accentColor.opacity(isPressed ? 0.65 : isHovered ? 1 : 0.85)) }
                    else { shape.fill(Color.primary.opacity(isPressed ? rest + 0.2 : isHovered ? rest + 0.1 : rest)) }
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
    var size: CGFloat = 0.2
    var detailSize: CGFloat = 0.165

    var body: some View {
        VStack(alignment: .leading, spacing: side * 0.025) {
            Text(title).font(.system(size: side * size, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.82)
            if let detail, !detail.isEmpty {
                Text(detail).font(.system(size: side * detailSize, weight: .medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}
