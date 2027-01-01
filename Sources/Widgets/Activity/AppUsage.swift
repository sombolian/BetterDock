import AppKit
import Darwin

/// What one app and all its helpers use.
struct AppUsage: Identifiable, Equatable {
    var id: pid_t
    var name: String
    /// Share of the whole processor, so that all apps add up to what the graph shows.
    var cpu: Double
    var memory: UInt64

    /// Whether a running program is an app of its own. Helpers count towards the
    /// app they work for, and parts of macOS are nothing the user could quit.
    static func isApp(_ url: URL?, hasDockIcon: Bool) -> Bool {
        if hasDockIcon { return true }
        guard let url, url.pathExtension == "app", !url.path.hasPrefix("/System/Library/") else { return false }
        return !url.deletingLastPathComponent().pathComponents.contains { $0.hasSuffix(".app") }
    }
}

/// Adds up processes by app. Reads only while the panel is open.
final class AppUsageReader {
    private struct Reading { var time: UInt64; var memory: UInt64 }
    private var last: [pid_t: Reading] = [:]
    private var lastRead: UInt64 = 0

    /// macOS's own answer to which app a helper works for.
    private static let responsible: (@convention(c) (pid_t) -> pid_t)? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    /// nil the first time, when there is nothing to compare with.
    /// - apps: names by process. Call from one queue only.
    func read(_ apps: [pid_t: String]) -> [AppUsage]? {
        let isFirst = lastRead == 0, cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        let now = mach_absolute_time(), elapsed = Double(now - lastRead)
        var readings: [pid_t: Reading] = [:], totals: [pid_t: AppUsage] = [:]
        for pid in pids.prefix(max(0, count)) where pid > 0 {
            let owner = apps[pid] == nil ? Self.responsible?(pid) ?? pid : pid
            guard let name = apps[owner] else { continue }
            var info = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard status == 0 else { continue }
            let reading = Reading(time: info.ri_user_time + info.ri_system_time, memory: info.ri_phys_footprint)
            readings[pid] = reading
            var total = totals[owner] ?? AppUsage(id: owner, name: name, cpu: 0, memory: 0)
            total.memory += reading.memory
            // Both times count in the same unit, so the ratio needs no conversion.
            if let before = last[pid], elapsed > 0, reading.time >= before.time { total.cpu += Double(reading.time - before.time) / elapsed / cores }
            totals[owner] = total
        }
        last = readings
        lastRead = now
        return isFirst ? nil : Array(totals.values)
    }
}
