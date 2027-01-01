import AppKit

/// Notes which windows are off the screen right now. If BetterDock ends in that
/// moment, the next start brings them back. Usually there is no such file.
final class FlightRecovery {
    struct Record: Codable, Equatable {
        var pid: pid_t
        /// Process numbers are used again. Together with this one it is the same process.
        var started: TimeInterval
        var window: CGWindowID
        var home: CGRect
    }

    private let file: URL
    private let lock = NSLock()
    private var records: [Record]

    init(file: URL = FlightRecovery.standard) {
        self.file = file
        records = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Record].self, from: $0) } ?? []
    }

    static var standard: URL {
        // A test build must not take the installed one's file away.
        let isRelease = Bundle.main.bundleIdentifier?.hasSuffix(".dev") == false
        return NativeAppleDockStore.folder.appendingPathComponent(isRelease ? "Flights.json" : "Flights Dev.json")
    }

    var isEmpty: Bool { lock.withLock { records.isEmpty } }

    func note(_ pid: pid_t, _ window: CGWindowID, home: CGRect) {
        change { $0.removeAll { $0.window == window }; $0.append(Record(pid: pid, started: Self.started(pid) ?? 0, window: window, home: home)) }
    }

    func forget(_ window: CGWindowID) { change { $0.removeAll { $0.window == window } } }

    private func change(_ edit: (inout [Record]) -> Void) {
        lock.withLock {
            let old = records
            edit(&records)
            guard records != old else { return }
            if records.isEmpty { try? FileManager.default.removeItem(at: file); return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(records).write(to: file, options: .atomic)
        }
    }

    /// Brings every noted window back into sight. Blocks: not on the main thread.
    /// What doesn't work stays noted.
    func repair(displays: [CGRect] = OffStage.displays(), started: (pid_t) -> TimeInterval? = FlightRecovery.started,
                body: (Record) -> WindowBody? = FlightRecovery.body) {
        for record in lock.withLock({ records }) {
            guard let start = started(record.pid), abs(start - record.started) < 1, let body = body(record), !body.isGone else {
                forget(record.window)
                continue
            }
            guard let frame = body.frame else { continue }
            if OffStage.isInSight(frame, displays) { forget(record.window); continue }
            let home = OffStage.reachable(record.home, displays: displays)
            body.setFrame(home)
            if let now = body.frame, OffStage.isInSight(now, displays) { forget(record.window) }
        }
    }

    static func body(_ record: Record) -> WindowBody? {
        // Never ourselves: asked from here, AppKit would answer right on this thread.
        guard record.pid != getpid() else { return nil }
        return NSRunningApplication(processIdentifier: record.pid).map { AXBody($0, record.window) }
    }

    static func started(_ pid: pid_t) -> TimeInterval? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let time = info.kp_proc.p_starttime
        return TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1e6
    }
}
