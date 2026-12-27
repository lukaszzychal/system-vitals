import Testing

@testable import SystemVitalsCore

private let gib: UInt64 = 1 << 30

private func point(_ time: Double, cpu: Double?, temperature: Double? = 50) -> HistoryPoint {
    HistoryPoint(time: time, cpu: cpu, memory: 0.5, swapBytes: 1e9, temperature: temperature, pressure: 0)
}

@Suite("History charts")
struct HistorySeriesTests {
    @Test("points are averaged into equal time buckets for the chart")
    func buckets() {
        // Given four readings over 40 seconds
        let points = [point(0, cpu: 0.2), point(10, cpu: 0.4), point(20, cpu: 0.6), point(30, cpu: 1.0)]

        // When the 40-second range is split into two buckets
        let series = HistorySeries.downsample(points, from: 0, to: 40, buckets: 2)

        // Then each bucket holds the mean of its readings, stamped at the bucket's middle
        #expect(series.map(\.time) == [10, 30])
        #expect(series.map(\.cpu).map { $0.map { ($0 * 100).rounded() / 100 } } == [0.3, 0.8])
    }

    @Test("an unreadable value is left out of the mean, and empty buckets leave a gap")
    func gapsAndMissingValues() {
        let points = [point(0, cpu: 0.2, temperature: nil), point(5, cpu: 0.4, temperature: 60), point(35, cpu: 0.9)]

        let series = HistorySeries.downsample(points, from: 0, to: 40, buckets: 4)

        #expect(series.count == 2)
        #expect(series.first?.temperature == 60)
        #expect(series.map(\.time) == [5, 35])
    }

    @Test("a pause longer than the allowed gap starts a new line segment, so the chart shows a gap")
    func segments() {
        // Given readings every 10 s, then a 5-minute pause (Mac asleep), then readings again
        let times: [Double] = [0, 10, 20, 320, 330]

        // When gaps above 30 s break the line
        let segments = HistorySeries.segments(times, maxGap: 30)

        // Then the points after the pause belong to a second segment
        #expect(segments == [0, 0, 0, 1, 1])
        #expect(HistorySeries.segments([], maxGap: 30).isEmpty)
    }

    @Test("nothing recorded gives an empty chart")
    func empty() {
        #expect(HistorySeries.downsample([], from: 0, to: 3600, buckets: 60).isEmpty)
    }
}

@Suite("Top consumers")
struct TopConsumersTests {
    private func sample(_ time: Double, _ id: String, cpu: Double, memory: UInt64) -> AppHistorySample {
        AppHistorySample(time: time, groupID: id, name: id.uppercased(), cpu: cpu, memoryBytes: memory)
    }

    @Test("averages count every recorded minute, so an app seen once is not ranked as if always busy")
    func averagesOverTheWholeRange() throws {
        // Given three recorded minutes; "a" is busy in all of them, "b" only in one
        let samples = [
            sample(0, "a", cpu: 0.10, memory: 2 * gib), sample(0, "b", cpu: 0.30, memory: gib),
            sample(60, "a", cpu: 0.10, memory: 2 * gib),
            sample(120, "a", cpu: 0.10, memory: 4 * gib),
        ]

        // When
        let summary = TopConsumers.rank(samples)

        // Then "b" (0.30 once) averages the same 0.10 as "a" (0.10 always); peak and mean memory are kept
        let a = try #require(summary.first { $0.groupID == "a" })
        let b = try #require(summary.first { $0.groupID == "b" })
        #expect(abs(a.averageCPU - 0.10) < 1e-9)
        #expect(abs(b.averageCPU - 0.10) < 1e-9)
        #expect(a.peakMemoryBytes == 4 * gib)
        #expect(a.averageMemoryBytes == UInt64(Double(8 * gib) / 3))
        #expect(b.averageMemoryBytes == UInt64(Double(gib) / 3))
        #expect(a.name == "A")
    }

    @Test("sorting by CPU or by memory puts the biggest first and cuts the list")
    func ordering() {
        let samples = [
            sample(0, "cpu-hog", cpu: 0.5, memory: gib), sample(0, "mem-hog", cpu: 0.01, memory: 20 * gib),
            sample(0, "quiet", cpu: 0.0, memory: gib / 2),
        ]

        let byCPU = TopConsumers.rank(samples, by: .cpu, limit: 2).map(\.groupID)
        let byMemory = TopConsumers.rank(samples, by: .memory, limit: 2).map(\.groupID)

        #expect(byCPU == ["cpu-hog", "mem-hog"])
        #expect(byMemory == ["mem-hog", "cpu-hog"])
    }

    @Test("the name shown is the latest one an app had")
    func latestName() {
        let samples = [
            AppHistorySample(time: 0, groupID: "x", name: "Old", cpu: 0, memoryBytes: 1),
            AppHistorySample(time: 60, groupID: "x", name: "New", cpu: 0, memoryBytes: 1),
        ]

        #expect(TopConsumers.rank(samples).first?.name == "New")
    }
}

@Suite("History recording")
struct HistoryRecordingTests {
    @Test("only the heaviest apps by CPU and by memory are kept per minute")
    func heaviestApps() {
        func group(_ id: String, cpu: Double, memory: UInt64) -> AppGroup {
            AppGroup(
                id: id, name: id, kind: .app,
                instances: [AppInstance(pid: 1, processes: [], cpu: cpu, memoryBytes: memory)])
        }
        let groups = [
            group("big-mem", cpu: 0, memory: 30 * gib), group("busy", cpu: 0.4, memory: gib),
            group("both", cpu: 0.3, memory: 10 * gib), group("idle", cpu: 0, memory: gib / 10),
        ]

        let kept = HistoryRecording.appSamples(groups, at: 100, perKind: 2).map(\.groupID).sorted()

        #expect(kept == ["big-mem", "both", "busy"])
    }
}

@Suite("Swap history")
struct SwapHistoryTests {
    @Test("a bucket averages swap bytes and skips older points that only had a percentage")
    func averagesBytes() {
        func point(_ time: Double, _ swap: Double?) -> HistoryPoint {
            HistoryPoint(time: time, cpu: 0.1, memory: 0.5, swapBytes: swap, temperature: nil, pressure: 0)
        }

        let points = HistorySeries.downsample(
            [point(1, nil), point(11, nil), point(12, 8e9), point(13, 10e9)], from: 0, to: 20, buckets: 2)

        #expect(points.map(\.swapBytes) == [nil, 9e9])
    }
}

@Suite("Battery in the history")
struct BatteryHistoryTests {
    @Test("averages the battery level per bucket and keeps gaps on a Mac without one")
    func downsamples() {
        func point(_ time: Double, _ battery: Double?) -> HistoryPoint {
            HistoryPoint(
                time: time, cpu: nil, memory: nil, swapBytes: nil, temperature: nil, pressure: nil, battery: battery)
        }
        let result = HistorySeries.downsample(
            [point(1, 0.8), point(2, 0.6), point(11, nil)], from: 0, to: 20, buckets: 2)

        #expect(result.map { $0.battery.map { Int(($0 * 100).rounded()) } } == [70, nil])
    }
}
