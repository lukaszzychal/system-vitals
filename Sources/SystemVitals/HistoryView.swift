import Charts
import SwiftUI
import SystemVitalsCore

/// The "Historia" window: charts of the system readings and the apps that used the most.
struct HistoryView: View {
    let store: HistoryStore

    @State private var range: HistoryRange = .hour
    @State private var order: TopConsumers.Order = .memory
    @State private var points: [HistoryPoint] = []
    @State private var apps: [AppHistorySample] = []
    @State private var loadedAt = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("Zakres", selection: $range) {
                    ForEach(HistoryRange.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 260)
                Spacer()
                Button {
                    Task { await reload() }
                } label: {
                    Label("Odśwież", systemImage: "arrow.clockwise")
                }
                InfoButton(text: Glossary.history)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }
                    .padding(.trailing, 12)  // room for the scroll bar
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 420)
        // Refreshes while the window is open, at the pace new readings are recorded. The task ends
        // when the window closes, because its content is dropped then.
        .task(id: range) {
            while !Task.isCancelled {
                await reload()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    @ViewBuilder private var content: some View {
        if points.isEmpty {
            Text(
                "Brak zapisanych pomiarów w tym zakresie. Historia zapisuje się co 15 sekund od uruchomienia tej wersji."
            )
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            chart("CPU", unit: "%", values: points.map { ($0.time, $0.cpu.map { $0 * 100 }) }, maxY: 100)
            chart("Pamięć RAM", unit: "%", values: points.map { ($0.time, $0.memory.map { $0 * 100 }) }, maxY: 100)
            chart(
                "Swap", unit: "GB", values: points.map { ($0.time, $0.swapBytes.map { $0 / Double(1 << 30) }) },
                maxY: nil, decimals: 1)
            chart("Temperatura układu", unit: "°C", values: points.map { ($0.time, $0.temperature) }, maxY: nil)
            // Left out on a Mac without a battery (and until the first reading with one).
            if points.contains(where: { $0.battery != nil }) {
                chart("Bateria", unit: "%", values: points.map { ($0.time, $0.battery.map { $0 * 100 }) }, maxY: 100)
            }
        }
        Divider()
        topConsumers
    }

    private func chart(_ title: String, unit: String, values: [(Double, Double?)], maxY: Double?, decimals: Int = 0)
        -> some View
    {
        let readable = values.compactMap { time, value in value.map { (time, $0) } }
        // Two empty buckets in a row mean the Mac slept or the app was not running.
        let segments = HistorySeries.segments(readable.map(\.0), maxGap: range.seconds / 240 * 2.5)
        let samples = zip(readable, segments).map {
            ChartSample(time: Date(timeIntervalSince1970: $0.0), value: $0.1, segment: $1)
        }
        let latest =
            samples.last.map { "\($0.value.formatted(.number.precision(.fractionLength(decimals)))) \(unit)" } ?? "—"
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text("ostatnio \(latest)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Chart(samples) { sample in
                AreaMark(
                    x: .value("Czas", sample.time), y: .value(title, sample.value),
                    series: .value("Odcinek", sample.segment)
                )
                .foregroundStyle(.tint.opacity(0.15))
                LineMark(
                    x: .value("Czas", sample.time), y: .value(title, sample.value),
                    series: .value("Odcinek", sample.segment))
            }
            .chartXScale(domain: range.domain(now: loadedAt))
            // "Aligned" keeps the first and last label inside the chart instead of cutting them at the edge.
            .chartXAxis { AxisMarks(preset: .aligned, values: .automatic(desiredCount: 5)) }
            .chartYScale(domain: 0...(maxY ?? max((samples.map(\.value).max() ?? 0) * 1.1, 1)))
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
            .frame(height: 70)
            .accessibilityLabel("\(title), ostatnio \(latest)")
        }
    }

    private var topConsumers: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Najwięcej zużywały (\(range.title))").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Sortuj", selection: $order) {
                    Text("Pamięć").tag(TopConsumers.Order.memory)
                    Text("CPU").tag(TopConsumers.Order.cpu)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }
            if top.isEmpty {
                Text("Lista aplikacji zapisuje się raz na minutę.").font(.caption).foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        Text("Aplikacja")
                        Text("Śr. CPU").gridColumnAlignment(.trailing)
                        Text("Śr. pamięć").gridColumnAlignment(.trailing)
                        Text("Szczyt").gridColumnAlignment(.trailing)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    ForEach(top) { app in
                        GridRow {
                            Text(app.name).lineLimit(1)
                            Text("\(Int((app.averageCPU * 100).rounded()))%")
                            Text(memory(app.averageMemoryBytes))
                            Text(memory(app.peakMemoryBytes))
                        }
                        .monospacedDigit()
                    }
                }
            }
        }
    }

    private var top: [AppUsageSummary] { TopConsumers.rank(apps, by: order, limit: 10) }

    private func memory(_ bytes: UInt64) -> String {
        ByteFormat.memory(bytes, decimalSeparator: Locale.current.decimalSeparator ?? ",")
    }

    private func reload() async {
        let now = Date()
        let from = now.timeIntervalSince1970 - range.seconds
        let loaded = await store.load(since: from)
        loadedAt = now
        points = HistorySeries.downsample(loaded.points, from: from, to: now.timeIntervalSince1970, buckets: 240)
        apps = loaded.apps
    }
}

private struct ChartSample: Identifiable {
    var time: Date
    var value: Double
    var segment: Int
    var id: Date { time }
}

enum HistoryRange: String, CaseIterable, Identifiable {
    case hour, day, week

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hour: "1 godzina"
        case .day: "24 godziny"
        case .week: "7 dni"
        }
    }

    var seconds: Double {
        switch self {
        case .hour: 3600
        case .day: 24 * 3600
        case .week: HistoryStore.retention
        }
    }

    func domain(now: Date) -> ClosedRange<Date> { now.addingTimeInterval(-seconds)...now }
}
