import AppKit

/// The bar's material: the very glass Apple's Dock is made of.
///
/// AppKit's glass view can draw every kind of system glass, but only has names
/// for two. Number 3 is the Dock's. Together with the active look of
/// `FloatingPanel` it matches Apple's bar pixel for pixel. The others were
/// picked by eye over white, black, a photo and a page full of text: 11 is
/// undimmed and bends the picture at its rim, 9 is clear enough to be tinted,
/// 0 is the glass of Apple's menus.
final class BarGlass: NSView, BarSurface {
    private static func variant(_ material: BarMaterial) -> Int {
        switch material {
        case .glass, .dark: 3
        case .clear: 11
        case .light: 0
        case .tinted: 9
        }
    }

    private var glass: NSView?
    private var fallback: NSVisualEffectView?
    private var current: (BarMaterial, String)?
    var radius: CGFloat = 0 { didSet { if radius != oldValue { applyRadius() } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        if #available(macOS 26.0, *) {
            let view = NSGlassEffectView(frame: bounds)
            view.contentView = NSView()
            addSubview(view)
            glass = view
        } else {
            let view = NSVisualEffectView(frame: bounds)
            view.material = .popover
            view.blendingMode = .behindWindow
            view.state = .active
            view.wantsLayer = true
            view.layer?.cornerCurve = .continuous
            view.layer?.borderWidth = 0.5
            addSubview(view)
            fallback = view
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Not left to autoresizing: starting from an empty view, that never catches up.
    override func resizeSubviews(withOldSize oldSize: NSSize) { subviews.forEach { $0.frame = bounds } }

    func apply(_ material: BarMaterial, tint: String) {
        guard current?.0 != material || current?.1 != tint else { return }
        current = (material, tint)
        appearance = Self.appearance(for: material, tint: tint)
        if #available(macOS 26.0, *), let glass = glass as? NSGlassEffectView {
            if glass.responds(to: NSSelectorFromString("set_variant:")) { glass.setValue(Self.variant(material), forKey: "_variant") }
            else { glass.style = material == .clear ? .clear : .regular }
            glass.tintColor = switch material {
            case .glass, .clear: nil
            case .light: NSColor.white.withAlphaComponent(0.3)
            case .dark: NSColor.black.withAlphaComponent(0.5)
            case .tinted: NSColor(hex: tint)?.withAlphaComponent(0.65)
            }
        }
        fallback?.layer?.backgroundColor = material == .tinted ? NSColor(hex: tint)?.withAlphaComponent(0.35).cgColor : nil
        fallback?.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
    }

    /// Light and dark keep their look whatever the system uses, and a colour
    /// decides by itself whether marks on it have to be white or black.
    static func appearance(for material: BarMaterial, tint: String = "") -> NSAppearance? {
        switch material {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        case .tinted: NSColor(hex: tint).map { NSAppearance(named: $0.luminance > 0.36 ? .aqua : .darkAqua) } ?? nil
        case .glass, .clear: nil
        }
    }

    func show(_ look: SurfaceLook) {
        radius = look.radius
        apply(look.material, tint: look.tint)
    }

    private func applyRadius() {
        if #available(macOS 26.0, *), let glass = glass as? NSGlassEffectView { glass.cornerRadius = radius }
        guard let fallback, radius > 0 else { return }
        fallback.layer?.cornerRadius = radius
        // A behind-window blur ignores layer clipping, so it carries its own mask.
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { [radius] rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        fallback.maskImage = mask
    }
}

extension NSColor {
    convenience init?(hex: String) {
        let text = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
                  blue: CGFloat(value & 255) / 255, alpha: 1)
    }

    /// How bright it looks, 0 to 1.
    var luminance: CGFloat {
        guard let color = usingColorSpace(.sRGB) else { return 0.5 }
        func linear(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }

    var hex: String {
        guard let color = usingColorSpace(.sRGB) else { return "#808080" }
        return String(format: "#%02X%02X%02X", Int((color.redComponent * 255).rounded()),
                      Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
    }
}
