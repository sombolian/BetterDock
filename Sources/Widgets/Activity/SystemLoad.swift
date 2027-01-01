import Darwin
import Foundation

/// The processor's time since start-up, in ticks: user, system, idle, nice.
enum ProcessorTicks {
    /// Share of the time between two readings the processor was busy. The
    /// counters are 32 bits wide and wrap around after some weeks.
    static func load(from old: [UInt32], to new: [UInt32]) -> Double? {
        guard old.count == Int(CPU_STATE_MAX), new.count == old.count else { return nil }
        let change = zip(new, old).map { Double($0 &- $1) }
        let total = change.reduce(0, +)
        return total > 0 ? (total - change[Int(CPU_STATE_IDLE)]) / total : nil
    }

    static func read() -> [UInt32]? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(Host.port, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        return status == KERN_SUCCESS ? [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3] : nil
    }
}

private enum Host { static let port = mach_host_self() }

struct MemoryUse: Equatable {
    var used: UInt64
    static let total = ProcessInfo.processInfo.physicalMemory
    var share: Double { min(1, Double(used) / Double(Self.total)) }

    /// "Memory Used" as Activity Monitor adds it up: apps, wired and compressed.
    static func read() -> MemoryUse? {
        var info = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(Host.port, HOST_VM_INFO64, $0, &count) }
        }
        guard status == KERN_SUCCESS else { return nil }
        let apps = UInt64(info.internal_page_count) - min(UInt64(info.internal_page_count), UInt64(info.purgeable_count))
        return MemoryUse(used: (apps + UInt64(info.wire_count) + UInt64(info.compressor_page_count)) * UInt64(vm_kernel_page_size))
    }
}
