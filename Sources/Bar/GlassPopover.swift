import AppKit
import SwiftUI

/// A glass panel that opens from a tile: folders and widgets.
/// It can take the keyboard for typing without activating BetterDock.
final class GlassPopover {
    private final class Panel: FloatingPanel {
        var cancel: () -> Void = {}
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { cancel() }
    }

    final class State: ObservableObject { @Published var isOpen = false }

    private(set) var owner: DockTile.ID?
    var onClose: () -> Void = {}
    private var panel: Panel?
    private var motion: PanelMotion?
    private var state = State()
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    /// Glass needs room around it for its shadow.
    static let margin: CGFloat = 28
    /// For content that opens and closes in its own way.
    static let duration = 0.18

    var isVisible: Bool { panel != nil }

    /// Where a taskbar's panels stand, which have no tail to point with.
    struct Placement {
        var gap: CGFloat
        /// Kept free at the sides of the screen.
        var inset: CGFloat
        /// The left end of a panel this wide, on screen.
        var left: (_ width: CGFloat) -> CGFloat
    }

    /// - content: decides its own size.
    /// - radius: the panel's corners; nil when the content draws its own surface.
    /// - movesItself: the content opens and closes in its own way, by `isPopoverOpen` in its environment.
    func show(_ content: some View, for owner: DockTile.ID, from anchor: CGRect, edge: DockEdge, on screen: NSScreen,
              radius: CGFloat? = 26, appearance: NSAppearance? = nil, movesItself: Bool = false, placement: Placement? = nil) {
        close(animated: false)
        self.owner = owner
        state = State()
        let host = FirstMouseHostingView(rootView: Shell(state: state, radius: radius, content: AnyView(content)))
        let size = host.fittingSize
        let gap = placement?.gap ?? 10, margin = Self.margin
        var origin = switch edge {
        case .bottom: CGPoint(x: anchor.midX - size.width / 2, y: anchor.maxY + gap - margin)
        case .left: CGPoint(x: anchor.maxX + gap - margin, y: anchor.midY - size.height / 2)
        case .right: CGPoint(x: anchor.minX - gap + margin - size.width, y: anchor.midY - size.height / 2)
        }
        if let placement { origin.x = placement.left(size.width - margin * 2) - margin }
        let inset = placement?.inset ?? 8
        let area = CGRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width,
                          height: screen.visibleFrame.maxY - screen.frame.minY).insetBy(dx: inset - margin, dy: inset - margin)
        origin.x = min(max(origin.x, area.minX), area.maxX - size.width).rounded()
        origin.y = min(max(origin.y, area.minY), area.maxY - size.height).rounded()

        let rises = placement != nil && !movesItself
        // A taskbar's panel comes out from behind the bar.
        let panel = Panel(level: rises ? NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) - 1) : .popUpMenu)
        panel.appearance = appearance
        panel.cancel = { [weak self] in self?.close() }
        panel.contentView = host
        let home = CGRect(origin: origin, size: size)
        let motion = PanelMotion(panel, home: home, style: movesItself ? .none : rises ? .rise(size.height - margin + gap) : .lift(edge), on: screen)
        self.panel = panel
        self.motion = motion
        state.isOpen = true
        panel.setFrame(home, display: false)
        motion.open {
            #if DEBUG
            if PanelMotion.strength < 1 { panel.ignoresMouseEvents = true; return panel.orderFrontRegardless() }
            #endif
            panel.makeKeyAndOrderFront(nil)
        }
        watch(panel, on: screen.frame)
    }

    private func watch(_ panel: Panel, on frame: CGRect) {
        let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: presses, handler: { [weak self] _ in self?.close() }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: presses, handler: { [weak self, weak panel] event in
            // The bar decides itself what a click on a tile does to an open popover.
            if let window = event.window, window !== panel, !(window is FloatingPanel), window.sheetParent !== panel { self?.close() }
            return event
        }) { monitors.append(monitor) }
        let workspace = NSWorkspace.shared.notificationCenter
        // Another app that comes to the front takes the keyboard with it. Not while something is dragged out of the panel.
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in if NSEvent.pressedMouseButtons == 0 { self?.close() }
            }))
        }
        // Also sent when only the Dock moved. Close when this screen is gone or changed.
        observers.append((.default, NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                if !NSScreen.screens.contains(where: { $0.frame == frame }) { self?.close() }
            }))
    }

    func close(animated: Bool = true) {
        guard let panel else { return }
        self.panel = nil
        owner = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        state.isOpen = false
        // On its way out it is no longer there for the pointer.
        panel.ignoresMouseEvents = true
        // Frees the whole view tree with the panel.
        let gone = {
            panel.orderOut(nil)
            panel.contentView = nil
        }
        if animated, let motion { motion.close(gone) } else { DispatchQueue.main.async(execute: gone) }
        motion = nil
        onClose()
    }

    private struct Shell: View {
        @ObservedObject var state: State
        var radius: CGFloat?
        var content: AnyView

        var body: some View {
            Group {
                if let radius { content.glassSlab(cornerRadius: radius) } else { content }
            }
            .padding(GlassPopover.margin)
            .environment(\.isPopoverOpen, state.isOpen)
        }
    }
}

private struct PopoverOpenKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// False just before a popover's content appears and while it goes away.
    var isPopoverOpen: Bool {
        get { self[PopoverOpenKey.self] }
        set { self[PopoverOpenKey.self] = newValue }
    }
}
