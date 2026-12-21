/// What a menu bar value is about; the app picks a word ("CPU") or an icon for it.
public enum Metric: Equatable, Sendable {
    case cpu, memory, temperature
}

/// How the menu bar names each value. Raw values are stored in user defaults: keep them stable.
public enum LabelStyle: String, CaseIterable, Sendable {
    case text
    case icons
}

public struct LabelSegment: Equatable, Sendable {
    public var metric: Metric
    /// Formatted value, e.g. "12%" or "54°"; "—" when the value could not be read.
    public var value: String
}

/// Content of the combined menu bar item: CPU, RAM and temperature.
public enum MenuBarLabel {
    static let missing = "—"

    public static func segments(for snapshot: VitalsSnapshot) -> [LabelSegment] {
        let temperature = wholeNumber(snapshot.temperatureCelsius).map(String.init) ?? missing
        return [
            LabelSegment(metric: .cpu, value: percent(snapshot.cpuUsage)),
            LabelSegment(metric: .memory, value: percent(snapshot.memoryUsage)),
            LabelSegment(metric: .temperature, value: "\(temperature)°"),
        ]
    }

    /// Plain text form, also used as the accessibility label in both styles.
    public static func text(for snapshot: VitalsSnapshot) -> String {
        segments(for: snapshot)
            .map { segment in
                let word = word(segment.metric)
                return word.isEmpty ? segment.value : "\(word) \(segment.value)"
            }
            .joined(separator: " · ")
    }

    /// Word shown before the value in the text style; the temperature needs none ("54°").
    public static func word(_ metric: Metric) -> String {
        switch metric {
        case .cpu: "CPU"
        case .memory: "RAM"
        case .temperature: ""
        }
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
