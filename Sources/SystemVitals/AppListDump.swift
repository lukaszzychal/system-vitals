import Foundation
import SystemVitalsCore

/// `SystemVitals --dump-apps`: prints the grouped app list to the terminal and exits.
/// Lets you check grouping and roles without opening the panel.
enum AppListDump {
    static let argument = "--dump-apps"
    static let alertsArgument = "--dump-alerts"
    private static let topGroups = 12

    static func run() -> Never {
        let sampler = ProcessSampler()
        _ = sampler.sample()  // CPU needs a baseline
        Thread.sleep(forTimeInterval: 1)
        let list = sampler.sample()
        print("\(list.processCount) processes in \(list.groups.count) groups, \(list.deniedCount) without access")
        for group in AppListQuery.sorted(list.groups, by: .memory).prefix(topGroups) {
            print(
                String(
                    format: "%@  ×%d  %d proc.  CPU %.1f%%  %@", group.name, group.instances.count,
                    group.processCount, group.cpu * 100, ByteFormat.memory(group.memoryBytes, decimalSeparator: ".")))
            for role in RoleSummary.summarize(group.instances.flatMap(\.processes)).prefix(6) {
                print(
                    "    \(role.role): \(role.count) proc., \(ByteFormat.memory(role.memoryBytes, decimalSeparator: "."))"
                )
            }
        }
        exit(0)
    }

    /// `SystemVitals --dump-alerts`: which alerts the current state would raise once their duration has
    /// passed. Durations are skipped here, so the answer comes in one second instead of ten minutes.
    static func runAlerts() -> Never {
        let sampler = ProcessSampler()
        let ticks = CPUReader.ticks()
        _ = sampler.sample()
        Thread.sleep(forTimeInterval: 1)
        let list = sampler.sample()
        var cpu: Double?
        if let ticks, let now = CPUReader.ticks() {
            cpu = CPULoadCalculator.load(previous: ticks, current: now, efficiencyCoreCount: 0)?.total
        }
        let battery = BatteryReader.status(wear: BatteryReader.wear())
        let disk = DiskReader.space()
        print("battery: \(battery.map { "\($0)" } ?? "none")")
        print("disk: \(disk.map { "\($0)" } ?? "unknown")")
        let inputs = AlertInputs(
            cpuTotal: cpu, pressure: MemoryReader.pressure(), swap: MemoryReader.swap(),
            thermalLevel: ProcessInfo.processInfo.thermalState.rawValue,
            totalMemoryBytes: MemoryReader.usage()?.totalBytes ?? 0,
            coreCount: ProcessInfo.processInfo.activeProcessorCount, apps: list.groups, memoryGrowthPerHour: [:],
            battery: battery, disk: disk)
        let settings = AlertSettings.load(from: UserDefaults.standard.data(forKey: VitalsModel.alertSettingsKey))
        let signals = AlertSignals.make(inputs, settings: settings).map { signal in
            var signal = signal
            signal.rule.warningAfter = 0
            signal.rule.criticalAfter = 0
            return signal
        }
        var tracker = AlertTracker()
        _ = tracker.update(signals, now: 0)
        print("\(signals.count) signals checked, \(tracker.active.count) alerts")
        for alert in tracker.active {
            print("[\(alert.level == .critical ? "CRITICAL" : "warning")] \(alert.signal.summary)")
            print("    \(alert.signal.detail)")
        }
        exit(0)
    }
}
