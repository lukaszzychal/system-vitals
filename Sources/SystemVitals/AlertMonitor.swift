import Foundation
import SystemVitalsCore

/// Checks the thresholds in the background. System values come from the 2-second sampler; the
/// per-app values need a walk over every process (~40 ms), so that runs only every `interval`.
@MainActor
final class AlertMonitor {
    static let interval: TimeInterval = 15

    private static let wearNoticesKey = "batteryWearNoticesSent"

    private let model: VitalsModel
    private let notifier: AlertNotifier
    private let processes = ProcessSampler()
    private var tracker = AlertTracker()
    private var growth = MemoryGrowth()
    private var batteryConsumers = BatteryConsumers()
    private let coreCount = ProcessInfo.processInfo.activeProcessorCount
    /// Tab reports come every 30 s; waiting longer than that keeps the same tabs from being sent twice.
    private static let tabSleepCooldown: TimeInterval = 120
    private var lastTabSleep: [String: TimeInterval] = [:]
    /// Called after every check with the same readings and the number of active alerts, e.g. to keep
    /// the history and the widget up to date.
    var onCheck: ((VitalsReading, [AppGroup], Int) -> Void)?

    init(model: VitalsModel, notifier: AlertNotifier) {
        self.model = model
        self.notifier = notifier
    }

    func start() {
        processes.start(every: Self.interval) { [weak self] list in
            Task { @MainActor in self?.check(list) }
        }
    }

    private func check(_ list: AppListReading) {
        // The first round has no CPU baseline yet: app CPU would read 0, which is harmless but pointless.
        guard list.cpuReady, let reading = model.reading else { return }
        let now = ProcessInfo.processInfo.systemUptime
        growth.record(list.groups, now: now)
        batteryConsumers.record(list.groups, onBattery: reading.battery.map { !$0.isPluggedIn } ?? false)
        model.batteryConsumers = batteryConsumers.top(limit: 3)
        let inputs = AlertInputs(
            cpuTotal: reading.cpu?.total, pressure: reading.pressure, swap: reading.swap,
            thermalLevel: reading.thermalState.rawValue, totalMemoryBytes: reading.memory?.totalBytes ?? 0,
            coreCount: coreCount, apps: list.groups, memoryGrowthPerHour: growth.perHour(),
            battery: reading.battery, disk: reading.disk)

        let changes = tracker.update(AlertSignals.make(inputs, settings: model.alertSettings), now: now)
        model.alerts = tracker.active
        sleepIdleTabs()
        onCheck?(reading, list.groups, tracker.active.count)
        guard model.notificationsEnabled else { return }
        notifier.requestPermission()  // switched on later in the panel
        for change in changes where change.notify {
            notifier.send(change)
        }
        if let battery = reading.battery, model.alertSettings.batteryWearNotices,
            model.notificationsAllowed == true
        {
            noticeWear(battery)
        }
    }

    /// Only when macOS shows notifications: a notice marked as sent but never shown would be lost.
    private func noticeWear(_ battery: BatteryStatus) {
        let defaults = UserDefaults.standard
        let sent = Set(defaults.stringArray(forKey: Self.wearNoticesKey) ?? [])
        var notices = BatteryWearNotices(sent: sent)
        notices.due(battery).forEach(notifier.send)
        if notices.sent != sent { defaults.set(notices.sent.sorted(), forKey: Self.wearNoticesKey) }
    }

    /// While a browser's memory alert is on, its idle tabs go to sleep (only when switched on in settings).
    private func sleepIdleTabs() {
        let settings = model.alertSettings.tabAutoSleep
        guard settings.enabled else { return }
        let now = Date().timeIntervalSince1970
        let commands = TabAutoSleep.commands(
            alerts: tracker.active, reports: BrowserTabsFiles.loadReports(), settings: settings, now: now)
        for command in commands where now - (lastTabSleep[command.browserBundleID] ?? 0) >= Self.tabSleepCooldown {
            lastTabSleep[command.browserBundleID] = now
            BrowserTabsFiles.requestSleep(browser: command.browserBundleID, tabIDs: command.discard)
        }
    }
}
