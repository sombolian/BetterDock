import AppKit

/// An invented window, icon and desktop for showing a flight.
enum FlightSampleArt {
    static func window(_ size: CGSize, scale: CGFloat, isDark: Bool) -> CGImage? {
        draw(size, scale) { context in
            let whole = CGRect(origin: .zero, size: size), ink = CGColor(gray: isDark ? 1 : 0, alpha: 1)
            func fill(_ rect: CGRect, _ radius: CGFloat, _ color: CGColor) {
                context.setFillColor(color)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: min(radius, rect.width / 2, rect.height / 2),
                                       cornerHeight: min(radius, rect.width / 2, rect.height / 2), transform: nil))
                context.fillPath()
            }
            func line(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ strength: CGFloat) {
                fill(CGRect(x: x, y: size.height - y - height, width: width, height: height), height / 2, ink.copy(alpha: strength)!)
            }
            context.addPath(CGPath(roundedRect: whole, cornerWidth: size.height * 0.035, cornerHeight: size.height * 0.035, transform: nil))
            context.clip()
            context.setFillColor(isDark ? CGColor(gray: 0.15, alpha: 1) : CGColor(gray: 1, alpha: 1))
            context.fill(whole)
            let u = size.height / 100, side = size.width * 0.27
            context.setFillColor(isDark ? CGColor(gray: 0.21, alpha: 1) : CGColor(gray: 0.945, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: side, height: size.height))
            for (index, color) in [(1, 0.37, 0.34), (1, 0.74, 0.18), (0.16, 0.79, 0.26)].enumerated() {
                fill(CGRect(x: 4 * u + CGFloat(index) * 5 * u, y: size.height - 7.5 * u, width: 3.4 * u, height: 3.4 * u), 2 * u,
                     CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            }
            // The sidebar, with one entry selected.
            fill(CGRect(x: 2.5 * u, y: size.height - 26.5 * u, width: side - 5 * u, height: 7 * u), 2 * u, CGColor(srgbRed: 0.04, green: 0.48, blue: 1, alpha: 1))
            for index in 0..<7 {
                let y = 15 * u + CGFloat(index) * 7.6 * u, isSelected = index == 1
                let color = isSelected ? CGColor(gray: 1, alpha: 0.95) : ink.copy(alpha: 0.4)!
                fill(CGRect(x: 5 * u, y: size.height - y - 2 * u, width: (side - 14 * u) * [0.7, 0.9, 0.6, 0.8, 0.5, 0.75, 0.65][index], height: 2 * u), u, color)
            }
            // A headline, a picture and some text.
            let x = side + 7 * u, width = size.width - x - 7 * u
            line(x, 12 * u, width * 0.5, 4.2 * u, 0.8)
            line(x, 20 * u, width * 0.28, 2 * u, 0.3)
            let photo = CGRect(x: x, y: size.height - 63 * u, width: width, height: 36 * u)
            context.saveGState()
            context.addPath(CGPath(roundedRect: photo, cornerWidth: 2.5 * u, cornerHeight: 2.5 * u, transform: nil))
            context.clip()
            if let desktop = LookView.morning { context.draw(desktop, in: photo.insetBy(dx: 0, dy: -8 * u)) }
            context.restoreGState()
            fill(CGRect(x: photo.maxX - 17 * u, y: photo.maxY - 14 * u, width: 8 * u, height: 8 * u), 4 * u, CGColor(srgbRed: 1, green: 0.78, blue: 0.35, alpha: 1))
            for index in 0..<6 { line(x, 69 * u + CGFloat(index) * 5 * u, width * [1, 0.94, 0.98, 0.9, 0.97, 0.45][index], 2 * u, 0.26) }
        }
    }

    /// Shaped like any app icon, with the usual empty margin.
    static func icon(_ side: CGFloat, hue: CGFloat = 0.58) -> CGImage? {
        draw(CGSize(width: side, height: side), 1) { context in
            let u = side / 100, body = CGRect(x: 10 * u, y: 10 * u, width: 80 * u, height: 80 * u)
            context.addPath(.continuousRect(body, radius: 18.4 * u))
            context.clip()
            let colors = [NSColor(hue: hue, saturation: 0.55, brightness: 0.98, alpha: 1).cgColor, NSColor(hue: hue + 0.03, saturation: 0.82, brightness: 0.86, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
            }
            // A sheet of paper with a few lines.
            context.setFillColor(CGColor(gray: 1, alpha: 0.96))
            context.addPath(CGPath(roundedRect: CGRect(x: 31 * u, y: 26 * u, width: 38 * u, height: 48 * u), cornerWidth: 5 * u, cornerHeight: 5 * u, transform: nil))
            context.fillPath()
            context.setFillColor(colors[1].copy(alpha: 0.55)!)
            for index in 0..<4 {
                context.addPath(CGPath(roundedRect: CGRect(x: 37 * u, y: (62 - CGFloat(index) * 9) * u, width: (index == 3 ? 15 : 26) * u, height: 3.6 * u),
                                       cornerWidth: 1.8 * u, cornerHeight: 1.8 * u, transform: nil))
            }
            context.fillPath()
        }
    }

    private static func draw(_ size: CGSize, _ scale: CGFloat, _ paint: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        paint(context)
        return context.makeImage()
    }
}
