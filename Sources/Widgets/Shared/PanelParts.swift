import AppKit
import SwiftUI

private struct ClosePanelKey: EnvironmentKey { static let defaultValue: () -> Void = {} }

extension EnvironmentValues {
    var closePanel: () -> Void {
        get { self[ClosePanelKey.self] }
        set { self[ClosePanelKey.self] = newValue }
    }
}

/// The last line of a panel, as in Apple's own menu bar panels: opens the app
/// or settings the panel is a small version of.
struct PanelLink: View {
    var title: String
    var open: () -> Void
    @Environment(\.closePanel) private var close
    @State private var hovering = false

    init(_ title: String, open: @escaping () -> Void) {
        self.title = title
        self.open = open
    }

    init(_ title: String, app bundleID: String) {
        self.init(title) { NSWorkspace.shared.openApp(bundleID) }
    }

    var body: some View {
        VStack(spacing: 5) {
            Divider().opacity(0.7).padding(.horizontal, 10)
            Button { close(); open() } label: {
                Text(title).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).frame(height: 26).contentShape(shape)
                    .background { shape.fill(Color.primary.opacity(hovering ? 0.1 : 0)) }
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
        }
        .padding(.horizontal, 8).padding(.bottom, 8)
    }

    private var shape: some InsettableShape { RoundedRectangle(cornerRadius: 9, style: .continuous) }
}

/// BetterDock stays in the background while its panel has the keyboard. SwiftUI
/// would draw every control in it as if it were switched off.
struct DrawnAsActive: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) { content.environment(\.appearsActive, true) }
        else { content.environment(\.controlActiveState, .key) }
    }
}

/// A panel whose content changes size grows away from the bar. Left alone, the
/// window keeps its top edge and grows over it.
struct PanelAnchor: NSViewRepresentable {
    var edge: DockEdge

    func makeNSView(context: Context) -> NSView { Anchor(edge: edge) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Anchor: NSView {
        private let edge: DockEdge
        private var last = CGRect.zero
        private var tokens: [NSObjectProtocol] = []

        init(edge: DockEdge) {
            self.edge = edge
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError() }
        deinit { forget() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func forget() {
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens = []
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forget()
            guard let window else { return }
            tokens = [NSWindow.didResizeNotification, NSWindow.didMoveNotification].map { name in
                // No queue: it has to be in place before the new size is drawn.
                NotificationCenter.default.addObserver(forName: name, object: window, queue: nil) { [weak self] _ in self?.settle() }
            }
        }

        private func settle() {
            guard let window else { return }
            defer { last = window.frame }
            guard window.isVisible, last.size != window.frame.size, last.width > 0 else { return }
            let size = window.frame.size
            var origin = switch edge {
            case .bottom: CGPoint(x: last.midX - size.width / 2, y: last.minY)
            case .left: CGPoint(x: last.minX, y: last.midY - size.height / 2)
            case .right: CGPoint(x: last.maxX - size.width, y: last.midY - size.height / 2)
            }
            if let area = window.screen?.visibleFrame { origin.y = min(origin.y, area.maxY + GlassPopover.margin - size.height) }
            if origin != window.frame.origin { window.setFrameOrigin(CGPoint(x: origin.x.rounded(), y: origin.y.rounded())) }
        }
    }
}
