import SwiftUI

/// The body of an app icon on Apple's grid: a plate 824/1024 of the square with
/// the light edge and soft shadow macOS gives every icon, measured from its own.
struct IconPlate<Content: View>: View {
    var fill: AnyShapeStyle
    /// Gets the plate's side.
    @ViewBuilder var content: (CGFloat) -> Content
    @Environment(\.displayScale) private var scale

    init(_ fill: some ShapeStyle, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.fill = AnyShapeStyle(fill)
        self.content = content
    }

    var body: some View {
        GeometryReader { space in
            let square = min(space.size.width, space.size.height)
            let side = IconGrid.plate(in: square, scale: scale)
            let shape = RoundedRectangle(cornerRadius: side * IconGrid.roundness, style: .continuous)
            content(side)
                .frame(width: side, height: side)
                .background(fill)
                .clipShape(shape)
                .overlay { edge(shape, side) }
                // Smaller than the plate, or its black shows at the corners.
                .background { shape.inset(by: 1).fill(.black).shadow(color: .black.opacity(0.35), radius: square * 0.0215, y: square * 0.0137) }
                .frame(width: space.size.width, height: space.size.height)
        }
    }

    /// Light from above, a little of it from below, none at the sides.
    private func edge(_ shape: some InsettableShape, _ side: CGFloat) -> some View {
        shape.strokeBorder(LinearGradient(stops: [
            .init(color: .white.opacity(0.42), location: 0), .init(color: .white.opacity(0), location: 0.3),
            .init(color: .white.opacity(0), location: 0.72), .init(color: .white.opacity(0.26), location: 1)
        ], startPoint: .top, endPoint: .bottom), lineWidth: max(0.5, side * 0.012))
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }
}

/// The white plate most of Apple's icons have, black for those who chose dark icons.
/// What is on it sees that as its colour scheme.
struct PaperPlate<Content: View>: View {
    @ViewBuilder var content: (CGFloat) -> Content
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var style = IconStyle.shared

    var body: some View {
        let isDark = IconStyle.isDark(style.theme, inDarkMode: scheme == .dark)
        IconPlate(LinearGradient(colors: isDark ? [Color(white: 0.19), Color(white: 0.08)] : [Color(white: 0.99), Color(white: 0.94)],
                                 startPoint: .top, endPoint: .bottom), content: content)
            .foregroundStyle(isDark ? Color.white : Color(white: 0.07))
            .environment(\.colorScheme, isDark ? .dark : .light)
    }
}

/// Apple's icon grid.
enum IconGrid {
    /// Of the plate's side.
    static let roundness = 0.225

    /// The plate's side, with its edges on whole pixels.
    static func plate(in square: CGFloat, scale: CGFloat) -> CGFloat {
        let scale = max(1, scale)
        return square - (square * 100 / 1024 * scale).rounded(.down) / scale * 2
    }
}

/// Apple's colours with their true values. The named ones turn pale on glass.
enum Paint {
    static let red = Color(rgb: 0xFF3B30), orange = Color(rgb: 0xFF9500), yellow = Color(rgb: 0xFFCC00)
    static let green = Color(rgb: 0x34C759), blue = Color(rgb: 0x0A84FF)
}

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
