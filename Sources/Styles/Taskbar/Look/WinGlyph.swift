import SwiftUI

/// The small symbols of a taskbar, drawn by us as thin strokes on a grid of 16:
/// rounded as in Windows 11, or square as in Windows 10.
struct WinGlyph: View {
    enum Kind: Hashable {
        case chevronUp, chevronDown, chevronRight, chevronLeft, search, bell, bubble, power, gear, document, picture, download, menu, bluetooth, moon, sun, contrast, accessibility
        /// 0…3 waves; nil when muted.
        case speaker(Int?)
        case wifi, ethernet, offline
        /// 0…1
        case battery(Double, isCharging: Bool, isSaving: Bool)
    }

    var kind: Kind
    var isSquare = false
    var size: CGFloat = 16
    /// For symbols that are drawn heavier, such as search in the taskbar.
    var weight: CGFloat = 1
    @Environment(\.colorScheme) private var scheme

    /// A battery is wider than high.
    private var width: CGFloat { if case .battery = kind { isSquare ? 16 : 20 } else { 16 } }

    var body: some View {
        ZStack {
            Image(nsImage: picture(.ink))
            if let accent { Image(nsImage: picture(.accent)).foregroundStyle(accent) }
        }
        .frame(width: width * size / 16, height: size)
        .accessibilityHidden(true)
    }

    // MARK: Pictures

    /// Two layers at most: what has the text's colour, and a battery's own.
    private enum Layer { case ink, accent }
    private struct Key: Hashable { var kind: Kind; var isSquare: Bool; var size: CGFloat; var weight: CGFloat; var layer: Layer; var hasAccent: Bool }
    private static var pictures: [Key: NSImage] = [:]

    /// Small images rather than a `Canvas`, which brings a Metal renderer of 45 MB along.
    private func picture(_ layer: Layer) -> NSImage {
        let key = Key(kind: kind, isSquare: isSquare, size: size, weight: weight, layer: layer, hasAccent: accent != nil)
        if let known = Self.pictures[key] { return known }
        let scale = size / 16
        let image = NSImage(size: NSSize(width: width * scale, height: size), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: scale, y: scale)
            self.draw(Pen(context: context, style: self.isSquare ? StrokeStyle(lineWidth: self.weight, lineCap: .butt, lineJoin: .miter)
                                                                 : StrokeStyle(lineWidth: self.weight, lineCap: .round, lineJoin: .round), layer: layer, hasAccent: key.hasAccent))
            return true
        }
        image.isTemplate = true
        // A battery has a hundred levels.
        if Self.pictures.count > 160 { Self.pictures = [:] }
        Self.pictures[key] = image
        return image
    }

    private struct Pen {
        let context: CGContext
        let style: StrokeStyle
        let layer: Layer
        let hasAccent: Bool

        func stroke(_ path: Path, _ opacity: Double = 1, width: CGFloat? = nil) {
            var style = style
            if let width { style.lineWidth = width }
            fill(path.strokedPath(style), opacity)
        }

        func fill(_ path: Path, _ opacity: Double = 1, in part: Layer = .ink) {
            guard part == layer else { return }
            context.setFillColor(gray: 0, alpha: opacity)
            context.addPath(path.cgPath)
            context.fillPath()
        }

        /// Leaves a gap around what is drawn next.
        func clear(_ path: Path) {
            context.setBlendMode(.clear)
            context.addPath(path.cgPath)
            context.fillPath()
            context.setBlendMode(.normal)
        }
    }

    private func line(_ points: (CGFloat, CGFloat)..., closed: Bool = false) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    private func arc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ from: Double, _ to: Double) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return path
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }

    private func draw(_ pen: Pen) {
        func stroke(_ path: Path, _ opacity: Double = 1) { pen.stroke(path, opacity) }
        func fill(_ path: Path) { pen.fill(path) }
        switch kind {
        case .chevronUp: stroke(line((2.7, 10.4), (8, 5.3), (13.3, 10.4)))
        case .chevronDown: stroke(line((2.7, 5.6), (8, 10.7), (13.3, 5.6)))
        case .chevronRight: stroke(line((5.8, 3), (10.6, 8), (5.8, 13)))
        case .chevronLeft: stroke(line((10.2, 3), (5.4, 8), (10.2, 13)))
        case .search:
            // Windows 10 has the handle on the other side.
            if isSquare { stroke(circle(10, 6, 5)); stroke(line((6.4, 9.6), (0.8, 15.2))) } else {
                stroke(circle(6.5, 6.5, 5))
                stroke(line((10.2, 10.2), (14.4, 14.4)))
            }
        case .bell:
            var path = Path()
            path.move(to: CGPoint(x: 8, y: 1.5))
            path.addCurve(to: CGPoint(x: 3.5, y: 6), control1: CGPoint(x: 5.5, y: 1.5), control2: CGPoint(x: 3.5, y: 3.5))
            path.addLine(to: CGPoint(x: 3.5, y: 8.4))
            path.addLine(to: CGPoint(x: 2.1, y: 11.3))
            path.addQuadCurve(to: CGPoint(x: 2.6, y: 12), control: CGPoint(x: 1.9, y: 12))
            path.addLine(to: CGPoint(x: 13.4, y: 12))
            path.addQuadCurve(to: CGPoint(x: 13.9, y: 11.3), control: CGPoint(x: 14.1, y: 12))
            path.addLine(to: CGPoint(x: 12.5, y: 8.4))
            path.addLine(to: CGPoint(x: 12.5, y: 6))
            path.addCurve(to: CGPoint(x: 8, y: 1.5), control1: CGPoint(x: 12.5, y: 3.5), control2: CGPoint(x: 10.5, y: 1.5))
            path.closeSubpath()
            stroke(path)
            stroke(arc(8, 12.2, 1.9, 8, 172))
        case .bubble:
            stroke(line((0.5, 1.5), (15.5, 1.5), (15.5, 12.5), (10.1, 12.5), (8, 14.6), (5.9, 12.5), (0.5, 12.5), closed: true))
        case .power:
            stroke(arc(8, 8.6, 5.6, -58, 238))
            stroke(line((8, 1.6), (8, 7.6)))
        case .gear: drawGear(pen)
        case .document:
            stroke(line((3.5, 1.5), (9.5, 1.5), (12.5, 4.5), (12.5, 14.5), (3.5, 14.5), closed: true))
            stroke(line((9.5, 1.5), (9.5, 4.5), (12.5, 4.5)))
        case .picture:
            stroke(Path(CGRect(x: 1.5, y: 2.5, width: 13, height: 11)))
            stroke(line((1.5, 11.5), (5.5, 7.5), (11.5, 13.5)))
            stroke(line((9, 11), (11, 9), (14.5, 12.5)))
            fill(circle(11, 5.6, 1))
        case .download:
            stroke(line((8, 2), (8, 11)))
            stroke(line((3.8, 7), (8, 11.2), (12.2, 7)))
            stroke(line((2.5, 14), (13.5, 14)))
        case .menu: for y in [3.5, 8, 12.5] { stroke(line((1, y), (15, y))) }
        case .bluetooth: stroke(line((4, 4.6), (12, 11.2), (8, 14.8), (8, 1.2), (12, 4.8), (4, 11.4)))
        case .moon:
            var path = Path()
            path.move(to: CGPoint(x: 6.2, y: 2))
            path.addCurve(to: CGPoint(x: 13.9, y: 10.2), control1: CGPoint(x: 5.2, y: 7.4), control2: CGPoint(x: 9, y: 11.2))
            path.addCurve(to: CGPoint(x: 2, y: 8.3), control1: CGPoint(x: 11.4, y: 16), control2: CGPoint(x: 2.6, y: 15.2))
            path.addCurve(to: CGPoint(x: 6.2, y: 2), control1: CGPoint(x: 1.9, y: 5.4), control2: CGPoint(x: 3.6, y: 3))
            path.closeSubpath()
            stroke(path)
        case .sun:
            stroke(circle(8, 8, 2.9))
            for step in 0..<8 {
                let angle = Double(step) * .pi / 4, x = cos(angle), y = sin(angle)
                stroke(line((8 + x * 5.3, 8 + y * 5.3), (8 + x * 6.7, 8 + y * 6.7)))
            }
        case .contrast:
            stroke(circle(8, 8, 6.3))
            var half = arc(8, 8, 4.3, -90, 90)
            half.closeSubpath()
            fill(half)
        case .accessibility:
            stroke(circle(8, 2.9, 1.5))
            stroke(line((2.8, 5.4), (6.3, 6.6), (6.3, 9.4), (4.6, 14)))
            stroke(line((13.2, 5.4), (9.7, 6.6), (9.7, 9.4), (11.4, 14)))
            stroke(line((6.3, 9.8), (8, 9.8), (9.7, 9.8)))
        case .speaker(let level): drawSpeaker(level, pen)
        case .wifi:
            fill(circle(8, 12.6, 1.05))
            for radius in [3.5, 6.4, 9.3] { stroke(arc(8, 12.6, radius, 227, 313)) }
        case .ethernet: drawEthernet(pen)
        case .offline:
            stroke(circle(7.4, 7.4, 5.9))
            stroke(Path(ellipseIn: CGRect(x: 4.7, y: 1.5, width: 5.4, height: 11.8)))
            stroke(line((1.9, 5.2), (12.9, 5.2)))
            stroke(line((1.9, 9.6), (9.2, 9.6)))
            pen.clear(circle(12.2, 12.2, 3.9))
            stroke(line((10.1, 10.1), (14.3, 14.3)))
            stroke(line((14.3, 10.1), (10.1, 14.3)))
        case .battery(let level, let isCharging, let isSaving): drawBattery(pen, level, isCharging)
        }
    }

    private func drawSpeaker(_ level: Int?, _ pen: Pen) {
        let body = isSquare ? line((0.5, 5.5), (3.2, 5.5), (6.5, 2.2), (6.5, 13.8), (3.2, 10.5), (0.5, 10.5), closed: true)
            : line((1.3, 6.1), (3.6, 6.1), (7, 3), (7, 13), (3.6, 9.9), (1.3, 9.9), closed: true)
        pen.stroke(body)
        guard let level else {
            pen.stroke(line((10, 5.8), (14.4, 10.2)))
            pen.stroke(line((14.4, 5.8), (10, 10.2)))
            return
        }
        // Waves that aren't sounding stay as a shadow.
        for (index, radius) in [2.6, 5.0, 7.4].enumerated() {
            pen.stroke(arc(6.9, 8, radius, isSquare ? -45 : -40, isSquare ? 45 : 40), index < level ? 1 : 0.3)
        }
    }

    private func drawEthernet(_ pen: Pen) {
        if isSquare {
            pen.stroke(line((4.5, 3.5), (15.5, 3.5), (15.5, 11.5), (2.5, 11.5), (2.5, 7.5)))
            pen.stroke(Path(CGRect(x: 0.5, y: 2.5, width: 4, height: 4)))
            pen.stroke(line((2.5, 6.5), (2.5, 14.5)))
            pen.stroke(line((9, 11.5), (9, 14.5)))
            pen.stroke(line((5.5, 14.5), (12.5, 14.5)))
            return
        }
        var screen = Path()
        screen.move(to: CGPoint(x: 9.8, y: 1.8))
        screen.addLine(to: CGPoint(x: 3, y: 1.8))
        screen.addQuadCurve(to: CGPoint(x: 1.2, y: 3.6), control: CGPoint(x: 1.2, y: 1.8))
        screen.addLine(to: CGPoint(x: 1.2, y: 10.4))
        screen.addQuadCurve(to: CGPoint(x: 3, y: 12.2), control: CGPoint(x: 1.2, y: 12.2))
        screen.addLine(to: CGPoint(x: 11.4, y: 12.2))
        pen.stroke(screen)
        pen.stroke(Path(roundedRect: CGRect(x: 11.4, y: 1.3, width: 3.4, height: 5.6), cornerRadius: 1.5))
        pen.stroke(line((13.1, 6.9), (13.1, 14.6)))
        pen.stroke(line((4, 14.6), (9.8, 14.6)))
        pen.stroke(line((5.4, 12.4), (5.4, 14.4)))
        pen.stroke(line((8.4, 12.4), (8.4, 14.4)))
    }

    private func drawGear(_ pen: Pen) {
        var path = Path()
        let teeth = 8
        for index in 0..<teeth * 4 {
            // Two points out, two points in.
            let angle = (Double(index) - 0.5) / Double(teeth * 4) * 2 * .pi - .pi / 2 - .pi / Double(teeth * 4)
            let isOut = index % 4 < 2, radius = isOut ? 6.9 : 5.3
            let shift = (index % 4 == 0 || index % 4 == 3 ? 0.035 : -0.035) * (isOut ? 1 : -1)
            let point = CGPoint(x: 8 + cos(angle + shift) * radius, y: 8 + sin(angle + shift) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        pen.stroke(path)
        pen.stroke(circle(8, 8, 2.3))
    }

    /// A battery is green while charging, yellow while saving, and red when it runs low.
    private var accent: Color? {
        guard !isSquare, case .battery(let level, let isCharging, let isSaving) = kind else { return nil }
        let isDark = scheme == .dark
        return isCharging ? Color(rgb: isDark ? 0x6CCB5F : 0x37801F) : isSaving ? Color(rgb: isDark ? 0xFCE100 : 0x9D5D00)
            : level <= 0.2 ? Color(rgb: isDark ? 0xFF99A4 : 0xC42B1C) : nil
    }

    private func drawBattery(_ pen: Pen, _ level: Double, _ isCharging: Bool) {
        let level = min(1, max(0, level)), thin = StrokeStyle(lineWidth: 1)
        func outline(_ path: Path) { pen.fill(path.strokedPath(thin)) }
        if isSquare {
            outline(Path(CGRect(x: 1.5, y: 4.5, width: 12, height: 7)))
            pen.fill(Path(CGRect(x: 14, y: 6.5, width: 1.5, height: 3)))
            pen.fill(Path(CGRect(x: 3, y: 6, width: 9 * level, height: 4)))
            guard isCharging else { return }
            pen.clear(Path(CGRect(x: -1, y: 1, width: 6.5, height: 9)))
            outline(line((1.5, 1.5), (1.5, 4)))
            outline(line((4, 1.5), (4, 4)))
            pen.fill(Path(CGRect(x: 0, y: 4, width: 5.5, height: 3.4)))
            outline(line((2.75, 7.4), (2.75, 11.5), (4, 11.5)))
            return
        }
        outline(Path(roundedRect: CGRect(x: 1, y: 3.5, width: 16, height: 9), cornerRadius: 2.8))
        var cap = Path()
        cap.move(to: CGPoint(x: 18.2, y: 6))
        cap.addQuadCurve(to: CGPoint(x: 18.2, y: 10), control: CGPoint(x: 20, y: 8))
        cap.closeSubpath()
        pen.fill(cap)
        pen.stroke(cap, width: 0.6)
        pen.fill(Path(roundedRect: CGRect(x: 2.5, y: 5, width: max(1.5, 13 * level), height: 6), cornerRadius: 1.5), in: pen.hasAccent ? .accent : .ink)
        guard isCharging else { return }
        // The bolt stands in a gap of its own.
        let bolt = line((9.9, 1.2), (6.9, 6.1), (8.9, 6.1), (8.1, 9.8), (11.2, 4.9), (9.2, 4.9), closed: true)
        pen.clear(bolt.strokedPath(StrokeStyle(lineWidth: 2.2, lineJoin: .round)))
        pen.fill(bolt)
    }
}
