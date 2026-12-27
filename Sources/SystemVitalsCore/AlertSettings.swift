import Foundation

/// What the author changed about the alerts: thresholds, switched-off kinds, muted apps.
/// Saved as JSON; anything missing or unreadable falls back to the defaults, field by field,
/// so a settings file from an older version never resets everything.
public struct AlertSettings: Equatable, Sendable, Codable {
    public var rules: AlertRules
    public var disabled: Set<AlertMetric>
    /// App group id → name at the time of muting (to list them even when the app is not running).
    public var mutedApps: [String: String]
    /// Put a browser's idle tabs to sleep while its memory alert is on (needs the browser extension).
    public var tabAutoSleep: TabAutoSleepSettings
    /// Say once when the battery gets worn.
    public var batteryWearNotices: Bool

    public static let defaults = AlertSettings(rules: .defaults, disabled: [], mutedApps: [:])

    public init(
        rules: AlertRules, disabled: Set<AlertMetric>, mutedApps: [String: String],
        tabAutoSleep: TabAutoSleepSettings = .defaults, batteryWearNotices: Bool = true
    ) {
        self.rules = rules
        self.disabled = disabled
        self.mutedApps = mutedApps
        self.tabAutoSleep = tabAutoSleep
        self.batteryWearNotices = batteryWearNotices
    }

    public static func load(from data: Data?) -> AlertSettings {
        guard let data, let settings = try? JSONDecoder().decode(AlertSettings.self, from: data) else {
            return .defaults
        }
        return settings.sanitized()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rules = (try? container.decodeIfPresent(AlertRules.self, forKey: .rules)) ?? .defaults
        // Unknown metric names (from a newer version) are skipped, not fatal.
        let names = (try? container.decodeIfPresent([String].self, forKey: .disabled)) ?? []
        disabled = Set(names.compactMap(AlertMetric.init(rawValue:)))
        mutedApps = (try? container.decodeIfPresent([String: String].self, forKey: .mutedApps)) ?? [:]
        tabAutoSleep = (try? container.decodeIfPresent(TabAutoSleepSettings.self, forKey: .tabAutoSleep)) ?? .defaults
        batteryWearNotices = (try? container.decodeIfPresent(Bool.self, forKey: .batteryWearNotices)) ?? true
    }

    /// Critical never below warning, durations never negative.
    public func sanitized() -> AlertSettings {
        var copy = self
        copy.rules = AlertRules(
            memoryPressure: rules.memoryPressure.sanitized(), swap: rules.swap.sanitized(), cpu: rules.cpu.sanitized(),
            thermal: rules.thermal.sanitized(), appMemory: rules.appMemory.sanitized(),
            appCPU: rules.appCPU.sanitized(), appGrowth: rules.appGrowth.sanitized(),
            battery: rules.battery.sanitized(), disk: rules.disk.sanitized())
        copy.tabAutoSleep.idleMinutes = max(tabAutoSleep.idleMinutes, TabAutoSleepSettings.minimumIdleMinutes)
        return copy
    }
}

extension AlertMetric: Codable {}

public struct TabAutoSleepSettings: Equatable, Sendable, Codable {
    /// Off by default: sleeping tabs reloads them later, which the author should opt into.
    public var enabled: Bool
    /// Only tabs unused for longer than this are put to sleep.
    public var idleMinutes: Double

    public static let defaults = TabAutoSleepSettings(enabled: false, idleMinutes: 30)
    public static let minimumIdleMinutes = 5.0

    public init(enabled: Bool, idleMinutes: Double) {
        self.enabled = enabled
        self.idleMinutes = idleMinutes
    }
}

extension ThresholdRule {
    fileprivate func sanitized() -> ThresholdRule {
        var copy = self
        if let warning, let critical, critical < warning { copy.critical = warning }
        copy.warningAfter = max(warningAfter, 0)
        copy.criticalAfter = max(criticalAfter, 0)
        return copy
    }

    /// Every field optional: a saved rule fills in only what it has.
    fileprivate struct Partial: Decodable {
        var warning: Double?
        var critical: Double?
        var warningAfter: Double?
        var criticalAfter: Double?
        var release: Double?

        func merged(onto base: ThresholdRule) -> ThresholdRule {
            ThresholdRule(
                warning: warning ?? base.warning, critical: critical ?? base.critical,
                warningAfter: warningAfter ?? base.warningAfter, criticalAfter: criticalAfter ?? base.criticalAfter,
                release: release ?? base.release)
        }
    }
}

extension AlertRules: Codable {
    private enum CodingKeys: String, CodingKey {
        case memoryPressure, cpu, thermal, appMemory, appCPU, appGrowth, battery, disk
        /// A new key: "swap" held a share of the swap files, which would mean something else now.
        case swap = "swapShareOfRAM"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let base = AlertRules.defaults
        func rule(_ key: CodingKeys, _ fallback: ThresholdRule) -> ThresholdRule {
            let partial = try? container.decodeIfPresent(ThresholdRule.Partial.self, forKey: key)
            return partial?.merged(onto: fallback) ?? fallback
        }
        self.init(
            memoryPressure: rule(.memoryPressure, base.memoryPressure), swap: rule(.swap, base.swap),
            cpu: rule(.cpu, base.cpu), thermal: rule(.thermal, base.thermal),
            appMemory: rule(.appMemory, base.appMemory), appCPU: rule(.appCPU, base.appCPU),
            appGrowth: rule(.appGrowth, base.appGrowth), battery: rule(.battery, base.battery),
            disk: rule(.disk, base.disk))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(memoryPressure, forKey: .memoryPressure)
        try container.encode(swap, forKey: .swap)
        try container.encode(cpu, forKey: .cpu)
        try container.encode(thermal, forKey: .thermal)
        try container.encode(appMemory, forKey: .appMemory)
        try container.encode(appCPU, forKey: .appCPU)
        try container.encode(appGrowth, forKey: .appGrowth)
        try container.encode(battery, forKey: .battery)
        try container.encode(disk, forKey: .disk)
    }
}
