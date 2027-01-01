import AppKit

/// What lies behind and beside an app's icon in a taskbar: plate, running mark, title.
/// The icon itself, with its badge and bounce, is the same `TileLayer` as in the Dock.
final class TaskbarButton: CALayer {
    struct State: Hashable {
        var isRunning = false
        var isActive = false
        var isHovered = false
        var isPressed = false
        var isTitled = false
    }

    struct Mark: Equatable {
        /// In the button, y upwards.
        var frame: CGRect
        var radius: CGFloat = 0
        var color: NSColor
    }

    private let plate = CALayer(), mark = CALayer(), title = CALayer()
    private var shown: (text: String, width: CGFloat, look: Int)?

    override init() {
        super.init()
        for layer in [plate, mark, title] { addSublayer(layer) }
        mark.opacity = 0
        title.contentsGravity = .left
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// Inside the caller's transaction, whose duration is the fade.
    func show(plate picture: CGImage?, mark new: Mark?, scale: CGFloat) {
        plate.frame = bounds
        plate.contentsScale = scale
        plate.contents = picture
        guard let new else { mark.opacity = 0; return }
        if mark.opacity == 0 {
            // It grows from its middle, not from wherever it was last.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            mark.frame = new.frame.insetBy(dx: new.frame.width / 2 - new.frame.height / 2, dy: 0)
            CATransaction.commit()
        }
        // Also where the caller wants everything else to change at once.
        let resizes = CATransaction.disableActions() && mark.opacity == 1 && mark.bounds.size != new.frame.size
        MarkMotion.run(resizes: resizes) {
            mark.frame = new.frame
            mark.cornerRadius = new.radius
            mark.backgroundColor = new.color.cgColor
        }
        mark.opacity = 1
    }

    func stopFading() { plate.removeAnimation(forKey: "contents") }

    /// - left: where the title starts. nil for a button without one.
    func show(title text: String, from left: CGFloat?, to right: CGFloat, attributes: [NSAttributedString.Key: Any], look: Int, scale: CGFloat) {
        CATransaction.begin()
        defer { CATransaction.commit() }
        CATransaction.setDisableActions(true)
        guard let left, right - left > 8 else { title.isHidden = true; shown = nil; return }
        title.isHidden = false
        let width = right - left
        title.frame = CGRect(x: left, y: 0, width: width, height: bounds.height)
        guard shown?.text != text || shown?.width != width || shown?.look != look || title.contentsScale != scale else { return }
        shown = (text, width, look)
        title.contentsScale = scale
        title.contents = Self.picture(of: text, size: title.bounds.size, attributes: attributes, scale: scale)
    }

    /// One line, cut with an ellipsis, in the middle of the button's height.
    private static func picture(of text: String, size: CGSize, attributes: [NSAttributedString.Key: Any], scale: CGFloat) -> CGImage? {
        var attributes = attributes
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        // Next to the icon whatever language the title is in.
        style.alignment = .left
        attributes[.paragraphStyle] = style
        let string = NSAttributedString(string: text.replacingOccurrences(of: "\n", with: " "), attributes: attributes)
        let font = attributes[.font] as? NSFont ?? .systemFont(ofSize: 12)
        let height = ceil(font.ascender - font.descender + font.leading)
        return TaskbarDrawing.picture(size: size, scale: scale, appearance: nil) { rect in
            // The letters' middle, not the line's, sits in the middle of the button.
            let base = rect.midY - font.capHeight / 2 + font.descender
            string.draw(with: CGRect(x: 0, y: base, width: rect.width, height: height),
                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }
}

enum TaskbarDrawing {
    static func picture(size: CGSize, scale: CGFloat, appearance: NSAppearance?, _ draw: (CGRect) -> Void) -> CGImage? {
        let wide = Int((size.width * scale).rounded()), high = Int((size.height * scale).rounded())
        guard wide > 0, high > 0, let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { return nil }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let rect = CGRect(origin: .zero, size: size)
        if let appearance { appearance.performAsCurrentDrawingAppearance { draw(rect) } } else { draw(rect) }
        return bitmap.cgImage
    }
}

extension NSColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }
}
