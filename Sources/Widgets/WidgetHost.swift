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
        let side = look.form == .tall ? bounds.width : bounds.height
        veil.frame = isFree ? Self.plate(widget, look.form, in: bounds) : bounds
        veil.layer?.cornerRadius = side * (isFree ? CardSize.plateRadius : look.hasTiles ? CardSize.tileRadius : CardSize.radius)
        // Behind words that stand free, as behind an icon. A tile covers what is behind it.
        if isFree != (subviews.first === veil) { addSubview(veil, positioned: isFree ? .below : .above, relativeTo: host) }
    }

    /// It stands in the bar's glass without a tile of its own.
    private var isFree: Bool { !look.hasTiles && !look.isFlat }

    /// The plate under the pointer: as high as the one behind an icon, and as far around what
    /// one sees. That can be wider than the card, which only keeps the neighbours apart.
    static func plate(_ widget: DockWidget, _ form: CardForm, in bounds: CGRect) -> CGRect {
        let side = form == .tall ? bounds.width : bounds.height, high = side * (CardSize.plate - 1) / 2, margin = side * (CardSize.plate - CardText.picture) / 2
        // The ring is a little wider than its card.
        let along = margin + (widget == .activity ? max(0, side * CardText.picture - (form == .tall ? bounds.height : bounds.width)) / 2 : 0)
        return form == .tall ? bounds.insetBy(dx: -high, dy: -along) : bounds.insetBy(dx: -along, dy: -high)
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
        let opacity: Float
        if isFree {
            // The same as behind an icon. See `BarView.paintPlate`.
            opacity = (isLit || isPressed) && widget != .controls && widget != .shortcuts ? 1 : 0
            if opacity > 0 {
                let (gray, alpha): (CGFloat, CGFloat) = look.isClear ? (0.45, isPressed ? 0.5 : 0.34) : isDark ? (1, isPressed ? 0.2 : 0.12) : (0, isPressed ? 0.17 : 0.1)
                layer.backgroundColor = CGColor(gray: gray, alpha: alpha)
                layer.borderColor = look.isClear ? CGColor(gray: 1, alpha: 0.35) : isDark ? CGColor(gray: 1, alpha: 0.16) : CGColor(gray: 0, alpha: 0.05)
            }
            layer.borderWidth = 0.5
        } else {
            opacity = isPressed ? 0.22 : isLit ? (isDark ? 0.09 : 0.06) : 0
            if opacity > 0 { layer.backgroundColor = CGColor(gray: isDark && !isPressed ? 1 : 0, alpha: 1) }
            layer.borderWidth = 0
        }
        // Comes at once and leaves softly.
        if opacity < layer.opacity {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = layer.opacity
            fade.duration = 0.1
            layer.add(fade, forKey: "shade")
        } else { layer.removeAnimation(forKey: "shade") }
        layer.opacity = opacity
    }
}
