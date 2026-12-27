/// One system reading kept in the history. Times are seconds since 1970; `nil` means not readable.
public struct HistoryPoint: Equatable, Sendable {
    public var time: Double
    public var cpu: Double?
    /// Share of physical memory in use.
    public var memory: Double?
    /// Swap in use, in bytes. Not a share: macOS resizes the swap files, so a percentage says little.
    public var swapBytes: Double?
    public var temperature: Double?
    /// 0 normal, 1 warning, 2 critical.
    public var pressure: Double?
    /// Battery level, 0...1; `nil` on a Mac without one.
    public var battery: Double?

    public init(
        time: Double, cpu: Double?, memory: Double?, swapBytes: Double?, temperature: Double?, pressure: Double?,
        battery: Double? = nil
    ) {
        self.time = time
        self.cpu = cpu
        self.memory = memory
        self.swapBytes = swapBytes
        self.temperature = temperature
        self.pressure = pressure
        self.battery = battery
    }
}

/// One app's usage at one recorded minute.
public struct AppHistorySample: Equatable, Sendable {
    public var time: Double
    public var groupID: String
    public var name: String
    /// Share of the whole machine, like the app list.
    public var cpu: Double
    public var memoryBytes: UInt64

    public init(time: Double, groupID: String, name: String, cpu: Double, memoryBytes: UInt64) {
        self.time = time
        self.groupID = groupID
        self.name = name
        self.cpu = cpu
        self.memoryBytes = memoryBytes
    }
}

public enum HistorySeries {
    /// A segment number per point (times ascending): a pause longer than `maxGap` starts a new one, so a
    /// chart draws a gap instead of a straight line across the time the Mac slept.
    public static func segments(_ times: [Double], maxGap: Double) -> [Int] {
        var segment = 0
        return times.indices.map { index in
            if index > 0 && times[index] - times[index - 1] > maxGap { segment += 1 }
            return segment
        }
    }

    /// Means per equal time bucket between `from` and `to`, stamped at the bucket's middle. Buckets
    /// without readings are skipped, so the chart shows a gap (Mac asleep, app not running).
    public static func downsample(_ points: [HistoryPoint], from: Double, to: Double, buckets: Int) -> [HistoryPoint] {
        guard buckets > 0, to > from else { return [] }
        let width = (to - from) / Double(buckets)
        var grouped: [Int: [HistoryPoint]] = [:]
        for point in points where point.time >= from && point.time < to {
            grouped[min(Int((point.time - from) / width), buckets - 1), default: []].append(point)
        }
        return grouped.keys.sorted().map { index in
            let members = grouped[index] ?? []
            func mean(_ value: (HistoryPoint) -> Double?) -> Double? {
                let values = members.compactMap(value)
                return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            }
            return HistoryPoint(
                time: from + (Double(index) + 0.5) * width, cpu: mean(\.cpu), memory: mean(\.memory),
                swapBytes: mean(\.swapBytes), temperature: mean(\.temperature), pressure: mean(\.pressure),
                battery: mean(\.battery))
        }
    }
}

public struct AppUsageSummary: Equatable, Sendable, Identifiable {
    public var groupID: String
    public var name: String
    public var averageCPU: Double
    public var averageMemoryBytes: UInt64
    public var peakMemoryBytes: UInt64
    public var id: String { groupID }
}

public enum TopConsumers {
    public enum Order: Sendable {
        case cpu, memory
    }

    /// Averages run over every recorded minute in the samples: a minute where an app was not among
    /// the heaviest counts as zero, so one busy minute does not rank like a whole busy hour.
    public static func rank(_ samples: [AppHistorySample], by order: Order = .cpu, limit: Int = .max)
        -> [AppUsageSummary]
    {
        let minutes = Double(Set(samples.map(\.time)).count)
        guard minutes > 0 else { return [] }
        let summaries = Dictionary(grouping: samples, by: \.groupID).map { id, appSamples in
            let latest = appSamples.max { $0.time < $1.time }
            return AppUsageSummary(
                groupID: id, name: latest?.name ?? id,
                averageCPU: appSamples.reduce(0) { $0 + $1.cpu } / minutes,
                averageMemoryBytes: UInt64(Double(appSamples.reduce(0) { $0 + $1.memoryBytes }) / minutes),
                peakMemoryBytes: appSamples.map(\.memoryBytes).max() ?? 0)
        }
        let sorted = summaries.sorted { lhs, rhs in
            switch order {
            case .cpu: (lhs.averageCPU, lhs.averageMemoryBytes) > (rhs.averageCPU, rhs.averageMemoryBytes)
            case .memory: (lhs.averageMemoryBytes, lhs.averageCPU) > (rhs.averageMemoryBytes, rhs.averageCPU)
            }
        }
        return Array(sorted.prefix(limit))
    }
}

public enum HistoryRecording {
    /// Keeps the `perKind` heaviest apps by CPU and by memory: a full list every minute for a week
    /// would be ~2 million rows for little gain.
    public static func appSamples(_ groups: [AppGroup], at time: Double, perKind: Int = 15) -> [AppHistorySample] {
        let byCPU = groups.sorted { $0.cpu > $1.cpu }.prefix(perKind).filter { $0.cpu > 0 }
        let byMemory = groups.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(perKind)
        var seen: Set<String> = []
        return (byCPU + byMemory).compactMap { group in
            guard seen.insert(group.id).inserted else { return nil }
            return AppHistorySample(
                time: time, groupID: group.id, name: group.name, cpu: group.cpu, memoryBytes: group.memoryBytes)
        }
    }
}
