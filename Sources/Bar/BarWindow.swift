import AppKit

/// The bar on one screen: a clear panel along the edge with the bar in it.
final class BarWindow {
    let view = BarView()
    private(set) var screen: NSScreen
    private(set) var layout: BarLayout?
    private let panel = FloatingPanel(level: NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow))))
    private let slider = NSView()

    // Auto-hide.
    private(set) var isRevealed = true
    private var hides = false
    private var monitors: [Any] = []
    private var pending: DispatchWorkItem?
    private var visiting: DispatchWorkItem?
    /// Something fills this screen. The bar leaves at once and returns with it.
    var isAway = false {
        didSet {
            guard isAway != oldValue else { return }
            if isAway { panel.orderOut(nil) } else if layout != nil { panel.orderFrontRegardless(); view.refreshHover() }
        }
    }
    /// A menu, preview, popover or drag needs the bar to stay.
    var staysOpen: () -> Bool = { false }

    init(screen: NSScreen, actions: BarActions) {
        self.screen = screen
        view.actions = actions
        // Present on every desktop, absent from full-screen ones.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.hasShadow = false
        slider.wantsLayer = true
        slider.addSubview(view)
        let content = NSView()
        content.wantsLayer = true
        content.addSubview(slider)
        panel.contentView = content
        panel.setAccessibilityLabel("BetterDock")
    }

    func close() {
        setHides(false)
        panel.orderOut(nil)
    }

    /// - base: the rectangle whose edge the bar sits on.
    func show(_ tiles: [DockTile], on screen: NSScreen, base: CGRect, area: CGRect, edge: DockEdge,
              preferences: DockPreferences, trashIsFull: Bool) {
        self.screen = screen
        let next = BarLayout(tiles: tiles.map { ($0.id, $0.kind) }, screen: base, area: area, edge: edge,
                             style: .with(preferences.style),
                             options: preferences.barOptions(for: tiles))
        // Room for shadow and a jumping icon. Only as long as the bar, so the
        // rest of the edge belongs to the windows there.
        let room = next.metrics.icon * 0.6 + 26
        var frame = next.reach
        switch next.edge {
        case .bottom: frame = CGRect(x: frame.minX - 30, y: frame.minY, width: frame.width + 60, height: frame.height + room)
        case .left: frame = CGRect(x: frame.minX, y: frame.minY - 30, width: frame.width + room, height: frame.height + 60)
        case .right: frame = CGRect(x: frame.minX - room, y: frame.minY - 30, width: frame.width + room, height: frame.height + 60)
        }
        frame = frame.integral
        // Grow at once, so an animated bar is never cut off. Shrink afterwards.
        let isFirst = layout == nil || layout?.edge != next.edge || !panel.isVisible || isAway
        let union = isFirst ? frame : frame.union(panel.frame)
        layout = next
        setFrame(union)
        view.show(tiles, layout: next, origin: union.origin, preferences: preferences, trashIsFull: trashIsFull, animated: !isFirst)
        if union != frame {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.layout == next else { return }
                self.setFrame(frame)
                self.view.show(self.view.tiles, layout: next, origin: frame.origin, preferences: preferences,
                               trashIsFull: trashIsFull, animated: false)
            }
        }
        if !panel.isVisible, !isAway { panel.orderFrontRegardless() }
        setHides(preferences.autoHide)
    }

    private func setFrame(_ frame: CGRect) {
        guard panel.frame != frame else { return }
        panel.setFrame(frame, display: false)
        let bounds = CGRect(origin: .zero, size: frame.size)
        slider.frame = isRevealed ? bounds : bounds.offsetBy(dx: hiddenOffset.x, dy: hiddenOffset.y)
        view.frame = bounds
    }

    // MARK: Auto-hide

    private var hiddenOffset: CGPoint {
        guard let layout else { return .zero }
        let distance = layout.metrics.thickness + layout.metrics.edgeGap + 4
        return switch layout.edge {
        case .bottom: CGPoint(x: 0, y: -distance)
        case .left: CGPoint(x: -distance, y: 0)
        case .right: CGPoint(x: distance, y: 0)
        }
    }

    /// Where a tile is on screen, beyond the edge while the bar is hidden.
    func icon(of id: DockTile.ID) -> CGRect? {
        layout?.slot(id).map { isRevealed ? $0.icon : $0.icon.offsetBy(dx: hiddenOffset.x, dy: hiddenOffset.y) }
    }

    /// Comes out for a moment by itself, so that an icon that jumps can be seen.
    func visit(for seconds: TimeInterval) {
        guard hides, !isAway else { return }
        visiting?.cancel()
        let end = DispatchWorkItem { [weak self] in
            self?.visiting = nil
            self?.pointerMoved()
        }
        visiting = end
        pending?.cancel()
        pending = nil
        reveal(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: end)
    }

    private func setHides(_ on: Bool) {
        guard on != hides else { return }
        hides = on
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        pending?.cancel()
        guard on else { return reveal(true) }
        // Only exists while auto-hide is on, and costs nothing while the mouse rests.
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in self?.pointerMoved() }) {
            monitors.append(monitor)
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] in self?.pointerMoved(); return $0 }) {
            monitors.append(monitor)
        }
        pointerMoved()
    }

    /// Call when whatever kept the bar open has closed.
    func pointerMoved() {
        guard hides, let layout else { return }
        let point = NSEvent.mouseLocation
        let wants: Bool
        if isRevealed {
            wants = visiting != nil || staysOpen() || layout.reach.insetBy(dx: -4, dy: -4).contains(point)
        } else {
            let isAtEdge = switch layout.edge {
            case .bottom: point.y <= layout.screen.minY + 1 && layout.reach.minX...layout.reach.maxX ~= point.x
            case .left: point.x <= layout.screen.minX + 1 && layout.reach.minY...layout.reach.maxY ~= point.y
            case .right: point.x >= layout.screen.maxX - 2 && layout.reach.minY...layout.reach.maxY ~= point.y
            }
            wants = isAtEdge && NSMouseInRect(point, screen.frame, false)
        }
        if wants == isRevealed { pending?.cancel(); pending = nil; return }
        guard pending == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.pending = nil
            self?.reveal(wants)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (wants ? 0.06 : 0.35), execute: work)
    }

    /// For something opened from the keyboard.
    func revealNow() {
        pending?.cancel()
        pending = nil
        reveal(true)
    }

    private func reveal(_ on: Bool) {
        guard on != isRevealed else { return }
        isRevealed = on
        let target = on ? CGPoint.zero : hiddenOffset
        NSAnimationContext.runAnimationGroup {
            $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
            $0.timingFunction = CAMediaTimingFunction(name: on ? .easeOut : .easeIn)
            slider.animator().setFrameOrigin(target)
        }
        if on { view.refreshHover() }
    }
}
