import Foundation
import Observation
import SystemVitalsCore

/// State shared by the menu bar item and the panel. Lives on the main thread.
@MainActor
@Observable
final class VitalsModel {
    private static let labelStyleKey = "labelStyle"
    private static let appSortKey = "appSort"

    var reading: VitalsReading?
    /// Filled only while the panel is open.
    var appList: AppListReading?
    var appQuery = ""

    var labelStyle: LabelStyle {
        didSet { UserDefaults.standard.set(labelStyle.rawValue, forKey: Self.labelStyleKey) }
    }

    var appSort: AppListQuery.Sort {
        didSet { UserDefaults.standard.set(appSort.rawValue, forKey: Self.appSortKey) }
    }

    init() {
        let defaults = UserDefaults.standard
        labelStyle = defaults.string(forKey: Self.labelStyleKey).flatMap(LabelStyle.init(rawValue:)) ?? .text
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
