import Foundation
import ServiceManagement
import os

/// "Uruchamiaj przy logowaniu": the app registers itself as a login item (System Settings → General →
/// Login Items). No helper app and no admin password; the author can switch it off in either place.
enum LoginItem {
    private static let log = Logger(subsystem: "dev.lukaszzychal.system-vitals", category: "login-item")

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// macOS may want the author to confirm the new login item in System Settings first.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    /// Returns the state after the change: unchanged when macOS refused it.
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log.error("Login item change to \(enabled) failed: \(error.localizedDescription, privacy: .public)")
        }
        return isEnabled
    }

    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
