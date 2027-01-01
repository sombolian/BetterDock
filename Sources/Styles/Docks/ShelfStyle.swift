import AppKit

/// The Mac's Dock of 2007: icons stand on a sheet of glass seen at an angle, and
/// are mirrored in it. On the sides of the screen it was a flat dark strip.
enum ShelfStyle {
    static let look = DockLook(style: .shelf, edgeGap: 0, hover: .lift)

    static let style = BarStyle(id: .shelf, name: "Mac 2007", metrics: { icon in
        BarMetrics(icon: icon, pitch: icon * 1.1, thickness: (icon * 1.3).rounded(), padding: icon * 0.62,
                   separatorSlot: icon * 0.56, spacerSlot: icon * 0.6, edgeGap: 0,
                   separatorLength: icon * 0.8, markSize: (icon * 0.1).rounded(), markInset: icon * 0.05,
                   activeMarkLength: (icon * 0.1).rounded(), plate: icon, plateRadius: icon * 0.2, rise: icon * 0.05)
    }, dress: { ShelfDress() }, options: [], marks: [.dot, .none])
}

/// The sheet's measures, for the surface and for everything standing on it.
struct ShelfShape {
    /// Height of the sheet on screen, and of the thick front edge below it.
    let depth: CGFloat, lip: CGFloat
    /// How much shorter the back is than the front, on each side.
    let slant: CGFloat

    init(icon: CGFloat) {
        depth = (icon * 0.56).rounded()
        lip = max(2, (icon * 0.055).rounded())
        slant = depth * 0.72
    }

    /// The sheet without its front edge.
    func sheet(_ width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: 0, y: lip), CGPoint(x: slant, y: depth), CGPoint(x: width - slant, y: depth), CGPoint(x: width, y: lip)])
        path.closeSubpath()
        return path
    }

    func whole(_ width: CGFloat) -> CGPath {
        let path = CGMutablePath(), round = lip * 0.7
        path.move(to: CGPoint(x: 0, y: lip))
        path.addLine(to: CGPoint(x: slant, y: depth))
        path.addLine(to: CGPoint(x: width - slant, y: depth))
        path.addLine(to: CGPoint(x: width, y: lip))
        path.addArc(tangent1End: CGPoint(x: width, y: 0), tangent2End: CGPoint(x: width / 2, y: 0), radius: round)
        path.addArc(tangent1End: CGPoint(x: 0, y: 0), tangent2End: CGPoint(x: 0, y: lip), radius: round)
        path.closeSubpath()
        return path
    }

    /// Where a line that runs from the front to the back passes at a height.
    /// All of them meet far behind the sheet.
    func across(_ x: CGFloat, at y: CGFloat, width: CGFloat) -> CGFloat {
        let middle = width / 2, share = max(0, min(1, (y - lip) / (depth - lip)))
        return middle + (x - middle) * (1 - share * 2 * slant / max(width, 1))
    }
}

private final class ShelfSurface: NSView, BarSurface {
    private let blur = NSVisualEffectView()
    private let sheet = CAGradientLayer()
    private let sheen = CAGradientLayer()
    private let lip = CAGradientLayer()
    private let edge = CALayer()
    private let back = CALayer()
    private let art = NSView()
    private var look: SurfaceLook?
    private var drawn: (CGSize, SurfaceLook)?
    /// The shape cut out of the blur. Only another icon size needs another one.
    private var cut: (key: String, mask: NSImage)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        blur.blendingMode = .behindWindow
        blur.state = .active
        art.wantsLayer = true
        addSubview(blur)
        addSubview(art)
        for layer in [sheet, sheen, lip, edge, back] {
            // Everything follows the bar's own frame, which is animated already.
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "colors": NSNull(), "backgroundColor": NSNull(), "path": NSNull()]
            art.layer?.addSublayer(layer)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ look: SurfaceLook) {
        guard look != self.look else { return }
        self.look = look
        build()
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        build()
    }

    private func build() {
        guard let look, bounds.width > 1, bounds.height > 1, drawn?.0 != bounds.size || drawn?.1 != look else { return }
        drawn = (bounds.size, look)
        blur.frame = bounds
        art.frame = bounds
        blur.material = look.isDark ? .hudWindow : .underWindowBackground
        if look.edge.isHorizontal { buildSheet(look) } else { buildStrip(look) }
    }

    private func buildSheet(_ look: SurfaceLook) {
        let shape = ShelfShape(icon: look.icon), width = bounds.width, whole = shape.whole(width)
        art.layer?.cornerRadius = 0
        art.layer?.borderWidth = 0
        art.layer?.backgroundColor = nil
        [sheet, sheen, lip, edge, back].forEach { $0.isHidden = false }
        // The blur can only be cut out with a picture. Stretching keeps the slanted ends.
        blur.maskImage = mask("sheet \(look.icon) \(bounds.height)") { Self.mask(shape, height: bounds.height) }

        func gray(_ value: CGFloat, _ alpha: CGFloat) -> CGColor { CGColor(gray: value, alpha: alpha) }
        sheet.frame = CGRect(x: 0, y: 0, width: width, height: shape.depth)
        sheet.colors = look.isDark ? [gray(0.36, 0.62), gray(0.16, 0.6), gray(0.05, 0.62)] : [gray(0.96, 0.62), gray(0.84, 0.5), gray(0.6, 0.46)]
        sheet.locations = [0, 0.55, 1]
        sheet.startPoint = .zero
        sheet.endPoint = CGPoint(x: 0, y: 1)
        let cut = CAShapeLayer()
        cut.path = shape.sheet(width)
        sheet.mask = cut

        // Light falls on the middle of the sheet and fades towards its ends.
        sheen.frame = sheet.frame
        sheen.startPoint = .zero
        sheen.endPoint = CGPoint(x: 1, y: 0)
        sheen.colors = [gray(1, 0), gray(1, look.isDark ? 0.09 : 0.26), gray(1, 0)]
        let cut2 = CAShapeLayer()
        cut2.path = cut.path
        sheen.mask = cut2

        lip.frame = CGRect(x: 0, y: 0, width: width, height: shape.lip)
        lip.colors = look.isDark ? [gray(0.12, 0.95), gray(0.42, 0.9)] : [gray(0.56, 0.95), gray(0.86, 0.95)]
        lip.startPoint = .zero
        lip.endPoint = CGPoint(x: 0, y: 1)
        lip.cornerRadius = shape.lip * 0.7
        lip.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        lip.masksToBounds = true

        edge.frame = CGRect(x: 0, y: shape.lip - 0.5, width: width, height: 1)
        edge.backgroundColor = gray(1, look.isDark ? 0.62 : 0.95)
        back.frame = CGRect(x: shape.slant, y: shape.depth - 0.5, width: width - shape.slant * 2, height: 0.5)
        back.backgroundColor = gray(1, look.isDark ? 0.22 : 0.6)

        art.layer?.shadowPath = whole
        art.layer?.shadowOpacity = 0.35
        art.layer?.shadowRadius = 5
        art.layer?.shadowOffset = CGSize(width: 0, height: -1)
    }

    /// On the sides: dark, flat, rounded towards the windows, with a thin rim.
    private func buildStrip(_ look: SurfaceLook) {
        [sheet, sheen, lip, edge, back].forEach { $0.isHidden = true }
        guard let layer = art.layer else { return }
        let radius = (look.icon * 0.16).rounded()
        blur.material = .hudWindow
        blur.maskImage = mask("strip \(radius)") { Self.roundedMask(radius) }
        layer.shadowOpacity = 0
        layer.backgroundColor = CGColor(gray: 0, alpha: look.isDark ? 0.42 : 0.28)
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = CGColor(gray: 1, alpha: 0.34)
    }

    private func mask(_ key: String, _ draw: () -> NSImage) -> NSImage {
        if let cut, cut.key == key { return cut.mask }
        let mask = draw()
        cut = (key, mask)
        return mask
    }

    private static func mask(_ shape: ShelfShape, height: CGFloat) -> NSImage {
        let end = shape.slant + 2, width = end * 2 + 2
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(cgPath: shape.whole(width)).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: 0, left: end, bottom: 0, right: end)
        image.resizingMode = .stretch
        return image
    }

    private static func roundedMask(_ radius: CGFloat) -> NSImage {
        let side = radius * 2 + 2
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(cgPath: CGPath.continuousRect(rect, radius: radius)).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

private final class ShelfDress: BarDress {
    override func makeSurface() -> BarSurface { ShelfSurface() }

    /// Icons have an empty margin. What is mirrored is what can be seen.
    private static let margin: CGFloat = 0.095

    override func finish(_ layer: TileLayer, _ spot: TileSpot) {
        guard spot.edge.isHorizontal, spot.tile.isInteractive, let picture = spot.look.picture else { layer.mirror = nil; return }
        let mirror = layer.mirror ?? {
            let made = CALayer(), fade = CAGradientLayer()
            made.contentsGravity = .resizeAspect
            fade.startPoint = CGPoint(x: 0, y: 0)
            fade.endPoint = CGPoint(x: 0, y: 1)
            made.mask = fade
            layer.mirror = made
            return made
        }()
        let shape = ShelfShape(icon: spot.metrics.icon)
        let icon = spot.slot.icon.offsetBy(dx: -spot.slot.frame.minX, dy: -spot.slot.frame.minY)
        let floor = icon.minY + icon.height * Self.margin
        // The part of the reflection that still lies on the sheet, above its front edge.
        let shown = max(0, floor - shape.lip) / icon.height
        mirror.contents = picture
        mirror.contentsScale = spot.look.scale
        // The picture's lowest strip, upside down.
        mirror.contentsRect = CGRect(x: 0, y: 1 - Self.margin, width: 1, height: -min(shown, 1 - Self.margin))
        mirror.contentsGravity = .resize
        mirror.bounds = CGRect(x: 0, y: 0, width: icon.width, height: floor - shape.lip)
        mirror.position = CGPoint(x: icon.midX, y: shape.lip + (floor - shape.lip) / 2)
        mirror.opacity = 1
        guard let fade = mirror.mask as? CAGradientLayer else { return }
        fade.frame = mirror.bounds
        fade.colors = [CGColor(gray: 0, alpha: 0.1), CGColor(gray: 0, alpha: 0.5)]
    }

    override func paintMark(_ layer: TileLayer, _ spot: TileSpot) -> Bool {
        let mark = layer.mark
        mark.shadowOpacity = 0
        mark.backgroundColor = nil
        mark.cornerRadius = 0
        mark.compositingFilter = nil
        if !spot.tile.isInteractive { paintLane(mark, spot); return true }
        mark.contents = Self.lamp
        // A lamp in the front edge, or at the side of the strip.
        let long = spot.metrics.icon * (spot.tile.isActive ? 0.5 : 0.36), flat = spot.metrics.icon * (spot.tile.isActive ? 0.22 : 0.17)
        let frame = spot.slot.frame, inset = ShelfShape(icon: spot.metrics.icon).lip * 0.55
        let place = switch spot.edge {
        case .bottom: CGRect(x: frame.midX - long / 2, y: frame.minY + inset - flat / 2, width: long, height: flat)
        case .left: CGRect(x: frame.minX + inset - flat / 2 + 2, y: frame.midY - long / 2, width: flat, height: long)
        case .right: CGRect(x: frame.maxX - inset - flat / 2 - 2, y: frame.midY - long / 2, width: flat, height: long)
        }
        let stays = hypot(mark.frame.midX - place.midX, mark.frame.midY - place.midY) < 1.5
        MarkMotion.run(resizes: stays && !mark.isHidden && mark.bounds.size != place.size) { mark.frame = place }
        return true
    }

    /// The separator: a dashed lane that runs to the back of the sheet.
    private func paintLane(_ mark: CALayer, _ spot: TileSpot) {
        let lane = mark.sublayers?.first as? CAShapeLayer ?? {
            let made = CAShapeLayer()
            mark.addSublayer(made)
            return made
        }()
        let frame = spot.slot.frame, icon = spot.metrics.icon
        mark.frame = frame
        lane.frame = mark.bounds
        lane.fillColor = CGColor(gray: 1, alpha: spot.look.isDark ? 0.42 : 0.85)
        let path = CGMutablePath()
        guard spot.edge.isHorizontal else {
            lane.fillColor = CGColor(gray: 1, alpha: 0.4)
            let dash = icon * 0.14, y = mark.bounds.midY
            for index in 0..<4 { path.addRect(CGRect(x: mark.bounds.midX + (CGFloat(index) - 2) * dash * 1.7 + dash * 0.35, y: y - 1, width: dash, height: 2)) }
            lane.path = path
            return
        }
        let shape = ShelfShape(icon: icon), width = spot.bar.width
        let from = shape.lip + 2, height = shape.depth - from - 1
        func x(_ side: CGFloat, _ y: CGFloat) -> CGFloat { shape.across(frame.midX - spot.bar.minX + side, at: y, width: width) + spot.bar.minX - frame.minX }
        // Dashes get shorter and thinner the further back they lie.
        for (start, end) in [(0.0, 0.3), (0.44, 0.66), (0.77, 0.94)] as [(CGFloat, CGFloat)] {
            let low = from + height * start, high = from + height * end
            let near = icon * 0.03 * (1.25 - start * 0.5), far = icon * 0.03 * (1.25 - end * 0.5)
            path.addLines(between: [CGPoint(x: x(-near, low), y: low), CGPoint(x: x(-far, high), y: high), CGPoint(x: x(far, high), y: high), CGPoint(x: x(near, low), y: low)])
            path.closeSubpath()
        }
        lane.path = path
    }

    private static let lamp: CGImage? = {
        let size = CGSize(width: 120, height: 56)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func glow(_ stops: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)], scale: CGFloat) {
            let colors = stops.map { CGColor(srgbRed: $0.1, green: $0.2, blue: $0.3, alpha: $0.4) } as CFArray
            guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: stops.map(\.0)) else { return }
            context.saveGState()
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale * size.height / size.width)
            context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: size.width / 2, options: [])
            context.restoreGState()
        }
        glow([(0, 0.45, 0.78, 1, 0.9), (0.45, 0.4, 0.74, 1, 0.42), (1, 0.4, 0.74, 1, 0)], scale: 1)
        glow([(0, 1, 1, 1, 1), (0.5, 0.93, 0.98, 1, 0.95), (1, 0.8, 0.94, 1, 0)], scale: 0.5)
        return context.makeImage()
    }()

    /// Glossy, with a white rim and a shadow.
    override func badge(_ text: String, height: CGFloat) -> NSImage? {
        let flat = TileLayer.badgeImage(text, height: height)
        let rim = max(1, height * 0.09), size = NSSize(width: flat.size.width + rim * 2, height: height + rim * 2)
        return NSImage(size: size, flipped: false) { rect in
            let body = rect.insetBy(dx: rim, dy: rim)
            NSGraphicsContext.current?.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
            shadow.shadowBlurRadius = rim
            shadow.shadowOffset = NSSize(width: 0, height: -rim * 0.4)
            shadow.set()
            NSColor.white.setFill()
            NSBezierPath(roundedRect: body.insetBy(dx: -rim * 0.7, dy: -rim * 0.7), xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            NSGraphicsContext.current?.restoreGraphicsState()
            flat.draw(in: body)
            let shine = NSBezierPath(roundedRect: CGRect(x: body.minX + height * 0.14, y: body.midY + height * 0.02, width: body.width - height * 0.28, height: height * 0.42),
                                     xRadius: height * 0.21, yRadius: height * 0.21)
            NSGradient(starting: NSColor(white: 1, alpha: 0.12), ending: NSColor(white: 1, alpha: 0.55))?.draw(in: shine, angle: 90)
            return true
        }
    }
}
