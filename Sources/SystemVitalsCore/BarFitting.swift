/// Makes the menu bar item narrower when it does not fit: macOS hides a whole item that would overlap the
/// front app's menu or the notch, and only tells whether it is visible, not how much room there is.
public struct BarFitting: Sendable {
    /// How long a narrower form is trusted before the full width gets another try.
    static let memorySpan: Double = 600

    /// Values left out now; as many as there are values means only the icon is left.
    public private(set) var dropped = 0
    private var app = ""
    private var known: [String: (dropped: Int, since: Double)] = [:]
    /// Even the icon was hidden: no room at all, or the whole bar was hidden (full screen, screen asleep).
    /// The icon then waits, and the full width gets another try as soon as the icon shows.
    public private(set) var isWaiting = false

    public init() {}

    /// Every app has a menu of its own width.
    public mutating func frontAppChanged(to app: String, now: Double) {
        self.app = app
        isWaiting = false
        known = known.filter { now - $0.value.since < Self.memorySpan }
        dropped = known[app]?.dropped ?? 0
    }

    /// After the settings changed, or the screen woke up.
    public mutating func reset() {
        known = [:]
        dropped = 0
        isWaiting = false
    }

    /// Called once macOS has had time to place the item in its current form.
    public mutating func settled(isVisible: Bool, values: Int, now: Double) {
        if isVisible {
            if isWaiting {
                isWaiting = false
                dropped = 0
            } else if known[app]?.dropped != dropped {
                known[app] = (dropped, now)
            }
        } else if dropped < values {
            dropped += 1
        } else {
            isWaiting = true
        }
    }

    /// Most needed first; the rest is dropped from the end.
    private static let priority: [Metric] = [.memory, .battery, .cpu, .temperature, .disk]

    public static func kept(_ metrics: [Metric], dropping count: Int, levels: [Metric: AlertLevel]) -> [Metric] {
        let ranked = priority.filter(metrics.contains)
        func level(_ metric: Metric) -> AlertLevel { levels[metric] ?? .normal }
        // Worst alert first; `ranked` decides between equals.
        let ordered = [AlertLevel.critical, .warning, .normal].flatMap { wanted in
            ranked.filter { level($0) == wanted }
        }
        let kept = ordered.prefix(max(metrics.count - count, 0))
        return metrics.filter(kept.contains)
    }

    /// The compact modes are narrow at all times: macOS makes room for a wide item by hiding other apps' items
    /// and tells nobody, so waiting for a lack of room would crowd them out.
    public static func visibleCount(of count: Int, mode: BarMode, limit: Int) -> Int {
        switch mode {
        case .fixed, .alertsOnly: count
        case .important, .rotating: min(count, limit)
        }
    }

    private static let turnLength: Double = 4

    /// The groups of values to show one after another in the room that is left.
    public static func turns(_ metrics: [Metric], dropping count: Int) -> [[Metric]] {
        let slots = metrics.count - count
        guard slots > 0 else { return [[]] }
        guard slots < metrics.count else { return [metrics] }
        return metrics.indices.map { start in
            let indices = (0..<slots).map { (start * slots + $0) % metrics.count }
            return metrics.enumerated().filter { indices.contains($0.offset) }.map(\.element)
        }
    }

    public static func turn(of turns: [[Metric]], now: Double) -> [Metric] {
        turns.isEmpty ? [] : turns[Int(now / turnLength) % turns.count]
    }
}
