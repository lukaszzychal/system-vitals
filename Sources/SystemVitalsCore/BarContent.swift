/// What the menu bar item shows now: pinned values at all times, the others as the mode says.
public struct BarContent: Sendable {
    private let mode: BarMode
    private let levels: [Metric: AlertLevel]
    private let pinned: [Metric]
    private let others: [Metric]
    /// How many of `others` show at a time.
    private let slots: Int

    public init(layout: MenuBarLayout, mode: BarMode, limit: Int, levels: [Metric: AlertLevel]) {
        self.mode = mode
        self.levels = levels
        pinned = Metric.allCases.filter(layout.isPinned)
        others = layout.metrics(mode: mode, levels: levels).filter { !layout.isPinned($0) }
        slots = BarFitting.visibleCount(of: others.count, mode: mode, limit: limit)
    }

    /// Values shown at a time when there is room.
    public var count: Int { pinned.count + slots }

    /// The groups of values to show one after another, with `dropped` values left out for lack of room.
    /// Pinned values go last and stand first, so that they keep their place while the others change.
    public func turns(dropping dropped: Int) -> [[Metric]] {
        let hidden = others.count - max(slots - dropped, 0)
        let kept = BarFitting.kept(pinned, dropping: max(dropped - slots, 0), levels: levels)
        switch mode {
        case .rotating:
            return BarFitting.turns(others, dropping: hidden).map { kept + $0 }
        case .important, .alertsOnly:
            return [kept + BarFitting.kept(others, dropping: hidden, levels: levels)]
        case .fixed:
            let shown = kept + BarFitting.kept(others, dropping: hidden, levels: levels)
            return [Metric.allCases.filter(shown.contains)]
        }
    }
}
