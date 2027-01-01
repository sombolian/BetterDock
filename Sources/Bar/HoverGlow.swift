import AppKit

/// What surrounds the icon under the pointer: light on a dark bar. On a light
/// one nobody would see that, so there it is a soft shadow.
enum HoverGlow {
    static func image(isDark: Bool, strong: Bool) -> CGImage? { isDark ? (strong ? brightLight : light) : (strong ? deepShadow : shadow) }

    private static let light = draw(gray: 1, 0.62), brightLight = draw(gray: 1, 0.9)
    private static let shadow = draw(gray: 0, 0.4), deepShadow = draw(gray: 0, 0.55)

    private static func draw(gray: CGFloat, _ alpha: CGFloat) -> CGImage? {
        let side = 160
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // A bell instead of a straight ramp, so it has no visible edge.
        let steps = 16
        let colors = (0...steps).map { CGColor(gray: gray, alpha: alpha * (1 + cos(.pi * CGFloat($0) / CGFloat(steps))) / 2) }
        guard let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) else { return nil }
        let center = CGPoint(x: side / 2, y: side / 2)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: CGFloat(side) / 2, options: [])
        return context.makeImage()
    }
}
