import Foundation
import SystemVitalsCore

/// `SystemVitals --dump-apps`: prints the grouped app list to the terminal and exits.
/// Lets you check grouping and roles without opening the panel.
enum AppListDump {
    static let argument = "--dump-apps"
    private static let topGroups = 12

    static func run() -> Never {
        let sampler = ProcessSampler()
        _ = sampler.sample()  // CPU needs a baseline
        Thread.sleep(forTimeInterval: 1)
        let list = sampler.sample()
        print("\(list.processCount) processes in \(list.groups.count) groups, \(list.deniedCount) without access")
        for group in AppListQuery.sorted(list.groups, by: .memory).prefix(topGroups) {
            print(
                String(
                    format: "%@  ×%d  %d proc.  CPU %.1f%%  %@", group.name, group.instances.count,
                    group.processCount, group.cpu * 100, ByteFormat.memory(group.memoryBytes, decimalSeparator: ".")))
            for role in RoleSummary.summarize(group.instances.flatMap(\.processes)).prefix(6) {
                print(
                    "    \(role.role): \(role.count) proc., \(ByteFormat.memory(role.memoryBytes, decimalSeparator: "."))"
                )
            }
        }
        exit(0)
    }
}
