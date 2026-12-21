import Darwin
import Foundation
import SystemVitalsCore

/// Per-core scheduler ticks and the CPU cluster layout.
enum CPUReader {
    static func ticks() -> [CoreTicks]? {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard
            host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount)
                == KERN_SUCCESS, let info
        else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_, vm_address_t(bitPattern: info),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        let states = Int(CPU_STATE_MAX)
        return (0..<Int(coreCount)).map { core in
            func value(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[core * states + Int(state)]) }
            return CoreTicks(
                user: value(CPU_STATE_USER), system: value(CPU_STATE_SYSTEM),
                idle: value(CPU_STATE_IDLE), nice: value(CPU_STATE_NICE))
        }
    }

    /// Number of efficiency cores, 0 on a CPU with one performance level (Intel).
    static func efficiencyCoreCount() -> Int {
        guard Sysctl.int("hw.nperflevels") == 2 else { return 0 }
        return Sysctl.int("hw.perflevel1.logicalcpu") ?? 0
    }
}

enum MemoryReader {
    static func usage() -> MemoryUsage? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, let total = Sysctl.int("hw.memsize"), let pageSize = Sysctl.int("hw.pagesize")
        else { return nil }
        return MemoryUsage(
            MemoryCounters(
                pageSize: UInt64(pageSize), totalBytes: UInt64(total),
                internalPages: UInt64(stats.internal_page_count), purgeablePages: UInt64(stats.purgeable_count),
                wiredPages: UInt64(stats.wire_count), compressorPages: UInt64(stats.compressor_page_count),
                externalPages: UInt64(stats.external_page_count), freePages: UInt64(stats.free_count)))
    }

    static func pressure() -> MemoryPressure {
        Sysctl.int("kern.memorystatus_vm_pressure_level").map(MemoryPressure.init(kernelLevel:)) ?? .unknown
    }

    static func swap() -> SwapUsage? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return nil }
        return SwapUsage(totalBytes: usage.xsu_total, usedBytes: usage.xsu_used)
    }
}

enum Sysctl {
    /// Reads an integer sysctl of 4 or 8 bytes.
    static func int(_ name: String) -> Int? {
        var value: Int64 = 0
        var size = MemoryLayout<Int64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return size == MemoryLayout<Int32>.size ? Int(Int32(truncatingIfNeeded: value)) : Int(value)
    }
}
