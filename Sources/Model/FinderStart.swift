import ApplicationServices
import Foundation

/// What to do after a click that started Finder. Pure, so it can be tested.
enum FinderStart {
    enum Step: Equatable { case wait, ask, done }

    static func needsWindow(bundleID: String?, openedFiles: Bool) -> Bool { bundleID == AppIdentity.finder && !openedFiles }

    /// A click on the desktop puts Finder in front and leaves its windows where
    /// they are, even behind others. Asks Finder: use it off the main thread.
    static func desktopHasFocus(_ finder: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(finder).limited(0.3)
        var window: CFTypeRef?
        switch AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) {
        case .success: return (window as! AXUIElement).value(kAXRoleAttribute) as? String != kAXWindowRole
        case .noValue: return true
        default: return false // no answer: behave like any other app
        }
    }

    /// - asked: how often Finder was asked for a window so far. The first request
    ///   can come too early for it, so there is a second one a second later.
    static func step(ready: Bool, hasWindow: Bool, asked: Int, elapsed: TimeInterval, isGone: Bool) -> Step {
        if hasWindow || isGone || elapsed > 6 { return .done }
        guard ready else { return .wait }
        switch asked {
        case 0: return .ask
        case 1: return elapsed > 1.6 ? .ask : .wait
        default: return .wait
        }
    }
}
