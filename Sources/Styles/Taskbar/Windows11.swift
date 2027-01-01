import SwiftUI

extension Taskbar {
    /// Every taskbar there is. One line per style.
    static let styles: [BarStyle.ID: BarStyle] = [
        .windows11: style(.windows11, "Windows 11", windows11),
        .windows10: style(.windows10, "Windows 10", windows10)
    ]

    static func style(_ id: BarStyle.ID, _ name: String, _ taskbar: Taskbar) -> BarStyle {
        BarStyle(id: id, name: name, extent: .wholeEdge, alignment: taskbar.centersApps ? .center : .leading, taskbar: taskbar,
                 metrics: taskbar.metrics, dress: { TaskbarDress(taskbar) }, options: [], marks: [.line, .none])
    }

    /// The look that goes with a style. Everything else about it is the style's own.
    static func look(_ id: BarStyle.ID) -> DockLook { DockLook(style: id, edgeGap: 0, mark: .line) }

    /// 48 high, buttons 44 apart, icons 24. Apple's icons fill 24 of a picture of 29.
    static let windows11 = Taskbar(height: 48, icon: 29, button: 44, inset: 10, centersApps: true, leading: [.start, .search],
                                   trailing: [.tray, .status, .clock, .showDesktop], theme: Windows11())
}

/// Measured from Windows 11 at 100 %, point for pixel.
struct Windows11: TaskbarTheme {
    var panelGap: CGFloat { 12 }
    var startGap: CGFloat { 12 }

    func tint(isDark: Bool) -> AcrylicTint { .mica(isDark: isDark) }
    func hairline(isDark: Bool) -> NSColor? { isDark ? NSColor(white: 1, alpha: 0.13) : NSColor(white: 0, alpha: 0.15) }

    fileprivate static func clockFont(_ scale: CGFloat) -> NSFont { .monospacedDigitSystemFont(ofSize: 12 * scale, weight: .regular) }

    func width(of part: Taskbar.Part, isCompact: Bool, scale: CGFloat) -> CGFloat {
        switch part {
        case .start, .overflow: 44 * scale
        // The box is 220 wide, 4 from Start and 2 from the first app.
        case .search: (isCompact ? 44 : 226) * scale
        case .tray: 32 * scale
        case .status: (TrayStatusView.hasBattery ? 92 : 60) * scale
        // The time, and behind it the bell.
        case .clock: TrayClock.width(font: Self.clockFont(scale), showsDate: true) + 42 * scale
        case .showDesktop: 12 * scale
        case .battery, .network, .volume, .notifications: 0
        }
    }

    func drawButton(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool) {
        let fill = Fluent.plate(isDark: isDark, isActive: state.isActive, isHovered: state.isHovered, isPressed: state.isPressed)
        guard fill > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        let plate = rect.insetBy(dx: 2 * scale, dy: 4 * scale), radius = 4 * scale
        NSColor(white: 1, alpha: fill).setFill()
        NSBezierPath(roundedRect: plate, xRadius: radius, yRadius: radius).fill()
        context.saveGState()
        context.addPath(CGPath(roundedRect: plate.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius - 0.5, cornerHeight: radius - 0.5, transform: nil))
        context.setLineWidth(1)
        context.replacePathWithStrokedPath()
        context.clip()
        let stops = Fluent.rim(isDark: isDark).reversed()
        NSGradient(colors: stops.map { NSColor($0.color) }, atLocations: stops.map { 1 - $0.location }, colorSpace: .sRGB)?.draw(in: plate, angle: 90)
        context.restoreGState()
    }

    func mark(_ state: TaskbarButton.State, in rect: CGRect, scale: CGFloat, isDark: Bool) -> TaskbarButton.Mark {
        let size = CGSize(width: (state.isActive ? 16 : 6) * scale, height: 3 * scale)
        return .init(frame: CGRect(x: rect.midX - size.width / 2, y: rect.minY + 4 * scale, width: size.width, height: size.height), radius: size.height / 2,
                     color: state.isActive ? WinAccent.fill(isDark: isDark) : NSColor(white: isDark ? 1 : 0, alpha: isDark ? 0.545 : 0.447))
    }

    func title(_ state: TaskbarButton.State, scale: CGFloat, isDark: Bool) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12 * scale), .foregroundColor: NSColor(white: isDark ? 1 : 0, alpha: isDark ? 1 : 0.894)]
    }

    func badge(_ text: String, height: CGFloat) -> NSImage { badge(text, height: height, color: NSColor(rgb: 0xC4314B), ink: .white) }

    func view(of part: Taskbar.Part, _ model: TaskbarPartModel) -> AnyView { AnyView(Windows11Part(model: model)) }
    func startMenu(_ model: StartModel) -> AnyView { AnyView(Windows11Start(model: model)) }
    var startShape: StartShape { Windows11Start.shape }
    func calendar() -> AnyView { AnyView(Windows11Calendar()) }
    func status(_ part: Taskbar.Part) -> AnyView { AnyView(Windows11QuickSettings()) }
    func panel(_ content: AnyView) -> AnyView { AnyView(content.modifier(AcrylicPanel(tint: AcrylicTint.flyout, radius: 8))) }
}

private struct Windows11Part: View {
    @ObservedObject var model: TaskbarPartModel
    @Environment(\.colorScheme) private var scheme

    private var scale: CGFloat { model.scale }
    private var isDark: Bool { scheme == .dark }
    private var fluent: Fluent { Fluent(isDark: isDark) }
    private var isLit: Bool { model.isHovered || model.keepsLight }

    var body: some View {
        content
            .foregroundStyle(fluent.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { plate }
    }

    @ViewBuilder private var content: some View {
        switch model.part {
        case .start: (isDark ? TaskbarLogo.windows11Dark : .windows11).view(side: 24 * scale, color: .accentColor).scaleEffect(model.isPressed ? 0.86 : 1)
        case .search:
            if model.isCompact { WinGlyph(kind: .search, size: 20 * scale, weight: 1.3) } else {
                HStack(spacing: 10 * scale) {
                    WinGlyph(kind: .search, size: 16 * scale, weight: 1.5)
                    Text("Search").font(.system(size: 14 * scale)).foregroundStyle(fluent.textSecondary).offset(y: -0.5 * scale)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 15 * scale)
            }
        case .overflow:
            HStack(spacing: 4 * scale) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 2.6 * scale, height: 2.6 * scale) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if model.hides.isRunning {
                        Capsule().fill(model.hides.isActive ? AnyShapeStyle(Color(nsColor: WinAccent.fill(isDark: isDark))) : AnyShapeStyle(Color(white: isDark ? 1 : 0).opacity(isDark ? 0.545 : 0.447)))
                            .frame(width: (model.hides.isActive ? 16 : 6) * scale, height: 3 * scale).padding(.bottom, 4 * scale)
                    }
                }
        case .tray: WinGlyph(kind: model.isOpen ? .chevronDown : .chevronUp, size: 16 * scale, weight: 1.1)
        case .status: TrayStatusView(scale: scale)
        case .clock:
            HStack(spacing: 11 * scale) {
                TrayClockView(font: Windows11.clockFont(scale), spacing: 1.5 * scale)
                WinGlyph(kind: .bell, size: 16 * scale)
            }
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 7 * scale)
        case .showDesktop: Rectangle().fill(fluent.textTertiary.opacity(model.isHovered || model.isPressed ? 1 : 0)).frame(width: 1, height: 16 * scale)
        case .battery, .network, .volume, .notifications: EmptyView()
        }
    }

    @ViewBuilder private var plate: some View {
        if model.part == .search, !model.isCompact {
            Capsule()
                .fill(model.isPressed ? fluent.controlPressed : isLit ? fluent.controlHover : fluent.control)
                .overlay { Capsule().strokeBorder(Fluent.rimStyle(isDark: isDark, strong: true), lineWidth: 1) }
                .padding(.leading, 4 * scale).padding(.trailing, 2 * scale).padding(.vertical, 8 * scale)
        } else if model.part != .showDesktop {
            let fill = Fluent.plate(isDark: isDark, isActive: false, isHovered: isLit, isPressed: model.isPressed)
            let shape = RoundedRectangle(cornerRadius: 4 * scale)
            shape.fill(Color.white.opacity(fill))
                .overlay { shape.strokeBorder(Fluent.rimStyle(isDark: isDark), lineWidth: 1).opacity(fill > 0 ? 1 : 0) }
                .padding(.horizontal, [.start, .search, .overflow].contains(model.part) ? 2 * scale : 0).padding(.vertical, 4 * scale)
        }
    }
}
