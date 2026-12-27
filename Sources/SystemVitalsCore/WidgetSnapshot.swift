import Foundation

/// What the desktop widget shows. The app writes it as JSON every check; the sandboxed widget only
/// reads the file, so it never touches the history database or system APIs.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct App: Codable, Equatable, Sendable {
        public var name: String
        public var cpu: Double
        public var memoryBytes: UInt64
    }

    /// Slots in the one-hour trend (2 minutes each).
    public static let trendSlots = 30
    public static let trendSpan: Double = 3600
    /// Older than this, the widget says the data is out of date.
    public static let staleAfter: Double = 120

    public var time: Double
    public var cpu: Double?
    public var memory: Double?
    public var swapBytes: Double?
    public var temperature: Double?
    /// 0 normal, 1 warning, 2 critical.
    public var pressure: Double?
    /// Battery level, 0...1; `nil` on a Mac without one and in files from older versions.
    public var battery: Double?
    public var pluggedIn: Bool?
    public var totalMemoryBytes: UInt64
    public var cpuTrend: [Double?]
    public var memoryTrend: [Double?]
    /// The three heaviest apps by memory.
    public var topApps: [App]
    public var alertCount: Int

    public func isStale(now: Double) -> Bool { now - time > Self.staleAfter }

    public static func make(
        now: Double, recent: [HistoryPoint], apps: [AppGroup], totalMemoryBytes: UInt64, alertCount: Int,
        pluggedIn: Bool? = nil
    ) -> WidgetSnapshot {
        let latest = recent.max { $0.time < $1.time }
        let from = now - trendSpan
        let buckets = HistorySeries.downsample(recent, from: from, to: now + 1e-9, buckets: trendSlots)
        func trend(_ value: (HistoryPoint) -> Double?) -> [Double?] {
            var slots = [Double?](repeating: nil, count: trendSlots)
            for bucket in buckets {
                let index = min(Int((bucket.time - from) / (trendSpan / Double(trendSlots))), trendSlots - 1)
                slots[index] = value(bucket)
            }
            return slots
        }
        let top = apps.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(3)
            .map { App(name: $0.name, cpu: $0.cpu, memoryBytes: $0.memoryBytes) }
        return WidgetSnapshot(
            time: latest?.time ?? now, cpu: latest?.cpu, memory: latest?.memory, swapBytes: latest?.swapBytes,
            temperature: latest?.temperature, pressure: latest?.pressure, battery: latest?.battery,
            pluggedIn: pluggedIn, totalMemoryBytes: totalMemoryBytes,
            cpuTrend: trend(\.cpu), memoryTrend: trend(\.memory), topApps: Array(top), alertCount: alertCount)
    }
}
