/// Which values the menu bar shows, chosen in the panel.
public struct MenuBarLayout: Equatable, Sendable {
    /// Raw values are stored in the user defaults: keep them stable.
    public enum Visibility: String, CaseIterable, Sendable {
        case always, onAlert, hidden
    }

    private var visibility: [Metric: Visibility]

    /// The bar as it was before this setting existed; battery and disk are for the user to switch on.
    public static let defaults = MenuBarLayout(visibility: [
        .cpu: .always, .memory: .always, .temperature: .always, .battery: .hidden, .disk: .hidden,
    ])

    private init(visibility: [Metric: Visibility]) {
        self.visibility = visibility
    }

    public init(stored: [String: String]) {
        self = .defaults
        for (name, value) in stored {
            guard let metric = Metric(rawValue: name), let value = Visibility(rawValue: value) else { continue }
            visibility[metric] = value
        }
    }

    public var stored: [String: String] {
        Dictionary(uniqueKeysWithValues: visibility.map { ($0.key.rawValue, $0.value.rawValue) })
    }

    public subscript(metric: Metric) -> Visibility {
        get { visibility[metric] ?? .hidden }
        set { visibility[metric] = newValue }
    }

    /// The values to draw now, always in the same order. May be empty: the bar then shows the app's icon.
    public func metrics(levels: [Metric: AlertLevel]) -> [Metric] {
        Metric.allCases.filter { metric in
            switch self[metric] {
            case .always: true
            case .onAlert: (levels[metric] ?? .normal) > .normal
            case .hidden: false
            }
        }
    }
}
