import AppKit

/// Measures of one cell. The icon's canvas includes the margin every macOS icon has around it.
struct GridStyle: Equatable {
    var cell: CGSize
    var icon: CGFloat
    /// From the top of the cell to the icon's canvas and to the middle of the name.
    var iconTop: CGFloat
    var nameMiddle: CGFloat
    var nameSize: CGFloat = 13

    /// Measured from Apple's grid: 128 point cells, 80 point app icons, 13 point names.
    static let grid = GridStyle(cell: CGSize(width: 128, height: 128), icon: 100, iconTop: 1.5, nameMiddle: 110.5)
    /// For screens with less room than three rows of that.
    static let small = GridStyle(cell: CGSize(width: 104, height: 104), icon: 74, iconTop: 3, nameMiddle: 86)
    /// Apple's Apps window.
    static let apps = GridStyle(cell: CGSize(width: 118, height: 108), icon: 76, iconTop: 6, nameMiddle: 92)
    /// The Apps view in a smaller place, such as a Start menu.
    static let compact = GridStyle(cell: CGSize(width: 96, height: 88), icon: 56, iconTop: 6, nameMiddle: 73, nameSize: 12)

    func iconFrame(in cell: CGRect) -> CGRect {
        CGRect(x: cell.midX - icon / 2, y: cell.minY + iconTop, width: icon, height: icon)
    }
    /// Behind the icon and its name, for the cell with the focus.
    func plateFrame(in cell: CGRect) -> CGRect {
        let top = cell.minY + iconTop + icon * 0.0977 - 8, bottom = min(cell.minY + nameMiddle + 13, cell.maxY)
        return CGRect(x: cell.minX + 5, y: top, width: cell.width - 10, height: bottom - top)
    }
}

/// An icon with its name below.
final class GridCellLayer: CALayer {
    let icon = CALayer()
    /// What `icon` shows or waits for.
    private(set) var picture: ItemCell.Picture?
    private(set) var isShortened = false
    private let caption = CALayer()
    private var drawn: (name: String, color: CGColor, width: CGFloat, scale: CGFloat)?
    private static let nameHeight: CGFloat = 20

    override init() {
        super.init()
        addSublayer(icon)
        addSublayer(caption)
        icon.contentsGravity = .resizeAspect
        let still: [String: CAAction] = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        icon.actions = still
        caption.actions = still
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    /// - color: resolved for light or dark.
    func show(_ cell: ItemCell, picture: CGImage?, style: GridStyle, color: CGColor, scale: CGFloat) {
        let bounds = CGRect(origin: .zero, size: style.cell)
        icon.frame = style.iconFrame(in: bounds)
        icon.contentsScale = scale
        icon.contents = picture
        self.picture = cell.picture
        let width = style.cell.width - 8
        caption.frame = CGRect(x: 4, y: style.nameMiddle - Self.nameHeight / 2, width: width, height: Self.nameHeight)
        guard drawn?.name != cell.name || drawn?.color != color || drawn?.width != width || drawn?.scale != scale else { return }
        drawn = (cell.name, color, width, scale)
        isShortened = ceil((cell.name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: style.nameSize)]).width) > width
        caption.contentsScale = scale
        caption.contents = Self.text(cell.name, font: style.nameSize, color: color, size: CGSize(width: width, height: Self.nameHeight), scale: scale)
    }

    private static let paragraph: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingMiddle
        return style
    }()

    private static func text(_ string: String, font: CGFloat, color: CGColor, size: CGSize, scale: CGFloat) -> CGImage? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        (string as NSString).draw(with: CGRect(x: 0, y: 2, width: size.width, height: 16), options: .usesLineFragmentOrigin, attributes: [
            .font: NSFont.systemFont(ofSize: font), .foregroundColor: NSColor(cgColor: color) ?? .labelColor, .paragraphStyle: paragraph])
        return bitmap.cgImage
    }
}
