import AppKit
import ImageIO
import SwiftUI

/// Turns cover data into a small picture, off the main thread.
enum Artwork {
    static let pixels = 300

    static func picture(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// The strongest colour of a cover, lightened until it reads on black. White for a grey one.
    static func tint(of picture: CGImage) -> Color {
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .white }
        context.interpolationQuality = .medium
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        // Each of twelve hues collects how much of it there is and how strong it is.
        var hues = [(weight: CGFloat, hue: CGFloat, saturation: CGFloat)](repeating: (0, 0, 0), count: 12)
        for index in 0..<side * side {
            let color = NSColor(srgbRed: CGFloat(pixels[index * 4]) / 255, green: CGFloat(pixels[index * 4 + 1]) / 255, blue: CGFloat(pixels[index * 4 + 2]) / 255, alpha: 1)
            let weight = color.saturationComponent * color.saturationComponent * color.brightnessComponent
            let place = min(11, Int(color.hueComponent * 12))
            hues[place].weight += weight
            hues[place].hue += color.hueComponent * weight
            hues[place].saturation += color.saturationComponent * weight
        }
        guard let best = hues.max(by: { $0.weight < $1.weight }), best.weight > CGFloat(side * side) * 0.01 else { return .white }
        return Color(hue: best.hue / best.weight, saturation: min(0.72, best.saturation / best.weight), brightness: 0.98)
    }

    /// Only from Spotify's own picture server.
    static func download(_ address: URL) -> Data? {
        guard address.scheme == "https", let host = address.host(), host == "i.scdn.co" || host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com")
        else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let done = DispatchSemaphore(value: 0)
        var result: Data?
        session.dataTask(with: address) { data, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200 { result = data }
            done.signal()
        }.resume()
        done.wait()
        return result
    }
}
