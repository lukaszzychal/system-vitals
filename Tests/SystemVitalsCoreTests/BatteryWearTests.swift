import Foundation
import Testing

@testable import SystemVitalsCore

private func battery(
    health: Double? = 0.95, cycles: Int? = 100, design: Int? = 1000, needsService: Bool = false
) -> BatteryStatus {
    BatteryStatus(
        charge: 0.8, isPluggedIn: true, isCharging: false, cycleCount: cycles, designCycleCount: design,
        health: health, needsService: needsService)
}

@Suite("Battery wear")
struct BatteryWearTests {
    @Test(
        "health is judged by the whole percent shown next to it",
        arguments: [
            (1, .good), (0.846, .good), (0.844, .watch), (0.7951, .watch), (0.794, .worn), (0.696, .worn),
            (0.694, .critical),
        ] as [(Double, WearLevel)])
    func health(share: Double, expected: WearLevel) {
        #expect(battery(health: share).healthLevel == expected)
    }

    @Test("macOS asking for service is critical whatever the capacity")
    func service() {
        #expect(battery(health: 0.95, needsService: true).healthLevel == .critical)
        #expect(battery(health: nil, needsService: true).healthLevel == .critical)
        #expect(battery(health: nil).healthLevel == nil)
    }

    @Test(
        "cycles are judged against the limit of this Mac, and are never critical by themselves",
        arguments: [
            (192, 1000, .good), (800, 1000, .watch), (999, 1000, .watch), (1000, 1000, .worn), (4000, 1000, .worn),
            (250, 300, .watch),
        ] as [(Int, Int, WearLevel)])
    func cycles(count: Int, design: Int, expected: WearLevel) {
        #expect(battery(cycles: count, design: design).cycleLevel == expected)
    }

    @Test("without a known limit the count has no level")
    func unknownLimit() {
        #expect(battery(design: nil).cycleLevel == nil)
        #expect(battery(design: 0).cycleLevel == nil)
        #expect(battery(cycles: nil).cycleLevel == nil)
    }
}

@Suite("Battery wear notices")
struct BatteryWearNoticesTests {
    @Test("each notice is sent once, also when the reading moves around the line")
    func once() {
        var notices = BatteryWearNotices(sent: [])

        #expect(notices.due(battery(health: 0.80)).isEmpty)
        #expect(notices.due(battery(health: 0.79)).map(\.id) == ["health.worn"])
        #expect(notices.due(battery(health: 0.80)).isEmpty)
        #expect(notices.due(battery(health: 0.79)).isEmpty)
    }

    @Test("is remembered between launches")
    func remembered() {
        var first = BatteryWearNotices(sent: [])
        _ = first.due(battery(health: 0.79))

        var second = BatteryWearNotices(sent: first.sent)

        #expect(second.due(battery(health: 0.79)).isEmpty)
        #expect(second.due(battery(health: 0.69)).map(\.id) == ["health.critical"])
    }

    @Test("a jump straight to critical sends only the critical notice")
    func jump() {
        var notices = BatteryWearNotices(sent: [])
        #expect(notices.due(battery(health: 0.60)).map(\.id) == ["health.critical"])
        #expect(notices.due(battery(health: 0.75)).isEmpty)
    }

    @Test("cycles and health are separate notices")
    func cycles() {
        var notices = BatteryWearNotices(sent: [])
        #expect(notices.due(battery(health: 0.79, cycles: 1000)).map(\.id) == ["health.worn", "cycles.worn"])
    }

    @Test("a new battery starts over")
    func newBattery() {
        var notices = BatteryWearNotices(sent: ["health.worn", "health.critical", "cycles.worn"])
        _ = notices.due(battery(health: 1, cycles: 2))
        #expect(notices.sent.isEmpty)
        #expect(notices.due(battery(health: 0.79)).map(\.id) == ["health.worn"])
    }

    @Test("settings saved before this notice existed have it on")
    func olderSettings() throws {
        #expect(AlertSettings.load(from: Data("{}".utf8)).batteryWearNotices)
        var settings = AlertSettings.defaults
        settings.batteryWearNotices = false
        #expect(!AlertSettings.load(from: try JSONEncoder().encode(settings)).batteryWearNotices)
    }
}
