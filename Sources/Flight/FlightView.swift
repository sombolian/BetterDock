import AppKit

/// Shows a flight in a view of its own.
final class FlightView: NSView {
    private let drawing: FlightDrawing

    /// - frame: the part of the screen this view covers.
    init(shape: FlightShape, picture: CGImage, covering frame: CGRect) {
        drawing = FlightDrawing(shape: shape, picture: picture, origin: frame.origin)
        super.init(frame: CGRect(origin: .zero, size: frame.size))
        layer = CALayer()
        wantsLayer = true
        layer?.addSublayer(drawing.layer)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ progress: CGFloat) { drawing.show(progress) }
}

/// Draws a window's picture in slices, each pulled into its place by the
/// graphics hardware. Moving it costs a few matrices per frame.
final class FlightDrawing {
    private static let side: CGFloat = 100

    let layer = CALayer()
    private let shape: FlightShape
    private let origin: CGPoint
    private let pictures = CALayer()
    private let shade = CALayer()
    private var slices: [CALayer] = []
    private var face: (layer: CALayer, small: CGImage, large: CGImage?)?

    init(shape: FlightShape, picture: CGImage, origin: CGPoint = .zero) {
        self.shape = shape
        self.origin = origin
        // As large as the window, and moved by the same kind of matrix as the picture.
        shade.anchorPoint = .zero
        shade.bounds = CGRect(origin: .zero, size: shape.window.size)
        shade.shadowOpacity = 0.35
        shade.shadowRadius = 22
        shade.shadowOffset = CGSize(width: 0, height: -14)
        shade.shadowPath = CGPath(roundedRect: shade.bounds, cornerWidth: min(12, shape.window.width / 2), cornerHeight: min(12, shape.window.height / 2), transform: nil)
        layer.addSublayer(shade)
        layer.addSublayer(pictures)
        for index in 0..<shape.slices {
            let slice = CALayer(), crop = shape.crop(index)
            slice.anchorPoint = .zero
            slice.bounds = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
            slice.contents = picture
            slice.contentsGravity = .resize
            slice.contentsRect = CGRect(x: crop.minX, y: 1 - crop.maxY, width: crop.width, height: crop.height)
            slice.minificationFilter = .trilinear
            // Smooth along the outside only. Between slices it would show as seams.
            slice.allowsEdgeAntialiasing = true
            slice.edgeAntialiasingMask = shape.slices == 1 ? [.layerLeftEdge, .layerRightEdge, .layerTopEdge, .layerBottomEdge]
                : shape.edge == .bottom ? [.layerLeftEdge, .layerRightEdge] : [.layerTopEdge, .layerBottomEdge]
            pictures.addSublayer(slice)
            slices.append(slice)
        }
        if shape.effect == .morph { prepareMorph() }
        show(0)
    }

    func show(_ progress: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        shade.opacity = Float(shape.shadow(at: progress))
        // Window and shadow fade as one. Apart, the shadow would show through the window and turn it grey.
        (shape.fadesWhole ? layer : pictures).opacity = Float(shape.opacity(at: progress))
        // In one piece the shadow comes along.
        if shape.slices == 1 || progress <= 0 {
            let place = shape.slices == 1 ? local(shape.corners(0, at: progress)) : local(FlightShape.outline(shape.window))
            let toSquare = CATransform3DMakeScale(Self.side / shape.window.width, Self.side / shape.window.height, 1)
            shade.transform = CATransform3DConcat(toSquare, Self.transform(to: place, side: Self.side))
        }
        if shape.effect == .morph { return show(shape.morph(at: progress)) }
        for (index, slice) in slices.enumerated() {
            var corners = local(shape.corners(index, at: progress))
            // Half a point under the next slice, so no gap can open between them.
            if index < slices.count - 1 {
                switch shape.edge {
                case .bottom: corners[2].y -= 0.5; corners[3].y -= 0.5
                case .left: corners[0].x -= 0.5; corners[3].x -= 0.5
                case .right: corners[1].x += 0.5; corners[2].x += 0.5
                }
            }
            slice.transform = Self.transform(to: corners, side: Self.side)
        }
    }

    private func local(_ points: [CGPoint]) -> [CGPoint] { points.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) } }

    // MARK: Morph

    private func prepareMorph() {
        slices[0].masksToBounds = true
        slices[0].cornerCurve = shape.icon.map { $0.roundness > 0.4 } == true ? .circular : .continuous
        guard let icon = shape.icon else { return }
        let layer = CALayer()
        layer.contents = icon.picture
        layer.minificationFilter = .trilinear
        layer.allowsEdgeAntialiasing = true
        pictures.addSublayer(layer)
        face = (layer, icon.picture, nil)
        // It is needed in about a tenth of a second. Until then the small one does.
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let large = icon.sharper() else { return }
            DispatchQueue.main.async { self?.face?.large = large }
        }
    }

    private func show(_ card: FlightShape.Card) {
        let slice = slices[0], frame = card.frame.offsetBy(dx: -origin.x, dy: -origin.y)
        slice.frame = frame
        slice.contentsRect = CGRect(x: card.crop.minX, y: 1 - card.crop.maxY, width: card.crop.width, height: card.crop.height)
        slice.cornerRadius = card.radius
        slice.opacity = Float(card.opacity)
        guard let face, let icon = shape.icon else { return }
        face.layer.frame = icon.frame(filling: frame)
        face.layer.opacity = Float(card.icon)
        // At its final size it is the tile's own picture, pixel for pixel.
        let picture = face.layer.frame.width > icon.frame.width * 1.05 ? face.large ?? face.small : face.small
        if face.layer.contents as! CGImage? !== picture { face.layer.contents = picture }
    }

    /// The perspective that carries a square of the given side to any four
    /// corners: top left, top right, bottom right, bottom left.
    static func transform(to c: [CGPoint], side: CGFloat) -> CATransform3D {
        let sx = c[0].x - c[1].x + c[2].x - c[3].x, sy = c[0].y - c[1].y + c[2].y - c[3].y
        let dx1 = c[1].x - c[2].x, dy1 = c[1].y - c[2].y, dx2 = c[3].x - c[2].x, dy2 = c[3].y - c[2].y
        let determinant = dx1 * dy2 - dx2 * dy1
        guard abs(determinant) > 1e-9 else { return CATransform3DMakeScale(0, 0, 1) }
        let g = (sx * dy2 - dx2 * sy) / determinant, h = (dx1 * sy - sx * dy1) / determinant
        let a = c[1].x - c[0].x + g * c[1].x, b = c[3].x - c[0].x + h * c[3].x
        let d = c[1].y - c[0].y + g * c[1].y, e = c[3].y - c[0].y + h * c[3].y
        // The layer's y points up, the picture's down: u = x / side, v = 1 - y / side.
        let s = 1 / side
        var t = CATransform3DIdentity
        (t.m11, t.m12, t.m14) = (a * s, d * s, g * s)
        (t.m21, t.m22, t.m24) = (-b * s, -e * s, -h * s)
        (t.m41, t.m42, t.m44) = (c[0].x + b, c[0].y + e, 1 + h)
        return t
    }
}

extension FlightShape {
    static func outline(_ rect: CGRect) -> [CGPoint] {
        [CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.minY)]
    }
}
