import AppKit
import SwiftUI

/// One widget in the bar. It moves, fades and darkens under a click exactly like
/// the icons next to it. The bar itself handles the mouse.
final class WidgetHost: NSView {
    private let shade = NSView()

    init(_ widget: DockWidget) {
        super.init(frame: .zero)
        wantsLayer = true
        let host = NSHostingView(rootView: WidgetTile(widget: widget))
        host.sizingOptions = []
        shade.wantsLayer = true
        shade.layer?.backgroundColor = .black
        shade.layer?.cornerCurve = .continuous
        shade.layer?.opacity = 0
        for view in [host, shade] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        subviews.first?.frame = bounds
        let side = IconGrid.plate(in: bounds.width, scale: window?.backingScaleFactor ?? 2)
        shade.frame = bounds.insetBy(dx: (bounds.width - side) / 2, dy: (bounds.height - side) / 2)
        shade.layer?.cornerRadius = side * IconGrid.roundness
    }

    /// The size changes at once and only the place is animated: drawing a widget anew in
    /// every size on the way would cost far more than it shows.
    func move(to frame: CGRect, animated: Bool) {
        let isNew = self.frame.isEmpty
        let frame = superview?.backingAlignedRect(frame, options: .alignAllEdgesNearest) ?? frame
        if frame.size != self.frame.size { setFrameSize(frame.size) }
        if isNew { alphaValue = 0 }
        NSAnimationContext.runAnimationGroup {
            // Also without an animation, to end one that is still running.
            $0.duration = animated ? 0.2 : 0
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if isNew { setFrameOrigin(frame.origin) } else { animator().setFrameOrigin(frame.origin) }
            animator().alphaValue = 1
        }
    }

    /// Like `TileLayer.isPressed`.
    var isPressed = false {
        didSet {
            guard isPressed != oldValue, let layer = shade.layer else { return }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
            fade.duration = isPressed ? 0.04 : 0.14
            layer.opacity = isPressed ? 0.42 : 0
            layer.add(fade, forKey: "press")
        }
    }
}
