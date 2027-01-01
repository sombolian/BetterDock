import SwiftUI

/// Windows' dense, blurred materials: a colour that lets the picture behind it show
/// through only as a hint.
struct AcrylicTint: Equatable {
    var color: UInt32
    var opacity: CGFloat

    /// The taskbar of Windows 11.
    static func mica(isDark: Bool) -> AcrylicTint { isDark ? .init(color: 0x1D1D1D, opacity: 0.93) : .init(color: 0xF3F3F3, opacity: 0.72) }
    /// Start and the flyouts of Windows 11.
    static func flyout(isDark: Bool) -> AcrylicTint { isDark ? .init(color: 0x242424, opacity: 0.93) : .init(color: 0xF4F4F4, opacity: 0.9) }
    /// The taskbar of Windows 10, and its Start menu and flyouts.
    static func ten(isDark: Bool) -> AcrylicTint { isDark ? .init(color: 0x0E0E0E, opacity: 0.92) : .init(color: 0xE4E4E4, opacity: 0.74) }
    static func tenMenu(isDark: Bool) -> AcrylicTint { isDark ? .init(color: 0x1F1F1F, opacity: 0.94) : .init(color: 0xE4E4E4, opacity: 0.9) }
}

final class AcrylicView: NSView {
    private let blur = NSVisualEffectView()
    private let tint = NSView()
    private let grain = CALayer()
    private var shown: (AcrylicTint, CGFloat)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.material = .fullScreenUI
        tint.wantsLayer = true
        addSubview(blur)
        addSubview(tint)
        grain.backgroundColor = Self.noise
        grain.opacity = 0.02
        tint.layer?.addSublayer(grain)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        layOut()
    }

    private func layOut() {
        blur.frame = bounds
        tint.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        grain.frame = bounds
        CATransaction.commit()
    }

    func show(_ new: AcrylicTint, radius: CGFloat) {
        guard shown?.0 != new || shown?.1 != radius else { return }
        shown = (new, radius)
        tint.layer?.backgroundColor = NSColor(rgb: new.color, alpha: new.opacity).cgColor
        tint.layer?.cornerRadius = radius
        tint.layer?.masksToBounds = true
        // A behind-window blur ignores layer clipping, so it carries its own mask.
        blur.maskImage = radius > 0 ? Self.mask(radius) : nil
    }

    private static func mask(_ radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    /// The fine grain that keeps acrylic from looking like plain paint.
    private static let noise: CGColor? = {
        let side = 96
        var seed: UInt32 = 2463534242, bytes = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<side * side {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            let value = UInt8(truncatingIfNeeded: seed >> 8)
            for channel in 0..<3 { bytes[index * 4 + channel] = value }
            bytes[index * 4 + 3] = 255
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let image = context.makeImage() else { return nil }
        return NSColor(patternImage: NSImage(cgImage: image, size: NSSize(width: side / 2, height: side / 2))).cgColor
    }()
}

/// The surface of a flyout: acrylic, a thin outline and Windows' soft shadow.
struct AcrylicPanel: ViewModifier {
    var tint: (Bool) -> AcrylicTint
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let isDark = scheme == .dark, shape = RoundedRectangle(cornerRadius: radius)
        content
            .clipShape(shape)
            .background { Surface(tint: tint(isDark), radius: radius) }
            .overlay { shape.inset(by: -0.5).stroke(Fluent(isDark: isDark).outline, lineWidth: 1).allowsHitTesting(false) }
            .background {
                // Only the shadow: the surface itself is see-through.
                shape.fill(.black).shadow(color: .black.opacity(isDark ? 0.37 : 0.2), radius: 12, y: 6)
                    .mask { Rectangle().padding(-40).overlay { shape.blendMode(.destinationOut) }.compositingGroup() }
                    .allowsHitTesting(false)
            }
    }

    private struct Surface: NSViewRepresentable {
        var tint: AcrylicTint
        var radius: CGFloat
        func makeNSView(context: Context) -> AcrylicView { AcrylicView() }
        func updateNSView(_ view: AcrylicView, context: Context) { view.show(tint, radius: radius) }
    }
}
