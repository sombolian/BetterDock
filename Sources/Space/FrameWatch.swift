import AppKit
import ApplicationServices
import Combine

/// Hears at once when an app has changed the size of one of its windows.
///
/// The window engine reads a changed window a moment later. That is right for
/// lists and previews, but a window that has just been sized to the whole screen
/// has to be answered before the screen shows it, within a few milliseconds.
/// Main thread only, except where noted.
final class FrameWatch {
    struct Event: Equatable {
        var pid: pid_t
        var windowID: CGWindowID
        var frame: CGRect
    }
    /// Never for a size the user is pulling with the mouse, nor for a full screen window.
    let resized = PassthroughSubject<Event, Never>()

    private var apps: [pid_t: App] = [:]
    /// Apps that could not be listened to yet, and when to try again.
    private var later: [pid_t: TimeInterval] = [:]
    /// Has a thread of its own: waiting for the main thread would cost the head start.
    private lazy var loop = Self.startLoop()

    func follow(_ all: Set<pid_t>) {
        let pids = all.subtracting([getpid()]) // ours are never asked from another thread
        for (pid, app) in apps where !pids.contains(pid) {
            app.stop(on: loop)
            apps[pid] = nil
        }
        later = later.filter { pids.contains($0.key) }
        let now = ProcessInfo.processInfo.systemUptime
        for pid in pids where apps[pid] == nil && now >= later[pid] ?? 0 {
            let app = App(pid) { [weak self] event in DispatchQueue.main.async { self?.resized.send(event) } }
            apps[pid] = app
            app.start(on: loop) { [weak self, weak app] in
                DispatchQueue.main.async {
                    guard let self, let app, self.apps[pid] === app else { return }
                    self.apps[pid] = nil
                    self.later[pid] = now + 5
                }
            }
        }
    }

    private static func startLoop() -> CFRunLoop {
        var loop: CFRunLoop?
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread {
            loop = CFRunLoopGetCurrent()
            // A loop without any source ends at once.
            var context = CFRunLoopSourceContext()
            CFRunLoopAddSource(loop, CFRunLoopSourceCreate(nil, 0, &context), .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "windows.resized"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return loop!
    }
}

/// One app. `heard` runs on the loop's thread, questions to the app on `queue`,
/// so an app that hangs only delays itself.
private final class App {
    private let pid: pid_t
    private let report: (FrameWatch.Event) -> Void
    private let queue: DispatchQueue
    private var observer: AXObserver?

    private let lock = NSLock()
    private var waiting: [AXUIElement] = []
    private var isReading = false
    private var hand = HandGate()

    init(_ pid: pid_t, report: @escaping (FrameWatch.Event) -> Void) {
        self.pid = pid
        self.report = report
        queue = DispatchQueue(label: "windows.\(pid).resized", qos: .userInteractive)
    }

    func start(on loop: CFRunLoop, failed: @escaping () -> Void) {
        queue.async { [self] in
            var made: AXObserver?
            guard AXObserverCreate(pid, Self.callback, &made) == .success, let made else { return failed() }
            // Asked of the app, this covers all its windows, new ones too.
            let app = AXUIElementCreateApplication(pid).limited()
            guard AXObserverAddNotification(made, app, kAXWindowResizedNotification as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success
            else { return failed() }
            observer = made
            CFRunLoopAddSource(loop, AXObserverGetRunLoopSource(made), .commonModes)
        }
    }

    func stop(on loop: CFRunLoop) {
        queue.async { [self] in
            guard let observer else { return }
            self.observer = nil
            // On the thread that calls us back, so no call can come after it.
            CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) {
                CFRunLoopRemoveSource(loop, AXObserverGetRunLoopSource(observer), .commonModes)
                withExtendedLifetime(self) {}
            }
            CFRunLoopWakeUp(loop)
        }
    }

    private static let callback: AXObserverCallback = { _, element, _, context in
        guard let context else { return }
        Unmanaged<App>.fromOpaque(context).takeUnretainedValue().heard(element)
    }

    private func heard(_ element: AXUIElement) {
        guard hand.passes(isDown: CGEventSource.buttonState(.combinedSessionState, button: .left), now: ProcessInfo.processInfo.systemUptime) else { return }
        lock.lock()
        defer { lock.unlock() }
        if !waiting.contains(where: { CFEqual($0, element) }) { waiting.append(element) }
        guard !isReading else { return }
        isReading = true
        queue.async { [self] in read() }
    }

    /// Steps of an animation that arrive meanwhile share the next reading.
    private func read() {
        while let element = next() {
            // The classic zoom keeps its app busy until the window is there, and
            // answers in that very moment. Give it the time.
            guard let frame = element.limited(2).frameUnlessFullScreen else { continue }
            let id = element.windowID
            if id != 0 { report(FrameWatch.Event(pid: pid, windowID: id, frame: frame)) }
        }
    }

    private func next() -> AXUIElement? {
        lock.lock()
        defer { lock.unlock() }
        if waiting.isEmpty { isReading = false; return nil }
        return waiting.removeFirst()
    }
}

/// Sizes that change under a pressed mouse button are the user's own, and an app
/// can be a little late in following the hand.
struct HandGate {
    static let pause = 0.3
    private var until: TimeInterval = 0

    mutating func passes(isDown: Bool, now: TimeInterval) -> Bool {
        if isDown { until = now + Self.pause }
        return now >= until
    }
}

private extension AXUIElement {
    /// Both in one question. A window that enters full screen gets the flag
    /// before the frame, and next to a camera housing that frame is the same as
    /// a zoomed window's.
    var frameUnlessFullScreen: CGRect? {
        var result: CFArray?
        let names = [kAXPositionAttribute, kAXSizeAttribute, "AXFullScreen"] as CFArray
        guard AXUIElementCopyMultipleAttributeValues(self, names, [], &result) == .success,
              let values = result as? [AnyObject], values.count == 3, values[2] as? Bool != true,
              CFGetTypeID(values[0]) == AXValueGetTypeID(), CFGetTypeID(values[1]) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(values[0] as! AXValue, .cgPoint, &frame.origin),
              AXValueGetValue(values[1] as! AXValue, .cgSize, &frame.size) else { return nil }
        return frame
    }
}
