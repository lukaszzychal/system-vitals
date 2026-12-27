import Foundation
import Testing

@testable import SystemVitalsCore

private func battery(
    _ charge: Double, pluggedIn: Bool = false, charging: Bool = false, minutes: Int? = nil
) -> BatteryStatus {
    BatteryStatus(
        charge: charge, isPluggedIn: pluggedIn, isCharging: charging, minutesRemaining: minutes, cycleCount: 192,
        health: 0.84)
}

private func inputs(battery: BatteryStatus? = nil, disk: DiskSpace? = nil) -> AlertInputs {
    AlertInputs(
        cpuTotal: nil, pressure: .unknown, swap: nil, thermalLevel: nil, totalMemoryBytes: 0, coreCount: 12, apps: [],
        memoryGrowthPerHour: [:], battery: battery, disk: disk)
}

private func levels(_ inputs: AlertInputs, settings: AlertSettings = .defaults) -> [AlertMetric: AlertLevel] {
    var tracker = AlertTracker()
    let signals = AlertSignals.make(inputs, settings: settings)
    _ = tracker.update(signals, now: 0)
    _ = tracker.update(signals, now: 10_000)
    return Dictionary(uniqueKeysWithValues: tracker.active.map { ($0.signal.metric, $0.level) })
}

@Suite("Battery alerts")
struct BatteryAlertTests {
    @Test(
        "warns at 20% and is critical at 10%, only on battery power",
        arguments: [
            (0.21, false, nil), (0.20, false, AlertLevel.warning), (0.11, false, .warning), (0.10, false, .critical),
            (0.05, true, nil),
        ] as [(Double, Bool, AlertLevel?)])
    func thresholds(charge: Double, pluggedIn: Bool, expected: AlertLevel?) {
        #expect(levels(inputs(battery: battery(charge, pluggedIn: pluggedIn)))[.battery] == expected)
    }

    @Test("plugging in clears the alert at once")
    func pluggingInClears() {
        var tracker = AlertTracker()
        _ = tracker.update(AlertSignals.make(inputs(battery: battery(0.08))), now: 0)
        #expect(tracker.active.count == 1)

        _ = tracker.update(AlertSignals.make(inputs(battery: battery(0.08, pluggedIn: true))), now: 15)

        #expect(tracker.active.isEmpty)
    }

    @Test("says how long is left when macOS knows it")
    func remainingTime() throws {
        let known = try #require(AlertSignals.make(inputs(battery: battery(0.15, minutes: 45))).first)
        let unknown = try #require(AlertSignals.make(inputs(battery: battery(0.15))).first)

        #expect(known.summary == "Bateria 15%: podłącz zasilacz")
        #expect(known.detail == "Zostało około 45 min pracy. Najlepiej ładować od około 20%.")
        #expect(unknown.detail == "Najlepiej ładować od około 20%.")

        let critical = try #require(AlertSignals.make(inputs(battery: battery(0.08, minutes: 12))).first)
        #expect(critical.summary == "Bateria 8%: podłącz zasilacz teraz")
        #expect(critical.detail == "Zostało około 12 min pracy. Bez zasilania Mac wkrótce się uśpi.")
    }

    @Test("a Mac without a battery has no battery alert")
    func noBattery() {
        #expect(AlertSignals.make(inputs()).isEmpty)
    }
}

@Suite("Disk space")
struct DiskSpaceTests {
    private let tb: UInt64 = 1_000_000_000_000

    @Test(
        "warns from 90% used and is critical from 95%",
        arguments: [(0.11, nil), (0.10, AlertLevel.warning), (0.04, .critical)] as [(Double, AlertLevel?)])
    func thresholds(free: Double, expected: AlertLevel?) {
        let disk = DiskSpace(totalBytes: tb, availableBytes: UInt64(Double(tb) * free))
        #expect(levels(inputs(disk: disk))[.disk] == expected)
    }

    @Test("clears after freeing a few percent, not a tenth of the disk")
    func clearsSoon() {
        var tracker = AlertTracker()
        func update(_ free: Double, now: Double) {
            let disk = DiskSpace(totalBytes: tb, availableBytes: UInt64(Double(tb) * free))
            _ = tracker.update(AlertSignals.make(inputs(disk: disk)), now: now)
        }
        update(0.09, now: 0)
        #expect(tracker.active.count == 1)
        update(0.11, now: 15)
        #expect(tracker.active.count == 1)
        update(0.13, now: 30)
        #expect(tracker.active.isEmpty)
    }

    @Test("used share stays within 0...1 for odd readings")
    func usedShare() {
        #expect(DiskSpace(totalBytes: 100, availableBytes: 25).usedShare == 0.75)
        #expect(DiskSpace(totalBytes: 100, availableBytes: 200).usedShare == 0)
        #expect(DiskSpace(totalBytes: 0, availableBytes: 0).usedShare == 0)
    }

    @Test(
        "sizes in decimal units, like Finder",
        arguments: [
            (148_400_000_000, "148 GB"), (9_460_000_000, "9,5 GB"), (1_240_000_000_000, "1,2 TB"), (0, "0,0 GB"),
        ] as [(UInt64, String)])
    func format(bytes: UInt64, expected: String) {
        #expect(ByteFormat.disk(bytes, decimalSeparator: ",") == expected)
    }
}

@Suite("Battery status")
struct BatteryStatusTests {
    @Test(
        "time left reads naturally",
        arguments: [(45, "45 min"), (60, "1 h"), (190, "3 h 10 min")])
    func duration(minutes: Int, expected: String) {
        #expect(BatteryStatus.duration(minutes: minutes) == expected)
    }

    @Test(
        "describes the power source",
        arguments: [
            (battery(0.8, minutes: 190), "Na baterii, zostało 3 h 10 min"),
            (battery(0.8), "Na baterii"),
            (battery(0.8, pluggedIn: true, charging: true, minutes: 60), "Ładuje się, do pełna 1 h"),
            (battery(0.8, pluggedIn: true), "Podłączona, nie ładuje się"),
            (battery(1, pluggedIn: true), "Naładowana"),
        ])
    func power(status: BatteryStatus, expected: String) {
        #expect(status.powerDescription == expected)
    }

    @Test(
        "the symbol follows the level; a bolt while plugged in, as in macOS",
        arguments: [
            (battery(0.05), "battery.0percent"), (battery(0.3), "battery.25percent"),
            (battery(0.5), "battery.50percent"), (battery(0.8), "battery.75percent"),
            (battery(0.95), "battery.100percent"), (battery(0.3, pluggedIn: true), "battery.100percent.bolt"),
        ])
    func symbol(status: BatteryStatus, expected: String) {
        #expect(status.symbolName == expected)
    }
}

@Suite("Apps using the battery")
struct BatteryConsumersTests {
    private func group(_ name: String, _ cpu: Double) -> AppGroup {
        AppGroup(
            id: name, name: name, kind: .app,
            instances: [AppInstance(pid: 1, processes: [], cpu: cpu, memoryBytes: 0)])
    }

    @Test("ranks apps by their share of the CPU time since unplugging")
    func shares() {
        var consumers = BatteryConsumers()
        consumers.record([group("Brave", 0.3), group("Mail", 0)], onBattery: true)
        consumers.record([group("Brave", 0.3), group("Xcode", 0.2)], onBattery: true)

        let top = consumers.top(limit: 3)

        #expect(top.map(\.name) == ["Brave", "Xcode"])
        #expect(top.map { Int(($0.share * 100).rounded()) } == [75, 25])
    }

    @Test("starts over after charging")
    func resetsWhenPluggedIn() {
        var consumers = BatteryConsumers()
        consumers.record([group("Brave", 0.3)], onBattery: true)
        consumers.record([group("Brave", 0.3)], onBattery: false)
        #expect(consumers.top(limit: 3).isEmpty)

        consumers.record([group("Mail", 0.1)], onBattery: true)
        #expect(consumers.top(limit: 3).map(\.name) == ["Mail"])
    }
}
