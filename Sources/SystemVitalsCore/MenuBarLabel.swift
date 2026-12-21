/// Text of the combined menu bar item: CPU, RAM and temperature in one line.
public enum MenuBarLabel {
    static let missing = "—"

    public static func text(for snapshot: VitalsSnapshot) -> String {
        let cpu = percent(snapshot.cpuUsage)
        let ram = percent(snapshot.memoryUsage)
        let temperature = wholeNumber(snapshot.temperatureCelsius).map(String.init) ?? missing
        return "CPU \(cpu) · RAM \(ram) · \(temperature)°"
    }

    /// Usage is clamped to 0...1: a sensor glitch should never show "-3%" or "140%".
    private static func percent(_ usage: Double?) -> String {
        guard let usage, usage.isFinite else { return missing }
        let clamped = min(max(usage, 0), 1)
        return "\(Int((clamped * 100).rounded()))%"
    }

    private static func wholeNumber(_ value: Double?) -> Int? {
        guard let value, value.isFinite else { return nil }
        return Int(value.rounded())
    }
}
