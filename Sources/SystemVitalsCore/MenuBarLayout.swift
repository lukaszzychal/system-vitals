/// How the menu bar item behaves. Raw values are stored in the user defaults: keep them stable.
public enum BarMode: String, CaseIterable, Sendable {
    /// All chosen values, always; macOS may hide the item when there is no room.
    case fixed
    /// Only values under an alert, otherwise just the icon.
    case alertsOnly
    /// All chosen values; without room only the most needed ones.
    case important
    /// All chosen values; without room they take turns.
    case rotating

    public static let `default` = BarMode.important
}

/// Which values the menu bar shows, chosen in the panel.
public struct MenuBarLayout: Equatable, Sendable {
    private static let shownValue = "always"
    private static let hiddenValue = "hidden"
    /// The first version could show a single value "on alert only"; `BarMode` does that for the whole bar now.
    private static let shownValues: Set = [shownValue, "onAlert"]

    private var shown: Set<Metric>

    /// The bar as it was before this setting existed; battery and disk are for the user to switch on.
    public static let defaults = MenuBarLayout(shown: [.cpu, .memory, .temperature])

    private init(shown: Set<Metric>) {
        self.shown = shown
    }

    public init(stored: [String: String]) {
        self = .defaults
        for (name, value) in stored {
            guard let metric = Metric(rawValue: name) else { continue }
            if Self.shownValues.contains(value) { self[metric] = true }
            if value == Self.hiddenValue { self[metric] = false }
        }
    }

    public var stored: [String: String] {
        Dictionary(
            uniqueKeysWithValues: Metric.allCases.map { ($0.rawValue, self[$0] ? Self.shownValue : Self.hiddenValue) })
    }

    public subscript(metric: Metric) -> Bool {
        get { shown.contains(metric) }
        set {
            if newValue { shown.insert(metric) } else { shown.remove(metric) }
        }
    }

    /// The values to draw when there is room, always in the same order. May be empty: the bar then shows the
    /// app's icon.
    public func metrics(mode: BarMode, levels: [Metric: AlertLevel]) -> [Metric] {
        Metric.allCases.filter { mode == .alertsOnly ? (levels[$0] ?? .normal) > .normal : self[$0] }
    }
}
