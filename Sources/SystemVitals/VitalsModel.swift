import Foundation
import Observation
import SystemVitalsCore

/// State shared by the menu bar item and the panel. Lives on the main thread.
@MainActor
@Observable
final class VitalsModel {
    private static let labelStyleKey = "labelStyle"
    private static let appSortKey = "appSort"
    private static let notificationsKey = "notificationsEnabled"

    var reading: VitalsReading?
    /// Filled only while the panel is open.
    var appList: AppListReading?
    var appQuery = ""
    /// Alerts in force, worst first; updated by `AlertMonitor` every 15 s.
    var alerts: [ActiveAlert] = []

    var notificationsEnabled: Bool {
        didSet { UserDefaults.standard.set(notificationsEnabled, forKey: Self.notificationsKey) }
    }

    var labelStyle: LabelStyle {
        didSet { UserDefaults.standard.set(labelStyle.rawValue, forKey: Self.labelStyleKey) }
    }

    var appSort: AppListQuery.Sort {
        didSet { UserDefaults.standard.set(appSort.rawValue, forKey: Self.appSortKey) }
    }

    init() {
        let defaults = UserDefaults.standard
        labelStyle = defaults.string(forKey: Self.labelStyleKey).flatMap(LabelStyle.init(rawValue:)) ?? .text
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
            temperatureCelsius: reading?.temperatures?.headline)
    }
}
