import Foundation
import Observation
import SystemVitalsCore

/// State shared by the menu bar item and the panel. Lives on the main thread.
@MainActor
@Observable
final class VitalsModel {
    private static let labelStyleKey = "labelStyle"
    private static let menuBarLayoutKey = "menuBarLayout"
    private static let barValueLimitKey = "menuBarValueLimit"
    private static let barModeKey = "menuBarMode"
    private static let appSortKey = "appSort"
    private static let notificationsKey = "notificationsEnabled"
    nonisolated static let alertSettingsKey = "alertSettings"

    var reading: VitalsReading?
    /// Filled only while the panel is open.
    var appList: AppListReading?
    /// Tabs from the browser extension, keyed by the browser's bundle id; read while the panel is open.
    var tabReports: [String: TabReport] = [:]
    var appQuery = ""
    /// Alerts in force, worst first; updated by `AlertMonitor` every 15 s.
    var alerts: [ActiveAlert] = []

    /// Thresholds, switched-off kinds and muted apps, saved as JSON.
    var alertSettings: AlertSettings {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(alertSettings), forKey: Self.alertSettingsKey)
            // Drop alerts that no longer apply now instead of waiting for the next 15-second check.
            alerts.removeAll { alert in
                alertSettings.disabled.contains(alert.signal.metric)
                    || alertSettings.mutedApps.keys.contains { alert.id.hasSuffix(":\($0)") }
            }
        }
    }

    /// Opens the alert settings window; set by the controller, which owns windows.
    @ObservationIgnored var openAlertSettings: (() -> Void)?
    /// `nil` when the history file could not be opened: the panel then hides the button.
    @ObservationIgnored var openHistory: (() -> Void)?

    func setMuted(_ muted: Bool, group: AppGroup) {
        alertSettings.mutedApps[group.id] = muted ? group.name : nil
    }

    /// Mirrors macOS's login item state; read again whenever the panel opens.
    var launchAtLogin = LoginItem.isEnabled

    var notificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(notificationsEnabled, forKey: Self.notificationsKey) }
    }

    /// Whether macOS lets the app show banners; `nil` until it answers.
    var notificationsAllowed: Bool?

    var labelStyle: LabelStyle {
        didSet { UserDefaults.standard.set(labelStyle.rawValue, forKey: Self.labelStyleKey) }
    }

    /// Which values the menu bar shows.
    var menuBarLayout: MenuBarLayout {
        didSet { UserDefaults.standard.set(menuBarLayout.stored, forKey: Self.menuBarLayoutKey) }
    }

    /// All values, alerts only, or a compact form.
    var barMode: BarMode {
        didSet { UserDefaults.standard.set(barMode.rawValue, forKey: Self.barModeKey) }
    }

    static let barValueLimits = 1...4
    /// How many values the compact modes show at a time.
    var barValueLimit: Int {
        didSet { UserDefaults.standard.set(barValueLimit, forKey: Self.barValueLimitKey) }
    }

    /// Apps that used the most CPU since the Mac was unplugged; empty on mains power.
    var batteryConsumers: [BatteryConsumers.App] = []

    var appSort: AppListQuery.Sort {
        didSet { UserDefaults.standard.set(appSort.rawValue, forKey: Self.appSortKey) }
    }

    init() {
        let defaults = UserDefaults.standard
        labelStyle = defaults.string(forKey: Self.labelStyleKey).flatMap(LabelStyle.init(rawValue:)) ?? .text
        menuBarLayout = MenuBarLayout(
            stored: defaults.dictionary(forKey: Self.menuBarLayoutKey) as? [String: String] ?? [:])
        barMode = defaults.string(forKey: Self.barModeKey).flatMap(BarMode.init(rawValue:)) ?? .default
        // Missing reads as 0, which the range turns into 1.
        barValueLimit = min(
            max(defaults.integer(forKey: Self.barValueLimitKey), Self.barValueLimits.lowerBound),
            Self.barValueLimits.upperBound)
        alertSettings = AlertSettings.load(from: defaults.data(forKey: Self.alertSettingsKey))
        // bool(forKey:) also understands "NO"/"YES" given on the command line; missing means on.
        notificationsEnabled =
            defaults.object(forKey: Self.notificationsKey) == nil ? true : defaults.bool(forKey: Self.notificationsKey)
        appSort = defaults.string(forKey: Self.appSortKey).flatMap(AppListQuery.Sort.init(rawValue:)) ?? .cpu
    }

    /// The app list as shown: searched, then sorted.
    var visibleGroups: [AppGroup] {
        guard let appList else { return [] }
        return AppListQuery.sorted(AppListQuery.filtered(appList.groups, query: appQuery), by: appSort)
    }

    var snapshot: VitalsSnapshot {
        VitalsSnapshot(
            cpuUsage: reading?.cpu?.total,
            memoryUsage: reading?.memory?.usage,
            temperatureCelsius: reading?.temperatures?.headline,
            battery: reading?.battery, disk: reading?.disk)
    }
}
