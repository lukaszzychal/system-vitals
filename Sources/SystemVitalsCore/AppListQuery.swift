import Foundation

/// Sorting and searching of the app list.
public enum AppListQuery {
    public enum Sort: String, CaseIterable, Sendable {
        case cpu
        case memory
    }

    public static func sorted(_ groups: [AppGroup], by sort: Sort) -> [AppGroup] {
        groups.sorted { left, right in
            switch sort {
            case .cpu where left.cpu != right.cpu: left.cpu > right.cpu
            case .memory where left.memoryBytes != right.memoryBytes: left.memoryBytes > right.memoryBytes
            default: left.name.localizedStandardCompare(right.name) == .orderedAscending
            }
        }
    }

    /// Matches the app name or any of its process names, ignoring case and diacritics ("zazol" finds "Zażółć").
    public static func filtered(_ groups: [AppGroup], query: String) -> [AppGroup] {
        let needle = normalized(query.trimmingCharacters(in: .whitespaces))
        guard !needle.isEmpty else { return groups }
        return groups.filter { group in
            normalized(group.name).contains(needle)
                || group.instances.contains { instance in
                    instance.processes.contains { process in
                        normalized(process.name).contains(needle)
                            || process.role.map { normalized($0).contains(needle) } == true
                    }
                }
        }
    }

    /// Instances and processes inside a group: busiest first, then biggest.
    static func isHeavier(_ left: AppInstance, _ right: AppInstance) -> Bool {
        left.cpu != right.cpu ? left.cpu > right.cpu : left.memoryBytes > right.memoryBytes
    }

    static func isHeavier(_ left: ProcessUsage, _ right: ProcessUsage) -> Bool {
        left.cpu != right.cpu ? left.cpu > right.cpu : left.memoryBytes > right.memoryBytes
    }

    /// "ł" has no decomposed form, so diacritic folding leaves it alone: map it by hand.
    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l")
    }
}
