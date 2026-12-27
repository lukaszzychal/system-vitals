import AppKit
import SystemVitalsCore
import UserNotifications

/// Banners in Notification Centre. Works only from the app bundle (scripts/build-app.sh): a bare
/// binary has no bundle id and UserNotifications would crash, so it stays silent then.
final class AlertNotifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    // @unchecked: `onClick` and `asked` are touched only on the main thread.
    /// Called when a banner is clicked.
    var onClick: (@MainActor () -> Void)?

    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    private var asked = false
    /// Told whether macOS lets the app show banners; `nil` settings (a bare binary) never report.
    var onPermission: (@MainActor (Bool) -> Void)?

    func refreshPermission() {
        let report = onPermission
        center?.getNotificationSettings { settings in
            let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            Task { @MainActor in report?(allowed) }
        }
    }

    static func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Asks macOS once per launch, and only when notifications are switched on.
    func requestPermission() {
        guard !asked else { return }
        asked = true
        center?.delegate = self
        // Bound to the main actor here: Swift 6.1 (CI) refuses to send a weak `self` from the callback.
        let refresh: @MainActor @Sendable () -> Void = { [weak self] in self?.refreshPermission() }
        center?.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error { NSLog("System Vitals: notification permission: \(error.localizedDescription)") }
            Task { @MainActor in refresh() }
        }
    }

    func send(_ change: AlertChange) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = change.signal.summary
        content.subtitle = change.to == .critical ? "Stan krytyczny" : "Ostrzeżenie"
        content.body = change.signal.detail
        content.sound = change.to == .critical ? .default : nil
        // One banner per alert: a newer one replaces the old instead of piling up.
        center.add(UNNotificationRequest(identifier: change.signal.id, content: content, trigger: nil))
    }

    func send(_ notice: BatteryWearNotices.Notice) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = notice.isCritical ? .default : nil
        center.add(UNNotificationRequest(identifier: "battery.\(notice.id)", content: content, trigger: nil))
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let open = onClick
        Task { @MainActor in open?() }
        completionHandler()
    }

    /// Menu bar apps are always "in front" for macOS: without this the banner would not show.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
