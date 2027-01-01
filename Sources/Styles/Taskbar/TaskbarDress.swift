import AppKit

/// Dresses a bar as a taskbar: its surface, and Start, the clock and the buttons behind the icons.
final class TaskbarDress: BarDress {
    private let taskbar: Taskbar
    init(_ taskbar: Taskbar) { self.taskbar = taskbar }

    override func makeSurface() -> BarSurface { TaskbarSurface(taskbar.theme) }
    override func makeTaskbar(in bar: BarView?) -> TaskbarView? { TaskbarView(taskbar, in: bar) }

    /// The button behind an app has its mark. Lines are drawn as on the Mac.
    override func paintMark(_ layer: TileLayer, _ spot: TileSpot) -> Bool {
        guard spot.tile.isInteractive else { return false }
        layer.mark.backgroundColor = nil
        return true
    }

    override func badge(_ text: String, height: CGFloat) -> NSImage? {
        taskbar.theme.badge(text, height: height)
    }
    override var badgeIsLow: Bool { taskbar.theme.badgeIsLow }
}

/// Dense blur from edge to edge, with a line along the top.
private final class TaskbarSurface: NSView, BarSurface {
    private let theme: TaskbarTheme
    private let acrylic = AcrylicView()
    private let line = CALayer()

    init(_ theme: TaskbarTheme) {
        self.theme = theme
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(acrylic)
        let top = NSView()
        top.wantsLayer = true
        top.layer?.addSublayer(line)
        addSubview(top)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Not left to autoresizing: starting from an empty view, that never catches up.
    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        subviews.forEach { $0.frame = bounds }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        line.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        CATransaction.commit()
    }

    func show(_ look: SurfaceLook) {
        acrylic.show(theme.tint(isDark: look.isDark), radius: 0)
        line.backgroundColor = theme.hairline(isDark: look.isDark)?.cgColor
    }
}
