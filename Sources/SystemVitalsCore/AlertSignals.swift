/// Default thresholds, in one place. Memory is judged by macOS's own pressure level rather than
/// "RAM used %": macOS fills free memory with cache on purpose, so 85–90% used is normal on a Mac.
public struct AlertRules: Equatable, Sendable {
    /// Value: 0 normal, 1 warning (yellow), 2 critical (red).
    public var memoryPressure: ThresholdRule
    /// Swap in use as a share of physical RAM, watched only while memory pressure is raised. Not a share of
    /// the swap files: macOS grows and shrinks those to fit, so they are nearly full most of the time.
    public var swap: ThresholdRule
    /// Share of all cores in use.
    public var cpu: ThresholdRule
    /// 0 nominal, 1 fair, 2 serious ("wysoki"), 3 critical: macOS already slows the CPU at 2.
    public var thermal: ThresholdRule
    /// One app's memory as a share of physical RAM.
    public var appMemory: ThresholdRule
    /// One app's CPU in cores (1 = one core fully busy, Activity Monitor's 100%).
    public var appCPU: ThresholdRule
    /// One app's memory growth in bytes per hour: the usual sign of a leak.
    public var appGrowth: ThresholdRule
    /// Share of the battery already used up (0.8 = 20% left), watched only on battery power.
    public var battery: ThresholdRule
    /// Share of the startup disk in use.
    public var disk: ThresholdRule

    public static let defaults = AlertRules(
        memoryPressure: ThresholdRule(warning: 1, critical: 2, warningAfter: 300, criticalAfter: 0),
        swap: ThresholdRule(warning: 0.25, critical: 0.5, warningAfter: 600, criticalAfter: 300),
        cpu: ThresholdRule(warning: 0.9, critical: nil, warningAfter: 120, criticalAfter: 0),
        thermal: ThresholdRule(warning: 2, critical: 3, warningAfter: 0, criticalAfter: 0),
        appMemory: ThresholdRule(warning: 0.25, critical: 0.5, warningAfter: 600, criticalAfter: 60),
        appCPU: ThresholdRule(warning: 1, critical: nil, warningAfter: 300, criticalAfter: 0),
        appGrowth: ThresholdRule(warning: Double(4 << 30), critical: nil, warningAfter: 0, criticalAfter: 0),
        battery: ThresholdRule(warning: 0.8, critical: 0.9, warningAfter: 0, criticalAfter: 0),
        // A tenth of a disk is a lot to free up: this one clears after 2%.
        disk: ThresholdRule(warning: 0.9, critical: 0.95, warningAfter: 0, criticalAfter: 0, release: 0.98))
}

/// What the alerts look at, read once per check.
public struct AlertInputs: Sendable {
    public var cpuTotal: Double?
    public var pressure: MemoryPressure
    public var swap: SwapUsage?
    /// `ProcessInfo.ThermalState` raw value; `nil` when unknown.
    public var thermalLevel: Int?
    public var totalMemoryBytes: UInt64
    public var coreCount: Int
    public var apps: [AppGroup]
    /// Bytes per hour by app group id, from `MemoryGrowth`.
    public var memoryGrowthPerHour: [String: Double]
    public var battery: BatteryStatus?
    public var disk: DiskSpace?

    public init(
        cpuTotal: Double?, pressure: MemoryPressure, swap: SwapUsage?, thermalLevel: Int?, totalMemoryBytes: UInt64,
        coreCount: Int, apps: [AppGroup], memoryGrowthPerHour: [String: Double],
        battery: BatteryStatus? = nil, disk: DiskSpace? = nil
    ) {
        self.cpuTotal = cpuTotal
        self.pressure = pressure
        self.swap = swap
        self.thermalLevel = thermalLevel
        self.totalMemoryBytes = totalMemoryBytes
        self.coreCount = coreCount
        self.apps = apps
        self.memoryGrowthPerHour = memoryGrowthPerHour
        self.battery = battery
        self.disk = disk
    }
}

/// Builds the signals to watch from one reading, with texts in Polish.
public enum AlertSignals {
    private static let separator = ","

    /// Muted apps and switched-off kinds of alert are left out here, so they never reach the tracker.
    public static func make(_ inputs: AlertInputs, settings: AlertSettings = .defaults) -> [AlertSignal] {
        let apps = inputs.apps.filter { settings.mutedApps[$0.id] == nil }
        let signals = system(inputs, rules: settings.rules) + apps.flatMap { app(inputs, $0, rules: settings.rules) }
        return signals.filter { !settings.disabled.contains($0.metric) }
    }

    private static func system(_ inputs: AlertInputs, rules: AlertRules) -> [AlertSignal] {
        var signals: [AlertSignal] = []
        if let pressure = inputs.pressure.level {
            signals.append(
                AlertSignal(
                    id: "memoryPressure", metric: .memoryPressure, value: pressure, rule: rules.memoryPressure,
                    summary: pressure >= 2 ? "Ciśnienie pamięci: krytyczne" : "Ciśnienie pamięci: podwyższone",
                    detail: "Brakuje RAM-u: macOS kompresuje pamięć i zapisuje ją na dysk, więc Mac może zwalniać. "
                        + "Zamknij nieużywane aplikacje lub karty."))
        }
        if let swap = inputs.swap, inputs.totalMemoryBytes > 0, let pressure = inputs.pressure.level, pressure >= 1 {
            let share = Double(swap.usedBytes) / Double(inputs.totalMemoryBytes)
            signals.append(
                AlertSignal(
                    id: "swap", metric: .swap, value: share, rule: rules.swap,
                    summary: "Dużo swapu: \(memory(swap.usedBytes))",
                    detail: "Na dysku leży tyle danych, ile mieści \(percent(share)) RAM-u, a pamięci nadal brakuje. "
                        + "Mac zwalnia, gdy musi je stamtąd czytać."))
        }
        if let cpu = inputs.cpuTotal {
            signals.append(
                AlertSignal(
                    id: "cpu", metric: .cpu, value: cpu, rule: rules.cpu,
                    summary: "Procesor obciążony w \(percent(cpu))",
                    detail: "Wysokie obciążenie trwa od \(minutes(rules.cpu.warningAfter)). "
                        + "Sprawdź listę aplikacji posortowaną po CPU."))
        }
        if let thermal = inputs.thermalLevel {
            signals.append(
                AlertSignal(
                    id: "thermal", metric: .thermal, value: Double(thermal), rule: rules.thermal,
                    summary: thermal >= 3 ? "Mac jest bardzo gorący" : "Mac jest gorący",
                    detail: "Stan termiczny \(thermal >= 3 ? "krytyczny" : "wysoki"): macOS zwalnia procesor, "
                        + "żeby go schłodzić."))
        }
        // No signal on mains power: plugging in clears the alert at once.
        if let battery = inputs.battery, !battery.isPluggedIn {
            let used = Double(100 - battery.percent) / 100
            let isCritical = rules.battery.critical.map { used >= $0 } ?? false
            let time =
                battery.minutesRemaining.map { "Zostało około \(BatteryStatus.duration(minutes: $0)) pracy. " } ?? ""
            signals.append(
                AlertSignal(
                    id: "battery", metric: .battery, value: used, rule: rules.battery,
                    summary: "Bateria \(battery.percent)%: podłącz zasilacz" + (isCritical ? " teraz" : ""),
                    detail: time
                        + (isCritical
                            ? "Bez zasilania Mac wkrótce się uśpi." : "Najlepiej ładować od około 20%.")))
        }
        if let disk = inputs.disk {
            signals.append(
                AlertSignal(
                    id: "disk", metric: .disk, value: disk.usedShare, rule: rules.disk,
                    summary: "Mało miejsca na dysku: \(diskSize(disk.availableBytes))",
                    detail:
                        "Wolne \(diskSize(disk.availableBytes)) z \(diskSize(disk.totalBytes)). Swap i aktualizacje "
                        + "macOS też potrzebują miejsca, a przy pełnym dysku aplikacje mogą się zamykać."))
        }
        return signals
    }

    private static func app(_ inputs: AlertInputs, _ group: AppGroup, rules: AlertRules) -> [AlertSignal] {
        var signals: [AlertSignal] = []
        if inputs.totalMemoryBytes > 0 {
            let share = Double(group.memoryBytes) / Double(inputs.totalMemoryBytes)
            let ram = memory(inputs.totalMemoryBytes)
            signals.append(
                AlertSignal(
                    id: "appMemory:\(group.id)", metric: .appMemory, value: share, rule: rules.appMemory,
                    summary: "\(group.name): \(memory(group.memoryBytes)) pamięci",
                    detail: share >= 1
                        ? "To więcej niż cały RAM (\(ram)): reszta jest skompresowana albo zrzucona do swapu."
                        : "To \(percent(share)) RAM-u (\(ram))."))
        }
        let cores = group.cpu * Double(inputs.coreCount)
        signals.append(
            AlertSignal(
                id: "appCPU:\(group.id)", metric: .appCPU, value: cores, rule: rules.appCPU,
                summary: "\(group.name): \(percent(cores)) CPU",
                detail: "Ponad cały rdzeń przez \(minutes(rules.appCPU.warningAfter)): proces może kręcić się w pętli.")
        )
        if let growth = inputs.memoryGrowthPerHour[group.id] {
            signals.append(
                AlertSignal(
                    id: "appGrowth:\(group.id)", metric: .appGrowth, value: growth, rule: rules.appGrowth,
                    summary: "\(group.name): +\(memory(UInt64(max(growth, 0)))) w godzinę",
                    detail: "Pamięć aplikacji stale rośnie, to częsty objaw wycieku. Pomaga ponowne uruchomienie."))
        }
        return signals
    }

    private static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    private static func memory(_ bytes: UInt64) -> String { ByteFormat.memory(bytes, decimalSeparator: separator) }

    private static func diskSize(_ bytes: UInt64) -> String { ByteFormat.disk(bytes, decimalSeparator: separator) }

    private static func minutes(_ seconds: Double) -> String { "\(Int((seconds / 60).rounded())) min" }
}
