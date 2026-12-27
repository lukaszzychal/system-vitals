import AppKit
import Observation

/// Rows expanded in the app list, outside the view so that the video can "click" them.
@MainActor
@Observable
final class DemoState {
    static let shared = DemoState()
    var expanded: Set<String> = []
}

/// Made-up readings for screenshots. Every app, tab and number here is invented.
@MainActor
enum Demo {
    // What the video changes as it goes; the still images use these values as they are.
    static var browserGB = 9.8
    /// Added to every core's load, for readings that move.
    static var extraLoad = 0.0
    /// The idle tabs have been put to sleep.
    static var idleTabsAsleep = false

    private static let gib = Double(1 << 30)
    private static let now = Date().timeIntervalSince1970

    private struct App {
        var bundleID: String
        var name: String
        var path: String
        var processes: Int
        var cpu: Double
        var memoryGB: Double
    }

    private static var apps: [App] {
        [
            App(
                bundleID: "com.brave.Browser", name: "Brave Browser", path: "/Applications/Brave Browser.app",
                processes: idleTabsAsleep ? 47 : 64, cpu: 0.052 + extraLoad / 4, memoryGB: browserGB),
            App(
                bundleID: "com.apple.dt.Xcode", name: "Xcode", path: "/Applications/Xcode.app", processes: 21,
                cpu: 0.143, memoryGB: 5.4),
            App(
                bundleID: "org.blenderfoundation.blender", name: "Blender", path: "/Applications/Blender.app",
                processes: 1, cpu: 0.031, memoryGB: 2.7),
            App(
                bundleID: "com.apple.Photos", name: "Zdjęcia", path: "/System/Applications/Photos.app", processes: 3,
                cpu: 0.004, memoryGB: 1.2),
            App(
                bundleID: "com.apple.mail", name: "Mail", path: "/System/Applications/Mail.app", processes: 5,
                cpu: 0.002, memoryGB: 0.71),
            App(
                bundleID: "com.apple.Music", name: "Muzyka", path: "/System/Applications/Music.app", processes: 2,
                cpu: 0.008, memoryGB: 0.44),
            App(
                bundleID: "com.apple.Notes", name: "Notatki", path: "/System/Applications/Notes.app", processes: 2,
                cpu: 0, memoryGB: 0.31),
            App(
                bundleID: "com.apple.Terminal", name: "Terminal", path: "/System/Applications/Utilities/Terminal.app",
                processes: 4, cpu: 0.001, memoryGB: 0.18),
        ]
    }

    static func icon(_ pid: Int32) -> NSImage? {
        guard apps.indices.contains(Int(pid) - 1) else { return nil }
        return NSWorkspace.shared.icon(forFile: apps[Int(pid) - 1].path)
    }

    static var groups: [AppGroup] {
        var groups = apps.enumerated().map { index, app in
            group("app:\(app.bundleID)", app.name, .app, pid: Int32(index + 1), app.processes, app.cpu, app.memoryGB)
        }
        groups.append(group("name:node", "node", .processes, pid: nil, 12, 0.012, 1.6))
        groups.append(group("name:python3", "python3", .processes, pid: nil, 3, 0.006, 0.52))
        groups.append(group("name:mds_stores", "mds_stores", .processes, pid: nil, 1, 0.003, 0.12))
        groups.append(group("name:zsh", "zsh", .processes, pid: nil, 6, 0, 0.03))
        return groups
    }

    private static func group(
        _ id: String, _ name: String, _ kind: AppGroup.Kind, pid: Int32?, _ count: Int, _ cpu: Double, _ gb: Double
    ) -> AppGroup {
        let processes = (0..<count).map { index in
            ProcessUsage(
                pid: Int32(4000 + index), name: name, cpu: cpu / Double(count),
                memoryBytes: UInt64(gb * gib / Double(count)))
        }
        return AppGroup(
            id: id, name: name, kind: kind,
            instances: [AppInstance(pid: pid, processes: processes, cpu: cpu, memoryBytes: UInt64(gb * gib))])
    }

    static var reading: VitalsReading {
        let cores = [0.42, 0.38, 0.31, 0.27, 0.58, 0.49, 0.33, 0.21, 0.12, 0.08, 0.05, 0.03].map {
            min(max($0 + extraLoad, 0.02), 1)
        }
        let page: UInt64 = 16384
        func pages(_ gb: Double) -> UInt64 { UInt64(gb * gib) / page }
        return VitalsReading(
            cpu: CPULoad(
                total: cores.reduce(0, +) / 12, efficiency: cores[..<4].reduce(0, +) / 4,
                performance: cores[4...].reduce(0, +) / 8, perCore: cores, efficiencyCoreCount: 4),
            memory: MemoryUsage(
                MemoryCounters(
                    pageSize: page, totalBytes: 32 << 30, internalPages: pages(18.9 + browserGB - 9.8),
                    purgeablePages: pages(0.6),
                    wiredPages: pages(3.1), compressorPages: pages(2.2), externalPages: pages(5), freePages: pages(1))),
            pressure: .normal, swap: SwapUsage(totalBytes: 3 << 30, usedBytes: UInt64(1.8 * gib)),
            temperatures: TemperatureSummary([
                SensorReading(name: "PMU tdie1", celsius: 51 + extraLoad * 40),
                SensorReading(name: "gas gauge battery", celsius: 31),
            ]),
            thermalState: .nominal,
            battery: BatteryStatus(
                charge: 0.64, isPluggedIn: false, isCharging: false, minutesRemaining: 250, cycleCount: 143,
                designCycleCount: 1000,
                health: 0.91),
            disk: DiskSpace(totalBytes: 994_700_000_000, availableBytes: 312_000_000_000))
    }

    static func model(alert: Bool) -> VitalsModel {
        let model = VitalsModel()
        update(model, alert: alert)
        model.openHistory = {}
        return model
    }

    static func update(_ model: VitalsModel, alert: Bool) {
        model.reading = reading
        let groups = groups
        var consumers = BatteryConsumers()
        consumers.record(groups, onBattery: true)
        model.batteryConsumers = consumers.top(limit: 3)
        model.appList = AppListReading(
            groups: groups, processCount: groups.reduce(0) { $0 + $1.processCount }, deniedCount: 214, cpuReady: true)
        model.tabReports = ["com.brave.Browser": tabs]
        if !alert {
            model.alerts = []
        } else {
            var signals = AlertSignals.make(
                AlertInputs(
                    cpuTotal: 0.27, pressure: .normal, swap: nil, thermalLevel: 0, totalMemoryBytes: 32 << 30,
                    coreCount: 12, apps: groups, memoryGrowthPerHour: [:]))
            signals.removeAll { $0.id != "appMemory:app:com.brave.Browser" }
            model.alerts = signals.map { ActiveAlert(signal: $0, level: .warning) }
        }
    }

    private static var tabs: TabReport {
        func tab(
            _ id: Int, _ title: String, _ host: String, mb: Double, nodes: Int, busy: Double = 0, idle: Double = 5,
            audible: Bool = false, pinned: Bool = false, asleep: Bool = false
        ) -> BrowserTab {
            let asleep = asleep || (idleTabsAsleep && idle > 30 && !audible && !pinned && id != 1)
            return BrowserTab(
                id: id, windowId: 1, title: title, url: "https://\(host)/", active: id == 1, discarded: asleep,
                audible: audible, pinned: pinned, lastAccessed: (now - idle * 60) * 1000,
                jsHeapBytes: asleep ? nil : UInt64(mb * 1_048_576), domNodes: asleep ? nil : nodes, busyShare: busy)
        }
        var all = [
            tab(1, "Mapa tras rowerowych: Dolny Śląsk", "mapy.example", mb: 284, nodes: 12_400, busy: 0.06),
            tab(2, "Arkusz: budżet remontu", "arkusze.example", mb: 171, nodes: 18_900, idle: 48),
            tab(3, "Koncert na żywo", "wideo.example", mb: 143, nodes: 5_200, busy: 0.09, audible: true),
            tab(4, "Poczta", "poczta.example", mb: 96, nodes: 7_800, pinned: true),
            tab(5, "Dokumentacja Swift Charts", "docs.example", mb: 61, nodes: 9_100, idle: 75),
            tab(6, "Przepis: chleb na zakwasie", "kuchnia.example", mb: 38, nodes: 3_300, idle: 190),
            tab(7, "Prognoza pogody", "pogoda.example", mb: 24, nodes: 2_100, idle: 40),
        ]
        all += (8...23).map { tab($0, "Artykuł \($0)", "czytelnia.example", mb: 0, nodes: 0, idle: 400, asleep: true) }
        return TabReport(browserBundleID: "com.brave.Browser", time: now, tabs: all)
    }

    // MARK: - History

    /// One hour with a build in the middle; the same curve every time.
    private static func point(_ secondsAgo: Double) -> HistoryPoint {
        let x = 1 - secondsAgo / 3600
        let bump = exp(-pow((x - 0.58) / 0.09, 2))
        let wave = sin(x * 41) * 0.03 + sin(x * 97) * 0.02
        return HistoryPoint(
            time: now - secondsAgo, cpu: 0.18 + 0.58 * bump + wave, memory: 0.62 + 0.14 * x + 0.05 * bump,
            swapBytes: (0.6 + 1.2 / (1 + exp(-(x - 0.55) * 18))) * gib, temperature: 44 + 27 * bump + wave * 40,
            pressure: 0, battery: 0.8 - 0.16 * x)
    }

    static func historyStore() -> HistoryStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("vitals-\(UUID().uuidString).sqlite")
        guard let store = HistoryStore(url: url) else { fatalError("cannot create the demo history") }
        for step in 0..<240 {
            let point = point(Double(239 - step) * 15)
            store.record(point, apps: step % 4 == 0 ? HistoryRecording.appSamples(groups, at: point.time) : [])
        }
        return store
    }

    static var widget: WidgetSnapshot {
        var snapshot = WidgetSnapshot.make(
            now: now, recent: (0..<240).map { point(Double(239 - $0) * 15) }, apps: groups,
            totalMemoryBytes: 32 << 30, alertCount: 0,
            pluggedIn: false)
        snapshot.cpu = reading.cpu?.total
        snapshot.memory = reading.memory?.usage
        snapshot.temperature = reading.temperatures?.headline
        return snapshot
    }
}
