/// The built-in battery at one moment.
public struct BatteryStatus: Equatable, Sendable {
    /// 0...1, the percentage macOS shows.
    public var charge: Double
    public var isPluggedIn: Bool
    /// Plugged in does not mean charging: macOS often holds the level at 80%.
    public var isCharging: Bool
    /// To empty on battery power, to full while charging; `nil` while macOS is still estimating.
    public var minutesRemaining: Int?
    public var cycleCount: Int?
    /// Cycles this Mac's battery is designed for (1000 on current MacBooks).
    public var designCycleCount: Int?
    /// Full capacity now as a share of the design capacity ("Maximum Capacity" in System Settings).
    public var health: Double?
    /// macOS itself asks for service ("Service Recommended").
    public var needsService: Bool

    public init(
        charge: Double, isPluggedIn: Bool, isCharging: Bool, minutesRemaining: Int? = nil, cycleCount: Int? = nil,
        designCycleCount: Int? = nil, health: Double? = nil, needsService: Bool = false
    ) {
        self.charge = charge
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
        self.minutesRemaining = minutesRemaining
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.health = health
        self.needsService = needsService
    }

    public var percent: Int { Int((min(max(charge, 0), 1) * 100).rounded()) }

    public var powerDescription: String {
        let time = minutesRemaining.map(Self.duration(minutes:))
        if !isPluggedIn { return "Na baterii" + (time.map { ", zostało \($0)" } ?? "") }
        if isCharging { return "Ładuje się" + (time.map { ", do pełna \($0)" } ?? "") }
        return percent == 100 ? "Naładowana" : "Podłączona, nie ładuje się"
    }

    /// SF Symbol. There is only one with a bolt, so on mains power the level is in the number beside it.
    public var symbolName: String {
        if isPluggedIn { return "battery.100percent.bolt" }
        return switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    public static func duration(minutes: Int) -> String {
        let (hours, rest) = (minutes / 60, minutes % 60)
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

/// Which apps loaded the Mac most since it was unplugged. An estimate: macOS gives no per-app energy
/// without administrator rights, so CPU time stands in for it (screen and GPU are not counted).
public struct BatteryConsumers: Sendable {
    public struct App: Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        /// Share of the CPU used by all apps in that time, 0...1.
        public var share: Double
    }

    private var used: [String: (name: String, cpu: Double)] = [:]

    public init() {}

    /// Called at a steady interval, so adding up CPU shares gives CPU time.
    public mutating func record(_ groups: [AppGroup], onBattery: Bool) {
        guard onBattery else {
            used = [:]
            return
        }
        for group in groups where group.cpu > 0 {
            used[group.id] = (group.name, (used[group.id]?.cpu ?? 0) + group.cpu)
        }
    }

    public func top(limit: Int) -> [App] {
        let total = used.values.reduce(0) { $0 + $1.cpu }
        guard total > 0 else { return [] }
        return used.map { App(id: $0.key, name: $0.value.name, share: $0.value.cpu / total) }
            .sorted { ($0.share, $1.id) > ($1.share, $0.id) }
            .prefix(limit).map { $0 }
    }
}
