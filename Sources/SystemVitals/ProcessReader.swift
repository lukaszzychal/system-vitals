import AppKit
import Darwin
import SystemVitalsCore

/// All processes the current user may inspect, plus how many it may not (root and other users).
struct ProcessTable: Sendable {
    var samples: [ProcessSample]
    var deniedCount: Int
}

enum ProcessReader {
    private typealias ResponsiblePid = @convention(c) (pid_t) -> pid_t

    /// Private libsystem call: the process macOS holds responsible (links XPC services to their app).
    /// Looked up with dlsym so a missing symbol only weakens grouping instead of crashing.
    private static let responsiblePid: ResponsiblePid? = {
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
        return dlsym(defaultHandle, "responsibility_get_pid_responsible_for_pid")
            .map { unsafeBitCast($0, to: ResponsiblePid.self) }
    }()

    /// rusage CPU times are in Mach ticks on Apple Silicon (125/3 ns each on M2), not nanoseconds.
    private static let timebase: (numer: UInt64, denom: UInt64) = {
        var info = mach_timebase_info()
        mach_timebase_info(&info)
        return (UInt64(max(info.numer, 1)), UInt64(max(info.denom, 1)))
    }()

    static func read() -> ProcessTable {
        let ownPid = getpid()
        var samples: [ProcessSample] = []
        var denied = 0
        for pid in allPids() where pid > 0 && pid != ownPid {
            if let sample = sample(pid) {
                samples.append(sample)
            } else {
                denied += 1
            }
        }
        return ProcessTable(samples: samples, deniedCount: denied)
    }

    private static func allPids() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)  // room for processes started meanwhile
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(count, 0))))
    }

    private static func sample(_ pid: pid_t) -> ProcessSample? {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        guard result == 0 else { return nil }  // EPERM for root and other users' processes

        var info = proc_bsdinfo()
        let infoSize = Int32(MemoryLayout<proc_bsdinfo>.size)
        let parent = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, infoSize) == infoSize ? Int32(info.pbi_ppid) : 0

        let path = executablePath(pid)
        let ticks = usage.ri_user_time + usage.ri_system_time
        return ProcessSample(
            pid: pid, parentPid: parent, responsiblePid: responsiblePid?(pid) ?? pid,
            name: displayName(path: path, info: info), path: path,
            cpuTimeNanoseconds: ticks.multipliedReportingOverflow(by: timebase.numer).partialValue / timebase.denom,
            memoryBytes: usage.ri_phys_footprint)
    }

    private static func executablePath(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// The kernel's name stops at 32 characters; the file name of the executable does not.
    private static func displayName(path: String, info: proc_bsdinfo) -> String {
        if let last = path.split(separator: "/").last { return String(last) }
        var info = info
        return withUnsafeBytes(of: &info.pbi_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

enum RunningApps {
    /// Apps with a Dock icon or a menu bar item; background-only agents are grouped by bundle instead.
    static func current() -> [RunningApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy != .prohibited }
            .map { app in
                RunningApp(
                    pid: app.processIdentifier,
                    name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "?",
                    bundleID: app.bundleIdentifier)
            }
    }
}
