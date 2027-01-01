import CoreGraphics

/// The icon a window turns into.
struct FlightIcon {
    /// All of its picture on screen, with the empty margin icons have.
    var frame: CGRect
    /// The very picture the tile shows, so nothing changes when it lands.
    var picture: CGImage
    /// The same, large enough for the middle of the flight. Not called on the main thread.
    var sharper: () -> CGImage?
    /// The visible part in unit coordinates, y pointing down.
    let body: CGRect
    /// Corner radius as a share of the body's side. A circle has 0.5.
    let roundness: CGFloat

    init(frame: CGRect, picture: CGImage, sharper: @escaping () -> CGImage? = { nil }) {
        self.frame = frame
        self.picture = picture
        self.sharper = sharper
        (body, roundness) = Self.outline(picture)
    }

    /// Where the whole picture has to be for its visible part to fill a rectangle.
    func frame(filling target: CGRect) -> CGRect {
        let width = target.width / body.width, height = target.height / body.height
        return CGRect(x: target.minX - body.minX * width, y: target.maxY + body.minY * height - height, width: width, height: height)
    }

    var bodyFrame: CGRect {
        CGRect(x: frame.minX + body.minX * frame.width, y: frame.maxY - body.maxY * frame.height,
               width: body.width * frame.width, height: body.height * frame.height)
    }

    /// Read from the picture itself, because icons are no longer all the same shape.
    private static func outline(_ picture: CGImage) -> (CGRect, CGFloat) {
        let whole = (CGRect(x: 0, y: 0, width: 1, height: 1), CGFloat(0.225))
        let width = min(256, picture.width), height = min(256, picture.height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        let drawn = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        func isSolid(_ x: Int, _ y: Int) -> Bool { alpha[y * width + x] > 127 }
        let rows = (0..<height).filter { y in (0..<width).contains { isSolid($0, y) } }
        let columns = (0..<width).filter { x in (0..<height).contains { isSolid(x, $0) } }
        guard drawn, let top = rows.first, let bottom = rows.last, let left = columns.first, let right = columns.last,
              right - left > width / 4, bottom - top > height / 4 else { return whole }
        // Along the diagonal a round corner of radius r begins 0.293 r from both sides.
        let side = min(right - left, bottom - top) + 1
        let inset = (0..<side / 2).first { isSolid(left + $0, top + $0) } ?? 0
        return (CGRect(x: CGFloat(left) / CGFloat(width), y: CGFloat(top) / CGFloat(height),
                       width: CGFloat(right - left + 1) / CGFloat(width), height: CGFloat(bottom - top + 1) / CGFloat(height)),
                min(0.5, CGFloat(inset) / 0.293 / CGFloat(side)))
    }
}

extension FlightShape {
    /// The window as a card that turns into an icon.
    struct Card {
        var frame: CGRect
        /// The part of the picture that shows, in unit coordinates, y pointing down.
        var crop: CGRect
        var radius: CGFloat
        /// Of the picture. The icon lies on top of it.
        var opacity: CGFloat
        var icon: CGFloat
    }

    static let landed: CGFloat = 0.95

    /// Like closing an app on an iPhone. The picture is never squeezed: the card
    /// gets the icon's proportions by covering its sides, and is square before
    /// the icon shows. It has its final size a little before it lands, and then
    /// lies exactly on the icon while it hands over to it.
    func morph(at progress: CGFloat) -> Card {
        let p = min(1, max(0, progress / Self.landed))
        let end = icon?.bodyFrame ?? tile
        let short = mix(min(window.width, window.height), min(end.width, end.height), Self.ease(p / 0.9))
        let shape = mix(log(window.width / window.height), log(end.width / end.height), Self.ease((p - 0.02) / 0.5))
        let size = CGSize(width: short * max(1, exp(shape)), height: short * max(1, exp(-shape)))
        // As large as it has to be to fill the card. What is too much goes on both sides, or at the bottom.
        let scale = max(size.width / window.width, size.height / window.height)
        let part = CGSize(width: size.width / scale / window.width, height: size.height / scale / window.height)
        return Card(frame: Self.rect(path(to: end.center, across: Self.ease(p / 0.86), along: pow(Self.ease(p), 1.4)), size),
                    crop: CGRect(x: (1 - part.width) / 2, y: 0, width: part.width, height: part.height),
                    radius: short * (icon?.roundness ?? 0.225) * Self.ease(p / 0.42),
                    opacity: icon == nil ? 1 : 1 - Self.ease((p - 0.58) / 0.2),
                    icon: icon == nil ? 0 : Self.ease((p - 0.3) / 0.28))
    }
}
