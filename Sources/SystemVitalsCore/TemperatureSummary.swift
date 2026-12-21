/// One temperature sensor value, named as the system reports it (e.g. "PMU tdie3").
public struct SensorReading: Equatable, Sendable {
    public var name: String
    public var celsius: Double

    public init(name: String, celsius: Double) {
        self.name = name
        self.celsius = celsius
    }
}

/// Temperatures grouped into zones. Apple Silicon reports thermal zones, not per-core values.
public struct TemperatureSummary: Equatable, Sendable {
    /// Hottest die sensor ("tdie") of the chip.
    public var soc: Double?
    public var battery: Double?
    /// Hottest valid sensor of any kind.
    public var hottest: Double?

    /// The value for the menu bar: the chip when known, otherwise the hottest sensor.
    public var headline: Double? { soc ?? hottest }

    public init(_ readings: [SensorReading]) {
        let valid = readings.filter(Self.isPlausible)
        soc = valid.filter { $0.name.contains("tdie") }.map(\.celsius).max()
        battery = valid.filter { $0.name.lowercased().contains("battery") }.map(\.celsius).max()
        hottest = valid.map(\.celsius).max()
    }

    /// "tcal" is a calibration constant, not a live reading; 0 and > 150 °C are sensor glitches.
    private static func isPlausible(_ reading: SensorReading) -> Bool {
        reading.celsius.isFinite && reading.celsius > 0 && reading.celsius < 150 && !reading.name.contains("tcal")
    }
}
