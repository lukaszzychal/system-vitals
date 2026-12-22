import Testing

@testable import SystemVitalsCore

private let gib: UInt64 = 1 << 30

private func signal(_ value: Double, rule: ThresholdRule, id: String = "x") -> AlertSignal {
    AlertSignal(id: id, metric: .cpu, value: value, rule: rule, summary: "s", detail: "d")
}

private func group(_ id: String, _ name: String, memory: UInt64, cpu: Double = 0) -> AppGroup {
    AppGroup(
        id: id, name: name, kind: .app,
        instances: [AppInstance(pid: 1, processes: [], cpu: cpu, memoryBytes: memory)])
}

@Suite("Alert tracker")
struct AlertTrackerTests {
    private let sustained = ThresholdRule(warning: 0.9, critical: nil, warningAfter: 120, criticalAfter: 0)
    private let appMemory = ThresholdRule(warning: 0.25, critical: 0.5, warningAfter: 600, criticalAfter: 60)

    @Test("a warning starts only after the value stays above the threshold for the whole duration")
    func sustainedWarning() {
        // Given CPU above 90% from t = 0
        var tracker = AlertTracker()

        // When it is checked at 0 s, 60 s and 119 s, then at 120 s
        let early = [0.0, 60, 119].flatMap { tracker.update([signal(0.95, rule: sustained)], now: $0) }
        let due = tracker.update([signal(0.95, rule: sustained)], now: 120)

        // Then nothing fires early, one notifying warning fires on time
        #expect(early.isEmpty)
        #expect(due.map(\.to) == [.warning])
        #expect(due.first?.notify == true)
        #expect(tracker.active.map(\.level) == [.warning])
    }

    @Test("a dip below the threshold restarts the clock")
    func dipRestartsTheClock() {
        var tracker = AlertTracker()
        _ = tracker.update([signal(0.95, rule: sustained)], now: 0)
        _ = tracker.update([signal(0.50, rule: sustained)], now: 60)
        _ = tracker.update([signal(0.95, rule: sustained)], now: 90)

        #expect(tracker.update([signal(0.95, rule: sustained)], now: 150).isEmpty)
        #expect(tracker.update([signal(0.95, rule: sustained)], now: 210).map(\.to) == [.warning])
    }

    @Test("an active alert clears only clearly below the threshold (hysteresis)")
    func hysteresis() {
        // Given an app memory warning at 30% of RAM
        let rule = ThresholdRule(warning: 0.25, critical: nil, warningAfter: 0, criticalAfter: 0)
        var tracker = AlertTracker()
        _ = tracker.update([signal(0.30, rule: rule)], now: 0)

        // When it falls to 24%, just under the threshold, it stays; at 22% (under 90% of it) it clears
        let justUnder = tracker.update([signal(0.24, rule: rule)], now: 10)
        let clearlyUnder = tracker.update([signal(0.22, rule: rule)], now: 20)

        #expect(justUnder.isEmpty)
        #expect(clearlyUnder.map(\.to) == [.normal])
        #expect(clearlyUnder.first?.notify == false)
        #expect(tracker.active.isEmpty)
    }

    @Test("a value far over the critical threshold goes straight to critical with one notification")
    func straightToCritical() {
        var tracker = AlertTracker()
        _ = tracker.update([signal(1.29, rule: appMemory)], now: 0)

        let changes = tracker.update([signal(1.29, rule: appMemory)], now: 60)

        #expect(changes.map(\.from) == [.normal])
        #expect(changes.map(\.to) == [.critical])
        #expect(changes.map(\.notify) == [true])
    }

    @Test("a lasting alert notifies once, and going down from critical to warning does not notify")
    func noRepeats() {
        var tracker = AlertTracker()
        let critical = (0...10).flatMap { tracker.update([signal(0.6, rule: appMemory)], now: Double($0) * 60) }
        let calmer = tracker.update([signal(0.3, rule: appMemory)], now: 700)

        #expect(critical.filter(\.notify).count == 1)
        #expect(calmer.map(\.to) == [.warning])
        #expect(calmer.first?.notify == false)
    }

    @Test("the same alert coming back within an hour is shown but not notified again; after an hour it is")
    func cooldown() {
        let rule = ThresholdRule(warning: 0.9, critical: nil, warningAfter: 0, criticalAfter: 0)
        var tracker = AlertTracker(cooldown: 3600)
        _ = tracker.update([signal(0.95, rule: rule)], now: 0)
        _ = tracker.update([signal(0.10, rule: rule)], now: 100)

        let soon = tracker.update([signal(0.95, rule: rule)], now: 200)
        _ = tracker.update([signal(0.10, rule: rule)], now: 300)
        let later = tracker.update([signal(0.95, rule: rule)], now: 3700)

        #expect(soon.map(\.notify) == [false])
        #expect(tracker.active.count == 1)
        #expect(later.map(\.notify) == [true])
    }

    @Test("an alert whose subject is gone (the app quit) disappears")
    func goneSubject() {
        let rule = ThresholdRule(warning: 0.25, critical: nil, warningAfter: 0, criticalAfter: 0)
        var tracker = AlertTracker()
        _ = tracker.update([signal(0.4, rule: rule, id: "app")], now: 0)

        _ = tracker.update([], now: 10)

        #expect(tracker.active.isEmpty)
    }

    @Test("active alerts list critical ones first")
    func activeOrder() {
        let rule = ThresholdRule(warning: 1, critical: 2, warningAfter: 0, criticalAfter: 0)
        var tracker = AlertTracker()
        _ = tracker.update([signal(1, rule: rule, id: "a"), signal(2, rule: rule, id: "b")], now: 0)

        #expect(tracker.active.map(\.id) == ["b", "a"])
    }
}

@Suite("Alert signals")
struct AlertSignalTests {
    private func inputs(
        cpu: Double? = 0.1, pressure: MemoryPressure = .normal, swap: SwapUsage? = nil, thermal: Int? = 0,
        apps: [AppGroup] = [], growth: [String: Double] = [:]
    ) -> AlertInputs {
        AlertInputs(
            cpuTotal: cpu, pressure: pressure, swap: swap, thermalLevel: thermal, totalMemoryBytes: 64 * gib,
            coreCount: 12, apps: apps, memoryGrowthPerHour: growth)
    }

    @Test("an app's memory is measured against physical RAM and described in plain words")
    func appMemory() throws {
        // Given Brave with 82.8 GB on a 64 GB Mac
        let brave = group("app:com.brave.Browser", "Brave Browser", memory: UInt64(82.8 * Double(gib)))

        // When
        let signals = AlertSignals.make(inputs(apps: [brave]))

        // Then
        let memory = try #require(signals.first { $0.metric == .appMemory })
        #expect(abs(memory.value - 82.8 / 64) < 0.001)
        #expect(memory.summary == "Brave Browser: 82,8 GB pamięci")
        #expect(memory.detail.contains("więcej niż cały RAM (64,0 GB)"))
        #expect(memory.rule == AlertRules.defaults.appMemory)
    }

    @Test("an app's CPU counts in cores, like Activity Monitor's 230%")
    func appCPU() throws {
        let node = group("name:node", "node", memory: gib, cpu: 2.3 / 12)

        let cpu = try #require(AlertSignals.make(inputs(apps: [node])).first { $0.metric == .appCPU })

        #expect(abs(cpu.value - 2.3) < 1e-9)
        #expect(cpu.summary == "node: 230% CPU")
    }

    @Test("system signals carry the values macOS gives, and unreadable values give no signal")
    func systemSignals() {
        let full = AlertSignals.make(
            inputs(
                cpu: 0.95, pressure: .warning, swap: SwapUsage(totalBytes: 45 * gib, usedBytes: 44 * gib),
                thermal: 2))
        let unreadable = AlertSignals.make(
            inputs(cpu: nil, pressure: .unknown, swap: SwapUsage(totalBytes: 0, usedBytes: 0), thermal: nil))

        let values = Dictionary(full.map { ($0.metric, $0.value) }, uniquingKeysWith: { first, _ in first })
        #expect(values[.cpu] == 0.95)
        #expect(values[.memoryPressure] == 1)
        #expect(abs((values[.swap] ?? 0) - 44.0 / 64) < 1e-9)  // of RAM, not of the swap files
        #expect(values[.thermal] == 2)
        #expect(unreadable.isEmpty)
    }

    @Test("memory growth gives a signal only for apps with a measured trend")
    func growthSignal() throws {
        let brave = group("app:b", "Brave Browser", memory: 10 * gib)
        let node = group("name:node", "node", memory: gib)

        let signals = AlertSignals.make(inputs(apps: [brave, node], growth: ["app:b": 5 * Double(gib)]))

        let growth = signals.filter { $0.metric == .appGrowth }
        #expect(growth.count == 1)
        #expect(growth.first?.summary == "Brave Browser: +5,0 GB w godzinę")
    }

    @Test("Brave at 82.8 GB of 64 GB becomes a critical alert a minute later with the default rules")
    func braveEndToEnd() {
        let brave = group("app:b", "Brave Browser", memory: UInt64(82.8 * Double(gib)))
        var tracker = AlertTracker()

        _ = tracker.update(AlertSignals.make(inputs(apps: [brave])), now: 0)
        let changes = tracker.update(AlertSignals.make(inputs(apps: [brave])), now: 60)

        #expect(changes.map(\.to) == [.critical])
        #expect(changes.first?.signal.summary == "Brave Browser: 82,8 GB pamięci")
    }
}

@Suite("Memory growth")
struct MemoryGrowthTests {
    @Test("growth is scaled to an hour once at least half an hour is measured")
    func growthPerHour() {
        // Given an app that grows by 2 GB in 30 minutes
        var growth = MemoryGrowth()
        growth.record([group("a", "A", memory: 10 * gib)], now: 0)
        growth.record([group("a", "A", memory: 11 * gib)], now: 900)
        let tooEarly = growth.perHour()
        growth.record([group("a", "A", memory: 12 * gib)], now: 1800)

        // Then nothing is claimed before 30 minutes, 4 GB per hour after
        #expect(tooEarly.isEmpty)
        #expect(growth.perHour()["a"] == 4 * Double(gib))
    }

    @Test("only the last hour counts, and apps that quit are forgotten")
    func windowAndForgetting() {
        var growth = MemoryGrowth()
        growth.record([group("a", "A", memory: 1 * gib), group("b", "B", memory: gib)], now: 0)
        growth.record([group("a", "A", memory: 9 * gib)], now: 1800)
        growth.record([group("a", "A", memory: 9 * gib)], now: 5400)

        let perHour = growth.perHour()
        #expect(perHour["a"] == 0)
        #expect(perHour["b"] == nil)
    }
}

@Suite("Alert colours in the menu bar")
struct AlertBarLevelTests {
    @Test("each menu bar value takes the worst alert about it; app alerts colour CPU or RAM")
    func worstPerValue() {
        let rule = ThresholdRule(warning: 1, critical: 2, warningAfter: 0, criticalAfter: 0)
        func active(_ metric: AlertMetric, _ level: AlertLevel) -> ActiveAlert {
            ActiveAlert(
                signal: AlertSignal(id: "\(metric)", metric: metric, value: 1, rule: rule, summary: "", detail: ""),
                level: level)
        }

        let levels = AlertLevel.byBarValue([
            active(.swap, .warning), active(.appMemory, .critical), active(.appCPU, .warning),
        ])

        #expect(levels == [.memory: .critical, .cpu: .warning])
    }
}

@Suite("Swap alert")
struct SwapAlertTests {
    private let gib: UInt64 = 1 << 30

    private func swapSignal(used: UInt64, total: UInt64, pressure: MemoryPressure) -> AlertSignal? {
        AlertSignals.make(
            AlertInputs(
                cpuTotal: nil, pressure: pressure, swap: SwapUsage(totalBytes: total * gib, usedBytes: used * gib),
                thermalLevel: nil, totalMemoryBytes: 64 * gib, coreCount: 12, apps: [], memoryGrowthPerHour: [:])
        ).first { $0.metric == .swap }
    }

    @Test("nearly full swap files are no alert: macOS grows and shrinks them to fit")
    func nearlyFullFiles() throws {
        let signal = try #require(swapSignal(used: 9, total: 10, pressure: .warning))

        #expect(signal.value < (signal.rule.warning ?? 0))
    }

    @Test("a lot of swap counts only while memory pressure is raised")
    func needsPressure() throws {
        #expect(swapSignal(used: 40, total: 45, pressure: .normal) == nil)
        #expect(swapSignal(used: 40, total: 45, pressure: .unknown) == nil)
        let signal = try #require(swapSignal(used: 40, total: 45, pressure: .warning))
        #expect(signal.value > (signal.rule.critical ?? 1))
    }

    @Test("an active swap alert clears when pressure returns to normal")
    func clears() throws {
        var tracker = AlertTracker()
        let signal = try #require(swapSignal(used: 40, total: 45, pressure: .critical))
        _ = tracker.update([signal], now: 0)
        _ = tracker.update([signal], now: 700)
        #expect(tracker.active.map(\.signal.metric) == [.swap])

        let relieved = swapSignal(used: 40, total: 45, pressure: .normal)
        _ = tracker.update([relieved].compactMap { $0 }, now: 715)

        #expect(tracker.active.isEmpty)
    }
}
