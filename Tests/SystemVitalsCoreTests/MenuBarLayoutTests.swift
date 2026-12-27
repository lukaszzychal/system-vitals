import Testing

@testable import SystemVitalsCore

@Suite("Menu bar layout")
struct MenuBarLayoutTests {
    @Test("by default the bar looks as before: CPU, RAM and temperature")
    func defaults() {
        #expect(MenuBarLayout.defaults.metrics(levels: [:]) == [.cpu, .memory, .temperature])
    }

    @Test("a value set to alerts only appears while its alert lasts, in its usual place")
    func onAlert() {
        var layout = MenuBarLayout.defaults
        layout[.memory] = .onAlert
        layout[.battery] = .always

        #expect(layout.metrics(levels: [:]) == [.cpu, .temperature, .battery])
        #expect(layout.metrics(levels: [.memory: .normal]) == [.cpu, .temperature, .battery])
        #expect(layout.metrics(levels: [.memory: .warning]) == [.cpu, .memory, .temperature, .battery])
    }

    @Test("a hidden value stays hidden even under an alert")
    func hidden() {
        var layout = MenuBarLayout.defaults
        for metric in Metric.allCases { layout[metric] = .hidden }

        #expect(layout.metrics(levels: [.cpu: .critical]).isEmpty)
    }

    @Test("survives saving; unknown names from another version are skipped")
    func storage() {
        var layout = MenuBarLayout.defaults
        layout[.temperature] = .onAlert
        layout[.disk] = .always
        #expect(MenuBarLayout(stored: layout.stored) == layout)

        let odd = MenuBarLayout(stored: ["cpu": "hidden", "fan": "always", "memory": "sometimes"])
        #expect(odd[.cpu] == .hidden)
        #expect(odd[.memory] == .always)
        #expect(odd[.battery] == .hidden)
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
