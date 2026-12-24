import Foundation
import Testing

@testable import SystemVitalsCore

private let mib: UInt64 = 1 << 20

private func tab(
    _ id: Int, active: Bool = false, discarded: Bool = false, audible: Bool = false, pinned: Bool = false,
    lastAccessed: Double? = nil, heap: UInt64? = nil, nodes: Int? = nil, busy: Double? = nil
) -> BrowserTab {
    BrowserTab(
        id: id, windowId: 1, title: "Tab \(id)", url: "https://example.com/\(id)", active: active,
        discarded: discarded, audible: audible, pinned: pinned, lastAccessed: lastAccessed,
        jsHeapBytes: heap, domNodes: nodes, busyShare: busy)
}

@Suite("Tab weight")
struct TabWeightTests {
    @Test("a big JavaScript heap or a busy main thread makes a tab heavy")
    func heavy() {
        #expect(TabWeight.of(tab(1, heap: 250 * mib)) == .heavy)
        #expect(TabWeight.of(tab(2, heap: 10 * mib, busy: 0.12)) == .heavy)
        #expect(TabWeight.of(tab(3, nodes: 60_000)) == .heavy)
    }

    @Test("middle values are medium, small ones light")
    func mediumAndLight() {
        #expect(TabWeight.of(tab(1, heap: 80 * mib)) == .medium)
        #expect(TabWeight.of(tab(2, heap: 10 * mib, busy: 0.03)) == .medium)
        #expect(TabWeight.of(tab(3, heap: 10 * mib, nodes: 900, busy: 0)) == .light)
    }

    @Test("a sleeping tab or one without measurements has no weight to show")
    func unknown() {
        #expect(TabWeight.of(tab(1, discarded: true, heap: 500 * mib)) == .asleep)
        #expect(TabWeight.of(tab(2)) == .unknown)
    }

    @Test("by memory: the biggest JavaScript heap first, whatever its colour; unmeasured and sleeping tabs last")
    func byMemory() {
        // A busy 20 MB tab is "heavy" by colour, yet a 199 MB tab uses more memory
        let tabs = [
            tab(1, heap: 20 * mib, busy: 0.2), tab(2, heap: 199 * mib), tab(3, discarded: true),
            tab(4), tab(5, heap: 261 * mib),
        ]

        #expect(TabWeight.sorted(tabs, by: .memory).map(\.id) == [5, 2, 1, 4, 3])
    }

    @Test("by CPU: the busiest main thread first, ties by memory")
    func byCPU() {
        let tabs = [
            tab(1, heap: 300 * mib, busy: 0), tab(2, heap: 10 * mib, busy: 0.3), tab(3, heap: 50 * mib, busy: 0),
            tab(4, discarded: true),
        ]

        #expect(TabWeight.sorted(tabs, by: .cpu).map(\.id) == [2, 1, 3, 4])
    }
}

@Suite("Putting tabs to sleep")
struct TabSleepTests {
    @Test("only background tabs unused for longer than the limit are picked")
    func idleCandidates() {
        // Given "now" and tabs last used 2 hours and 5 minutes ago, plus tabs that must stay awake
        let now = 10_000.0
        let hoursAgo = (now - 7200) * 1000
        let tabs = [
            tab(1, lastAccessed: hoursAgo),
            tab(2, lastAccessed: (now - 300) * 1000),
            tab(3, active: true, lastAccessed: hoursAgo),
            tab(4, discarded: true, lastAccessed: hoursAgo),
            tab(5, audible: true, lastAccessed: hoursAgo),
            tab(6, pinned: true, lastAccessed: hoursAgo),
            tab(7),
        ]

        // When the limit is 30 minutes
        let picked = TabSleep.idleCandidates(tabs, now: now, idleAfter: 1800)

        // Then only tab 1 qualifies; a tab with an unknown last use is left alone
        #expect(picked == [1])
    }
}

@Suite("Browser report")
struct TabReportTests {
    @Test("the extension's JSON decodes, with missing measurements left empty")
    func decodesExtensionJSON() throws {
        let json = """
            {"tabs":[{"id":7,"windowId":2,"title":"Docs","url":"https://docs.example/a","active":true,
            "discarded":false,"audible":false,"pinned":false,"lastAccessed":1700000000000,
            "jsHeapBytes":52428800,"domNodes":4200,"busyShare":0.01},
            {"id":8,"windowId":2,"title":"Asleep","url":"https://news.example/","active":false,
            "discarded":true,"audible":false,"pinned":false}]}
            """

        let message = try JSONDecoder().decode(TabsMessage.self, from: Data(json.utf8))

        #expect(message.tabs.count == 2)
        #expect(message.tabs[0].host == "docs.example")
        #expect(message.tabs[0].jsHeapBytes == 50 * mib)
        #expect(message.tabs[1].jsHeapBytes == nil)
        #expect(message.tabs[1].lastAccessed == nil)
    }

    @Test("the summary counts tabs, sleeping ones and heavy ones")
    func summary() {
        let report = TabReport(
            browserBundleID: "com.brave.Browser", time: 0,
            tabs: [tab(1, heap: 300 * mib), tab(2, discarded: true), tab(3, heap: mib)])

        #expect(report.summary == TabSummary(count: 3, asleep: 1, heavy: 1))
    }
}

@Suite("Native messaging frames")
struct NativeMessageFrameTests {
    @Test("a message is prefixed with its length as 4 little-endian bytes")
    func encode() {
        let frame = NativeMessageFrame.encode(Data("{}".utf8))

        #expect(Array(frame) == [2, 0, 0, 0, 0x7B, 0x7D])
    }

    @Test("decoding waits for a whole message and keeps the rest for the next one")
    func decodePartialAndMany() {
        var buffer = Data([3, 0, 0, 0, 0x61])  // only 1 of 3 bytes so far
        #expect(NativeMessageFrame.next(from: &buffer) == nil)

        buffer.append(contentsOf: [0x62, 0x63, 1, 0, 0, 0, 0x64])
        #expect(NativeMessageFrame.next(from: &buffer) == Data("abc".utf8))
        #expect(NativeMessageFrame.next(from: &buffer) == Data("d".utf8))
        #expect(buffer.isEmpty)
    }

    @Test("a message that was read leaves no bytes behind in the buffer's storage")
    func releasesReadBytes() {
        // Given a buffer with one whole message and the start of the next one
        var buffer = NativeMessageFrame.encode(Data(repeating: 0x61, count: 1000)) + Data([1, 0])

        // When the message is taken out
        _ = NativeMessageFrame.next(from: &buffer)

        // Then the rest sits in fresh storage: a slice (startIndex > 0) would keep every byte ever read
        #expect(buffer.startIndex == 0)
        #expect(Array(buffer) == [1, 0])
    }

    @Test("an absurd length is rejected instead of waiting forever")
    func rejectsHugeLength() {
        var buffer = Data([0xFF, 0xFF, 0xFF, 0x7F])

        #expect(NativeMessageFrame.next(from: &buffer) == nil)
        #expect(buffer.isEmpty)
    }
}

@Suite("Putting tabs to sleep on a memory alert")
struct TabAutoSleepTests {
    private let now = 1_000_000.0
    private let on = TabAutoSleepSettings(enabled: true, idleMinutes: 30)

    private func alert(_ id: String, metric: AlertMetric = .appMemory, level: AlertLevel = .warning) -> ActiveAlert {
        let rule = ThresholdRule(warning: 0.25, critical: 0.5, warningAfter: 0, criticalAfter: 0)
        return ActiveAlert(
            signal: AlertSignal(id: id, metric: metric, value: 0.4, rule: rule, summary: "", detail: ""), level: level)
    }

    private func report(_ browser: String, age: Double = 5) -> TabReport {
        let idle = (now - 3600) * 1000  // an hour ago, in milliseconds
        return TabReport(
            browserBundleID: browser, time: now - age,
            tabs: [
                tab(1, lastAccessed: idle), tab(2, active: true, lastAccessed: idle),
                tab(3, lastAccessed: (now - 60) * 1000), tab(4, pinned: true, lastAccessed: idle),
            ])
    }

    @Test("a memory alert on a browser with fresh tab data sleeps its idle tabs only")
    func sleepsIdleTabs() {
        let commands = TabAutoSleep.commands(
            alerts: [alert("appMemory:app:com.brave.Browser")],
            reports: ["com.brave.Browser": report("com.brave.Browser")],
            settings: on, now: now)

        #expect(commands == [TabCommand(browserBundleID: "com.brave.Browser", discard: [1])])
    }

    @Test("nothing when switched off, for other alert kinds, other apps or stale tab data")
    func nothingOtherwise() {
        let reports = ["com.brave.Browser": report("com.brave.Browser")]
        let brave = alert("appMemory:app:com.brave.Browser")
        var off = on
        off.enabled = false

        #expect(TabAutoSleep.commands(alerts: [brave], reports: reports, settings: off, now: now).isEmpty)
        #expect(
            TabAutoSleep.commands(
                alerts: [alert("appCPU:app:com.brave.Browser", metric: .appCPU)], reports: reports, settings: on,
                now: now
            ).isEmpty)
        #expect(
            TabAutoSleep.commands(
                alerts: [alert("appMemory:app:com.apple.Safari")], reports: reports, settings: on, now: now
            )
            .isEmpty)
        #expect(
            TabAutoSleep.commands(
                alerts: [brave], reports: ["com.brave.Browser": report("com.brave.Browser", age: 300)], settings: on,
                now: now
            ).isEmpty)
    }

    @Test("no command when every tab is already asleep or in use")
    func noEmptyCommand() {
        let busy = TabReport(browserBundleID: "com.brave.Browser", time: now, tabs: [tab(2, active: true)])

        #expect(
            TabAutoSleep.commands(
                alerts: [alert("appMemory:app:com.brave.Browser")], reports: ["com.brave.Browser": busy], settings: on,
                now: now
            ).isEmpty)
    }
}
