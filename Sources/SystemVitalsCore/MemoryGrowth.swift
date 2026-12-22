/// Each app's memory over the last hour, to spot steady growth (a leak) rather than one big number.
public struct MemoryGrowth: Sendable {
    private let window: Double
    private let minimumSpan: Double
    private var points: [String: [(at: Double, bytes: UInt64)]] = [:]

    /// `minimumSpan`: how much history is needed before a trend is claimed.
    public init(window: Double = 3600, minimumSpan: Double = 1800) {
        self.window = window
        self.minimumSpan = minimumSpan
    }

    /// Adds one reading. Apps missing from it (quit) are forgotten.
    public mutating func record(_ groups: [AppGroup], now: Double) {
        var next: [String: [(at: Double, bytes: UInt64)]] = [:]
        for group in groups {
            var history = points[group.id] ?? []
            history.append((now, group.memoryBytes))
            next[group.id] = history.filter { now - $0.at <= window }
        }
        points = next
    }

    /// Bytes per hour for apps with enough history; negative when an app shrank.
    public func perHour() -> [String: Double] {
        var growth: [String: Double] = [:]
        for (id, history) in points {
            guard let first = history.first, let last = history.last, last.at - first.at >= minimumSpan else {
                continue
            }
            growth[id] = (Double(last.bytes) - Double(first.bytes)) / (last.at - first.at) * 3600
        }
        return growth
    }
}
