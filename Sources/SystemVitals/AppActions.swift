import AppKit
import Darwin
import SystemVitalsCore

/// Quitting apps and processes from the list. Apps get a normal quit (they may ask to save);
/// force quit ends them at once. Loose processes get SIGTERM or SIGKILL.
@MainActor
enum AppActions {
    /// Returns how many processes could not be ended (usually: owned by root or another user).
    @discardableResult
    static func quit(_ group: AppGroup, force: Bool) -> Int {
        group.instances.reduce(0) { $0 + quit($1, kind: group.kind, force: force) }
    }

    @discardableResult
    static func quit(_ instance: AppInstance, kind: AppGroup.Kind, force: Bool) -> Int {
        if kind == .app, let pid = instance.pid, let app = NSRunningApplication(processIdentifier: pid) {
            let accepted = force ? app.forceTerminate() : app.terminate()
            return accepted ? 0 : 1
        }
        let ownPid = getpid()
        return instance.processes.filter { process in
            guard process.pid > 1, process.pid != ownPid else { return true }
            return kill(process.pid, force ? SIGKILL : SIGTERM) != 0
        }.count
    }
}
