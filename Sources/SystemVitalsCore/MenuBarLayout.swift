/// How the menu bar item behaves. Raw values are stored in the user defaults: keep them stable.
public enum BarMode: String, CaseIterable, Sendable {
    /// All chosen values.
    case fixed
    /// Only values under an alert, otherwise just the icon.
    case alertsOnly
    /// A set number of values: the most needed ones now.
    case important
    /// A set number of values at a time, all of them in turns.
    case rotating

    public static let `default` = BarMode.fixed
}

/// Which values the menu bar shows, chosen in the panel.
public struct MenuBarLayout: Equatable, Sendable {
    private static let shownValue = "always"
    private static let hiddenValue = "hidden"
    private static let pinnedValue = "pinned"
    /// The first version could show a single value "on alert only"; `BarMode` does that for the whole bar now.
    private static let shownValues: Set = [shownValue, pinnedValue, "onAlert"]

    private var shown: Set<Metric>
    /// Always a part of `shown`.
    private var pinned: Set<Metric> = []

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
            if value == Self.pinnedValue { setPinned(true, metric) }
            if value == Self.hiddenValue { self[metric] = false }
        }
    }

    public var stored: [String: String] {
        Dictionary(
            uniqueKeysWithValues: Metric.allCases.map { ($0.rawValue, storedValue($0)) })
    }

    private func storedValue(_ metric: Metric) -> String {
        if isPinned(metric) { return Self.pinnedValue }
        return self[metric] ? Self.shownValue : Self.hiddenValue
    }

    /// Visible in every mode, whatever the others do.
    public func isPinned(_ metric: Metric) -> Bool { pinned.contains(metric) }

    public mutating func setPinned(_ isPinned: Bool, _ metric: Metric) {
        if isPinned {
            shown.insert(metric)
            pinned.insert(metric)
        } else {
            pinned.remove(metric)
        }
    }

    public subscript(metric: Metric) -> Bool {
        get { shown.contains(metric) }
        set {
            if newValue {
                shown.insert(metric)
            } else {
                shown.remove(metric)
                pinned.remove(metric)
            }
        }
    }

    /// The values the mode draws from, always in the same order. May be empty: the bar then shows the app's icon.
    public func metrics(mode: BarMode, levels: [Metric: AlertLevel]) -> [Metric] {
        Metric.allCases.filter { mode == .alertsOnly ? (levels[$0] ?? .normal) > .normal : self[$0] }
    }
}
