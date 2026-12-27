import Foundation
import Testing

@testable import SystemVitalsCore

private let gib: UInt64 = 1 << 30

@Suite("Widget snapshot")
struct WidgetSnapshotTests {
    private func group(_ name: String, cpu: Double, memory: UInt64) -> AppGroup {
        AppGroup(
            id: name, name: name, kind: .app,
            instances: [AppInstance(pid: 1, processes: [], cpu: cpu, memoryBytes: memory)])
    }

    private func point(_ time: Double, cpu: Double) -> HistoryPoint {
        HistoryPoint(time: time, cpu: cpu, memory: 0.8, swapBytes: 5e9, temperature: 48, pressure: 1)
    }

    @Test("the latest reading, the three heaviest apps by memory and the alert count are kept")
    func latestAndTopApps() throws {
        // Given a recent hour of readings and four running apps
        let now = 10_000.0
        let groups = [
            group("Small", cpu: 0.01, memory: gib), group("Brave", cpu: 0.1, memory: 80 * gib),
            group("IDE", cpu: 0.05, memory: 12 * gib), group("node", cpu: 0.3, memory: 3 * gib),
        ]

        // When
        let snapshot = WidgetSnapshot.make(
            now: now, recent: [point(now - 30, cpu: 0.2), point(now, cpu: 0.4)], apps: groups,
            totalMemoryBytes: 64 * gib, alertCount: 2)

        // Then
        #expect(snapshot.cpu == 0.4)
        #expect(snapshot.pressure == 1)
        #expect(snapshot.topApps.map(\.name) == ["Brave", "IDE", "node"])
        #expect(snapshot.topApps.first?.memoryBytes == 80 * gib)
        #expect(snapshot.alertCount == 2)
        #expect(snapshot.totalMemoryBytes == 64 * gib)
    }

    @Test("trends cover the last hour in fixed slots, empty where nothing was recorded")
    func trends() {
        let now = 3600.0
        // Readings only in the first and the last two minutes of the hour
        let recent = [point(10, cpu: 0.2), point(3590, cpu: 0.6)]

        let snapshot = WidgetSnapshot.make(
            now: now, recent: recent, apps: [], totalMemoryBytes: 0, alertCount: 0)

        #expect(snapshot.cpuTrend.count == WidgetSnapshot.trendSlots)
        #expect(snapshot.cpuTrend.first == 0.2)
        #expect(snapshot.cpuTrend.last == 0.6)
        #expect(snapshot.cpuTrend.dropFirst().dropLast().allSatisfy { $0 == nil })
        #expect(snapshot.memoryTrend.last == 0.8)
    }

    @Test("a snapshot older than two minutes is stale: the app is not running or the Mac slept")
    func staleness() {
        let snapshot = WidgetSnapshot.make(
            now: 1000, recent: [point(1000, cpu: 0.1)], apps: [], totalMemoryBytes: 0, alertCount: 0)

        #expect(!snapshot.isStale(now: 1100))
        #expect(snapshot.isStale(now: 1121))
    }

    @Test("it survives the JSON round trip the widget reads, unreadable values included")
    func roundTrip() throws {
        var snapshot = WidgetSnapshot.make(
            now: 50, recent: [point(50, cpu: 0.3)], apps: [group("A", cpu: 0.1, memory: gib)],
            totalMemoryBytes: 8 * gib, alertCount: 0)
        snapshot.temperature = nil

        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))

        #expect(decoded == snapshot)
    }
}

@Suite("Memory pressure for display")
struct MemoryPressureDisplayTests {
    @Test("the stored level maps back to the same pressure, and anything else is unknown")
    func levelRoundTrip() {
        for pressure in [MemoryPressure.normal, .warning, .critical] {
            #expect(MemoryPressure(level: pressure.level) == pressure)
        }
        #expect(MemoryPressure(level: nil) == .unknown)
        #expect(MemoryPressure(level: 0.5) == .unknown)
    }

    @Test("every level has the Polish name the panel and the widget show")
    func names() {
        #expect(MemoryPressure.normal.displayName == "w normie")
        #expect(MemoryPressure.warning.displayName == "podwyższone")
        #expect(MemoryPressure.critical.displayName == "krytyczne")
        #expect(MemoryPressure.unknown.displayName == "—")
    }
}

@Suite("Battery in the widget")
struct WidgetBatteryTests {
    @Test("carries the latest level and the power source")
    func battery() {
        let point = HistoryPoint(
            time: 100, cpu: 0.1, memory: 0.5, swapBytes: 0, temperature: 40, pressure: 0, battery: 0.81)

        let snapshot = WidgetSnapshot.make(
            now: 100, recent: [point], apps: [], totalMemoryBytes: 1, alertCount: 0, pluggedIn: true)

        #expect(snapshot.battery == 0.81)
        #expect(snapshot.pluggedIn == true)
    }

    @Test("reads a file written before the battery was added")
    func oldFile() throws {
        let old = """
            {"time":1,"totalMemoryBytes":1,"cpuTrend":[],"memoryTrend":[],"topApps":[],"alertCount":0}
            """
        let snapshot = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(old.utf8))

        #expect(snapshot.battery == nil)
        #expect(snapshot.pluggedIn == nil)
    }
}
