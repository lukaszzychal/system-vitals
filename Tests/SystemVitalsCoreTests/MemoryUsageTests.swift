import Testing

@testable import SystemVitalsCore

@Suite("Memory usage")
struct MemoryUsageTests {
    private let page: UInt64 = 16_384

    @Test("used memory is app + wired + compressed, like Activity Monitor")
    func activityMonitorFormula() {
        // Given 1000 pages of RAM: app 300 (internal 350 - purgeable 50), wired 100, compressed 50
        let counters = MemoryCounters(
            pageSize: page, totalBytes: 1000 * page,
            internalPages: 350, purgeablePages: 50, wiredPages: 100,
            compressorPages: 50, externalPages: 200, freePages: 250)

        // When
        let usage = MemoryUsage(counters)

        // Then
        #expect(usage.appBytes == 300 * page)
        #expect(usage.usedBytes == 450 * page)
        #expect(usage.cachedBytes == 250 * page)
        #expect(usage.availableBytes == 550 * page)
        #expect(usage.usage == 0.45)
    }

    @Test("purgeable larger than internal never gives negative app memory")
    func purgeableLargerThanInternal() {
        let counters = MemoryCounters(
            pageSize: page, totalBytes: 100 * page,
            internalPages: 10, purgeablePages: 20, wiredPages: 0,
            compressorPages: 0, externalPages: 0, freePages: 0)

        #expect(MemoryUsage(counters).appBytes == 0)
    }

    @Test("used above total is capped: available never goes negative")
    func usedAboveTotal() {
        let counters = MemoryCounters(
            pageSize: page, totalBytes: 10 * page,
            internalPages: 20, purgeablePages: 0, wiredPages: 0,
            compressorPages: 0, externalPages: 0, freePages: 0)

        let usage = MemoryUsage(counters)

        #expect(usage.availableBytes == 0)
        #expect(usage.usage == 1)
    }

    @Test(
        "kernel pressure levels map to normal, warning and critical",
        arguments: [
            (1, MemoryPressure.normal), (2, .warning), (4, .critical), (0, .unknown), (3, .unknown),
        ])
    func pressureLevels(level: Int, expected: MemoryPressure) {
        #expect(MemoryPressure(kernelLevel: level) == expected)
    }
}
