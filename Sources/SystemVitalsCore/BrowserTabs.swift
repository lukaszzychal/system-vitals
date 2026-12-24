import Foundation

/// One browser tab as the System Vitals extension reports it. The weight fields are estimates measured
/// inside the page; extensions in a normal browser cannot read a tab's real memory or CPU.
public struct BrowserTab: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var windowId: Int
    public var title: String
    public var url: String
    public var active: Bool
    public var discarded: Bool
    public var audible: Bool
    public var pinned: Bool
    /// Milliseconds since 1970, as the browser gives it.
    public var lastAccessed: Double?
    /// JavaScript heap of the page (`performance.memory`); pages of one site may share it.
    public var jsHeapBytes: UInt64?
    public var domNodes: Int?
    /// Share of the last period the page's main thread spent in long tasks (over 50 ms).
    public var busyShare: Double?

    public var host: String { URL(string: url)?.host ?? "" }

    public init(
        id: Int, windowId: Int, title: String, url: String, active: Bool, discarded: Bool, audible: Bool,
        pinned: Bool, lastAccessed: Double?, jsHeapBytes: UInt64?, domNodes: Int?, busyShare: Double?
    ) {
        self.id = id
        self.windowId = windowId
        self.title = title
        self.url = url
        self.active = active
        self.discarded = discarded
        self.audible = audible
        self.pinned = pinned
        self.lastAccessed = lastAccessed
        self.jsHeapBytes = jsHeapBytes
        self.domNodes = domNodes
        self.busyShare = busyShare
    }
}

/// What the extension sends to the native host.
public struct TabsMessage: Codable, Sendable {
    public var tabs: [BrowserTab]

    public init(tabs: [BrowserTab]) { self.tabs = tabs }
}

/// The host's file for the app: the extension's tabs plus which browser sent them and when.
public struct TabReport: Codable, Equatable, Sendable {
    public var browserBundleID: String
    /// Seconds since 1970.
    public var time: Double
    public var tabs: [BrowserTab]

    public init(browserBundleID: String, time: Double, tabs: [BrowserTab]) {
        self.browserBundleID = browserBundleID
        self.time = time
        self.tabs = tabs
    }

    public var summary: TabSummary {
        TabSummary(
            count: tabs.count, asleep: tabs.filter(\.discarded).count,
            heavy: tabs.filter { TabWeight.of($0) == .heavy }.count)
    }

    /// The extension reports every 30 seconds; older than this, the browser or the extension is gone.
    public func isStale(now: Double) -> Bool { now - time > 90 }
}

public struct TabSummary: Equatable, Sendable {
    public var count: Int
    public var asleep: Int
    public var heavy: Int
}

/// A request from the app to the extension, passed through the native host as a file.
public struct TabCommand: Codable, Equatable, Sendable {
    public var browserBundleID: String
    public var discard: [Int]

    public init(browserBundleID: String, discard: [Int]) {
        self.browserBundleID = browserBundleID
        self.discard = discard
    }
}

public enum TabWeight: Int, Comparable, Sendable {
    case asleep, unknown, light, medium, heavy

    public static func < (lhs: TabWeight, rhs: TabWeight) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Thresholds are deliberately round: the signals are estimates, not a measured footprint.
    public static func of(_ tab: BrowserTab) -> TabWeight {
        if tab.discarded { return .asleep }
        guard tab.jsHeapBytes != nil || tab.domNodes != nil || tab.busyShare != nil else { return .unknown }
        let heapMiB = Double(tab.jsHeapBytes ?? 0) / Double(1 << 20)
        let nodes = tab.domNodes ?? 0
        let busy = tab.busyShare ?? 0
        if heapMiB >= 200 || busy >= 0.10 || nodes >= 50_000 { return .heavy }
        if heapMiB >= 50 || busy >= 0.02 || nodes >= 10_000 { return .medium }
        return .light
    }

    /// Most demanding first by the same choice as the app list: JavaScript memory or main-thread CPU.
    /// Tabs without measurements come after measured ones, sleeping tabs last.
    public static func sorted(_ tabs: [BrowserTab], by sort: AppListQuery.Sort) -> [BrowserTab] {
        func group(_ tab: BrowserTab) -> Int {
            switch of(tab) {
            case .asleep: 2
            case .unknown: 1
            default: 0
            }
        }
        return tabs.sorted { lhs, rhs in
            if group(lhs) != group(rhs) { return group(lhs) < group(rhs) }
            let (heapL, heapR) = (lhs.jsHeapBytes ?? 0, rhs.jsHeapBytes ?? 0)
            let (busyL, busyR) = (lhs.busyShare ?? 0, rhs.busyShare ?? 0)
            switch sort {
            case .memory: return heapL != heapR ? heapL > heapR : busyL > busyR
            case .cpu: return busyL != busyR ? busyL > busyR : heapL > heapR
            }
        }
    }
}

public enum TabSleep {
    /// Background tabs unused for longer than `idleAfter` seconds. The active, pinned and playing tabs
    /// stay awake, and so does a tab whose last use the browser did not report.
    public static func idleCandidates(_ tabs: [BrowserTab], now: Double, idleAfter: Double) -> [Int] {
        tabs.filter { tab in
            guard !tab.active, !tab.discarded, !tab.audible, !tab.pinned, let last = tab.lastAccessed else {
                return false
            }
            return now - last / 1000 > idleAfter
        }
        .map(\.id)
    }
}

public enum TabAutoSleep {
    /// Sleep requests for every browser whose memory alert is on and whose tab data is fresh.
    /// The browser's app group id is "app:<bundle id>", the alert id "appMemory:" + that.
    public static func commands(
        alerts: [ActiveAlert], reports: [String: TabReport], settings: TabAutoSleepSettings, now: Double
    ) -> [TabCommand] {
        guard settings.enabled else { return [] }
        let prefix = "appMemory:app:"
        return alerts.compactMap { alert in
            guard alert.signal.metric == .appMemory, alert.id.hasPrefix(prefix) else { return nil }
            let bundleID = String(alert.id.dropFirst(prefix.count))
            guard let report = reports[bundleID], !report.isStale(now: now) else { return nil }
            let idle = TabSleep.idleCandidates(report.tabs, now: now, idleAfter: settings.idleMinutes * 60)
            return idle.isEmpty ? nil : TabCommand(browserBundleID: bundleID, discard: idle)
        }
    }
}

/// Chrome's native messaging framing: a 4-byte little-endian length, then UTF-8 JSON.
public enum NativeMessageFrame {
    /// Chrome caps messages from the host at 1 MB; messages to it at 4 GB. Anything above this is junk.
    public static let maxLength = 64 << 20

    public static func encode(_ message: Data) -> Data {
        var length = UInt32(message.count).littleEndian
        return Data(bytes: &length, count: 4) + message
    }

    /// The next whole message, removed from `buffer`; `nil` while it is incomplete. A length above
    /// `maxLength` clears the buffer, since the stream cannot be trusted any more.
    public static func next(from buffer: inout Data) -> Data? {
        guard buffer.count >= 4 else { return nil }
        let bytes = [UInt8](buffer.prefix(4))
        let length = Int(bytes[0]) | Int(bytes[1]) << 8 | Int(bytes[2]) << 16 | Int(bytes[3]) << 24
        guard length <= maxLength else {
            buffer.removeAll()
            return nil
        }
        guard buffer.count >= 4 + length else { return nil }
        let message = buffer.subdata(in: buffer.startIndex + 4..<buffer.startIndex + 4 + length)
        // A copy, not removeFirst: that only moves the start of the slice, so the storage would keep
        // every byte ever received for as long as the browser runs.
        buffer = Data(buffer.dropFirst(4 + length))
        return message
    }
}
