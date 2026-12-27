import Testing

@testable import SystemVitalsCore

@Suite("Menu bar layout")
struct MenuBarLayoutTests {
    @Test("by default the bar looks as before: CPU, RAM and temperature")
    func defaults() {
        #expect(MenuBarLayout.defaults.metrics(mode: .default, levels: [:]) == [.cpu, .memory, .temperature])
    }

    @Test("shows the chosen values in their usual order", arguments: [BarMode.fixed, .important, .rotating])
    func chosen(mode: BarMode) {
        var layout = MenuBarLayout.defaults
        layout[.battery] = true
        layout[.memory] = false

        #expect(layout.metrics(mode: mode, levels: [.memory: .critical]) == [.cpu, .temperature, .battery])
    }

    @Test("alerts only: every value under an alert, chosen or not, and nothing else")
    func alertsOnly() {
        let layout = MenuBarLayout.defaults

        #expect(layout.metrics(mode: .alertsOnly, levels: [:]).isEmpty)
        #expect(layout.metrics(mode: .alertsOnly, levels: [.cpu: .normal]).isEmpty)
        #expect(
            layout.metrics(mode: .alertsOnly, levels: [.battery: .critical, .memory: .warning]) == [.memory, .battery])
    }

    @Test("survives saving; unknown names from another version are skipped")
    func storage() {
        var layout = MenuBarLayout.defaults
        layout[.temperature] = false
        layout[.disk] = true
        #expect(MenuBarLayout(stored: layout.stored) == layout)

        // "onAlert" could be set per value in the first version of this setting.
        let odd = MenuBarLayout(stored: ["cpu": "hidden", "fan": "always", "memory": "sometimes", "disk": "onAlert"])
        #expect(!odd[.cpu])
        #expect(odd[.memory])
        #expect(odd[.disk])
        #expect(!odd[.battery])
    }

    @Test("the default mode shows everything")
    func defaultMode() {
        #expect(BarMode.default == .fixed)
    }

    @Test("modes are stored by stable raw values")
    func modeRawValues() {
        #expect(BarMode.allCases.map(\.rawValue) == ["fixed", "alertsOnly", "important", "rotating"])
    }

    @Test("battery and disk in the text style")
    func segments() {
        let snapshot = VitalsSnapshot(
            cpuUsage: 0.12, memoryUsage: 0.6, temperatureCelsius: 50,
            battery: BatteryStatus(charge: 0.81, isPluggedIn: false, isCharging: false),
            disk: DiskSpace(totalBytes: 995_000_000_000, availableBytes: 148_000_000_000))

        #expect(
            MenuBarLabel.text(for: snapshot, metrics: [.cpu, .battery, .disk]) == "CPU 12% · BAT 81% · DYSK 148 GB")
        #expect(MenuBarLabel.text(for: .unknown, metrics: [.battery, .disk]) == "BAT — · DYSK —")
    }
}
