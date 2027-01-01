import SwiftUI

extension Taskbar {
    /// 40 high, buttons of 48 a point apart, icons 24.
    static let windows10 = Taskbar(height: 40, icon: 29, button: 49, leading: [.start, .search],
                                   trailing: [.tray, .battery, .network, .volume, .clock, .notifications, .showDesktop], theme: Windows10())
}

/// Measured from Windows 10 at 100 %, point for pixel.
struct Windows10: TaskbarTheme {
    func tint(isDark: Bool) -> AcrylicTint { .ten(isDark: isDark) }

    fileprivate static func clockFont(_ scale: CGFloat) -> NSFont { .monospacedDigitSystemFont(ofSize: 12 * scale, weight: .regular) }

    func width(of part: Taskbar.Part, isCompact: Bool, scale: CGFloat) -> CGFloat {
        switch part {
        case .start: 48 * scale
        case .search: (isCompact ? 48 : 344) * scale
        case .overflow, .tray, .network, .volume: 24 * scale
        case .battery: TrayStatusView.hasBattery ? 24 * scale : 0
        case .clock: TrayClock.width(font: Self.clockFont(scale), showsDate: true) + 6 * scale
        case .notifications: 50 * scale
        case .showDesktop: 5 * scale
        case .status: 0
        }
    }

    /// White over what lies below, alike for tiles and parts.
    static func lift(isDark: Bool, isActive: Bool, isHovered: Bool, isPressed: Bool) -> CGFloat {
        if isActive { return isDark ? (isHovered ? 0.25 : 0.18) : (isHovered ? 0.72 : 0.58) }
        return isPressed ? (isDark ? 0.06 : 0.25) : isHovered ? (isDark ? 0.1 : 0.4) : 0
    }

    func drawButton(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool) {
        NSColor(white: 1, alpha: Self.lift(isDark: isDark, isActive: state.isActive, isHovered: state.isHovered, isPressed: state.isPressed)).setFill()
        rect.insetBy(dx: 0.5 * scale, dy: 0).fill(using: .sourceOver)
    }

    func mark(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool) -> TaskbarButton.Mark {
        // 40 wide while the app is only open, 48 once it is in front or pointed at.
        let inset = (state.isActive || state.isHovered ? 0.5 : 4.5) * scale
        return .init(frame: CGRect(x: rect.minX + inset, y: 0, width: rect.width - inset * 2, height: 2 * scale), color: Self.accent(isDark: isDark))
    }

    static func accent(isDark: Bool) -> NSColor {
        let accent = WinAccent.fill(isDark: isDark)
        // Its blue is an older one.
        return accent == NSColor(rgb: 0x4CC2FF) ? NSColor(rgb: 0x76B9ED) : accent == NSColor(rgb: 0x0067C0) ? NSColor(rgb: 0x0078D7) : accent
    }

    func title(_ state: TaskbarButton.State, scale: CGFloat, isDark: Bool) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12 * scale), .foregroundColor: NSColor(white: isDark ? 1 : 0, alpha: 1)]
    }

    func badge(_ text: String, height: CGFloat) -> NSImage { badge(text, height: height, color: Self.accent(isDark: false), ink: .white) }
    var badgeIsLow: Bool { true }

    func view(of part: Taskbar.Part, _ model: TaskbarPartModel) -> AnyView { AnyView(Windows10Part(model: model)) }
    func startMenu(_ model: StartModel) -> AnyView { AnyView(Windows10Start(model: model)) }
    var startShape: StartShape { Windows10Start.shape }
    func calendar() -> AnyView { AnyView(Windows10Calendar()) }
    func status(_ part: Taskbar.Part) -> AnyView { AnyView(Windows10Flyout(part: part)) }
    var isSquare: Bool { true }
    func panel(_ content: AnyView) -> AnyView { AnyView(content.modifier(AcrylicPanel(tint: AcrylicTint.tenMenu, radius: 0))) }
}

private struct Windows10Part: View {
    @ObservedObject var model: TaskbarPartModel
    @ObservedObject private var typing = StartTyping.shared
    @Environment(\.colorScheme) private var scheme
    private var scale: CGFloat { model.scale }
    private var isDark: Bool { scheme == .dark }
    private var isLit: Bool { model.isHovered || model.keepsLight }
    private var isField: Bool { model.part == .search && !model.isCompact }
    private var ink: Color { isDark ? .white : .black }

    var body: some View {
        content
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isField {
                    (isDark ? Color(rgb: isLit ? 0x3D3D3D : 0x333333) : Color(rgb: isLit ? 0xFAFAFA : 0xFFFFFF))
                        .overlay { Rectangle().strokeBorder(Color(rgb: isDark ? (isLit ? 0x6E6E6E : 0x4A4A4A) : (isLit ? 0x8A8A8A : 0xCCCCCC)), lineWidth: 1) }
                } else {
                    Color.white.opacity(Windows10.lift(isDark: isDark, isActive: false, isHovered: isLit, isPressed: model.isPressed))
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch model.part {
        case .start:
            TaskbarLogo.windows10.view(side: 16 * scale, color: isLit ? Color(nsColor: Windows10.accent(isDark: isDark)) : ink)
        case .search:
            HStack(spacing: 12 * scale) {
                WinGlyph(kind: .search, isSquare: true, size: 16 * scale, weight: 1.1)
                if !model.isCompact {
                    HStack(spacing: 1) {
                        if typing.text.isEmpty { Text("Type here to search").foregroundStyle(ink.opacity(isDark ? 0.75 : 0.83)) } else {
                            Text(typing.text).truncationMode(.head)
                            ink.frame(width: 1, height: 17 * scale)
                        }
                    }
                    .font(.system(size: 15 * scale)).lineLimit(1)
                    .onAppear { typing.boxes += 1 }.onDisappear { typing.boxes -= 1 }
                    Spacer(minLength: 0)
                }
            }
            .padding(.leading, model.isCompact ? 0 : 12 * scale)
        case .overflow:
            WinGlyph(kind: .chevronRight, isSquare: true, size: 12 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if model.hides.isRunning {
                        Color(nsColor: Windows10.accent(isDark: isDark)).frame(height: 2 * scale).padding(.horizontal, model.hides.isActive ? 0 : 4 * scale)
                    }
                }
        case .tray: WinGlyph(kind: model.isOpen ? .chevronDown : .chevronUp, isSquare: true, size: 16 * scale)
        case .battery: TrayStatusView(items: [.battery], isSquare: true, scale: scale)
        case .network: TrayStatusView(items: [.network], isSquare: true, scale: scale)
        case .volume: TrayStatusView(items: [.volume], isSquare: true, scale: scale)
        case .clock: TrayClockView(font: Windows10.clockFont(scale), alignment: .center, spacing: 3 * scale)
        case .notifications: WinGlyph(kind: .bubble, isSquare: true, size: 16 * scale).offset(x: -3 * scale)
        case .showDesktop: Color.clear.overlay(alignment: .leading) { ink.opacity(0.3).frame(width: 1) }
        case .status: EmptyView()
        }
    }
}
