import AppKit

/// A tile being moved: its picture under the pointer and where it came from.
final class TileDrag {
    let tile: DockTile
    let canRemove: Bool
    let before: [DockTile]
    let original: BarLayout
    private let panel = FloatingPanel(level: .popUpMenu)
    private let picture = NSImageView()
    private let label = NameLabel()
    private var isRemoving = false

    init(tile: DockTile, picture image: NSImage, canRemove: Bool, before: [DockTile], layout: BarLayout) {
        self.tile = tile
        self.canRemove = canRemove
        self.before = before
        original = layout
        picture.image = image
        picture.imageScaling = .scaleProportionallyUpOrDown
        panel.ignoresMouseEvents = true
        panel.contentView = picture
        panel.setContentSize(image.size)
    }

    func follow(_ point: CGPoint, removing: Bool) {
        let size = panel.frame.size
        panel.setFrameOrigin(CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2))
        if !panel.isVisible { panel.orderFrontRegardless() }
        isRemoving = removing
        if removing { label.show("Remove", above: panel.frame, edge: .bottom, on: NSScreen.containing(point)) } else { label.hide() }
    }

    func land(in frame: CGRect, then done: @escaping () -> Void) {
        label.hide()
        NSAnimationContext.runAnimationGroup {
            $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        } completionHandler: { [panel] in
            done()
            panel.orderOut(nil)
        }
    }

    func vanish() {
        label.hide()
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.18
            panel.animator().alphaValue = 0
        } completionHandler: { [panel] in panel.orderOut(nil) }
    }

    /// What hangs on the pointer: the line itself, or the outline of the gap.
    static func divider(isLine: Bool, side: CGFloat, edge: DockEdge) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let isFlat = edge.isHorizontal
            if isLine {
                let line = isFlat ? NSRect(x: rect.midX - 1, y: 0, width: 2, height: rect.height) : NSRect(x: 0, y: rect.midY - 1, width: rect.width, height: 2)
                NSColor.white.withAlphaComponent(0.9).setFill()
                line.fill()
                return true
            }
            let box = isFlat ? rect.insetBy(dx: rect.width * 0.22, dy: rect.height * 0.08) : rect.insetBy(dx: rect.width * 0.08, dy: rect.height * 0.22)
            let shape = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
            NSColor.white.withAlphaComponent(0.28).setFill()
            shape.fill()
            NSColor.white.withAlphaComponent(0.7).setStroke()
            shape.lineWidth = 1
            shape.stroke()
            return true
        }
    }
}

extension NSScreen {
    static func containing(_ point: CGPoint) -> NSScreen {
        screens.first { NSMouseInRect(point, $0.frame, false) } ?? main ?? screens[0]
    }
}
