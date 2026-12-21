import Testing

@testable import SystemVitalsCore

@Suite("CPU load")
struct CPULoadTests {
    private func core(user: UInt32 = 0, system: UInt32 = 0, idle: UInt32 = 0, nice: UInt32 = 0) -> CoreTicks {
        CoreTicks(user: user, system: system, idle: idle, nice: nice)
    }

    @Test("total is busy ticks over all ticks since the previous sample")
    func totalLoad() throws {
        // Given two cores: one 75% busy, one 25% busy over 100 ticks each
        let previous = [core(), core()]
        let current = [core(user: 50, system: 25, idle: 25), core(user: 20, idle: 75, nice: 5)]

        // When
        let load = try #require(CPULoadCalculator.load(previous: previous, current: current, efficiencyCoreCount: 0))

        // Then
        #expect(load.total == 0.5)
        #expect(load.perCore == [0.75, 0.25])
        #expect(load.efficiency == nil)
        #expect(load.performance == nil)
    }

    @Test("efficiency cores come first; clusters are averaged separately")
    func clusters() throws {
        let previous = Array(repeating: core(), count: 3)
        let current = [core(idle: 100), core(user: 100), core(user: 50, idle: 50)]

        let load = try #require(CPULoadCalculator.load(previous: previous, current: current, efficiencyCoreCount: 1))

        #expect(load.efficiency == 0)
        #expect(load.performance == 0.75)
        #expect(load.efficiencyCoreCount == 1)
    }

    @Test("counters that wrapped around UInt32 still give the right delta")
    func wrappedCounters() throws {
        let previous = [core(user: UInt32.max - 9, idle: 0)]
        let current = [core(user: 10, idle: 20)]

        let load = try #require(CPULoadCalculator.load(previous: previous, current: current, efficiencyCoreCount: 0))

        #expect(load.total == 0.5)
    }

    @Test("no result when the core count changed or no time passed")
    func invalidSamples() {
        #expect(CPULoadCalculator.load(previous: [core()], current: [core(), core()], efficiencyCoreCount: 0) == nil)
        #expect(
            CPULoadCalculator.load(previous: [core(user: 5)], current: [core(user: 5)], efficiencyCoreCount: 0) == nil)
    }

    @Test("an efficiency core count that does not fit gives no clusters")
    func clusterCountOutOfRange() throws {
        let load = try #require(
            CPULoadCalculator.load(previous: [core()], current: [core(user: 1, idle: 1)], efficiencyCoreCount: 5))

        #expect(load.efficiency == nil)
        #expect(load.performance == nil)
        #expect(load.efficiencyCoreCount == 0)
    }
}
