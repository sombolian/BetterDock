import AppKit
import ApplicationServices
import Combine
import os

/// Sends a window into its tile when its own yellow button is clicked.
///
/// macOS animates that toward Apple's hidden Dock, and can't be told another
/// place. So the click itself is taken over. A press on a title bar could still
/// become a drag, but one on this button has a single meaning. Whatever isn't
/// exactly that click stays with macOS: with a modifier key, in full screen, on a
/// window that wouldn't fly.
///
/// Main thread only, except where noted.
final class MinimizeButton {
    /// Which of these windows would go into their tile right now.
    var flyable: ([WindowInfo]) -> Set<WindowInfo.ID> = { _ in [] }
    /// The mouse button has gone down on this window's button.
    var onPress: (WindowInfo) -> Void = { _ in }

    private let engine = WindowEngine.shared
    private let tap = ClickTap()
    private var subscription: AnyCancellable?
    private var apps: [pid_t: ButtonReader] = [:]
    private var buttons: [WindowInfo.ID: Button] = [:]
    private var shown: [WindowInfo.ID: Shape] = [:]
    private var isDue = false

    /// Everything about a window that matters here. Its title doesn't, and changes all the time.
    private struct Shape: Equatable {
        var frame: CGRect
        var isAway: Bool
        init(_ w: WindowInfo) { frame = w.frame; isAway = w.isMinimized || w.isHidden || w.isFullscreen || !w.isOnCurrentSpace }
    }
    private struct Button {
        /// The window's size when we asked.
        var size: CGSize
        /// nil: it has none, or can't be minimized at the moment.
        var place: CGRect?
        var asked: TimeInterval
    }

    /// Read by the tap's thread. This kind of lock lends its holder the priority of who waits.
    private let targets = OSAllocatedUnfairLock(initialState: [ButtonPress.Target]())
    // Only on the tap's thread.
    private var press = ButtonPress()
    private var isDisabled = Flag()

    func start() {
        guard subscription == nil else { return }
        // Looked up now, not while the first click waits.
        _ = TopWindow.at(.zero)
        tap.takes = { [unowned self] in takes($0, $1) }
        tap.onGap = { [unowned self] in press.forget() }
        subscription = engine.changed.sink { [weak self] in self?.windowsChanged() }
        refresh()
    }

    func stop() {
        subscription = nil
        publish([])
        apps = [:]
        buttons = [:]
        shown = [:]
    }

    // MARK: Where the buttons are

    private func windowsChanged() {
        guard !isDue else { return }
        let now = Dictionary(engine.windows.map { ($0.id, Shape($0)) }, uniquingKeysWith: { first, _ in first })
        if now != shown { refreshSoon() }
    }

    /// The bar has changed: a window may have a tile now, or none any more.
    func refreshSoon() {
        guard !isDue, subscription != nil else { return }
        isDue = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.isDue = false
            self?.refresh()
        }
    }

    func refresh() {
        guard subscription != nil else { return }
        let all = engine.windows
        shown = Dictionary(all.map { ($0.id, Shape($0)) }, uniquingKeysWith: { first, _ in first })
        let ids = Set(shown.keys), pids = Set(all.map(\.pid))
        buttons = buttons.filter { ids.contains($0.key) }
        apps = apps.filter { pids.contains($0.key) }

        guard AXIsProcessTrusted(), Self.macAnimates else { return publish([]) }
        let here = all.filter { !Shape($0).isAway }, flying = flyable(here), now = ProcessInfo.processInfo.systemUptime
        var targets: [ButtonPress.Target] = []
        for window in here where flying.contains(window.id) {
            let known = buttons[window.id]
            if known?.size != window.frame.size || known?.place == nil && now - known!.asked > 2 { ask(window) }
            if let place = known?.place, known?.size == window.frame.size {
                targets.append(.init(window: window.id, pid: window.pid, windowID: window.windowID, frame: window.frame, button: place))
            }
        }
        publish(targets)
    }

    private func ask(_ window: WindowInfo) {
        let app = apps[window.pid] ?? ButtonReader(window.pid)
        apps[window.pid] = app
        app.find(window.windowID) { [weak self] size, place in
            guard let self, self.subscription != nil, let size else { return }
            let old = self.buttons[window.id]
            self.buttons[window.id] = Button(size: size, place: place, asked: ProcessInfo.processInfo.systemUptime)
            if old?.place != place || old?.size != size { self.refresh() }
        }
    }

    private func publish(_ targets: [ButtonPress.Target]) {
        // The old ones are let go outside.
        _ = self.targets.withLock { held in defer { held = targets }; return held }
        tap.setWanted(!targets.isEmpty)
    }

    /// The user can switch window animations off for the whole Mac. Reduce Motion
    /// is something else: then the window fades into its tile.
    private static var macAnimates: Bool { UserDefaults.standard.object(forKey: "NSAutomaticWindowAnimationsEnabled") as? Bool != false }

    // MARK: Clicks, on the tap's thread

    private func takes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .leftMouseDown:
            let targets = targets.withLock { $0 }
            let verdict = press.down(at: event.location, clicks: event.getIntegerValueField(.mouseEventClickState), flags: event.flags,
                                     now: now, targets: targets, top: TopWindow.at)
            if case .pressed(let target) = verdict { pressed(target) }
            if press.isHeld { tap.watchDrags(true) }
            return verdict.isOurs
        case .leftMouseUp:
            guard press.isHeld else { return false }
            tap.watchDrags(false)
            let verdict = press.up(at: event.location, now: now)
            if case .clicked(let target) = verdict { clicked(target, isDisabled) }
            return verdict.isOurs
        case .leftMouseDragged:
            return press.isHeld
        default:
            return false
        }
    }

    /// The button can have been disabled since we last asked. There is time to
    /// find out until it is released.
    private func pressed(_ target: ButtonPress.Target) {
        let flag = Flag()
        isDisabled = flag
        DispatchQueue.main.async { [weak self] in
            self?.engine.windows.first { $0.id == target.window }.map { self?.onPress($0) }
            self?.apps[target.pid]?.ask(target.windowID) { if $0 == false { flag.raise() } }
        }
    }

    /// The app never hears of this click, so it must not get lost.
    private func clicked(_ target: ButtonPress.Target, _ isDisabled: Flag) {
        let isDone = Flag()
        DispatchQueue.main.async { [weak self] in
            guard let self, isDone.raise(), !isDisabled.isUp else { return }
            guard let window = self.engine.windows.first(where: { $0.id == target.window }) else { return ButtonReader.minimize(target) }
            // Goes our way if it still can, and macOS's way if not. Asked of a
            // window that is minimized already, it would bring it back.
            if !window.isMinimized { self.engine.perform(.minimize, on: window) }
        }
        // We are busy ourselves. Better the old animation than none.
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.5) {
            if isDone.raise(), !isDisabled.isUp { ButtonReader.minimize(target) }
        }
    }
}

/// Asks one app about its buttons, on a queue of its own: one that hangs only delays itself.
private final class ButtonReader {
    private let pid: pid_t
    private let queue: DispatchQueue
    /// Only on `queue`.
    private var known: [CGWindowID: AXUIElement] = [:]

    init(_ pid: pid_t) {
        self.pid = pid
        queue = DispatchQueue(label: "buttons.\(pid)", qos: .userInitiated)
    }

    /// Answers on the main thread: the window's size, and its button seen from the
    /// top left corner. No size means that the app didn't answer.
    func find(_ id: CGWindowID, _ done: @escaping (CGSize?, CGRect?) -> Void) {
        queue.async { [self] in
            let window = window(id), frame = window?.frame
            var place: CGRect?
            if let frame, let button = window?.element(kAXMinimizeButtonAttribute), button.flag(kAXEnabledAttribute) != false {
                place = button.frame?.offsetBy(dx: -frame.minX, dy: -frame.minY)
            }
            // Something that isn't a small button in the top strip is not what we are looking for.
            if let found = place, let frame, !Self.isPlausible(found, in: frame.size) { place = nil }
            DispatchQueue.main.async { done(frame?.size, place) }
        }
    }

    /// Answers on `queue`, nil when the app doesn't say.
    func ask(_ id: CGWindowID, _ done: @escaping (Bool?) -> Void) {
        queue.async { [self] in done(window(id)?.element(kAXMinimizeButtonAttribute)?.flag(kAXEnabledAttribute)) }
    }

    private func window(_ id: CGWindowID) -> AXUIElement? {
        if let element = known[id], element.windowID == id { return element }
        let all = AXUIElementCreateApplication(pid).limited(0.4).value(kAXWindowsAttribute) as? [AXUIElement] ?? []
        known = Dictionary(all.map { ($0.windowID, $0.limited(0.4)) }, uniquingKeysWith: { first, _ in first })
        return known[id]
    }

    static func isPlausible(_ button: CGRect, in window: CGSize) -> Bool {
        (6...40).contains(button.width) && (6...40).contains(button.height)
            && button.minX >= 0 && button.maxX <= window.width && button.minY >= 0 && button.maxY <= min(80, window.height)
    }

    /// The way macOS does it. On any thread but the main one, or with a short wait.
    static func minimize(_ target: ButtonPress.Target) {
        DispatchQueue.global(qos: .userInteractive).async {
            let all = AXUIElementCreateApplication(target.pid).limited(0.4).value(kAXWindowsAttribute) as? [AXUIElement] ?? []
            all.first { $0.windowID == target.windowID }?.set(kAXMinimizedAttribute, true)
        }
    }
}

/// Which window is really on top at a point. On any thread.
enum TopWindow {
    private typealias Find = @convention(c) (Int32, Int32, Int32, Int32, UnsafePointer<CGPoint>, UnsafeMutablePointer<CGPoint>,
                                             UnsafeMutablePointer<UInt32>, UnsafeMutablePointer<Int32>) -> Int32
    private static let find = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        .flatMap { dlsym($0, "SLSFindWindowAndOwner") }.map { unsafeBitCast($0, to: Find.self) }

    /// nil when macOS won't say. Then no click is ours.
    static func at(_ point: CGPoint) -> ButtonPress.Top? {
        guard let find, SystemCalls.connection != 0 else { return nil }
        var point = point, inside = CGPoint.zero, window: UInt32 = 0, owner: Int32 = 0
        guard find(SystemCalls.connection, 0, 1, 0, &point, &inside, &window, &owner) == 0, window != 0 else { return nil }
        return (window, inside)
    }
}
