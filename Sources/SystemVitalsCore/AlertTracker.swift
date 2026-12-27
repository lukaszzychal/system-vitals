/// How serious an alert is. Ordered, so "worse than" is a plain comparison.
public enum AlertLevel: Int, Comparable, Sendable {
    case normal, warning, critical

    public static func < (lhs: AlertLevel, rhs: AlertLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// When a value turns into a warning or a critical alert.
public struct ThresholdRule: Equatable, Sendable, Encodable {
    /// Value at or above which a warning starts; `nil` for no warning level.
    public var warning: Double?
    /// Value at or above which a critical alert starts; `nil` for no critical level.
    public var critical: Double?
    /// Seconds the value must stay above the threshold first, so short spikes stay quiet.
    public var warningAfter: Double
    public var criticalAfter: Double
    /// An active alert clears only below `threshold × release`, so a value hovering at the line
    /// does not switch the alert on and off every few seconds.
    public var release: Double

    public init(warning: Double?, critical: Double?, warningAfter: Double, criticalAfter: Double, release: Double = 0.9)
    {
        self.warning = warning
        self.critical = critical
        self.warningAfter = warningAfter
        self.criticalAfter = criticalAfter
        self.release = release
    }
}

public enum AlertMetric: String, Sendable {
    case memoryPressure, swap, cpu, thermal, appMemory, appCPU, appGrowth, battery, disk
}

/// One value to watch, already described for people.
public struct AlertSignal: Equatable, Sendable {
    /// Stable across readings, e.g. "appMemory:app:com.brave.Browser".
    public var id: String
    public var metric: AlertMetric
    public var value: Double
    public var rule: ThresholdRule
    /// Notification title, e.g. "Brave Browser: 82,8 GB pamięci".
    public var summary: String
    /// Notification body: what it means.
    public var detail: String

    public init(id: String, metric: AlertMetric, value: Double, rule: ThresholdRule, summary: String, detail: String) {
        self.id = id
        self.metric = metric
        self.value = value
        self.rule = rule
        self.summary = summary
        self.detail = detail
    }
}

public struct AlertChange: Equatable, Sendable {
    public var signal: AlertSignal
    public var from: AlertLevel
    public var to: AlertLevel
    /// True only when it got worse and was not already notified recently.
    public var notify: Bool
}

public struct ActiveAlert: Equatable, Sendable, Identifiable {
    public var signal: AlertSignal
    public var level: AlertLevel
    public var id: String { signal.id }
}

/// Turns a stream of readings into alert changes: duration before an alert starts, hysteresis before
/// it clears, one notification per alert and a cooldown against the same alert flapping.
public struct AlertTracker: Sendable {
    private struct State: Sendable {
        var level: AlertLevel = .normal
        var warningSince: Double?
        var criticalSince: Double?
        var signal: AlertSignal
    }

    private let cooldown: Double
    private var states: [String: State] = [:]
    /// When each alert last notified, and at which level.
    private var notified: [String: (level: AlertLevel, at: Double)] = [:]

    public init(cooldown: Double = 3600) {
        self.cooldown = cooldown
    }

    public var active: [ActiveAlert] {
        states.values
            .filter { $0.level > .normal }
            .map { ActiveAlert(signal: $0.signal, level: $0.level) }
            .sorted { ($0.level, $1.id) > ($1.level, $0.id) }
    }

    /// `now` is any steadily increasing clock in seconds.
    public mutating func update(_ signals: [AlertSignal], now: Double) -> [AlertChange] {
        var changes: [AlertChange] = []
        var next: [String: State] = [:]
        for signal in signals {
            var state = states[signal.id] ?? State(signal: signal)
            state.signal = signal
            let previous = state.level
            state.level = Self.level(of: &state, now: now)
            if state.level != previous {
                changes.append(
                    AlertChange(
                        signal: signal, from: previous, to: state.level,
                        notify: state.level > previous && shouldNotify(signal.id, level: state.level, now: now)))
            }
            next[signal.id] = state
        }
        states = next
        notified = notified.filter { now - $0.value.at < cooldown }
        return changes
    }

    private static func level(of state: inout State, now: Double) -> AlertLevel {
        let rule = state.signal.rule
        let value = state.signal.value
        func holds(_ threshold: Double?, active: Bool) -> Bool {
            guard let threshold else { return false }
            return value >= (active ? threshold * rule.release : threshold)
        }
        let critical = holds(rule.critical, active: state.level == .critical)
        let warning = critical || holds(rule.warning, active: state.level >= .warning)
        state.criticalSince = critical ? (state.criticalSince ?? now) : nil
        state.warningSince = warning ? (state.warningSince ?? now) : nil

        if let since = state.criticalSince, now - since >= rule.criticalAfter { return .critical }
        if rule.warning != nil, let since = state.warningSince, now - since >= rule.warningAfter { return .warning }
        return .normal
    }

    private mutating func shouldNotify(_ id: String, level: AlertLevel, now: Double) -> Bool {
        if let last = notified[id], last.level >= level, now - last.at < cooldown { return false }
        notified[id] = (level, now)
        return true
    }
}

extension AlertMetric {
    /// The menu bar value an alert colours.
    public var barValue: Metric {
        switch self {
        case .memoryPressure, .swap, .appMemory, .appGrowth: .memory
        case .cpu, .appCPU: .cpu
        case .thermal: .temperature
        case .battery: .battery
        case .disk: .disk
        }
    }
}

extension AlertLevel {
    /// The worst level per menu bar value.
    public static func byBarValue(_ alerts: [ActiveAlert]) -> [Metric: AlertLevel] {
        alerts.reduce(into: [:]) { levels, alert in
            let key = alert.signal.metric.barValue
            levels[key] = max(levels[key] ?? .normal, alert.level)
        }
    }
}
