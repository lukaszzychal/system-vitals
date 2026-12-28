import Testing

@testable import SystemVitalsCore

@Suite("Pinned menu bar values")
struct BarContentTests {
    private func layout(shown: [Metric] = Metric.allCases, pinned: [Metric] = [.battery]) -> MenuBarLayout {
        var layout = MenuBarLayout.defaults
        for metric in Metric.allCases { layout[metric] = shown.contains(metric) }
        for metric in pinned { layout.setPinned(true, metric) }
        return layout
    }

    private func content(
        _ mode: BarMode, limit: Int = 1, pinned: [Metric] = [.battery], levels: [Metric: AlertLevel] = [:]
    ) -> BarContent {
        BarContent(layout: layout(pinned: pinned), mode: mode, limit: limit, levels: levels)
    }

    @Test("in turns: the pinned value stays in the same place, the others change next to it")
    func rotating() {
        #expect(
            content(.rotating).turns(dropping: 0)
                == [[.battery, .cpu], [.battery, .memory], [.battery, .temperature], [.battery, .disk]])
    }

    @Test("most needed: the pinned value does not use up the room for the others")
    func important() {
        #expect(content(.important).turns(dropping: 0) == [[.battery, .memory]])
        #expect(content(.important, levels: [.disk: .critical]).turns(dropping: 0) == [[.battery, .disk]])
        #expect(content(.important, levels: [.battery: .critical]).turns(dropping: 0) == [[.battery, .memory]])
        #expect(content(.important, limit: 2).count == 3)
    }

    @Test("alerts only: the pinned value always, a value under an alert next to it, never twice")
    func alertsOnly() {
        #expect(content(.alertsOnly).turns(dropping: 0) == [[.battery]])
        #expect(content(.alertsOnly, levels: [.cpu: .warning]).turns(dropping: 0) == [[.battery, .cpu]])
        #expect(content(.alertsOnly, levels: [.battery: .warning]).turns(dropping: 0) == [[.battery]])
        #expect(content(.alertsOnly, pinned: []).turns(dropping: 0) == [[]])
    }

    @Test("all values: pinning changes neither the values nor their order")
    func fixed() {
        #expect(content(.fixed).turns(dropping: 0) == [Metric.allCases])
    }

    @Test("without room the changing values go first, then the pinned ones, down to the icon")
    func noRoom() {
        let bar = content(.rotating, pinned: [.battery, .disk])

        #expect(bar.count == 3)
        #expect(bar.turns(dropping: 1) == [[.battery, .disk]])
        #expect(bar.turns(dropping: 2) == [[.battery]])
        #expect(bar.turns(dropping: 3) == [[]])
        #expect(content(.fixed, pinned: [.disk]).turns(dropping: 4) == [[.disk]])
    }

    @Test("everything pinned: nothing changes and no empty turn appears")
    func allPinned() {
        let bar = content(.rotating, pinned: Metric.allCases)

        #expect(bar.count == Metric.allCases.count)
        #expect(bar.turns(dropping: 0) == [Metric.allCases])
    }

    @Test("a pinned value is a shown one, and hiding it takes the pin away")
    func pinAndShow() {
        var layout = layout(shown: [.cpu], pinned: [])
        layout.setPinned(true, .battery)
        #expect(layout[.battery])
        layout[.battery] = false
        #expect(!layout.isPinned(.battery))
        layout[.battery] = true
        #expect(!layout.isPinned(.battery))
        layout.setPinned(true, .cpu)
        layout.setPinned(false, .cpu)
        #expect(layout[.cpu])
    }

    @Test("pins survive saving; nothing is pinned by default or in older settings")
    func storage() {
        let pinned = layout(shown: [.cpu, .battery])
        #expect(MenuBarLayout(stored: pinned.stored) == pinned)
        let older = MenuBarLayout(stored: ["cpu": "always", "battery": "always"])
        for metric in Metric.allCases {
            #expect(!MenuBarLayout.defaults.isPinned(metric))
            #expect(!older.isPinned(metric))
        }
    }
}
