import Darwin
import Foundation
import SystemVitalsCore

// Native messaging host for the System Vitals browser extension. The browser starts it and talks over
// stdin/stdout; it writes the tabs for the app and passes the app's sleep requests back. Nothing leaves
// the Mac. It exits when the browser closes the connection.

final class BrowserHost: @unchecked Sendable {
    // @unchecked: all state below is used only on `queue`; stdin is read on its own thread.
    private let queue = DispatchQueue(label: "dev.lukaszzychal.system-vitals.browser-host")
    private let browser: String
    private let reportURL: URL
    private let commandsFolder: URL
    private var timer: DispatchSourceTimer?

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SystemVitals", isDirectory: true)
        commandsFolder = folder.appendingPathComponent("tab-commands", isDirectory: true)
        try? FileManager.default.createDirectory(at: commandsFolder, withIntermediateDirectories: true)
        browser = Self.parentBrowserBundleID()
        reportURL = folder.appendingPathComponent("tabs-\(browser).json")
    }

    func run() -> Never {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [self] in passOnCommands() }
        timer.resume()
        self.timer = timer

        var buffer = Data()
        while true {
            // This loop never returns to a run loop, so without its own pool every chunk would stay in memory.
            let chunk = autoreleasepool { FileHandle.standardInput.availableData }
            if chunk.isEmpty { exit(0) }  // the browser closed the connection
            buffer.append(chunk)
            while let message = NativeMessageFrame.next(from: &buffer) {
                queue.async { [self] in handle(message) }
            }
        }
    }

    /// The browser that started this host: the bundle around the parent process. Brave runs from a
    /// code-signing clone ("Brave Browser.app.bundle" in a temporary folder), so look for the folder that
    /// holds Contents/Info.plist rather than for the ".app" extension.
    private static func parentBrowserBundleID() -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(getppid(), &buffer, UInt32(buffer.count)) > 0 else { return "unknown" }
        let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        var url = URL(fileURLWithPath: path)
        while url.path != "/" {
            let infoPlist = url.appendingPathComponent("Contents/Info.plist").path
            if FileManager.default.fileExists(atPath: infoPlist), let id = Bundle(url: url)?.bundleIdentifier {
                return id
            }
            url.deleteLastPathComponent()
        }
        return "unknown"
    }

    private func handle(_ message: Data) {
        guard let tabs = try? JSONDecoder().decode(TabsMessage.self, from: message) else {
            FileHandle.standardError.write(Data("System Vitals host: unreadable message\n".utf8))
            return
        }
        let report = TabReport(browserBundleID: browser, time: Date().timeIntervalSince1970, tabs: tabs.tabs)
        if let data = try? JSONEncoder().encode(report) { try? data.write(to: reportURL, options: .atomic) }
    }

    /// Sleep requests from the app for this browser: one file per request, removed once passed on.
    private func passOnCommands() {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: commandsFolder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                let command = try? JSONDecoder().decode(TabCommand.self, from: data),
                command.browserBundleID == browser,
                let encoded = try? JSONEncoder().encode(command)
            else { continue }
            FileHandle.standardOutput.write(NativeMessageFrame.encode(encoded))
            try? FileManager.default.removeItem(at: file)
        }
    }
}

BrowserHost().run()
