import AppKit
import SwiftUI

/// What the bar needs from the rest of the app. The view only knows tiles.
protocol BarActions: AnyObject {
    /// The mouse button has gone down on a tile. It may still become a drag.
    func press(_ tile: DockTile)
    func click(_ tile: DockTile, in bar: BarView, flags: NSEvent.ModifierFlags)
    func newInstance(_ tile: DockTile)
    func scroll(_ event: NSEvent, on tile: DockTile, in bar: BarView)
    func showMenu(for tile: DockTile?, in bar: BarView, event: NSEvent?)
    /// nil when the pointer is on no tile.
    func pointer(on tile: DockTile?, in bar: BarView)
    /// What dropping these on a tile does, empty if it doesn't take them.
    func drop(_ urls: [URL], on tile: DockTile, allowed: NSDragOperation) -> NSDragOperation
    func open(_ urls: [URL], with tile: DockTile, copies: Bool)
    /// Something dragged is being held over a running app or a folder.
    func springOpen(_ tile: DockTile, in bar: BarView)
    func insert(_ urls: [URL], before pin: String?, appSide: Bool)
    func move(_ tile: DockTile, before next: DockTile?)
    func remove(_ tile: DockTile)
    func canRemove(_ tile: DockTile) -> Bool
    /// Adds a space or line, or moves the one that is there.
    func place(_ divider: DockPin, before pin: String?, behind: Bool)
}

extension BarActions {
    func scroll(_ event: NSEvent, on tile: DockTile, in bar: BarView) {}
}

/// Draws the tiles and turns the mouse into actions.
final class BarView: NSView {
    weak var actions: BarActions?
    /// Replaced in tests, which must not move the real one.
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    private(set) var glass: BarSurface = BarGlass()
    private var dress: BarDress?
    private var worn = BarStyle.ID.mac
    private let canvas = NSView()
    private let widgetHost = PassThroughView()
    private let plate = CALayer()
    /// macOS sends clicks on clear pixels, and on bare glass, to the window behind.
    private let floor = CALayer()
    private var layers: [DockTile.ID: TileLayer] = [:]
    private var widgets: [DockTile.ID: WidgetHost] = [:]
    /// What a full-width bar has besides its tiles. nil in a Dock.
    private(set) var taskbar: TaskbarView?

    private(set) var tiles: [DockTile] = []
    private(set) var layout: BarLayout?
    /// Lower left corner of this view on screen.
    private var origin = CGPoint.zero
    private var preferences: DockPreferences?
    private var trashIsFull = false

    /// The tile an open preview, folder or widget belongs to. It is highlighted
    /// unless the pointer is on another one.
    var held: DockTile.ID? { didSet { if held != oldValue { updatePlate() } } }
    /// The tile whose menu is open. It keeps its highlight.
    var menuHeld: DockTile.ID? { didSet { if menuHeld != oldValue { updatePlate() } } }
    private(set) var hovered: DockTile.ID?
    /// The tile the rest of the app knows the pointer is on.
    private var announced: DockTile.ID?
    private var pressed: DockTile.ID? { didSet { if pressed != oldValue { showPress(oldValue) } } }
    private var dropTarget: DockTile.ID? { didSet { if dropTarget != oldValue { updatePlate() } } }
    private var down: (tile: DockTile, event: NSEvent)?
    /// The button on a card that the mouse went down on. It gets the click, not the card.
    private var cardButton: (id: DockTile.ID, action: CardAction)?
    private var drag: TileDrag?
    /// Index of the empty slot that shows where a dropped file will go.
    private var gap: Int?
    private var bouncing: Set<DockTile.ID> = []
    /// Shows what the rest of the app handed over last. A drag rearranges the
    /// tiles on its own, and may end without changing anything out there.
    private var latest: (() -> Void)?
    private var given: [DockTile.ID] = []
    private var isBehind = false
    private let escape = EscapeKey()

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }
    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for view in [glass, canvas, widgetHost] { addSubview(view) }
        canvas.wantsLayer = true
        plate.cornerCurve = .continuous
        plate.opacity = 0
        plate.actions = ["contents": NSNull()]
        floor.backgroundColor = CGColor(gray: 0, alpha: 0.004)
        canvas.layer?.addSublayer(floor)
        canvas.layer?.addSublayer(plate)
        // Text and pictures can't be dropped on the bar, but held over an app they bring it forward.
        registerForDraggedTypes([.fileURL, .URL, .string, .png, .tiff]
            + NSFilePromiseReceiver.readableDraggedTypes.map(NSPasteboard.PasteboardType.init(rawValue:)))
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel("Dock")
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
                                       owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resizeSubviews(withOldSize oldSize: NSSize) { canvas.frame = bounds; widgetHost.frame = bounds }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if layout != nil { draw(animated: false) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if layout != nil { draw(animated: false) }
    }

    // MARK: Contents

    /// - origin: this view's lower left corner on screen.
    func show(_ tiles: [DockTile], layout: BarLayout, origin: CGPoint, preferences: DockPreferences, trashIsFull: Bool,
              animated: Bool) {
        // A rearranging bar must not be rebuilt under the user's hand. It catches up afterwards.
        latest = { [weak self] in
            self?.show(tiles, layout: layout, origin: origin, preferences: preferences, trashIsFull: trashIsFull, animated: animated)
        }
        isBehind = drag != nil || gap != nil
        guard !isBehind else { return }
        given = tiles.map(\.id)
        if origin != self.origin { rebase(to: origin) }
        self.tiles = tiles
        self.layout = layout
        self.preferences = preferences
        self.trashIsFull = trashIsFull
        wear(preferences.style)
        appearance = hasMaterial ? BarGlass.appearance(for: preferences.material, tint: preferences.tint) : nil
        draw(animated: animated && !reducesMotion)
        updatePlate()
        // Everything may have moved under a pointer that rests on the bar.
        if hovered != nil { refreshHover() }
    }

    private var hasMaterial: Bool { BarStyle.with(worn).options.contains(.material) }

    /// Another style starts with nothing of the old one left.
    private func wear(_ style: BarStyle.ID) {
        guard style != worn else { return }
        worn = style
        dress = BarStyle.with(style).dress?()
        glass.removeFromSuperview()
        glass = dress?.makeSurface() ?? BarGlass()
        addSubview(glass, positioned: .below, relativeTo: canvas)
        taskbar?.removeFromSuperview()
        taskbar = dress?.makeTaskbar(in: self)
        if let taskbar { addSubview(taskbar, positioned: .below, relativeTo: canvas) }
        layers.values.forEach { $0.removeFromSuperlayer() }
        layers = [:]
        lifted = nil
        plate.opacity = 0
        if let layout { glass.frame = local(layout.bar) }
    }

    func tile(_ id: DockTile.ID?) -> DockTile? { tiles.first { $0.id == id } }

    /// The tile's rectangle on screen, as wide as its slot and as high as the bar.
    func anchor(of id: DockTile.ID) -> CGRect? { layout?.slot(id)?.frame }

    /// The tile's picture as it is on screen, without reading it again.
    func picture(of tile: DockTile) -> NSImage? {
        guard let layout else { return nil }
        return TileIcons.shared.picture(for: tile, side: layout.metrics.icon, scale: scale, trashIsFull: trashIsFull, appearance: effectiveAppearance)
            .map { NSImage(cgImage: $0, size: NSSize(width: layout.metrics.icon, height: layout.metrics.icon)) }
    }

    func redraw() { if layout != nil { draw(animated: false) } }

    private func draw(animated: Bool) {
        guard let layout, let preferences else { return }
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.2)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else { CATransaction.setDisableActions(true) }

        let bar = local(layout.bar)
        glass.show(SurfaceLook(material: preferences.material, tint: preferences.tint,
                               radius: min(bar.width, bar.height) / 2 * preferences.roundness, edge: layout.edge,
                               icon: layout.metrics.icon, isDark: isDark))
        setGlass(bar, duration: animated ? 0.2 : 0)
        taskbar?.show(tiles, layout: layout, origin: origin, showsMarks: preferences.runningMark != .none, dragged: drag?.tile.id, duration: animated ? 0.2 : 0)
        floor.frame = local(layout.reach)

        var unused = Set(layers.keys)
        for slot in layout.slots where !slot.isHidden && (taskbar == nil || slot.kind != .separator) {
            guard let tile = tile(slot.id) else { continue }
            unused.remove(tile.id)
            var here = slot
            here.frame = local(slot.frame)
            here.icon = local(slot.icon)
            let layer = layers[tile.id] ?? add(tile, at: here)
            var picture: CGImage?
            if case .widget(let widget) = tile.kind { place(widget, tile, at: here.icon.offsetBy(dx: layer.lift.dx, dy: layer.lift.dy), animated: animated) } else {
                picture = dress?.picture(for: tile, among: tiles, side: layout.metrics.icon, scale: scale, appearance: effectiveAppearance)
                    ?? TileIcons.shared.picture(for: tile, side: layout.metrics.icon, scale: scale, trashIsFull: trashIsFull, appearance: effectiveAppearance)
            }
            layer.show(tile, slot: here, bar: bar, metrics: layout.metrics, edge: layout.edge, look: .init(
                picture: picture, isDark: isDark, mark: preferences.runningMark,
                badge: preferences.showsBadges ? tile.badge : nil, scale: scale,
                isClear: preferences.material == .clear && hasMaterial, dress: dress))
            layer.opacity = drag?.tile.id == tile.id ? 0 : 1
            if bouncing.contains(tile.id) { bounce(layer, times: .infinity) }
        }
        for id in unused {
            layers.removeValue(forKey: id)?.removeFromSuperlayer()
            widgets.removeValue(forKey: id)?.removeFromSuperview()
        }
        CATransaction.commit()
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }

    /// Always through the animator: a frame set directly is overwritten by an
    /// animation that is still running.
    private func setGlass(_ frame: CGRect, duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup {
            $0.duration = duration
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            glass.animator().frame = frame
        }
    }

    /// The panel moved under its contents. Everything stays where it is on screen,
    /// so that only real changes are animated afterwards.
    private func rebase(to new: CGPoint) {
        let dx = origin.x - new.x, dy = origin.y - new.y
        origin = new
        guard layout != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in canvas.layer?.sublayers ?? [] { layer.position = CGPoint(x: layer.position.x + dx, y: layer.position.y + dy) }
        for view in widgets.values { view.move(to: view.frame.offsetBy(dx: dx, dy: dy), animated: false) }
        setGlass(glass.frame.offsetBy(dx: dx, dy: dy), duration: 0)
        CATransaction.commit()
    }

    /// A new tile fades in where it belongs instead of flying in from a corner.
    private func add(_ tile: DockTile, at slot: BarLayout.Slot) -> TileLayer {
        let layer = TileLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = slot.frame
        layer.opacity = 0
        canvas.layer?.addSublayer(layer.mark)
        canvas.layer?.addSublayer(layer)
        CATransaction.commit()
        layers[tile.id] = layer
        return layer
    }

    private func place(_ widget: DockWidget, _ tile: DockTile, at frame: CGRect, animated: Bool) {
        let look = CardLook(form: layout?.metrics.form(of: widget) ?? .wide, isFlat: taskbar != nil, isClear: preferences?.material == .clear && hasMaterial, style: layout?.metrics.cardStyle ?? .tiles)
        let host = widgets[tile.id] ?? {
            let host = WidgetHost(widget, look: look)
            widgetHost.addSubview(host)
            widgets[tile.id] = host
            return host
        }()
        host.wear(look)
        host.move(to: frame, animated: animated)
        host.isHidden = drag?.tile.id == tile.id
    }

    /// Hides a card while something else stands for it.
    func setGhost(_ id: DockTile.ID, _ on: Bool) { widgets[id]?.isGhost = on }

    private func local(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -origin.x, dy: -origin.y) }
    private func onScreen(_ event: NSEvent) -> CGPoint {
        window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    // MARK: Highlight

    private var lifted: DockTile.ID?
    private var liftedAt: CFTimeInterval = 0
    private var highlighted: DockTile.ID? {
        // On Start or the clock the pointer is on another one, too.
        Self.highlighted(drop: dropTarget, pressed: pressed, menu: menuHeld, hovered: hovered, owner: taskbar?.hovered == nil ? held : nil)
    }
    static func highlighted(drop: DockTile.ID?, pressed: DockTile.ID?, menu: DockTile.ID?, hovered: DockTile.ID?, owner: DockTile.ID?) -> DockTile.ID? {
        drop ?? pressed ?? menu ?? hovered ?? owner
    }

    /// The highlight is on the tile under the pointer in the very next frame. It
    /// never travels and never fades in. Only leaving the bar lets it fade.
    private func updatePlate() {
        guard let layout else { return }
        if let taskbar {
            plate.opacity = 0
            let isQuiet = drag != nil || gap != nil
            taskbar.highlight(.init(lit: isQuiet ? nil : highlighted, pressed: isQuiet ? nil : pressed, owner: held))
            return
        }
        let slot = drag == nil && gap == nil ? layout.slot(highlighted) : nil
        // A card lights up itself. A plate behind it would not be seen.
        let isCard = slot.map { widgets[$0.id] != nil } ?? false
        for (id, card) in widgets { card.isLit = isCard && id == slot?.id && preferences?.hover != HoverStyle.none }
        let strong = slot != nil && (dropTarget == slot?.id || pressed == slot?.id)
        // Something dragged over a tile needs an answer, whatever the hover style.
        let style = dropTarget != nil ? .plate : preferences?.hover ?? .plate
        lift(style == .lift ? slot?.id : nil)
        let isShown = slot != nil && !isCard && (style == .plate || style == .glow)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let slot, isShown {
            plate.removeAllAnimations() // a fade that is still running
            let icon = local(slot.icon), size = layout.metrics.plate * (style == .glow ? 1.5 : 1)
            plate.frame = CGRect(x: icon.midX - size / 2, y: icon.midY - size / 2, width: size, height: size)
            if style == .glow { paintGlow(strong: strong) } else { paintPlate(layout.metrics, strong: strong) }
        }
        CATransaction.commit()
        guard plate.opacity != (isShown ? 1 : 0) else { return }
        CATransaction.begin()
        if isShown { CATransaction.setDisableActions(true) } else { CATransaction.setAnimationDuration(Self.fade) }
        plate.opacity = isShown ? 1 : 0
        CATransaction.commit()
    }

    /// When the pointer leaves the bar.
    private static let fade = 0.06

    private func paintPlate(_ metrics: BarMetrics, strong: Bool) {
        plate.contents = nil
        plate.cornerRadius = metrics.plateRadius
        plate.borderWidth = 0.5
        if preferences?.material == .clear, hasMaterial {
            // Smoke with a light rim shows on white as well as on black.
            plate.backgroundColor = CGColor(gray: 0.45, alpha: strong ? 0.5 : 0.34)
            plate.borderColor = CGColor(gray: 1, alpha: 0.35)
            plate.compositingFilter = nil
            return
        }
        plate.backgroundColor = isDark ? CGColor(gray: 1, alpha: strong ? 0.2 : 0.12) : CGColor(gray: 0, alpha: strong ? 0.17 : 0.1)
        plate.borderColor = isDark ? CGColor(gray: 1, alpha: 0.16) : CGColor(gray: 0, alpha: 0.05)
        plate.compositingFilter = isDark ? TileLayer.addsLight : nil
    }

    private func paintGlow(strong: Bool) {
        plate.backgroundColor = nil
        plate.borderWidth = 0
        plate.cornerRadius = 0
        plate.compositingFilter = nil
        plate.contents = HoverGlow.image(isDark: isDark, strong: strong)
    }

    /// Lifts one tile and lets the last one down. The new one starts at once. The
    /// old one only settles softly if the pointer had come to rest on it: behind
    /// a fast pointer a row of sinking icons would trail.
    private func lift(_ id: DockTile.ID?) {
        guard lifted != id, let layout else { return }
        let height = max(4, (layout.metrics.icon * 0.1).rounded()), now = CACurrentMediaTime()
        let rested = now - liftedAt > Self.rise
        for (tile, height, time) in [(lifted, 0, rested ? Self.fade : 0), (id, height, Self.rise)] {
            guard let tile else { continue }
            let vector = switch layout.edge {
            case .bottom: CGVector(dx: 0, dy: height)
            case .left: CGVector(dx: height, dy: 0)
            case .right: CGVector(dx: -height, dy: 0)
            }
            let duration = reducesMotion ? 0 : time
            layers[tile]?.setLift(vector, duration: duration)
            guard let view = widgets[tile], let slot = layout.slot(tile) else { continue }
            NSAnimationContext.runAnimationGroup {
                $0.duration = duration
                view.animator().frame = local(slot.icon).offsetBy(dx: vector.dx, dy: vector.dy)
            }
        }
        lifted = id
        liftedAt = now
    }

    private static let rise = 0.08

    private func showPress(_ old: DockTile.ID?) {
        if let old { layers[old]?.isPressed = false; widgets[old]?.isPressed = false }
        // In a taskbar the button behind the icon shows it.
        if let pressed, taskbar == nil { layers[pressed]?.isPressed = true; widgets[pressed]?.isPressed = true }
        updatePlate()
    }

    private func setHovered(_ id: DockTile.ID?) {
        guard hovered != id else { return }
        hovered = id
        updatePlate()
        // On its way to the screen before anything slower begins.
        CATransaction.flush()
    }

    /// Names, previews and everything else that hangs on the pointer. A pointer
    /// that is already on its way to the next tile skips it.
    private func announceHover() {
        guard announced != hovered || taskbar?.isAnnounced == false, window?.nextEvent(matching: .mouseMoved, until: nil, inMode: .default, dequeue: false) == nil else { return }
        if announced != hovered {
            announced = hovered
            actions?.pointer(on: tile(hovered), in: self)
        }
        taskbar?.announceHover()
    }

    /// Looks where the pointer is now, not where it was when the event was sent.
    func refreshHover() {
        let point = pointer()
        if taskbar?.pointerMoved(to: point) == true { updatePlate() }
        let slot = layout?.slot(at: point)
        setHovered(tile(slot?.id)?.isInteractive == true ? slot?.id : nil)
        let action = cardAction(at: point)
        for (id, card) in widgets { card.hover(id == slot?.id ? action : nil) }
        announceHover()
    }

    // MARK: Bouncing

    func setBouncing(_ id: DockTile.ID, _ on: Bool) {
        guard preferences?.bounces == true || !on else { return }
        if on, bouncing.insert(id).inserted, let layer = layer(of: id) { bounce(layer, times: .infinity) }
        if !on, bouncing.remove(id) != nil { layer(of: id)?.stopBouncing() }
    }

    /// The app's tile, or that of its first window where each has one.
    private func layer(of id: DockTile.ID) -> TileLayer? {
        layers[id] ?? tiles.first { $0.window != nil && $0.id.hasPrefix(id + "#") }.flatMap { layers[$0.id] }
    }

    func bounceOnce(_ id: DockTile.ID) {
        if preferences?.bounces == true, let layer = layer(of: id) { bounce(layer, times: 1) }
    }

    private func bounce(_ layer: TileLayer, times: Float) {
        guard let layout, !reducesMotion else { return }
        layer.bounce(toward: layout.edge, height: layout.metrics.icon * 0.55, times: times)
    }

    // MARK: Mouse

    override func mouseEntered(with event: NSEvent) { refreshHover() }
    override func mouseMoved(with event: NSEvent) { refreshHover() }

    override func mouseExited(with event: NSEvent) {
        guard drag == nil else { return }
        if taskbar?.pointerMoved(to: nil) == true { updatePlate() }
        setHovered(nil)
        widgets.values.forEach { $0.hover(nil) }
        announceHover()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        if taskbar?.press(at: onScreen(event)) == true { return }
        guard let tile = tile(layout?.slot(at: onScreen(event))?.id) else { return }
        down = (tile, event)
        if let action = cardAction(at: onScreen(event)) {
            cardButton = (tile.id, action)
            widgets[tile.id]?.press(action)
            return
        }
        if tile.isInteractive { pressed = tile.id }
        actions?.press(tile)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = onScreen(event)
        if taskbar?.drag(to: point) == true { return }
        if let drag { return move(drag, to: point) }
        guard let down else { return }
        let start = down.event.locationInWindow
        if hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 5, canDrag(down.tile) {
            releaseCardButton()
            begin(down.tile, at: point)
        } else if let cardButton {
            widgets[cardButton.id]?.press(cardAction(at: point) == cardButton.action ? cardButton.action : nil)
        } else {
            pressed = layout?.slot(at: point)?.id == down.tile.id && down.tile.isInteractive ? down.tile.id : nil
        }
    }

    override func mouseUp(with event: NSEvent) {
        if taskbar?.release() == true { return }
        if let cardButton {
            let tile = tile(cardButton.id)
            releaseCardButton()
            down = nil
            // Every click counts, as on the buttons of a player.
            if let tile, cardAction(at: onScreen(event)) == cardButton.action, !cardButton.action.perform() {
                actions?.click(tile, in: self, flags: event.modifierFlags)
            }
            return
        }
        let tile = pressed.flatMap(tile)
        pressed = nil
        down = nil
        if let drag { return finish(drag) }
        // Every click on an app counts, however quickly it follows the last one. What a
        // click opens otherwise, such as a folder, a double-click must not close again.
        let counts = event.clickCount < 2 || tile?.kind == .app && preferences?.clicksWithoutWaiting != false
        if let tile, counts { actions?.click(tile, in: self, flags: event.modifierFlags) }
    }

    private func releaseCardButton() {
        cardButton.map { widgets[$0.id]?.press(nil) }
        cardButton = nil
    }

    /// The button under a point on screen, if a card is there and has one.
    private func cardAction(at point: CGPoint) -> CardAction? {
        guard let slot = layout?.slot(at: point), let card = widgets[slot.id] else { return nil }
        return card.button(at: CGPoint(x: point.x - slot.icon.minX, y: point.y - slot.icon.minY))
    }

    override func rightMouseDown(with event: NSEvent) {
        if taskbar?.menu(at: onScreen(event)) == true { return }
        let tile = tile(layout?.slot(at: onScreen(event))?.id)
        actions?.showMenu(for: tile?.isInteractive == true || tile?.isDivider == true ? tile : nil, in: self, event: event)
    }

    override func scrollWheel(with event: NSEvent) {
        guard let tile = tile(layout?.slot(at: onScreen(event))?.id), tile.isWidget else { return super.scrollWheel(with: event) }
        // Without the run-out after the fingers have left.
        if event.momentumPhase.isEmpty { actions?.scroll(event, on: tile, in: self) }
    }

    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2, let tile = tile(layout?.slot(at: onScreen(event))?.id), tile.kind == .app else { return }
        actions?.newInstance(tile)
    }

    // MARK: Rearranging

    private func canDrag(_ tile: DockTile) -> Bool {
        switch tile.kind {
        case .separator, .trash, .launcher: false
        // A window's button without a kept app behind it has no place of its own.
        case .app: tile.bundleID != AppIdentity.finder && (tile.window == nil || tile.pin != nil)
        default: true
        }
    }

    private func begin(_ tile: DockTile, at point: CGPoint) {
        guard let layout, let slot = layout.slot(tile.id) else { return }
        pressed = nil
        setHovered(nil)
        announced = nil
        actions?.pointer(on: nil, in: self)
        let picture: NSImage? = if let view = widgets[tile.id] { view.snapshot() }
        else if tile.isDivider { TileDrag.divider(isLine: tile.kind == .line, side: slot.icon.width, edge: layout.edge) } else {
            TileIcons.shared.picture(for: tile, side: layout.metrics.icon, scale: scale, trashIsFull: false, appearance: effectiveAppearance)
                .map { NSImage(cgImage: $0, size: slot.icon.size) }
        }
        let drag = TileDrag(tile: tile, picture: picture ?? NSImage(size: slot.icon.size), canRemove: actions?.canRemove(tile) ?? false,
                            before: tiles, layout: layout)
        self.drag = drag
        escape.pressed = { [weak self] in self?.cancelDrag() }
        escape.isOn = true
        move(drag, to: point)
    }

    private func move(_ drag: TileDrag, to point: CGPoint) {
        let isFar = !drag.original.bar.insetBy(dx: -drag.original.metrics.pitch, dy: -drag.original.metrics.thickness).contains(point)
        drag.follow(point, removing: isFar && drag.canRemove)
        var order = drag.before.filter { $0.id != drag.tile.id }
        if !(isFar && drag.canRemove) {
            let index = arranged(order).insertion(at: point)
            order.insert(drag.tile, at: DockTiles.landing(drag.tile, at: index, in: order, from: drag.before))
        }
        guard order.map(\.id) != tiles.map(\.id) else { return }
        tiles = order
        layout = arranged(order)
        draw(animated: !reducesMotion)
    }

    private func finish(_ drag: TileDrag) {
        let order = tiles
        self.drag = nil
        escape.isOn = false
        defer { catchUp() }
        guard let index = order.firstIndex(where: { $0.id == drag.tile.id }) else {
            drag.vanish()
            actions?.remove(drag.tile)
            return
        }
        land(drag)
        if order.map(\.id) != drag.before.map(\.id) {
            if let pin = drag.tile.pin, drag.tile.isDivider {
                actions?.place(pin, before: order[(index + 1)...].first?.pin?.id,
                               behind: DockTiles.isBehind(index, in: order.filter { $0.id != drag.tile.id }))
            } else { actions?.move(drag.tile, before: DockTiles.next(of: drag.tile, at: index + 1, in: order)) }
        }
        refreshHover()
    }

    private func land(_ drag: TileDrag) {
        drag.land(in: layout?.slot(drag.tile.id)?.icon ?? .zero) { [weak self] in
            self?.layers[drag.tile.id]?.opacity = 1
            self?.widgets[drag.tile.id]?.isHidden = false
        }
    }

    /// Esc: the tile flies back and everything is as before. The button is still
    /// down, but it doesn't hold anything any more.
    private func cancelDrag() {
        guard let drag else { return }
        tiles = drag.before
        layout = drag.original
        draw(animated: !reducesMotion)
        self.drag = nil
        down = nil
        escape.isOn = false
        land(drag)
        catchUp()
    }

    private func catchUp() {
        // Only if the drop itself has not brought anything newer by then.
        DispatchQueue.main.async { [weak self] in
            if let self, self.isBehind || self.tiles.map(\.id) != self.given { self.latest?() }
        }
    }

    private func arranged(_ tiles: [DockTile]) -> BarLayout {
        layout!.with(tiles.map { ($0.id, $0.kind) })
    }

    // MARK: Files dragged in

    /// What is being dragged in. The pointer reports many times a second, and
    /// asking what a file is and who opens it takes time. So it is asked once.
    private struct Incoming {
        var number: Int
        var urls: [URL]
        var areApps: Bool
        var canBeKept: Bool
        var answers: [String: NSDragOperation] = [:]
    }
    private var incoming: Incoming?
    private var spring: (id: DockTile.ID, work: DispatchWorkItem)?

    private func read(_ sender: NSDraggingInfo) -> Incoming {
        // Nothing may only mean that the files aren't there yet.
        if let incoming, incoming.number == sender.draggingSequenceNumber, !incoming.urls.isEmpty { return incoming }
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let new = Incoming(number: sender.draggingSequenceNumber, urls: urls,
                           areApps: !urls.isEmpty && urls.allSatisfy { $0.pathExtension.lowercased() == "app" },
                           canBeKept: urls.contains { DockPin.make(from: $0) != nil })
        incoming = new
        return new
    }

    private func drop(_ sender: NSDraggingInfo, on tile: DockTile) -> NSDragOperation {
        let allowed = sender.draggingSourceOperationMask, key = "\(tile.id)|\(allowed.rawValue)"
        let urls = read(sender).urls
        if let known = incoming?.answers[key] { return known }
        let answer = urls.isEmpty ? [] : actions?.drop(urls, on: tile, allowed: allowed) ?? []
        incoming?.answers[key] = answer
        return answer
    }

    /// Held over one tile for a moment, once until the pointer leaves it.
    private func hold(over tile: DockTile?) {
        guard spring?.id != tile?.id else { return }
        spring?.work.cancel()
        spring = nil
        guard let tile, SpringLoading.isOn else { return }
        let work = DispatchWorkItem { [weak self] in self.map { $0.actions?.springOpen(tile, in: $0) } }
        spring = (tile.id, work)
        DispatchQueue.main.asyncAfter(deadline: .now() + SpringLoading.delay, execute: work)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let window, let layout else { return [] }
        let incoming = read(sender), areApps = incoming.areApps
        let point = window.convertPoint(toScreen: sender.draggingLocation)
        let under = layout.reach.contains(point) ? tile(layout.slot(at: point)?.id) : nil
        var held = under?.kind == .app && under?.isRunning == true && !areApps ? under : nil
        defer { hold(over: held) }
        guard layout.reach.contains(point), !incoming.urls.isEmpty else { return leaveDrop() }
        // Apps are kept, everything else opens in the app under it.
        if let tile = under, let slot = layout.slot(tile.id), tile.kind != .app || !areApps,
           case let operation = drop(sender, on: tile), !operation.isEmpty {
            // Between two folders there is room for another one: the outer fifth of a tile.
            let inset = (layout.edge.isHorizontal ? slot.frame.width : slot.frame.height) * (tile.isAppSide || tile.kind == .trash ? 0 : 0.2)
            let core = layout.edge.isHorizontal ? slot.frame.insetBy(dx: inset, dy: -99) : slot.frame.insetBy(dx: -99, dy: inset)
            if core.contains(point) {
                setGap(nil)
                dropTarget = tile.id
                if tile.kind == .folder { held = tile }
                return operation
            }
        }
        dropTarget = nil
        let keeping = DropRule.operation(on: .stack, allowed: sender.draggingSourceOperationMask, isSameDisk: true)
        guard incoming.canBeKept, !keeping.isEmpty else { return leaveDrop() }
        let room = DockTiles.room(forApps: areApps, in: tiles.filter { $0.id != Self.gapID })
        let index = layout.insertion(at: point, ignoring: Self.gapID)
        // Documents have no place among the apps. One that can't open them says no.
        // Over the widgets there is none either, but behind them there is.
        if !areApps, index < min(room.lowerBound, tiles.firstIndex(where: \.isWidget) ?? .max) { return leaveDrop() }
        setGap(min(room.upperBound, max(room.lowerBound, index)))
        return keeping
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { endDrop() }
    override func draggingEnded(_ sender: NSDraggingInfo) { endDrop() }
    private func endDrop() {
        hold(over: nil)
        incoming = nil
        _ = leaveDrop()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = read(sender).urls, target = tile(dropTarget), gap = gap
        let copies = target.map { drop(sender, on: $0) } == .copy
        let clean = tiles.filter { $0.id != Self.gapID }
        let appSide = urls.allSatisfy { $0.pathExtension.lowercased() == "app" }
        let next = gap.flatMap { DockTiles.next(of: DockTile(id: Self.gapID, kind: appSide ? .app : .folder, name: ""), at: $0, in: clean) }
        endDrop()
        if let target { actions?.open(urls, with: target, copies: copies); return true }
        guard gap != nil else { return false }
        actions?.insert(urls, before: next?.pin?.id, appSide: appSide)
        return true
    }

    private static let gapID = "gap"

    private func leaveDrop() -> NSDragOperation {
        dropTarget = nil
        setGap(nil)
        catchUp()
        return []
    }

    private func setGap(_ index: Int?) {
        guard gap != index, layout != nil else { return }
        gap = index
        tiles.removeAll { $0.id == Self.gapID }
        if let index { tiles.insert(DockTile(id: Self.gapID, kind: .app, name: ""), at: min(index, tiles.count)) }
        layout = arranged(tiles)
        draw(animated: !reducesMotion)
        layers[Self.gapID]?.opacity = 0
        updatePlate()
    }

    // MARK: Accessibility

    private var tileElements: [TileElement] = []

    override func accessibilityChildren() -> [Any]? {
        tileElements = tiles.filter(\.isInteractive).map { tile in
            let element = TileElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(tile.name)
            element.setAccessibilityValue(tile.badge ?? (tile.isRunning ? "Running" : nil))
            element.setAccessibilityFrame(anchor(of: tile.id) ?? .zero)
            element.setAccessibilityIdentifier(tile.id)
            element.press = { [weak self] in self.map { $0.actions?.click(tile, in: $0, flags: []) } }
            element.menu = { [weak self] in self.map { $0.actions?.showMenu(for: tile, in: $0, event: nil) } }
            return element
        }
        for tile in tiles {
            guard let card = widgets[tile.id], let place = layout?.slot(tile.id)?.icon else { continue }
            tileElements += card.buttons.map { button in
                let element = TileElement()
                element.setAccessibilityParent(self)
                element.setAccessibilityRole(.button)
                element.setAccessibilityLabel(button.action.name)
                element.setAccessibilityFrame(CGRect(x: place.minX + button.frame.minX, y: place.maxY - button.frame.maxY, width: button.frame.width, height: button.frame.height))
                element.press = { [weak self] in if !button.action.perform() { self.map { $0.actions?.click(tile, in: $0, flags: []) } } }
                return element
            }
        }
        tileElements += (taskbar?.accessibleParts ?? []).map { item in
            let element = TileElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(item.name)
            element.setAccessibilityFrame(item.frame)
            element.setAccessibilityIdentifier(item.part.id)
            element.press = { [weak self] in self?.taskbar?.perform(item.part) }
            element.menu = { [weak self] in self?.taskbar?.showMenu(for: item.part) }
            return element
        }
        return tileElements
    }
}

private final class TileElement: NSAccessibilityElement {
    var press: () -> Void = {}
    var menu: () -> Void = {}
    override func accessibilityPerformPress() -> Bool { DispatchQueue.main.async(execute: press); return true }
    override func accessibilityPerformShowMenu() -> Bool { DispatchQueue.main.async(execute: menu); return true }
}

/// Shows widgets above the tiles without taking the mouse from the bar.
private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension NSView {
    func snapshot() -> NSImage? {
        guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: bitmap)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(bitmap)
        return image
    }
}
