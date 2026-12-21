import Foundation

/// Command lines do not change while a process lives, so each one is read once. Keyed by pid and
/// start time: a reused pid never inherits the arguments of the process that had it before.
/// Not thread-safe: owned and used by `ProcessSampler` on its queue.
final class ArgumentsCache {
    private struct Entry {
        var started: UInt64
        var arguments: [String]
    }

    private var entries: [Int32: Entry] = [:]

    func arguments(pid: Int32, started: UInt64, read: () -> [String]) -> [String] {
        if let entry = entries[pid], entry.started == started { return entry.arguments }
        let arguments = read()
        entries[pid] = Entry(started: started, arguments: arguments)
        return arguments
    }

    /// Forgets processes that have ended, so the cache does not grow forever.
    func keepOnly(_ pids: Set<Int32>) {
        entries = entries.filter { pids.contains($0.key) }
    }
}
