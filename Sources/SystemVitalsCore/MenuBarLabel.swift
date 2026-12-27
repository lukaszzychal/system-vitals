/// What a menu bar value is about; the app picks a word ("CPU") or an icon for it.
/// In the order they are drawn. Raw values are stored in user defaults: keep them stable.
public enum Metric: String, CaseIterable, Sendable {
    case cpu, memory, temperature, battery, disk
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
    /// Battery only: the symbol for its level, and whether the Mac runs on mains power.
    public var batterySymbol: String?
    public var isPluggedIn = false
}

/// Content of the combined menu bar item.
public enum MenuBarLabel {
    static let missing = "—"

    /// `metrics`: what to show, from `MenuBarLayout.metrics(levels:)`.
    public static func segments(
        for snapshot: VitalsSnapshot, metrics: [Metric] = MenuBarLayout.defaults.metrics(mode: .default, levels: [:])
    ) -> [LabelSegment] {
        metrics.map { metric in
            switch metric {
            case .cpu: LabelSegment(metric: .cpu, value: percent(snapshot.cpuUsage))
            case .memory: LabelSegment(metric: .memory, value: percent(snapshot.memoryUsage))
            case .temperature:
                LabelSegment(
                    metric: .temperature,
                    value: "\(wholeNumber(snapshot.temperatureCelsius).map(String.init) ?? missing)°")
            case .battery:
                LabelSegment(
                    metric: .battery, value: percent(snapshot.battery?.charge),
                    batterySymbol: snapshot.battery?.symbolName, isPluggedIn: snapshot.battery?.isPluggedIn ?? false)
            case .disk:
                LabelSegment(
                    metric: .disk,
                    value: snapshot.disk.map { ByteFormat.disk($0.availableBytes, decimalSeparator: ",") } ?? missing)
            }
        }
    }

    /// Plain text form, also used as the accessibility label in both styles.
    public static func text(
        for snapshot: VitalsSnapshot, metrics: [Metric] = MenuBarLayout.defaults.metrics(mode: .default, levels: [:])
    ) -> String {
        segments(for: snapshot, metrics: metrics)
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
        case .battery: "BAT"
        case .disk: "DYSK"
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
