import Foundation
import Darwin

/// Usage of a finite resource (RAM or disk).
struct ResourceUsage {
    let usedBytes: Int64
    let totalBytes: Int64

    var percent: Double {
        totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) * 100 : 0
    }
}

/// How hard macOS is working to find free memory, as shown in Activity Monitor's pressure graph.
/// A better signal than "Memory Used", which stays high even when the Mac has memory to spare.
enum MemoryPressure: Int {
    case normal = 1, warning = 2, critical = 4
}

/// Reads system-wide CPU, memory and disk usage from the kernel.
final class SystemStats {
    private static let diskInterval = Duration.seconds(30)

    private var previousTicks: host_cpu_load_info?
    private var lastDisk: (usage: ResourceUsage, time: ContinuousClock.Instant)?

    /// Percentage of total CPU capacity used since the previous call (0 on the first call).
    func cpuUsage() -> Double {
        guard let ticks = Self.readCPUTicks() else { return 0 }
        defer { previousTicks = ticks }
        return previousTicks.map { Self.cpuUsage(from: $0, to: ticks) } ?? 0
    }

    /// Busy share of the ticks between two readings, free of system calls so it can be unit tested.
    static func cpuUsage(from previous: host_cpu_load_info, to current: host_cpu_load_info) -> Double {
        let (oldUser, oldSystem, oldIdle, oldNice) = previous.cpu_ticks
        let (user, system, idle, nice) = current.cpu_ticks
        let busy = ticks(from: oldUser, to: user) + ticks(from: oldSystem, to: system) + ticks(from: oldNice, to: nice)
        let total = busy + ticks(from: oldIdle, to: idle)
        return total > 0 ? busy / total * 100 : 0
    }

    /// The kernel counts ticks in 32 bits, all cores together, so each counter restarts from zero after weeks awake.
    /// `&-` gives the right difference across that restart. A counter that went backwards counts as 0.
    private static func ticks(from previous: UInt32, to current: UInt32) -> Double {
        Double(max(0, Int32(bitPattern: current &- previous)))
    }

    /// Same formula as Activity Monitor's "Memory Used": app memory + wired + compressed.
    func memoryUsage() -> ResourceUsage {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return ResourceUsage(usedBytes: 0, totalBytes: total) }

        let appPages = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
        let usedPages = appPages + Int64(stats.wire_count) + Int64(stats.compressor_page_count)
        return ResourceUsage(usedBytes: usedPages * Int64(vm_kernel_page_size), totalBytes: total)
    }

    func memoryPressure() -> MemoryPressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return MemoryPressure(rawValue: Int(level)) ?? .normal
    }

    /// Memory macOS moved to disk because RAM ran short.
    func swapUsage() -> ResourceUsage {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return ResourceUsage(usedBytes: 0, totalBytes: 0) }
        return ResourceUsage(usedBytes: Int64(swap.xsu_used), totalBytes: Int64(swap.xsu_total))
    }

    /// Startup volume usage, read again after 30 seconds: the reading is slow and the number changes slowly.
    /// When a reading fails, the last value stays and the next call tries again.
    func diskUsage(now: ContinuousClock.Instant = .now, read: () -> ResourceUsage? = SystemStats.readDisk) -> ResourceUsage {
        if let last = lastDisk, now - last.time < Self.diskInterval { return last.usage }
        if let usage = read() { lastDisk = (usage, now) }
        return lastDisk?.usage ?? ResourceUsage(usedBytes: 0, totalBytes: 0)
    }

    /// Purgeable space counts as free, matching Finder.
    static func readDisk() -> ResourceUsage? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return ResourceUsage(usedBytes: Int64(total) - free, totalBytes: Int64(total))
    }

    private static func readCPUTicks() -> host_cpu_load_info? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info : nil
    }
}
