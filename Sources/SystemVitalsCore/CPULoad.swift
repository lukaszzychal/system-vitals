/// Cumulative scheduler ticks of one core, as the kernel reports them. The counters wrap around UInt32.
public struct CoreTicks: Equatable, Sendable {
    public var user: UInt32
    public var system: UInt32
    public var idle: UInt32
    public var nice: UInt32

    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

/// CPU load between two samples, each value 0...1.
public struct CPULoad: Equatable, Sendable {
    /// All cores together.
    public var total: Double
    /// Efficiency (E) cores, `nil` on a CPU without clusters.
    public var efficiency: Double?
    /// Performance (P) cores, `nil` on a CPU without clusters.
    public var performance: Double?
    /// Per core, in the kernel's order: the first `efficiencyCoreCount` values are E cores.
    public var perCore: [Double]
    /// 0 when the CPU has no E/P split.
    public var efficiencyCoreCount: Int
}

public enum CPULoadCalculator {
    /// - Parameter efficiencyCoreCount: the kernel lists efficiency cores first (checked on M2 Max), so the
    ///   first `efficiencyCoreCount` cores form the E cluster. 0 means no cluster split.
    public static func load(previous: [CoreTicks], current: [CoreTicks], efficiencyCoreCount: Int) -> CPULoad? {
        guard previous.count == current.count, !current.isEmpty else { return nil }
        let deltas = zip(previous, current).map(Delta.init)
        let total = Delta.combined(deltas)
        guard total.all > 0 else { return nil }

        var load = CPULoad(
            total: total.busyShare, efficiency: nil, performance: nil, perCore: deltas.map(\.busyShare),
            efficiencyCoreCount: 0)
        if efficiencyCoreCount > 0, efficiencyCoreCount < deltas.count {
            load.efficiencyCoreCount = efficiencyCoreCount
            load.efficiency = Delta.combined(deltas[..<efficiencyCoreCount]).busyShare
            load.performance = Delta.combined(deltas[efficiencyCoreCount...]).busyShare
        }
        return load
    }

    private struct Delta {
        var busy: Double
        var all: Double

        init(busy: Double, all: Double) {
            self.busy = busy
            self.all = all
        }

        init(from old: CoreTicks, to new: CoreTicks) {
            // Wrapping subtraction: a counter that overflowed still yields the elapsed ticks.
            let busy = Double(new.user &- old.user) + Double(new.system &- old.system) + Double(new.nice &- old.nice)
            self.init(busy: busy, all: busy + Double(new.idle &- old.idle))
        }

        var busyShare: Double { all > 0 ? busy / all : 0 }

        static func combined<S: Sequence>(_ deltas: S) -> Delta where S.Element == Delta {
            deltas.reduce(Delta(busy: 0, all: 0)) { Delta(busy: $0.busy + $1.busy, all: $0.all + $1.all) }
        }
    }
}
