import AppKit

/// What can be read from another app's window and asked of it. Every call may
/// wait for that app, so none belongs on the main thread. Tests bring an
/// invented window.
protocol WindowBody: AnyObject {
    /// In Quartz coordinates, as the app itself says. nil when it doesn't answer.
    var frame: CGRect? { get }
    var isMinimized: Bool? { get }
    var isAppHidden: Bool? { get }
    var isOnScreen: Bool { get }
    /// What the window server shows of it at this moment, also halfway through
    /// an animation. nil while it shows nothing.
    var shown: CGRect? { get }
    /// Closed, or its app has quit.
    var isGone: Bool { get }
    func move(to origin: CGPoint)
    func setFrame(_ frame: CGRect)
    func minimize(_ on: Bool)
    /// In front of the app's other windows.
    func raise()
    func hideApp()
    func showApp()
}

final class AXBody: WindowBody {
    private let app: NSRunningApplication
    private let id: CGWindowID
    private lazy var application = AXUIElementCreateApplication(app.processIdentifier).limited(0.4)
    /// Some apps ease every move while an assistive app watches. Asked once: a
    /// question right before a move can cost the moment it was meant for.
    private lazy var eases = application.flag("AXEnhancedUserInterface") == true
    private lazy var element: AXUIElement? = {
        let windows = application.value(kAXWindowsAttribute) as? [AXUIElement] ?? []
        return windows.first { $0.windowID == id }?.limited(0.4)
    }()

    init(_ app: NSRunningApplication, _ id: CGWindowID) {
        self.app = app
        self.id = id
    }

    var frame: CGRect? { element?.frame }
    var isMinimized: Bool? { element?.flag(kAXMinimizedAttribute) }
    var isAppHidden: Bool? { application.flag(kAXHiddenAttribute) }
    var isOnScreen: Bool { shown != nil }
    var shown: CGRect? { WindowServer.surfaces([id])[id].flatMap { $0.isOnScreen ? $0.frame : nil } }
    var isGone: Bool { app.isTerminated || WindowServer.surfaces([id])[id] == nil }

    func move(to origin: CGPoint) {
        guard let element else { return }
        if eases { application.set("AXEnhancedUserInterface", false) }
        defer { if eases { application.set("AXEnhancedUserInterface", true) } }
        var origin = origin
        if let value = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value) }
    }

    func setFrame(_ frame: CGRect) { _ = element.flatMap { WindowActions.setFrame(frame, of: $0) } }
    func minimize(_ on: Bool) { element?.set(kAXMinimizedAttribute, on) }
    func raise() { element?.act(kAXRaiseAction) }

    /// Through Accessibility the app does it itself and says when. A busy one
    /// must not hold up whoever is watching the clock.
    func hideApp() {
        let application = application
        DispatchQueue.global(qos: .userInteractive).async { application.set(kAXHiddenAttribute, true) }
    }

    func showApp() { app.unhide() }
}
