import Foundation
import Testing

@testable import SystemVitalsCore

private let gib: UInt64 = 1 << 30

private func inputs(apps: [AppGroup]) -> AlertInputs {
    AlertInputs(
        cpuTotal: 0.95, pressure: .warning, swap: SwapUsage(totalBytes: 10 * gib, usedBytes: 9 * gib),
        thermalLevel: 0, totalMemoryBytes: 64 * gib, coreCount: 12, apps: apps, memoryGrowthPerHour: [:])
}

private func app(_ id: String, memory: UInt64) -> AppGroup {
    AppGroup(id: id, name: id, kind: .app, instances: [AppInstance(pid: 1, processes: [], cpu: 0, memoryBytes: memory)])
}

@Suite("Alert settings")
struct AlertSettingsTests {
    @Test("a muted app gives no signals; other apps and the system still do")
    func mutedApp() {
        // Given Brave muted
        var settings = AlertSettings.defaults
        settings.mutedApps = ["app:brave": "Brave Browser"]

        // When
        let signals = AlertSignals.make(
            inputs(apps: [app("app:brave", memory: 80 * gib), app("app:mail", memory: gib)]), settings: settings)

        // Then
        #expect(!signals.contains { $0.id.hasSuffix("app:brave") })
        #expect(signals.contains { $0.id == "appMemory:app:mail" })
        #expect(signals.contains { $0.metric == .swap })
    }

    @Test("a switched-off kind of alert gives no signals at all")
    func disabledMetric() {
        var settings = AlertSettings.defaults
        settings.disabled = [.swap, .appCPU]

        let metrics = Set(AlertSignals.make(inputs(apps: [app("a", memory: gib)]), settings: settings).map(\.metric))

        #expect(!metrics.contains(.swap))
        #expect(!metrics.contains(.appCPU))
        #expect(metrics.contains(.appMemory))
    }

    @Test("the author's own thresholds are the ones the signals carry")
    func customRule() throws {
        var settings = AlertSettings.defaults
        settings.rules.appMemory.warning = 0.1

        let memory = try #require(
            AlertSignals.make(inputs(apps: [app("a", memory: gib)]), settings: settings).first {
                $0.metric == .appMemory
            })

        #expect(memory.rule.warning == 0.1)
    }

    @Test("settings survive a save and load")
    func roundTrip() throws {
        var settings = AlertSettings.defaults
        settings.rules.swap.critical = 0.95
        settings.disabled = [.thermal]
        settings.mutedApps = ["name:node": "node"]

        let loaded = AlertSettings.load(from: try JSONEncoder().encode(settings))

        #expect(loaded == settings)
    }

    @Test("missing, older or broken saved settings fall back to the defaults field by field")
    func tolerantLoad() {
        let partial = Data(#"{"disabled":["swap"],"rules":{"cpu":{"warning":0.8}}}"#.utf8)

        let loaded = AlertSettings.load(from: partial)

        #expect(loaded.disabled == [.swap])
        #expect(loaded.rules.cpu.warning == 0.8)
        #expect(loaded.rules.cpu.warningAfter == AlertRules.defaults.cpu.warningAfter)
        #expect(loaded.rules.swap == AlertRules.defaults.swap)
        #expect(AlertSettings.load(from: Data("garbage".utf8)) == .defaults)
        #expect(AlertSettings.load(from: nil) == .defaults)
    }

    @Test("putting tabs to sleep on a memory alert is off by default and survives a save; older files keep it off")
    func tabAutoSleep() throws {
        #expect(AlertSettings.defaults.tabAutoSleep == TabAutoSleepSettings(enabled: false, idleMinutes: 30))
        var settings = AlertSettings.defaults
        settings.tabAutoSleep = TabAutoSleepSettings(enabled: true, idleMinutes: 45)

        #expect(AlertSettings.load(from: try JSONEncoder().encode(settings)).tabAutoSleep == settings.tabAutoSleep)
        #expect(AlertSettings.load(from: Data(#"{"mutedApps":{}}"#.utf8)).tabAutoSleep.enabled == false)
        #expect(
            AlertSettings.load(from: Data(#"{"tabAutoSleep":{"enabled":true,"idleMinutes":-5}}"#.utf8)).tabAutoSleep
                .idleMinutes == 5)
    }

    @Test("swap thresholds saved as a share of the swap files are dropped, other saved rules stay")
    func oldSwapThresholds() {
        let old = Data(#"{"rules":{"swap":{"warning":0.75,"critical":0.9},"cpu":{"warning":0.8}}}"#.utf8)

        let loaded = AlertSettings.load(from: old)

        #expect(loaded.rules.swap == AlertRules.defaults.swap)
        #expect(loaded.rules.cpu.warning == 0.8)
    }

    @Test("a critical threshold below the warning one is lifted to it, durations are never negative")
    func sanitized() {
        var settings = AlertSettings.defaults
        settings.rules.appMemory.warning = 0.6
        settings.rules.appMemory.critical = 0.5
        settings.rules.cpu.warningAfter = -5

        let clean = settings.sanitized()

        #expect(clean.rules.appMemory.critical == 0.6)
        #expect(clean.rules.cpu.warningAfter == 0)
    }
}

@Suite("Settings saved before battery and disk alerts")
struct OlderAlertSettingsTests {
    @Test("keep the author's own thresholds and get defaults for the new rules")
    func olderFile() {
        let old = Data(#"{"rules":{"cpu":{"warning":0.7}},"disabled":["swap"],"mutedApps":{}}"#.utf8)

        let settings = AlertSettings.load(from: old)

        #expect(settings.rules.cpu.warning == 0.7)
        #expect(settings.disabled == [.swap])
        #expect(settings.rules.battery == AlertRules.defaults.battery)
        #expect(settings.rules.disk == AlertRules.defaults.disk)
    }

    @Test("changed battery and disk thresholds survive saving")
    func roundTrip() throws {
        var settings = AlertSettings.defaults
        settings.rules.battery.warning = 0.7
        settings.rules.disk.critical = 0.99

        #expect(AlertSettings.load(from: try JSONEncoder().encode(settings)) == settings)
    }
}
