import Foundation
import SwiftUI
import SystemVitalsCore
import WidgetKit

/// Reads the snapshot the app writes every 15 seconds. The widget is sandboxed and may read only this
/// folder; inside the sandbox the home directory points at the container, so the real one comes from
/// the user database.
enum SnapshotFile {
    static func load() -> WidgetSnapshot? {
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return nil }
        let url = URL(fileURLWithPath: String(cString: home))
            .appendingPathComponent("Library/Application Support/SystemVitals/widget.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

struct VitalsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct VitalsProvider: TimelineProvider {
    func placeholder(in context: Context) -> VitalsEntry { VitalsEntry(date: Date(), snapshot: .preview) }

    func getSnapshot(in context: Context, completion: @escaping (VitalsEntry) -> Void) {
        completion(VitalsEntry(date: Date(), snapshot: SnapshotFile.load() ?? .preview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VitalsEntry>) -> Void) {
        // The app asks for a reload every minute while it runs; this is only the fallback.
        let entry = VitalsEntry(date: Date(), snapshot: SnapshotFile.load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(5 * 60))))
    }
}

struct VitalsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VitalsEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemMedium: medium(snapshot)
                default: small(snapshot)
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "gauge.with.dots.needle.33percent").font(.title2)
                    Text("Uruchom System Vitals, żeby zobaczyć dane.").font(.caption).multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func small(_ snapshot: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(snapshot)
            Spacer(minLength: 0)
            MeterRow(title: "CPU", value: snapshot.cpu)
            MeterRow(title: "RAM", value: snapshot.memory, warning: (snapshot.pressure ?? 0) >= 1)
            PressureRow(pressure: MemoryPressure(level: snapshot.pressure))
            HStack {
                Text("Temp.").font(.caption).foregroundStyle(.secondary)
                Text(snapshot.temperature.map { "\(Int($0.rounded()))°" } ?? "—").font(.caption.bold())
                    .monospacedDigit()
                Spacer()
                if let charge = snapshot.battery {
                    BatteryLabel(charge: charge, pluggedIn: snapshot.pluggedIn ?? false)
                }
            }
        }
    }

    private func medium(_ snapshot: WidgetSnapshot) -> some View {
        HStack(alignment: .top, spacing: 14) {
            small(snapshot).frame(maxWidth: 130)
            VStack(alignment: .leading, spacing: 6) {
                TrendView(title: "CPU, ostatnia godzina", values: snapshot.cpuTrend)
                TrendView(title: "RAM, ostatnia godzina", values: snapshot.memoryTrend)
                Spacer(minLength: 0)
                ForEach(snapshot.topApps, id: \.name) { app in
                    HStack {
                        Text(app.name).lineLimit(1)
                        Spacer()
                        Text(WidgetFormat.memory(app.memoryBytes)).monospacedDigit()
                    }
                    .font(.caption2)
                }
            }
        }
    }

    private func header(_ snapshot: WidgetSnapshot) -> some View {
        HStack(spacing: 4) {
            // Old data first: an old alert count must not look current.
            if snapshot.isStale(now: entry.date.timeIntervalSince1970) {
                Image(systemName: "clock")
                Text("Dane z \(Date(timeIntervalSince1970: snapshot.time), format: .dateTime.hour().minute())")
            } else if snapshot.alertCount > 0 {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Alerty: \(snapshot.alertCount)")
            } else {
                Text("System Vitals")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

private struct MeterRow: View {
    let title: String
    let value: Double?
    var warning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—").font(.caption.bold()).monospacedDigit()
            }
            // A plain bar: it draws the same in the widget and in an offline render.
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(warning || (value ?? 0) >= 0.9 ? Color.orange : .accentColor)
                        .frame(width: geometry.size.width * min(max(value ?? 0, 0), 1))
                }
            }
            .frame(height: 5)
        }
    }
}

/// Beside the temperature: a fifth row would not fit the small widget.
private struct BatteryLabel: View {
    let charge: Double
    let pluggedIn: Bool

    var body: some View {
        let status = BatteryStatus(charge: charge, isPluggedIn: pluggedIn, isCharging: false)
        HStack(spacing: 3) {
            Image(systemName: status.symbolName).font(.caption).foregroundStyle(.secondary)
            Text("\(status.percent)%").font(.caption.bold()).monospacedDigit()
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bateria \(status.percent)%")
    }
}

/// Memory pressure as a coloured dot and a word, the same colours as in the panel.
private struct PressureRow: View {
    let pressure: MemoryPressure

    var body: some View {
        HStack(spacing: 4) {
            Text("Ciśnienie").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Circle().fill(color).frame(width: 7, height: 7)
            Text(pressure.displayName).font(.caption.bold()).minimumScaleFactor(0.75)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch pressure {
        case .normal: .green
        case .warning: .yellow
        case .critical: .red
        case .unknown: .gray
        }
    }
}

/// A small bar chart of the one-hour trend; empty slots stay empty.
private struct TrendView: View {
    let title: String
    let values: [Double?]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            GeometryReader { geometry in
                HStack(alignment: .bottom, spacing: 1) {
                    ForEach(values.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.accentColor.opacity(values[index] == nil ? 0 : 0.8))
                            .frame(height: max(1, geometry.size.height * min(max(values[index] ?? 0, 0), 1)))
                    }
                }
            }
            .frame(height: 18)
        }
    }
}

enum WidgetFormat {
    static func memory(_ bytes: UInt64) -> String {
        ByteFormat.memory(bytes, decimalSeparator: Locale.current.decimalSeparator ?? ",")
    }
}

extension WidgetSnapshot {
    /// Shown in the widget gallery before any data exists.
    static let preview = WidgetSnapshot.make(
        now: Date().timeIntervalSince1970,
        recent: [
            HistoryPoint(
                time: Date().timeIntervalSince1970, cpu: 0.24, memory: 0.71, swapBytes: 2_000_000_000, temperature: 46,
                pressure: 0, battery: 0.8)
        ],
        apps: [], totalMemoryBytes: 0, alertCount: 0, pluggedIn: false)
}

struct VitalsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SystemVitals", provider: VitalsProvider()) { entry in
            VitalsWidgetView(entry: entry)
        }
        .configurationDisplayName("System Vitals")
        .description(
            "CPU, pamięć, temperatura i bateria; w większym rozmiarze także ostatnia godzina i najcięższe aplikacje."
        )
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct VitalsWidgetBundle: WidgetBundle {
    var body: some Widget { VitalsWidget() }
}
