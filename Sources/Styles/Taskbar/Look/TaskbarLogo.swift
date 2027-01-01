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

    /// - color: for Windows 10's, which has only one.
    func view(side: CGFloat, color: Color) -> some View {
        Group {
            if let picture { Image(nsImage: picture).resizable().interpolation(.high).foregroundStyle(color) }
            else if self != .windows10 { PaneMark.colored(Color.accentColor).padding(side * 0.06) } else {
                PaneMark(gap: 0.1, outer: 0.2, inner: 0.02).fill(color)
            }
        }
        .frame(width: side, height: side)
    }
}

/// Four panes in one soft square: our own mark, in the system's accent.
struct PaneMark: Shape {
    var gap: CGFloat = 0.1
    var outer: CGFloat = 0.34
    var inner: CGFloat = 0.06
    /// Counted from the upper left. nil: all four.
    var only: Int?

    /// Light falls through from the upper left.
    static func colored(_ color: Color) -> some View {
        ZStack { ForEach(0..<4, id: \.self) { pane in PaneMark(only: pane).fill(color.opacity([1, 0.82, 0.82, 0.62][pane])) } }
    }

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height), pane = side * (1 - gap) / 2, step = side - pane
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        var path = Path()
        for column in 0..<2 {
            for row in 0..<2 where only == nil || only == row * 2 + column {
                func radius(_ x: Int, _ y: Int) -> CGFloat { side * (column == x && row == y ? outer : inner) }
                path.addPath(UnevenRoundedRectangle(topLeadingRadius: radius(0, 0), bottomLeadingRadius: radius(0, 1), bottomTrailingRadius: radius(1, 1),
                                                    topTrailingRadius: radius(1, 0), style: .continuous)
                    .path(in: CGRect(x: origin.x + CGFloat(column) * step, y: origin.y + CGFloat(row) * step, width: pane, height: pane)))
            }
        }
        return path
    }
}
