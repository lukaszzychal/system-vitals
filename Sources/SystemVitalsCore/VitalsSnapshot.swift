/// One reading of the values shown in the menu bar. `nil` means the value could not be read.
public struct VitalsSnapshot: Equatable, Sendable {
    /// Share of all CPU cores in use, 0...1.
    public var cpuUsage: Double?
    /// Share of physical memory in use, 0...1.
    public var memoryUsage: Double?
    /// Hottest thermal zone, in degrees Celsius.
    public var temperatureCelsius: Double?

    public init(cpuUsage: Double?, memoryUsage: Double?, temperatureCelsius: Double?) {
        self.cpuUsage = cpuUsage
        self.memoryUsage = memoryUsage
        self.temperatureCelsius = temperatureCelsius
    }

    public static let unknown = VitalsSnapshot(cpuUsage: nil, memoryUsage: nil, temperatureCelsius: nil)
}
