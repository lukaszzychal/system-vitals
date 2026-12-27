import Foundation
import IOKit
import IOKit.ps
import SystemVitalsCore

enum BatteryReader {
    struct Wear {
        var cycleCount: Int?
        var health: Double?
    }

    /// Level and power source from macOS's power source list; `nil` on a Mac without a battery.
    static func status(wear: Wear) -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard
                let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let current = values[kIOPSCurrentCapacityKey] as? Int,
                let maximum = values[kIOPSMaxCapacityKey] as? Int, maximum > 0
            else { continue }
            let isPluggedIn = values[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let isCharging = values[kIOPSIsChargingKey] as? Bool ?? false
            // Both are -1 while macOS is still estimating.
            let minutes = values[isPluggedIn ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            return BatteryStatus(
                charge: Double(current) / Double(maximum), isPluggedIn: isPluggedIn, isCharging: isCharging,
                minutesRemaining: isPluggedIn && !isCharging ? nil : minutes.flatMap { $0 > 0 ? $0 : nil },
                cycleCount: wear.cycleCount, designCycleCount: values["DesignCycleCount"] as? Int, health: wear.health,
                // Empty while the battery is fine.
                needsService: (values[kIOPSBatteryHealthConditionKey] as? String).map { !$0.isEmpty } ?? false)
        }
        return nil
    }

    /// Cycle count and health change over weeks, so the caller reads them rarely.
    static func wear() -> Wear {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return Wear() }
        defer { IOObjectRelease(service) }
        func int(_ key: String) -> Int? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
                as? Int
        }
        var health: Double?
        // On Intel "MaxCapacity" is in mAh and the raw key is missing; on Apple Silicon it is always 100.
        if let design = int("DesignCapacity"), design > 0,
            let maximum = int("AppleRawMaxCapacity") ?? int("MaxCapacity"), maximum > 100
        {
            health = min(Double(maximum) / Double(design), 1)
        }
        return Wear(cycleCount: int("CycleCount"), health: health)
    }
}

enum DiskReader {
    /// The volume with the user's files. The "important usage" number is the one Finder shows.
    static func space() -> DiskSpace? {
        // Runs on a background queue without its own autorelease pool.
        autoreleasepool {
            let keys: Set<URLResourceKey> = [
                .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
            ]
            guard let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
                let total = values.volumeTotalCapacity, total > 0
            else { return nil }
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            // macOS answers 0 when it cannot tell; the plain free space is then the honest number.
            let available = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
            return DiskSpace(totalBytes: UInt64(total), availableBytes: UInt64(max(available, 0)))
        }
    }
}
