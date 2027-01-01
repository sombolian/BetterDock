import AppKit
import SwiftUI

/// What the parts of a taskbar ask of the rest of the app.
protocol TaskbarActions: AnyObject {
    func click(_ part: Taskbar.Part, in bar: BarView)
    func showMenu(for part: Taskbar.Part, in bar: BarView)
    /// nil when the pointer is on no part.
    func pointer(on part: Taskbar.Part?, in bar: BarView)
}

/// What a full-width bar has besides its tiles: the buttons behind the icons,
/// Start, search and the clock's side. Lies between the surface and the tiles and
/// gets the mouse from `BarView`.
final class TaskbarView: NSView {
    let taskbar: Taskbar
    private weak var bar: BarView?
    private var theme: TaskbarTheme { taskbar.theme }
    private let buttonHost = CALayer(), partHost = PartHost()
    private var buttons: [DockTile.ID: TaskbarButton] = [:]
    private(set) var parts: [Taskbar.Part: (model: TaskbarPartModel, view: NSView)] = [:]

    private var tiles: [DockTile] = []
    private var layout: BarLayout?
    private var showsMarks = true
    private var dragged: DockTile.ID?
    private(set) var highlight = Highlight()
    private var pictures: [PictureKey: CGImage] = [:]
    private var token: NSObjectProtocol?

    /// - lit: the one tile, or part with an open panel, that has the light. `BarView` decides.
    /// - owner: whose preview or panel is open.
    struct Highlight: Equatable { var lit, pressed, owner: DockTile.ID? }
    private struct PictureKey: Hashable { var state: TaskbarButton.State; var size: CGSize; var scale: CGFloat; var appearance: String }

    private(set) var hovered: Taskbar.Part?
    private var pressed: Taskbar.Part? { didSet { if pressed != oldValue { changePart(oldValue, pressed) { $0.isPressed = $1 } } } }
    private var pressBegan: Taskbar.Part?

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    private var pixels: CGFloat { window?.backingScaleFactor ?? 2 }

    /// - bar: nil for a picture of a bar.
    init(_ taskbar: Taskbar, in bar: BarView?) {
        self.taskbar = taskbar
        self.bar = bar
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(buttonHost)
        addSubview(partHost)
        // The running mark has the system's accent.
        token = NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification, object: nil, queue: .main) {
            [weak self] _ in self?.forgetPictures()
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { token.map(NotificationCenter.default.removeObserver) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func forgetPictures() {
        pictures = [:]
        redraw(duration: 0)
    }

    // MARK: Contents

    /// - origin: of the bar's view, on screen.
    func show(_ tiles: [DockTile], layout: BarLayout, origin: CGPoint, showsMarks: Bool, dragged: DockTile.ID?, duration: TimeInterval) {
        // Which app is in front shows at once. Only what moves to another place glides there.
        let duration = self.layout == layout ? 0 : duration
        self.tiles = tiles
        self.layout = layout
        self.showsMarks = showsMarks
        self.dragged = dragged
        // Everything in here is measured from the bar's own corner.
        frame = layout.bar.offsetBy(dx: -origin.x, dy: -origin.y)
        partHost.frame = bounds
        showParts(layout)
        redraw(duration: duration)
    }

    private func local(_ rect: CGRect) -> CGRect {
        layout.map { rect.offsetBy(dx: -$0.bar.minX, dy: -$0.bar.minY) } ?? rect
    }

    private var scale: CGFloat { layout.map { $0.metrics.icon / taskbar.icon } ?? 1 }

    private func redraw(duration: TimeInterval) {
        guard let layout else { return }
        CATransaction.begin()
        if duration > 0 {
            CATransaction.setAnimationDuration(duration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else { CATransaction.setDisableActions(true) }
        var unused = Set(buttons.keys)
        for slot in layout.slots where !slot.isHidden {
            guard let tile = tiles.first(where: { $0.id == slot.id }), tile.isInteractive else { continue }
            unused.remove(tile.id)
            let button = buttons[tile.id] ?? add(tile.id, at: local(slot.frame))
            button.frame = local(slot.frame)
            draw(button, tile, slot)
        }
        for id in unused { buttons.removeValue(forKey: id)?.removeFromSuperlayer() }
        CATransaction.commit()
    }

    /// A new button appears where it belongs instead of flying in from a corner.
    private func add(_ id: DockTile.ID, at frame: CGRect) -> TaskbarButton {
        let button = TaskbarButton()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        button.frame = frame
        buttonHost.addSublayer(button)
        CATransaction.commit()
        buttons[id] = button
        return button
    }

    private func state(of tile: DockTile) -> TaskbarButton.State {
        TaskbarButton.State(isRunning: tile.isRunning, isActive: tile.isActive, isHovered: highlight.lit == tile.id,
                            isPressed: highlight.pressed == tile.id,
                            isTitled: layout?.isTitled(tile.id) == true)
    }

    private func draw(_ button: TaskbarButton, _ tile: DockTile, _ slot: BarLayout.Slot) {
        let state = state(of: tile), size = button.bounds.size
        let key = PictureKey(state: state, size: size, scale: pixels, appearance: effectiveAppearance.name.rawValue)
        if pictures[key] == nil {
            if pictures.count > 120 { pictures = [:] }
            pictures[key] = TaskbarDrawing.picture(size: size, scale: pixels, appearance: effectiveAppearance) {
                theme.drawButton(state, in: $0, scale: scale, isDark: isDark)
            }
        }
        var mark: TaskbarButton.Mark?
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if showsMarks, tile.isRunning { mark = theme.mark(state, in: CGRect(origin: .zero, size: size), scale: scale, isDark: isDark) }
        }
        button.show(plate: pictures[key], mark: mark, scale: pixels)
        button.opacity = dragged == tile.id ? 0 : 1
        let icon = slot.icon.maxX - slot.frame.minX
        var attributes: [NSAttributedString.Key: Any] = [:]
        effectiveAppearance.performAsCurrentDrawingAppearance { attributes = theme.title(state, scale: scale, isDark: isDark) }
        button.show(title: tile.name, from: state.isTitled ? icon + 5 * scale : nil, to: size.width - 6 * scale,
                    attributes: attributes, look: state.hashValue ^ (isDark ? 1 : 0), scale: pixels)
    }

    // MARK: Highlight

    /// Lit in the very next frame, wherever the pointer goes: no fade in, and nothing
    /// left behind on the way to the next item. Only leaving them all fades, briefly.
    private static let fadeOut = 0.06

    func highlight(_ new: Highlight) {
        for (part, entry) in parts {
            if entry.model.isOpen != (part.id == new.owner) { entry.model.isOpen.toggle() }
            if entry.model.keepsLight != (part.id == new.lit) { entry.model.keepsLight.toggle() }
        }
        guard new != highlight else { return }
        let changed = [new.lit, new.pressed, highlight.lit, highlight.pressed].compactMap { $0 }
        highlight = new
        guard let layout else { return }
        // The next item is lit: whatever is still fading goes out now.
        if new.lit != nil || hovered != nil { buttons.values.forEach { $0.stopFading() } }
        let isLeaving = new.lit == nil && hovered == nil
        CATransaction.begin()
        if isLeaving {
            CATransaction.setAnimationDuration(Self.fadeOut)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else { CATransaction.setDisableActions(true) }
        for id in Set(changed) {
            guard let button = buttons[id], let slot = layout.slot(id), let tile = tiles.first(where: { $0.id == id }) else { continue }
            draw(button, tile, slot)
        }
        CATransaction.commit()
    }

    // MARK: Parts

    private func showParts(_ layout: BarLayout) {
        var unused = Set(parts.keys)
        for slot in layout.parts {
            unused.remove(slot.part)
            let (model, view) = parts[slot.part] ?? {
                let model = TaskbarPartModel(slot.part)
                model.scale = scale
                let host = NSHostingView(rootView: theme.view(of: slot.part, model))
                host.sizingOptions = []
                partHost.addSubview(host)
                parts[slot.part] = (model, host)
                return (model, host)
            }()
            if model.scale != scale { model.scale = scale }
            if model.isCompact != slot.isCompact { model.isCompact = slot.isCompact }
            if slot.part == .overflow {
                let hidden = Set(layout.slots.filter(\.isHidden).map(\.id)), apps = tiles.filter { hidden.contains($0.id) }
                let hides = TaskbarButton.State(isRunning: apps.contains(where: \.isRunning), isActive: apps.contains(where: \.isActive))
                if model.hides != hides { model.hides = hides }
            }
            view.frame = local(slot.frame)
        }
        for part in unused { parts.removeValue(forKey: part)?.view.removeFromSuperview() }
    }

    private func changePart(_ old: Taskbar.Part?, _ new: Taskbar.Part?, _ set: (TaskbarPartModel, Bool) -> Void) {
        if let old, let model = parts[old]?.model { set(model, false) }
        if let new, let model = parts[new]?.model { set(model, true) }
    }

    // MARK: Mouse. Each returns true when the event was for a part.

    private var actions: TaskbarActions? { bar?.actions as? TaskbarActions }

    /// - point: on screen; nil when the pointer left the bar.
    /// - Returns: whether it is on another part now.
    func pointerMoved(to point: CGPoint?) -> Bool {
        let part = point.flatMap { layout?.part(at: $0)?.part }
        guard part != hovered else { return false }
        let old = hovered
        hovered = part
        if part != nil { buttons.values.forEach { $0.stopFading() } }
        let under = part == nil ? point.flatMap { layout?.slot(at: $0) } : nil
        let isLeaving = part == nil && tiles.first { $0.id == under?.id }?.isInteractive != true
        withAnimation(isLeaving ? .easeOut(duration: Self.fadeOut) : nil) { changePart(old, part) { $0.isHovered = $1 } }
        return true
    }

    private var announced: Taskbar.Part?
    var isAnnounced: Bool { announced == hovered }

    /// Names come after the light, as for tiles.
    func announceHover() {
        guard !isAnnounced, let bar else { return }
        announced = hovered
        actions?.pointer(on: hovered, in: bar)
    }

    func press(at point: CGPoint) -> Bool {
        guard let part = layout?.part(at: point)?.part else { return false }
        pressBegan = part
        pressed = part
        return true
    }

    func drag(to point: CGPoint) -> Bool {
        guard let pressBegan else { return false }
        pressed = layout?.part(at: point)?.part == pressBegan ? pressBegan : nil
        return true
    }

    func release() -> Bool {
        guard pressBegan != nil else { return false }
        let part = pressed
        pressBegan = nil
        pressed = nil
        if let part { perform(part) }
        return true
    }

    func menu(at point: CGPoint) -> Bool {
        guard let part = layout?.part(at: point)?.part else { return false }
        showMenu(for: part)
        return true
    }

    func perform(_ part: Taskbar.Part) { if let bar { actions?.click(part, in: bar) } }
    func showMenu(for part: Taskbar.Part) { if let bar { actions?.showMenu(for: part, in: bar) } }

    // MARK: Accessibility

    var accessibleParts: [(part: Taskbar.Part, name: String, frame: CGRect)] {
        (layout?.parts ?? []).map { ($0.part, $0.part.spokenName, $0.frame) }
    }

    /// Holds the parts' views without taking the mouse from the bar.
    private final class PartHost: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension Taskbar.Part {
    var spokenName: String {
        switch self {
        case .start: "Start"
        case .search: "Search"
        case .overflow: "More apps"
        case .tray: "Menu bar apps"
        case .status: TrayStatus.current.spoken
        case .network: TrayStatus.current.lines[0]
        case .volume: TrayStatus.current.lines[1]
        case .battery: TrayStatus.current.lines.last ?? ""
        case .notifications: "Notification Center"
        case .clock: TrayClock.tooltip(Date())
        case .showDesktop: "Show desktop"
        }
    }
}
