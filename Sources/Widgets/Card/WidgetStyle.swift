import SwiftUI

/// How all widgets look. One choice for all of them, so that they stay one set.
enum WidgetStyle: String, Codable, CaseIterable, Identifiable {
    /// Words stand free in the bar's glass and keys share a pill, like Control Centre.
    case glass
    /// Solid tiles exactly as high as the icons, like the widgets of macOS.
    case tiles
    /// Only the live card. Everything else opens when one points at it.
    case single
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tiles: "Tiles"
        case .glass: "Control Center"
        case .single: "One Live Widget"
        }
    }

    var summary: String {
        switch self {
        case .tiles: "Solid, as tall as your icons"
        case .glass: "Free text, buttons in a pill"
        case .single: "Point at it for everything else"
        }
    }

    /// The widgets that stand in the bar. The others are only put away.
    func shown(of widgets: [DockWidget]) -> [DockWidget] { self == .single ? widgets.filter { $0 == .live } : widgets }
}

/// The solid tile behind a widget, with the corners of an app's icon.
struct TileBack: View {
    /// Of its own, such as the sky. From top to bottom.
    var fill: [Color]?
    var side: CGFloat
    @Environment(\.colorScheme) private var scheme

    static func shape(_ side: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: side * CardSize.tileRadius, style: .continuous) }

    var body: some View {
        let isDark = scheme == .dark, shape = Self.shape(side)
        shape.fill(LinearGradient(colors: fill ?? (isDark ? [Color(rgb: 0x3A3A3E), Color(rgb: 0x232326)] : [.white, Color(rgb: 0xEFEFF2)]), startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: isDark ? [.white.opacity(0.28), .white.opacity(0.06)] : [.white, .black.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(isDark ? 0 : 0.14), radius: side * 0.025, y: side * 0.015)
    }
}
