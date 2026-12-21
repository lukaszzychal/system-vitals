import Testing

@testable import SystemVitalsCore

@Suite("Temperature summary")
struct TemperatureSummaryTests {
    @Test("SoC is the hottest die sensor, battery the hottest battery sensor")
    func zones() {
        // Given sensor names as Apple Silicon reports them
        let readings = [
            SensorReading(name: "PMU tdie1", celsius: 47.0),
            SensorReading(name: "PMU tdie10", celsius: 52.5),
            SensorReading(name: "PMU tdev2", celsius: 45.8),
            SensorReading(name: "gas gauge battery", celsius: 33.0),
            SensorReading(name: "gas gauge battery", celsius: 34.1),
        ]

        // When
        let summary = TemperatureSummary(readings)

        // Then
        #expect(summary.soc == 52.5)
        #expect(summary.battery == 34.1)
        #expect(summary.hottest == 52.5)
        #expect(summary.headline == 52.5)
    }

    @Test("calibration values and impossible readings are ignored")
    func ignoresNoise() {
        let readings = [
            SensorReading(name: "PMU tcal", celsius: 51.9),
            SensorReading(name: "PMU tdie1", celsius: .nan),
            SensorReading(name: "PMU tdie2", celsius: 0),
            SensorReading(name: "PMU tdie3", celsius: 180),
            SensorReading(name: "PMU tdev1", celsius: 44.4),
        ]

        let summary = TemperatureSummary(readings)

        #expect(summary.soc == nil)
        #expect(summary.hottest == 44.4)
        #expect(summary.headline == 44.4)
    }

    @Test("no sensors means no values")
    func empty() {
        let summary = TemperatureSummary([])

        #expect(summary.headline == nil)
        #expect(summary.battery == nil)
    }
}
