import AppKit

/// One tile's picture, badge, running mark or separator line.
final class TileLayer: CALayer {
    /// Everything that jumps when the app launches. The mark stays put.
    let body = CALayer()
    let picture = CALayer()
    let shade = CALayer()
    private let shadeMask = CALayer()
    private let badge = CALayer()
    /// The running mark or separator line. It lies next to this layer, not in it:
    /// the additive blend only reaches the glass from there.
    let mark = CALayer()
    /// A reflection. It moves the other way when the icon jumps or lifts.
    var mirror: CALayer? { didSet { oldValue?.removeFromSuperlayer(); if let mirror { insertSublayer(mirror, below: body) } } }
    private var place = CGRect.zero
    private(set) var lift = CGVector.zero
    private(set) var tileID: DockTile.ID = ""
    private var badgeText: String?

    override init() {
        super.init()
        for layer in [picture, shade] { body.addSublayer(layer) }
        picture.contentsGravity = .resizeAspect
        shadeMask.contentsGravity = .resizeAspect
        shade.backgroundColor = .black
        shade.opacity = 0
        shade.mask = shadeMask
        body.addSublayer(badge)
        addSublayer(body)
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    struct Look {
        var picture: CGImage?
        var isDark: Bool
        var mark = RunningMark.dot
        var badge: String?
        var scale: CGFloat
        /// Nobody knows what is behind it, so marks have to stand out from anything.
        var isClear = false
        var dress: BarDress?
    }

    /// - slot: in this layer's superlayer's coordinates.
    func show(_ tile: DockTile, slot: BarLayout.Slot, bar: CGRect = .zero, metrics: BarMetrics, edge: DockEdge, look: Look) {
        let spot = TileSpot(tile: tile, slot: slot, bar: bar, metrics: metrics, edge: edge, look: look)
        defer { look.dress?.finish(self, spot) }
        let isNew = tileID.isEmpty
        tileID = tile.id
        frame = slot.frame
        let icon = slot.icon.offsetBy(dx: -slot.frame.minX, dy: -slot.frame.minY)
        place = icon
        body.frame = icon.offsetBy(dx: lift.dx, dy: lift.dy)
        for layer in [picture, shade, shadeMask] {
            layer.frame = body.bounds
            layer.contentsScale = look.scale
        }
        picture.contents = look.picture
        shadeMask.contents = look.picture

        guard tile.kind == .separator || tile.kind == .line else {
            if look.mark == .none || !tile.isRunning { mark.isHidden = true } else {
                let appears = setMark { if look.dress?.paintMark(self, spot) == true { mark.isHidden = false } else { showMark(tile, metrics, edge, look) } }
                // A new icon fades in, and its mark with it.
                if appears, !isNew { MarkMotion.appear(mark) }
            }
            showBadge(look.badge, icon: icon.width, scale: look.scale, dress: look.dress, height: metrics.badge)
            return
        }
        badge.isHidden = true
        setMark {
            mark.isHidden = false
            if look.dress?.paintMark(self, spot) == true { return }
            let length = metrics.separatorLength
            mark.cornerRadius = 0
            mark.frame = edge.isHorizontal
                ? CGRect(origin: crisp(frame.midX, frame.midY - length / 2), size: CGSize(width: 1, height: length))
                : CGRect(origin: crisp(frame.midX - length / 2, frame.midY), size: CGSize(width: length, height: 1))
            paint(mark, look, bright: 0.255, dim: 0.16)
        }
    }

    /// A mark that can't be seen yet has no place, or the one from last time. It must not travel
    /// from there, so it gets its place at once.
    /// - Returns: whether it wasn't there before.
    @discardableResult private func setMark(_ paint: () -> Void) -> Bool {
        guard mark.isHidden || mark.bounds.isEmpty else { paint(); return false }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        paint()
        CATransaction.commit()
        return true
    }

    /// The blend is not public. Without it the marks are painted normally.
    static let addsLight: Any? = {
        let selector = NSSelectorFromString("filterWithType:")
        guard let filter = NSClassFromString("CAFilter") as? NSObject.Type, filter.responds(to: selector) else { return nil }
        return filter.perform(selector, with: "plusL")?.takeUnretainedValue()
    }()

    /// Apple adds light to the glass instead of painting on it.
    private func paint(_ layer: CALayer, _ look: Look, bright: CGFloat, dim: CGFloat) {
        // Seen on everything: a separator in the middle between black and white, a mark in white with a dark edge.
        let isMark = layer.cornerRadius > 0
        layer.shadowOpacity = look.isClear && isMark ? 0.55 : 0
        layer.borderWidth = look.isClear && isMark ? 0.5 : 0
        if look.isClear {
            layer.backgroundColor = isMark ? CGColor(gray: 1, alpha: 0.96) : CGColor(gray: 0.55, alpha: 0.8)
            layer.borderColor = CGColor(gray: 0, alpha: 0.6)
            layer.compositingFilter = nil
            layer.shadowOffset = .zero
            layer.shadowRadius = 1.5
            return
        }
        layer.backgroundColor = look.isDark ? CGColor(gray: 1, alpha: bright) : CGColor(gray: 0, alpha: dim)
        layer.compositingFilter = look.isDark ? Self.addsLight : nil
    }

    /// Whole pixels on screen, although tiles start anywhere between them.
    private func crisp(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x * 2).rounded() / 2, y: (y * 2).rounded() / 2) }

    private func showMark(_ tile: DockTile, _ metrics: BarMetrics, _ edge: DockEdge, _ look: Look) {
        let wasShown = !mark.isHidden && !mark.bounds.isEmpty
        mark.isHidden = false
        // A line is flatter than the dot and tells the app in front by its length.
        let isLine = look.mark == .line
        let height = isLine ? max(2, (metrics.markSize * 1.2).rounded() / 2) : metrics.markSize
        let length = tile.isActive ? (isLine ? (metrics.icon * 0.5).rounded() : metrics.activeMarkLength)
            : isLine ? (metrics.icon * 0.2).rounded() : metrics.markSize
        let size = edge.isHorizontal ? CGSize(width: length, height: height) : CGSize(width: height, height: length)
        let center = switch edge {
        case .bottom: CGPoint(x: frame.midX, y: frame.minY + metrics.markInset)
        case .left: CGPoint(x: frame.minX + metrics.markInset, y: frame.midY)
        case .right: CGPoint(x: frame.maxX - metrics.markInset, y: frame.midY)
        }
        // It says which app is in front, so it starts to change at once. On the way to another place it glides along with its icon.
        let stays = hypot(mark.frame.midX - center.x, mark.frame.midY - center.y) < 1.5
        CATransaction.begin()
        if stays { CATransaction.setDisableActions(true) }
        MarkMotion.run(resizes: stays && wasShown && mark.bounds.size != size) {
            mark.cornerRadius = height / 2
            mark.frame = CGRect(origin: crisp(center.x - size.width / 2, center.y - size.height / 2), size: size)
            paint(mark, look, bright: tile.isActive ? 0.72 : 0.5, dim: tile.isActive ? 0.7 : 0.5)
        }
        CATransaction.commit()
    }

    private func showBadge(_ text: String?, icon: CGFloat, scale: CGFloat, dress: BarDress?, height own: CGFloat? = nil) {
        badge.isHidden = text == nil
        guard let text else { badgeText = nil; return }
        let height = own ?? (icon * 0.4).rounded()
        if text != badgeText || badge.bounds.height != height || badge.contentsScale != scale {
            badgeText = text
            let image = dress?.badge(text, height: height) ?? Self.badgeImage(text, height: height)
            badge.contentsScale = scale
            badge.contents = image.layerContents(forContentsScale: scale)
            badge.bounds.size = image.size
        }
        badge.position = CGPoint(x: icon - badge.bounds.width / 2, y: dress?.badgeIsLow == true ? height / 2 : icon - height / 2)
    }

    static func badgeImage(_ text: String, height: CGFloat) -> NSImage {
        let label = text.count > 5 ? String(text.prefix(4)) + "…" : text
        let string = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: height * 0.53), .foregroundColor: NSColor.white])
        let size = string.size()
        let width = max(height, ceil(size.width + height * 0.4))
        return NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            NSColor(srgbRed: 0.92, green: 0.22, blue: 0.19, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: height / 2, yRadius: height / 2).fill()
            string.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return true
        }
    }

    override func removeFromSuperlayer() {
        super.removeFromSuperlayer()
        mark.removeFromSuperlayer()
    }

    override var opacity: Float { didSet { mark.opacity = opacity } }

    // MARK: Feedback

    /// Raises the icon a little, away from the screen's edge.
    func setLift(_ new: CGVector, duration: TimeInterval) {
        guard new != lift else { return }
        lift = new
        CATransaction.begin()
        if duration > 0 {
            CATransaction.setAnimationDuration(duration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else {
            CATransaction.setDisableActions(true)
            // It may still be on its way up.
            body.removeAnimation(forKey: "position")
            mirror?.removeAnimation(forKey: "transform")
        }
        body.position = CGPoint(x: place.midX + new.dx, y: place.midY + new.dy)
        mirror?.setAffineTransform(CGAffineTransform(translationX: -new.dx, y: -new.dy))
        CATransaction.commit()
    }

    var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(isPressed ? 0.04 : 0.14)
            shade.opacity = isPressed ? 0.42 : 0
            CATransaction.commit()
        }
    }

    /// Apple's launch bounce: up fast, down like a thrown ball, again and again.
    func bounce(toward edge: DockEdge, height: CGFloat, times: Float) {
        guard body.animation(forKey: "bounce") == nil else { return }
        let jump = CAKeyframeAnimation(keyPath: edge.isHorizontal ? "transform.translation.y" : "transform.translation.x")
        jump.values = [0, edge == .right ? -height : height, 0]
        jump.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.2, 0.6, 0.4, 1),
                                CAMediaTimingFunction(controlPoints: 0.6, 0, 0.8, 0.4)]
        jump.duration = 0.72
        jump.repeatCount = times
        body.add(jump, forKey: "bounce")
        guard let mirror, let dive = jump.mutableCopy() as? CAKeyframeAnimation else { return }
        dive.values = [0, edge == .right ? height : -height, 0]
        mirror.add(dive, forKey: "bounce")
    }

    /// Lets the current jump land instead of cutting it off in the air.
    func stopBouncing() {
        guard let jump = body.animation(forKey: "bounce") as? CAKeyframeAnimation, jump.repeatCount > 1,
              let landing = jump.mutableCopy() as? CAKeyframeAnimation else { return }
        let elapsed = body.convertTime(CACurrentMediaTime(), from: nil) - jump.beginTime
        landing.repeatCount = 1
        landing.timeOffset = 0
        landing.beginTime = body.convertTime(CACurrentMediaTime(), from: nil) - elapsed.truncatingRemainder(dividingBy: jump.duration)
        body.removeAnimation(forKey: "bounce")
        body.add(landing, forKey: "landing")
        guard let mirror, let dive = landing.mutableCopy() as? CAKeyframeAnimation else { return }
        dive.values = landing.values?.compactMap { ($0 as? CGFloat).map { -$0 } }
        mirror.removeAnimation(forKey: "bounce")
        mirror.add(dive, forKey: "landing")
    }
}
