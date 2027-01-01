import CoreGraphics
import Foundation

/// Sees left clicks on their way to the apps, and can keep one.
///
/// macOS holds a click back until a tap has answered, whichever app it is for.
/// Measured: neither switching the tap off from another thread nor closing its
/// port sets a waiting click free, and ending the process loses it. So nothing in
/// here may wait, not for our main thread and not for another app, and the tap
/// has a thread of its own. When an answer was slow all the same, the tap steps
/// aside for a while. How long macOS itself would wait is one setting for all taps
/// on the Mac, so it isn't ours to change.
final class ClickTap {
    /// On the tap's thread. True keeps the event from the apps.
    var takes: (CGEventType, CGEvent) -> Bool = { _, _ in false }
    /// On the tap's thread. Clicks may have gone past us.
    var onGap: () -> Void = {}

    /// Nearly every click takes microseconds, one on a yellow button well under a
    /// millisecond. This would already be felt.
    static let patience = 0.03

    /// Only this process's clicks: for checks that must not touch anybody else's.
    private let pid: pid_t?
    private let orders = DispatchQueue(label: "clicks.orders", qos: .userInteractive)
    private let lock = NSLock()
    // Under `lock`, which the tap's thread never takes for a click.
    private var clicks: CFMachPort?
    private var drags: CFMachPort?
    private var isWanted = false
    private var leaving: DispatchWorkItem?
    private var isPaused = false
    private var isStarting = false
    private var care = TapCare()

    init(only pid: pid_t? = nil) { self.pid = pid }

    /// Off while there is nothing to take: then no click passes through here at all.
    func setWanted(_ wanted: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if !wanted {
            guard isWanted, leaving == nil else { return }
            // A press may be held right now. Its release still has to come here.
            let leave = DispatchWorkItem { [self] in
                lock.lock()
                defer { lock.unlock() }
                guard leaving != nil else { return }
                leaving = nil
                isWanted = false
                apply()
            }
            leaving = leave
            orders.asyncAfter(deadline: .now() + 2, execute: leave)
            return
        }
        leaving?.cancel()
        leaving = nil
        guard !isWanted else { return }
        isWanted = true
        if clicks == nil, !isStarting {
            isStarting = true
            let thread = Thread { [self] in run() }
            thread.name = "clicks"
            thread.qualityOfService = .userInteractive
            thread.start()
        }
        apply()
    }

    /// Only for as long as a press is ours. Otherwise every drag on the Mac would come by.
    /// Asks the window server, so not on the tap's own thread.
    func watchDrags(_ on: Bool) {
        orders.async { [self] in
            lock.lock()
            defer { lock.unlock() }
            if let drags, !on || isWanted && !isPaused { CGEvent.tapEnable(tap: drags, enable: on) }
        }
    }

    // MARK: The tap

    /// For the life of the app. A tap that is off costs nothing.
    private func run() {
        func make(_ types: [CGEventType], _ callback: CGEventTapCallBack) -> CFMachPort? {
            let mask = types.reduce(CGEventMask(0)) { $0 | 1 << CGEventMask($1.rawValue) }, me = Unmanaged.passUnretained(self).toOpaque()
            // At the end of the line: what other tools take is theirs.
            if let pid { return CGEvent.tapCreateForPid(pid: pid, place: .tailAppendEventTap, options: .defaultTap, eventsOfInterest: mask, callback: callback, userInfo: me) }
            return CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap, eventsOfInterest: mask, callback: callback, userInfo: me)
        }
        let made = make([.leftMouseDown, .leftMouseUp], Self.clicked), dragged = made == nil ? nil : make([.leftMouseDragged], Self.dragged)
        for port in [made, dragged].compactMap({ $0 }) {
            CGEvent.tapEnable(tap: port, enable: false)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
        }
        lock.lock()
        clicks = made
        drags = dragged
        isStarting = false
        // Without Accessibility there is no tap. The next time it is wanted we try again.
        if made == nil { isWanted = false }
        apply()
        lock.unlock()
        if made != nil { withExtendedLifetime(self) { CFRunLoopRun() } }
    }

    private static let clicked: CGEventTapCallBack = { _, type, event, context in
        guard let context else { return Unmanaged.passUnretained(event) }
        let tap = Unmanaged<ClickTap>.fromOpaque(context).takeUnretainedValue()
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            tap.onGap()
            // Ours is told the same way, and late. Only when it is off and shouldn't
            // be did macOS have enough of waiting, or somebody else do it.
            tap.orders.async { if tap.wasSwitchedOff { tap.stepAside() } }
            return nil
        default:
            let start = ProcessInfo.processInfo.systemUptime
            var isTaken = tap.takes(type, event)
            if ProcessInfo.processInfo.systemUptime - start > patience {
                tap.orders.async { tap.stepAside() }
                // Its release will go past us, so the press has to as well.
                if type == .leftMouseDown, isTaken {
                    tap.onGap()
                    isTaken = false
                }
            }
            return isTaken ? nil : Unmanaged.passUnretained(event)
        }
    }

    private static let dragged: CGEventTapCallBack = { _, type, event, context in
        guard let context, type == .leftMouseDragged else { return Unmanaged.passUnretained(event) }
        return Unmanaged<ClickTap>.fromOpaque(context).takeUnretainedValue().takes(type, event) ? nil : Unmanaged.passUnretained(event)
    }

    private var wasSwitchedOff: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isWanted, !isPaused, let clicks else { return false }
        return !CGEvent.tapIsEnabled(tap: clicks)
    }

    /// Off at once, so that no click waits any longer, and on again after a pause.
    private func stepAside() {
        lock.lock()
        defer { lock.unlock() }
        guard !isPaused else { return }
        isPaused = true
        apply()
        guard let pause = care.pause(now: ProcessInfo.processInfo.systemUptime) else { return }
        DispatchQueue.global().asyncAfter(deadline: .now() + pause) { [self] in
            lock.lock()
            defer { lock.unlock() }
            isPaused = false
            apply()
        }
    }

    private func apply() {
        if let clicks { CGEvent.tapEnable(tap: clicks, enable: isWanted && !isPaused) }
        if let drags, !isWanted || isPaused { CGEvent.tapEnable(tap: drags, enable: false) }
    }
}

/// Raised once, read from anywhere.
final class Flag {
    private let lock = NSLock()
    private var up = false
    var isUp: Bool { lock.lock(); defer { lock.unlock() }; return up }
    /// True for the one who raised it.
    @discardableResult func raise() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        defer { up = true }
        return !up
    }
}
