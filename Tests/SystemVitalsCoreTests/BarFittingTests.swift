import Testing

@testable import SystemVitalsCore

@Suite("Fitting the menu bar")
struct BarFittingTests {
    @Test("drops one value at a time until macOS shows the item, down to the icon")
    func shrinks() {
        var fitting = BarFitting()
        fitting.settled(isVisible: false, values: 3, now: 0)
        #expect(fitting.dropped == 1)
        fitting.settled(isVisible: false, values: 3, now: 1)
        fitting.settled(isVisible: true, values: 3, now: 2)
        #expect(fitting.dropped == 2)
        fitting.settled(isVisible: false, values: 3, now: 3)
        #expect(fitting.dropped == 3)
    }

    @Test("waits as an icon while even that is hidden, then tries the full width once it shows")
    func waitsAsIcon() {
        var fitting = BarFitting()
        for time in 0..<8 { fitting.settled(isVisible: false, values: 3, now: Double(time)) }
        #expect(fitting.dropped == 3)

        fitting.settled(isVisible: true, values: 3, now: 9)
        #expect(fitting.dropped == 0)
        for time in 10..<13 { fitting.settled(isVisible: false, values: 3, now: Double(time)) }
        fitting.settled(isVisible: true, values: 3, now: 14)
        #expect(fitting.dropped == 3)
    }

    @Test("remembers what fits next to each app, so switching back does not blink")
    func remembersPerApp() {
        var fitting = BarFitting()
        fitting.frontAppChanged(to: "ide", now: 0)
        fitting.settled(isVisible: false, values: 3, now: 1)
        fitting.settled(isVisible: true, values: 3, now: 2)

        fitting.frontAppChanged(to: "finder", now: 10)
        #expect(fitting.dropped == 0)
        fitting.frontAppChanged(to: "ide", now: 20)
        #expect(fitting.dropped == 1)
    }

    @Test("tries the full width again after ten minutes, even if the app was used all the time")
    func forgets() {
        var fitting = BarFitting()
        fitting.frontAppChanged(to: "ide", now: 0)
        fitting.settled(isVisible: false, values: 3, now: 1)
        for time in stride(from: 2.0, to: 650, by: 2) { fitting.settled(isVisible: true, values: 3, now: time) }

        fitting.frontAppChanged(to: "ide", now: 650)

        #expect(fitting.dropped == 0)
    }

    @Test("a reset forgets everything")
    func reset() {
        var fitting = BarFitting()
        fitting.frontAppChanged(to: "ide", now: 0)
        fitting.settled(isVisible: false, values: 3, now: 1)
        fitting.settled(isVisible: true, values: 3, now: 2)
        fitting.reset()
        #expect(fitting.dropped == 0)
        fitting.frontAppChanged(to: "ide", now: 3)
        #expect(fitting.dropped == 0)
    }

    @Test("the least needed values go first, a value under an alert goes last, the order stays")
    func whichValues() {
        let all: [Metric] = [.cpu, .memory, .temperature, .battery]
        #expect(BarFitting.kept(all, dropping: 0, levels: [:]) == all)
        #expect(BarFitting.kept(all, dropping: 1, levels: [:]) == [.cpu, .memory, .battery])
        #expect(BarFitting.kept(all, dropping: 3, levels: [:]) == [.memory])
        #expect(BarFitting.kept(all, dropping: 3, levels: [.temperature: .warning]) == [.temperature])
        #expect(BarFitting.kept(all, dropping: 9, levels: [:]).isEmpty)
    }

    @Test("in turns: every value gets the same time in the room that is left")
    func rotation() {
        let all: [Metric] = [.cpu, .memory, .temperature]

        #expect(BarFitting.turns(all, dropping: 0) == [all])
        #expect(
            BarFitting.turns(all, dropping: 1) == [[.cpu, .memory], [.cpu, .temperature], [.memory, .temperature]])
        #expect(BarFitting.turns(all, dropping: 2) == [[.cpu], [.memory], [.temperature]])
        #expect(BarFitting.turns(all, dropping: 3) == [[]])
        #expect(BarFitting.turns([], dropping: 0) == [[]])
    }

    @Test("a turn lasts four seconds, then the next one comes")
    func turnTiming() {
        let turns: [[Metric]] = [[.cpu], [.memory]]

        #expect([0, 3.9, 4, 8].map { BarFitting.turn(of: turns, now: $0) } == [[.cpu], [.cpu], [.memory], [.cpu]])
    }

    @Test(
        "the compact modes never take more room than the chosen number of values",
        arguments: [
            (BarMode.fixed, 5), (.alertsOnly, 5), (.important, 2), (.rotating, 2),
        ])
    func compactModes(mode: BarMode, expected: Int) {
        #expect(BarFitting.visibleCount(of: 5, mode: mode, limit: 2) == expected)
        #expect(BarFitting.visibleCount(of: 1, mode: mode, limit: 2) == 1)
        #expect(BarFitting.visibleCount(of: 0, mode: mode, limit: 2) == 0)
    }

    @Test("with room for one value, a critical alert goes before a warning")
    func worstFirst() {
        let levels: [Metric: AlertLevel] = [.memory: .warning, .disk: .critical]

        #expect(BarFitting.kept(Metric.allCases, dropping: 4, levels: levels) == [.disk])
        #expect(BarFitting.kept(Metric.allCases, dropping: 3, levels: levels) == [.memory, .disk])
    }
}
