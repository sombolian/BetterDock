import AppKit
import SwiftUI

/// What makes a style a taskbar: a bar along the whole bottom edge with areas of
/// its own beside the tiles. All measures are at the style's natural size.
struct Taskbar {
    /// The areas that are not tiles.
    enum Part: String, CaseIterable {
        case start, search, overflow
        /// Apps that live in the menu bar.
        case tray
        /// Connection, volume and battery in one, or each for itself.
        case status, battery, network, volume
        case clock, notifications, showDesktop
        /// Names the part as the owner of a panel, next to the ids of tiles.
        var id: DockTile.ID { "part:" + rawValue }
    }

    /// Buttons with the window's title in them, one for each window. Off until the user asks for them.
    struct Titles: Equatable { var widest: CGFloat; var narrowest: CGFloat }

    var height: CGFloat
    /// Side of an app's picture. Apple's icons keep a margin, so it is larger than Windows' own number.
    var icon: CGFloat
    /// Width of a button that shows only an icon.
    var button: CGFloat
    /// Before the first part or tile.
    var inset: CGFloat = 0
    /// Between Start or search and the first app.
    var gap: CGFloat = 0
    var centersApps = false
    var leading: [Part] = [.start]
    var trailing: [Part] = [.clock]
    var titles = Titles(widest: 168, narrowest: 76)
    /// From the left end of a titled button to its icon.
    var titleInset: CGFloat = 8
    var theme: TaskbarTheme

    static let scales: ClosedRange<Double> = 0.8...1.6

    /// Left end of an open Start menu: over the middle of centred icons, as in Windows,
    /// but never away from its button.
    func startLeft(_ width: CGFloat, bar: CGRect, button: CGRect, startsLeft: Bool) -> CGFloat {
        centersApps && !startsLeft ? min(bar.midX - width / 2, button.minX) : button.minX
    }

    func metrics(_ size: CGFloat) -> BarMetrics {
        let scale = size / icon
        return BarMetrics(icon: size, pitch: (button * scale).rounded(), thickness: (height * scale).rounded(), padding: inset * scale,
                          separatorSlot: (button * scale / 3).rounded(), spacerSlot: (button * scale / 2).rounded(), edgeGap: 0, separatorLength: size * 0.8,
                          markSize: 0, markInset: 0, activeMarkLength: 0, plate: 0, plateRadius: 0,
                          air: 0, badge: (size * 0.55).rounded())
    }
}

/// How one taskbar looks. A style is one of these and one `Taskbar` value.
protocol TaskbarTheme {
    func tint(isDark: Bool) -> AcrylicTint
    /// The line along the upper edge.
    func hairline(isDark: Bool) -> NSColor?

    /// 0 for a part this Mac has no use for.
    func width(of part: Taskbar.Part, isCompact: Bool, scale: CGFloat) -> CGFloat
    /// The plate or button behind an icon.
    func drawButton(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool)
    func mark(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool) -> TaskbarButton.Mark
    func title(_ state: TaskbarButton.State, scale: CGFloat, isDark: Bool) -> [NSAttributedString.Key: Any]
    func badge(_ text: String, height: CGFloat) -> NSImage
    /// At the lower corner of the icon.
    var badgeIsLow: Bool { get }

    func view(of part: Taskbar.Part, _ model: TaskbarPartModel) -> AnyView
    func startMenu(_ model: StartModel) -> AnyView
    var startShape: StartShape { get }
    /// The surface of the panels the clock, the status icons and the overflow open.
    func panel(_ content: AnyView) -> AnyView
    /// What the clock opens, with its surface.
    func calendar() -> AnyView
    /// What the status icons open.
    func status(_ part: Taskbar.Part) -> AnyView
    /// Corners without any rounding, and symbols to match.
    var isSquare: Bool { get }
    /// Between the bar and an open panel, and between the panel and the side of the screen.
    var panelGap: CGFloat { get }
    var startGap: CGFloat { get }
}

extension TaskbarTheme {
    var panelGap: CGFloat { 0 }
    var startGap: CGFloat { 0 }
    var badgeIsLow: Bool { false }
    var isSquare: Bool { false }
    func hairline(isDark: Bool) -> NSColor? { nil }

    /// A round count, wider when it has more digits.
    func badge(_ text: String, height: CGFloat, color: NSColor, ink: NSColor) -> NSImage {
        let label = NSAttributedString(string: text.count > 3 ? "99+" : text, attributes: [
            .font: NSFont.systemFont(ofSize: height * 0.64, weight: .medium), .foregroundColor: ink])
        let size = label.size(), width = max(height, ceil(size.width + height * 0.44))
        return NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: height / 2, yRadius: height / 2).fill()
            label.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return true
        }
    }
}

/// What a part's view needs to know about itself.
final class TaskbarPartModel: ObservableObject {
    let part: Taskbar.Part
    @Published var isHovered = false
    @Published var isPressed = false
    /// Its panel is open.
    @Published var isOpen = false
    /// Its panel is open, and the pointer is on nothing else.
    @Published var keepsLight = false
    @Published var isCompact = false
    @Published var scale: CGFloat = 1
    /// What the overflow button hides: nothing, an open app, the app in front.
    @Published var hides = TaskbarButton.State()

    init(_ part: Taskbar.Part) { self.part = part }
}
