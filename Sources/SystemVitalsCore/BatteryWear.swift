/// How worn the battery is. Not an alert level: wear never goes back, so an alert would stay on for good.
public enum WearLevel: Int, Sendable {
    case good, watch, worn, critical
}

extension BatteryStatus {
    /// Apple designs batteries to keep up to 80% of their capacity at the cycle limit, hence the line at 80%.
    /// The line at 70% is ours: well below what the battery was designed for.
    public var healthLevel: WearLevel? {
        if needsService { return .critical }
        guard let health else { return nil }
        return switch Int((health * 100).rounded()) {
        case 85...: .good
        case 80...: .watch
        case 70...: .worn
        default: .critical
        }
    }

    /// Never critical: past the limit a battery still works, and its health says how well.
    public var cycleLevel: WearLevel? {
        guard let cycleCount, let designCycleCount, designCycleCount > 0 else { return nil }
        if cycleCount >= designCycleCount { return .worn }
        return cycleCount * 10 >= designCycleCount * 8 ? .watch : .good
    }
}

/// Says once that the battery is worn, instead of an alert that would never clear.
public struct BatteryWearNotices: Sendable {
    public struct Notice: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var body: String
        public var isCritical: Bool
    }

    private static let healthWorn = "health.worn"
    private static let healthCritical = "health.critical"
    private static let cyclesWorn = "cycles.worn"

    /// Ids of notices already sent, to be stored between launches.
    public private(set) var sent: Set<String>

    public init(sent: Set<String>) {
        self.sent = sent
    }

    public mutating func due(_ battery: BatteryStatus) -> [Notice] {
        // Clearly better than before means a new battery.
        if battery.healthLevel == .good { sent.subtract([Self.healthWorn, Self.healthCritical]) }
        if battery.cycleLevel == .good { sent.remove(Self.cyclesWorn) }

        var notices: [Notice] = []
        let health = battery.health.map { "Kondycja: \(Int(($0 * 100).rounded()))%. " } ?? ""
        if battery.healthLevel == .critical, sent.insert(Self.healthCritical).inserted {
            sent.insert(Self.healthWorn)
            let reason = battery.needsService ? "macOS zaleca serwis baterii." : "Bateria trzyma dużo krócej niż nowa."
            notices.append(
                Notice(
                    id: Self.healthCritical, title: "Bateria do wymiany", body: health + reason, isCritical: true))
        } else if battery.healthLevel == .worn, sent.insert(Self.healthWorn).inserted {
            notices.append(
                Notice(
                    id: Self.healthWorn, title: "Bateria jest zużyta",
                    body: health + "Mac będzie krócej pracował bez zasilacza. Rozważ wymianę baterii.",
                    isCritical: false))
        }
        if battery.cycleLevel == .worn, sent.insert(Self.cyclesWorn).inserted {
            notices.append(
                Notice(
                    id: Self.cyclesWorn, title: "Bateria osiągnęła limit cykli",
                    body: "Cykle: \(battery.cycleCount ?? 0) z \(battery.designCycleCount ?? 0). "
                        + "Można jej dalej używać, ale Apple zaleca wymianę.",
                    isCritical: false))
        }
        return notices
    }
}
