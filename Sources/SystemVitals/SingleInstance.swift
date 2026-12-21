import AppKit
import Darwin

/// Only one copy runs at a time: two copies would mean two menu bar items and, later, every alert twice.
/// An exclusive `flock` on a file decides it. The kernel drops the lock when the process ends, even after
/// a crash, so a stale lock can never block the next launch, and two copies started at the same moment
/// cannot both win.
enum SingleInstance {
    /// For development only: run a build next to the installed copy.
    static let bypassArgument = "--second-instance"

    /// Kept open for the whole life of the process: closing it would release the lock.
    nonisolated(unsafe) private static var lockDescriptor: Int32 = -1

    /// Call before anything is set up. A second copy shows the first one's panel and exits.
    @MainActor static func claim() {
        guard !CommandLine.arguments.contains(bypassArgument) else { return }
        guard let lockPath = lockFilePath() else { return }  // cannot lock: better to run than to refuse
        let descriptor = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { return }
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            lockDescriptor = descriptor
            return
        }
        close(descriptor)
        showRunningCopy()
        exit(0)
    }

    /// Opening an app that is already running sends it a reopen event; it answers by showing its panel.
    @MainActor private static func showRunningCopy() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0.processIdentifier != getpid() }
        if let url = running?.bundleURL { NSWorkspace.shared.open(url) }
    }

    private static func lockFilePath() -> String? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        let folder = support.appendingPathComponent("SystemVitals", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            NSLog("System Vitals: cannot create %@: %@", folder.path, error.localizedDescription)
            return nil
        }
        return folder.appendingPathComponent("instance.lock").path
    }
}
