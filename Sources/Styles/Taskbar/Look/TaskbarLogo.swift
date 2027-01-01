import SwiftUI

/// The mark on the Start button: four panes, or a picture of your own in its place.
enum TaskbarLogo: String {
    case windows11, windows10
    /// Lighter, for a dark bar.
    case windows11Dark = "windows11-dark"

    /// Pictures that aren't part of the sources. See `IconSet`.
    static var folder = IconSet.places.last?.appendingPathComponent("Taskbar")

    private static var pictures: [String: NSImage?] = [:]

    var picture: NSImage? {
        guard let url = Self.folder?.appendingPathComponent(rawValue + ".svg") else { return nil }
        if let known = Self.pictures[url.path] { return known }
        let image = NSImage(contentsOf: url)
        image?.isTemplate = self == .windows10
        Self.pictures[url.path] = image
        return image
    }

    private var blues: [Color] { self == .windows11Dark ? [Color(rgb: 0x86DEFF), Color(rgb: 0x3FC2FC), Color(rgb: 0x1397F7)] : [Color(rgb: 0x49C4F5), Color(rgb: 0x1F9AE2), Color(rgb: 0x0B79D2)] }

    /// - color: for Windows 10's, which has only one.
    func view(side: CGFloat, color: Color) -> some View {
        Group {
            if let picture { Image(nsImage: picture).resizable().interpolation(.high).foregroundStyle(color) }
            else if self == .windows10 { PaneMark(gap: 0.05, lean: 0.085).fill(color) } else {
                PaneMark(gap: 0.055).fill(LinearGradient(colors: blues, startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: side, height: side)
    }
}

/// A window of four panes, drawn from scratch: for everybody who has no picture in its place.
struct PaneMark: Shape {
    /// Between the panes, in shares of the side.
    var gap: CGFloat
    /// How much lower the window is at its left than at its right, above and below each.
    var lean: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height), origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        // Further away on the left, so that half is a little narrower as well.
        let middle = 0.5 - lean * 0.55, half = gap / 2
        /// Up and down are measured from the middle, and everything there shrinks to the left.
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let height = abs(y) < 0.49 ? y : y * (1 - 2 * lean * (1 - x))
            return CGPoint(x: origin.x + x * side, y: origin.y + (0.5 + height) * side)
        }
        var path = Path()
        for (left, right) in [(0, middle - half), (middle + half, 1)] {
            for (top, bottom) in [(-0.5, -half), (half, 0.5)] {
                path.addLines([point(left, top), point(right, top), point(right, bottom), point(left, bottom)])
                path.closeSubpath()
            }
        }
        return path
    }
}
