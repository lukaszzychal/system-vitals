import Foundation
import SystemVitalsCore
import WidgetKit

/// Writes what the desktop widget shows to `widget.json` next to the history and asks macOS to redraw
/// the widget. macOS decides how often it really does (usually every few minutes); the menu bar stays
/// the live view.
@MainActor
final class WidgetPublisher {
    static let kind = "SystemVitals"
    /// The sandboxed widget may read only this folder (see `scripts/widget.entitlements`).
    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SystemVitals", isDirectory: true)
            .appendingPathComponent("widget.json")
    }

    private var recent: [HistoryPoint] = []
    private var lastReload = Date.distantPast
    private let encoder = JSONEncoder()

    func publish(
        _ point: HistoryPoint, apps: [AppGroup], totalMemoryBytes: UInt64, alertCount: Int, pluggedIn: Bool?
    ) {
        recent.append(point)
        recent.removeAll { $0.time < point.time - WidgetSnapshot.trendSpan }
        let snapshot = WidgetSnapshot.make(
            now: point.time, recent: recent, apps: apps, totalMemoryBytes: totalMemoryBytes, alertCount: alertCount,
            pluggedIn: pluggedIn)
        do {
            try encoder.encode(snapshot).write(to: Self.fileURL, options: .atomic)
        } catch {
            NSLog("System Vitals: cannot write widget data: \(error.localizedDescription)")
            return
        }
        if Date().timeIntervalSince(lastReload) >= 60 {
            lastReload = Date()
            WidgetCenter.shared.reloadTimelines(ofKind: Self.kind)
        }
    }
}
