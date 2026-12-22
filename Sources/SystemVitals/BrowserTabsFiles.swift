import Foundation
import SystemVitalsCore

/// Files shared with the native messaging host: tab reports it writes, sleep requests the app writes.
enum BrowserTabsFiles {
    static let extensionID = "pcicmhffplddglidhmlmcbonbggpnohk"
    static let hostName = "dev.lukaszzychal.system_vitals"

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SystemVitals", isDirectory: true)
    }

    /// Reports keyed by the browser's bundle id.
    static func loadReports() -> [String: TabReport] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var reports: [String: TabReport] = [:]
        for file in files where file.lastPathComponent.hasPrefix("tabs-") && file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                let report = try? JSONDecoder().decode(TabReport.self, from: data)
            else { continue }
            reports[report.browserBundleID] = report
        }
        return reports
    }

    /// One file per request; the host passes it to the extension within a second and removes it.
    static func requestSleep(browser: String, tabIDs: [Int]) {
        guard !tabIDs.isEmpty else { return }
        let commands = folder.appendingPathComponent("tab-commands", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: commands, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(TabCommand(browserBundleID: browser, discard: tabIDs))
            try data.write(to: commands.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
        } catch {
            NSLog("System Vitals: cannot ask the browser to put tabs to sleep: \(error.localizedDescription)")
        }
    }
}

/// Registers the native messaging host with the Chromium browsers installed for this user, pointing at
/// the host inside this app. Runs at every launch, so the path follows the app if it moves.
enum NativeHostInstaller {
    /// Profile folders of browsers that load the extension, relative to Application Support.
    private static let browserFolders = [
        "BraveSoftware/Brave-Browser", "Google/Chrome", "Microsoft Edge", "Chromium", "Vivaldi",
    ]

    /// Brave was seen reading the Chrome folder (with its own profile overridden); writing both is harmless.
    private static let alsoChromeFolderFor = "BraveSoftware/Brave-Browser"

    static func install() {
        let hostPath = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/SystemVitalsBrowserHost").path
        guard FileManager.default.isExecutableFile(atPath: hostPath) else { return }
        let manifest: [String: Any] = [
            "name": BrowserTabsFiles.hostName,
            "description": "System Vitals: tabs for the menu bar app",
            "path": hostPath,
            "type": "stdio",
            "allowed_origins": ["chrome-extension://\(BrowserTabsFiles.extensionID)/"],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        else { return }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var folders = browserFolders.filter {
            FileManager.default.fileExists(atPath: support.appendingPathComponent($0, isDirectory: true).path)
        }
        if folders.contains(alsoChromeFolderFor) && !folders.contains("Google/Chrome") {
            folders.append("Google/Chrome")
        }
        for folder in folders {
            let browser = support.appendingPathComponent(folder, isDirectory: true)
            let hosts = browser.appendingPathComponent("NativeMessagingHosts", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: hosts, withIntermediateDirectories: true)
                try data.write(to: hosts.appendingPathComponent("\(BrowserTabsFiles.hostName).json"), options: .atomic)
            } catch {
                NSLog("System Vitals: cannot register the browser host for \(folder): \(error.localizedDescription)")
            }
        }
    }
}
