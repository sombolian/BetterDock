import AppKit
import SwiftUI

/// The name above a tile: Apple's glass bubble with a tail pointing at the icon.
/// There at once, gone at once.
final class NameLabel {
    private let panel = FloatingPanel(level: .popUpMenu)
    private var shown: (name: String, edge: DockEdge)?
    private var host: NSHostingView<NameBubble>?

    var isVisible: Bool { panel.isVisible }

    init() { panel.ignoresMouseEvents = true }

    /// - frame: the tile on screen, as high as the bar.
    func show(_ name: String, above frame: CGRect, edge: DockEdge, on screen: NSScreen, appearance: NSAppearance? = nil) {
        guard !name.isEmpty else { return hide() }
        let margin = NameBubble.margin, gap: CGFloat = 3
        panel.appearance = appearance
        if shown?.name != name || shown?.edge != edge {
            shown = (name, edge)
            // Measured by hand: asking SwiftUI for its size costs a second layout.
            panel.setContentSize(NameBubble.size(name, edge: edge))
            let bubble = NameBubble(name: name, edge: edge)
            if let host { host.rootView = bubble } else {
                let host = NSHostingView(rootView: bubble)
                host.sizingOptions = []
                self.host = host
                panel.contentView = host
            }
        }
        let size = panel.frame.size
        var origin = switch edge {
        case .bottom: CGPoint(x: frame.midX - size.width / 2, y: frame.maxY + gap - margin)
        case .left: CGPoint(x: frame.maxX + gap - margin, y: frame.midY - size.height / 2)
        case .right: CGPoint(x: frame.minX - gap + margin - size.width, y: frame.midY - size.height / 2)
        }
        let limits = screen.frame.insetBy(dx: 4 - margin, dy: 4 - margin)
        origin.x = (min(max(origin.x, limits.minX), limits.maxX - size.width) * 2).rounded() / 2
        origin.y = (min(max(origin.y, limits.minY), limits.maxY - size.height) * 2).rounded() / 2
        panel.setFrameOrigin(origin)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() { if panel.isVisible { panel.orderOut(nil) } }
}

private struct NameBubble: View {
    static let margin: CGFloat = 16
    var name: String
    var edge: DockEdge

    private static let font = NSFont.systemFont(ofSize: 13)
    private static let widest: CGFloat = 320

    static func size(_ name: String, edge: DockEdge) -> CGSize {
        let text = min(widest, ceil((name as NSString).size(withAttributes: [.font: font]).width) + 1)
        let tail = BubbleShape.tailLength
        return CGSize(width: text + 28 + 2 * margin + (edge.isHorizontal ? 0 : tail), height: 25 + 2 * margin + (edge.isHorizontal ? tail : 0))
    }

    private var tail: Edge {
        switch edge {
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }

    var body: some View {
        Text(name)
            .font(.system(size: 13))
            .lineLimit(1).truncationMode(.middle)
            .padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 25)
            .padding(Edge.Set(tail), BubbleShape.tailLength)
            .glassBar(in: BubbleShape(tail: tail))
            .padding(Self.margin)
    }
}

/// A capsule with a soft tail on one side.
struct BubbleShape: Shape {
    static let tailLength: CGFloat = 6
    var tail: Edge

    func path(in rect: CGRect) -> Path {
        let length = Self.tailLength
        var body = rect
        switch tail {
        case .bottom: body.size.height -= length
        case .leading: body.origin.x += length; body.size.width -= length
        case .trailing: body.size.width -= length
        case .top: body.origin.y += length; body.size.height -= length
        }
        let capsule = Path(roundedRect: body, cornerRadius: min(body.height, body.width) / 2, style: .continuous)
        // Drawn pointing down from the origin, then turned to its side.
        var point = Path()
        point.move(to: CGPoint(x: -10, y: -1))
        point.addLine(to: CGPoint(x: -10, y: 0))
        point.addCurve(to: CGPoint(x: -2.2, y: length - 1), control1: CGPoint(x: -6, y: 0), control2: CGPoint(x: -4.2, y: length * 0.55))
        point.addQuadCurve(to: CGPoint(x: 2.2, y: length - 1), control: CGPoint(x: 0, y: length + 1))
        point.addCurve(to: CGPoint(x: 10, y: 0), control1: CGPoint(x: 4.2, y: length * 0.55), control2: CGPoint(x: 6, y: 0))
        point.addLine(to: CGPoint(x: 10, y: -1))
        point.closeSubpath()
        let (origin, angle): (CGPoint, CGFloat) = switch tail {
        case .bottom: (CGPoint(x: body.midX, y: body.maxY), 0)
        case .leading: (CGPoint(x: body.minX, y: body.midY), .pi / 2)
        case .top: (CGPoint(x: body.midX, y: body.minY), .pi)
        case .trailing: (CGPoint(x: body.maxX, y: body.midY), -.pi / 2)
        }
        return capsule.union(point.applying(CGAffineTransform(translationX: origin.x, y: origin.y).rotated(by: angle)))
    }
}
