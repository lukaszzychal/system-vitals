import Foundation
import Observation
import SystemVitalsCore

/// State shared by the menu bar item and the panel. Lives on the main thread.
@MainActor
@Observable
final class VitalsModel {
    private static let labelStyleKey = "labelStyle"

    var reading: VitalsReading?

    var labelStyle: LabelStyle {
        didSet { UserDefaults.standard.set(labelStyle.rawValue, forKey: Self.labelStyleKey) }
    }

    init() {
        let stored = UserDefaults.standard.string(forKey: Self.labelStyleKey)
        labelStyle = stored.flatMap(LabelStyle.init(rawValue:)) ?? .text
    }

    var snapshot: VitalsSnapshot {
        VitalsSnapshot(
            cpuUsage: reading?.cpu?.total,
            memoryUsage: reading?.memory?.usage,
            temperatureCelsius: reading?.temperatures?.headline)
    }
}
