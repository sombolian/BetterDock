import AppKit

/// What a click on an app does. Pure, so every case can be tested. Every answer
/// is something the user sees happen.
enum ClickAction: Equatable {
    case launch
    /// Bring the process forward. Without windows that sends "reopen".
    case activate(pid_t)
    case focus(WindowInfo.ID)
    case minimize(WindowInfo.ID)
    case showPreview, closePreview

    /// Who opened the preview of this app.
    enum Preview { case closed, byHovering, byClick }

    /// - pids: the tile's instances, most recently used first.
    /// - windows: the windows of all of them, most recently used first.
    /// - previewed: how many of those a preview would show.
    /// - isBehind: the app is in front, but its window is not what the user is looking at.
    /// - justOpened: the window the last click brought forward a moment ago. macOS
    ///   takes a while to say so, and a second click must not wait for that.
    /// - justMinimized: the same for one it has put away.
    static func decide(pids: [pid_t], windows: [WindowInfo], previewed: Int, front: pid_t?, preview: Preview,
                       minimizes: Bool, isBehind: Bool = false, justOpened: WindowInfo.ID? = nil,
                       justMinimized: WindowInfo.ID? = nil) -> ClickAction {
        guard let first = pids.first else { return .launch }
        if let window = windows.first(where: { $0.id == justMinimized }) { return .focus(window.id) }
        if minimizes, let window = windows.first(where: { $0.id == justOpened }), !window.isMinimized, !window.isFullscreen { return .minimize(window.id) }
        guard let recent = recent(windows) else { return .activate(first) }
        // Not what the user is looking at: a click always brings it there.
        guard let front, pids.contains(front), isInView(recent), !isBehind else { return .focus(recent.id) }
        if minimizes && !recent.isFullscreen { return .minimize(recent.id) }
        // Already in front, and not to be minimized. The preview is an answer too.
        if previewed > 0 { return preview == .byClick ? .closePreview : .showPreview }
        return .focus(recent.id)
    }

    /// The window used last, if possible one that is in view already. Without
    /// any, the minimized one used last.
    static func recent(_ windows: [WindowInfo]) -> WindowInfo? {
        windows.first(where: isInView) ?? windows.first { !$0.isMinimized } ?? windows.first
    }

    private static func isInView(_ window: WindowInfo) -> Bool {
        !window.isMinimized && !window.isHidden && window.isOnCurrentSpace
    }

    /// Whether another app's window lies over this one. An app can be in front
    /// without its windows: Finder is, after a click on the desktop.
    /// - order: the ids of the windows on screen, front to back, with their frames.
    /// - others: windows of other apps. Anything else on screen, such as an invisible overlay, covers nothing.
    static func isCovered(_ window: WindowInfo, order: [(id: CGWindowID, frame: CGRect)], others: Set<CGWindowID>) -> Bool {
        for surface in order {
            if surface.id == window.windowID { return false }
            // A little of it is always hidden by something. What counts is whether it can still be seen.
            let shared = surface.frame.intersection(window.frame)
            if others.contains(surface.id), !shared.isNull, shared.width * shared.height > 0.3 * window.frame.width * window.frame.height { return true }
        }
        return false
    }
}

/// What the keys held during a click on an app ask for, as in Apple's Dock.
/// Shift is ours.
enum ClickModifier: Equatable {
    case none, newInstance, reveal
    /// Hides the app the user comes from.
    case hidesPrevious
    case hidesOthers

    init(_ flags: NSEvent.ModifierFlags) {
        self = if flags.isSuperset(of: [.command, .option]) { .hidesOthers }
            else if flags.contains(.command) { .reveal }
            else if flags.contains(.option) { .hidesPrevious }
            else if flags.contains(.shift) { .newInstance }
            else { .none }
    }
}

/// macOS can hand back a copy of an app that is just quitting, or refuse to open
/// one because of it. That passes. Everything else, above all a question the
/// user has answered with Cancel, must not be asked again.
enum LaunchRetry {
    static func isWorthIt(attempt: Int, wasRunning: Bool, failed: Bool, gotQuittingCopy: Bool) -> Bool {
        attempt < 4 && (gotQuittingCopy || failed && wasRunning)
    }
}
