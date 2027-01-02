import AppKit
import SwiftUI

/// One widget's card in the bar. It moves, fades and darkens under a click like
/// the icons next to it. The bar itself handles the mouse.
final class WidgetHost: NSView {
    let widget: DockWidget
    private let touch = CardTouch()
    private let host: NSHostingView<AnyView>
    private let veil = NSView()
    private var look = CardLook()

    init(_ widget: DockWidget, look: CardLook = CardLook()) {
        self.widget = widget
        self.look = look
        host = NSHostingView(rootView: Self.content(widget, look, touch))
        super.init(frame: .zero)
        wantsLayer = true
        host.sizingOptions = []
        veil.wantsLayer = true
        veil.layer?.cornerCurve = .continuous
        veil.layer?.opacity = 0
        for view in [host, veil] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func content(_ widget: DockWidget, _ look: CardLook, _ touch: CardTouch) -> AnyView {
        AnyView(WidgetTile(widget: widget).environment(\.cardLook, look).environment(\.cardTouch, touch))
    }

    func wear(_ new: CardLook) {
        guard new != look else { return }
        look = new
        resizeSubviews(withOldSize: bounds.size)
        host.rootView = Self.content(widget, new, touch)
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        host.frame = bounds
        veil.frame = bounds
        veil.layer?.cornerRadius = (look.form == .tall ? bounds.width : bounds.height) * (look.hasTiles ? CardSize.tileRadius : CardSize.radius)
    }

    /// The size changes at once and only the place is animated: drawing a widget anew in
    /// every size on the way would cost far more than it shows.
    func move(to frame: CGRect, animated: Bool) {
        let isNew = self.frame.isEmpty
        let frame = superview?.backingAlignedRect(frame, options: .alignAllEdgesNearest) ?? frame
        if frame.size != self.frame.size { setFrameSize(frame.size) }
        if isNew { alphaValue = 0 }
        let opacity: CGFloat = isGhost ? 0 : 1
        NSAnimationContext.runAnimationGroup {
            // Also without an animation, to end one that is still running.
            $0.duration = animated ? 0.2 : 0
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            if isNew { setFrameOrigin(frame.origin) } else { animator().setFrameOrigin(frame.origin) }
            animator().alphaValue = opacity
        }
    }

    /// Something else stands for it at the moment. Its sources go on.
    var isGhost = false {
        didSet {
            guard isGhost != oldValue else { return }
            NSAnimationContext.runAnimationGroup {
                // It is there at once when it is needed again: the shape fades on top of it.
                $0.duration = isGhost ? 0.1 : 0
                animator().alphaValue = isGhost ? 0 : 1
            }
        }
    }

    // MARK: Pointer

    /// The button at a point of this view.
    func button(at point: CGPoint) -> CardAction? {
        let point = CGPoint(x: point.x, y: bounds.height - point.y)
        return buttons.first { $0.frame.contains(point) }?.action
    }

    var buttons: [CardButton] { CardButton.all(widget, look.form, look.style, in: bounds.size).filter { $0.action.name != nil } }

    func hover(_ action: CardAction?) { if touch.hovered != action { touch.hovered = action } }
    func press(_ action: CardAction?) { if touch.pressed != action { touch.pressed = action } }

    /// The pointer is on the card: at once, like the plate behind an icon.
    var isLit = false { didSet { if isLit != oldValue { shade() } } }
    /// Like `TileLayer.isPressed`.
    var isPressed = false { didSet { if isPressed != oldValue { shade() } } }

    private func shade() {
        guard let layer = veil.layer else { return }
        // Its keys light up by themselves, and there is nothing else on it.
        let isLit = isLit && widget != .controls && widget != .shortcuts
        let isDark = look.isClear || effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let (gray, opacity): (CGFloat, Float) = isPressed ? (0, 0.22) : isDark ? (1, isLit ? 0.09 : 0) : (0, isLit ? 0.06 : 0)
        // Comes at once and leaves softly.
        if opacity < layer.opacity {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = layer.opacity
            fade.duration = 0.1
            layer.add(fade, forKey: "shade")
        } else { layer.removeAnimation(forKey: "shade") }
        if opacity > 0 { layer.backgroundColor = CGColor(gray: gray, alpha: 1) }
        layer.opacity = opacity
    }
}
