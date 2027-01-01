import AppKit
import SwiftUI

/// Something a widget shows. It works only while a view that shows it can be
/// seen: not behind a full-screen app, in a hidden bar or on a sleeping screen.
class LiveSource: ObservableObject {
    private var views = Set<ObjectIdentifier>()
    private var visible = Set<ObjectIdentifier>()

    /// The first view of it was added, wherever it is.
    func attach() {}
    /// The last view of it is gone.
    func detach() {}
    /// It can be seen now. Whatever it last knew may be old.
    func start() {}
    func stop() {}

    var isLive: Bool { !visible.isEmpty }

    fileprivate func report(_ view: ObjectIdentifier, exists: Bool, isVisible: Bool) {
        let hadViews = !views.isEmpty, wasLive = isLive
        if exists { views.insert(view) } else { views.remove(view) }
        if exists, isVisible { visible.insert(view) } else { visible.remove(view) }
        if !hadViews, !views.isEmpty { attach() }
        if isLive != wasLive { isLive ? start() : stop() }
        if hadViews, views.isEmpty { detach() }
    }
}

extension View {
    /// Keeps a source running for as long as this view can be seen.
    func watches(_ source: LiveSource) -> some View {
        // The stack keeps one probe while the view inside switches between states.
        ZStack { self }.background(ScreenProbe(source: source).accessibilityHidden(true))
    }
}

/// Knows whether its place on screen can be seen, without ever asking twice:
/// windows, the sliding bar and the display all say when they change.
private struct ScreenProbe: NSViewRepresentable {
    var source: LiveSource

    func makeNSView(context: Context) -> Probe { Probe(source: source) }
    func updateNSView(_ view: Probe, context: Context) {}
    static func dismantleNSView(_ view: Probe, coordinator: ()) { view.end() }

    final class Probe: NSView {
        private let source: LiveSource
        private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
        private var screenSleeps = false
        private var last: (exists: Bool, isVisible: Bool) = (false, false)

        init(source: LiveSource) {
            self.source = source
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError() }
        deinit { end() }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            forget()
            guard let window else { return end() }
            func on(_ center: NotificationCenter, _ name: Notification.Name, _ object: Any?, _ act: @escaping (Probe) -> Void) {
                tokens.append((center, center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in self.map(act) }))
            }
            on(.default, NSWindow.didChangeOcclusionStateNotification, window) { $0.look() }
            // An auto-hiding bar slides out of its window.
            var parent = superview
            while let view = parent {
                on(.default, NSView.frameDidChangeNotification, view) { $0.look() }
                parent = view.superview
            }
            let workspace = NSWorkspace.shared.notificationCenter
            on(workspace, NSWorkspace.screensDidSleepNotification, nil) { $0.screenSleeps = true; $0.look() }
            on(workspace, NSWorkspace.screensDidWakeNotification, nil) { $0.screenSleeps = false; $0.look() }
            // After layout, when there is a frame, and outside SwiftUI's own update.
            DispatchQueue.main.async { [weak self] in self?.look() }
        }

        private func look() {
            guard let window else { return }
            #if DEBUG
            if TestSamples.countsAsVisible { return tell(exists: true, isVisible: true) }
            #endif
            let frame = convert(bounds, to: nil)
            let shown = window.occlusionState.contains(.visible) && !screenSleeps
                && window.contentView.map { $0.bounds.intersects(frame) } == true
            tell(exists: true, isVisible: shown)
        }

        private func forget() {
            tokens.forEach { $0.0.removeObserver($0.1) }
            tokens = []
        }

        func end() {
            forget()
            tell(exists: false, isVisible: false)
        }

        private func tell(exists: Bool, isVisible: Bool) {
            guard last != (exists, isVisible) else { return }
            last = (exists, isVisible)
            source.report(ObjectIdentifier(self), exists: exists, isVisible: isVisible)
        }
    }
}
