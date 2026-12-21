import AppKit
import SwiftUI
import SystemVitalsCore

/// The panel under the menu bar item: CPU, memory and temperatures in detail, plus settings.
struct VitalsPanel: View {
    @Bindable var model: VitalsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("System Vitals")
                .font(.headline)
            if let reading = model.reading {
                CPUSection(load: reading.cpu)
                MemorySection(memory: reading.memory, pressure: reading.pressure, swap: reading.swap)
                TemperatureSection(summary: reading.temperatures, thermalState: reading.thermalState)
            } else {
                Text("Pierwszy pomiar…")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Picker("Etykiety w pasku", selection: $model.labelStyle) {
                Text("Tekst").tag(LabelStyle.text)
                Text("Ikony").tag(LabelStyle.icons)
            }
            .pickerStyle(.segmented)
            Button("Zakończ System Vitals") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
    }
}

private struct CPUSection: View {
    let load: CPULoad?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MetricRow(title: "CPU", value: percent(load?.total), share: load?.total)
            if let load, let efficiency = load.efficiency, let performance = load.performance {
                Text("Rdzenie P: \(percent(performance)) · E: \(percent(efficiency))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                CoreBars(perCore: load.perCore)
            }
        }
    }
}

/// One thin bar per core, efficiency cores first (the kernel's order).
private struct CoreBars: View {
    let perCore: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(perCore.enumerated()), id: \.offset) { _, usage in
                ZStack(alignment: .bottom) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(.tint).frame(height: max(2, 22 * usage))
                }
                .frame(width: 8, height: 22)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct MemorySection: View {
    let memory: MemoryUsage?
    let pressure: MemoryPressure
    let swap: SwapUsage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MetricRow(title: "RAM", value: percent(memory?.usage), share: memory?.usage)
            if let memory {
                detail(
                    "Użyte \(bytes(memory.usedBytes)) z \(bytes(memory.totalBytes)), wolne \(bytes(memory.availableBytes))"
                )
                detail("Aplikacje \(bytes(memory.appBytes)) · skompresowana \(bytes(memory.compressedBytes))")
            }
            HStack(spacing: 6) {
                Circle().fill(pressureColor).frame(width: 8, height: 8)
                Text("Ciśnienie pamięci: \(pressureName)")
            }
            .font(.caption)
            if let swap, swap.totalBytes > 0 {
                detail("Swap: \(bytes(swap.usedBytes)) z \(bytes(swap.totalBytes))")
            }
        }
    }

    private var pressureName: String {
        switch pressure {
        case .normal: "w normie"
        case .warning: "podwyższone"
        case .critical: "krytyczne"
        case .unknown: "—"
        }
    }

    private var pressureColor: Color {
        switch pressure {
        case .normal: .green
        case .warning: .yellow
        case .critical: .red
        case .unknown: .gray
        }
    }
}

private struct TemperatureSection: View {
    let summary: TemperatureSummary?
    let thermalState: ProcessInfo.ThermalState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Temperatura")
                Spacer()
                Text(degrees(summary?.headline)).monospacedDigit()
            }
            .font(.callout.weight(.medium))
            if let battery = summary?.battery {
                detail("Bateria: \(degrees(battery))")
            }
            detail("Stan termiczny systemu: \(thermalName)")
        }
    }

    private var thermalName: String {
        switch thermalState {
        case .nominal: "w normie"
        case .fair: "podwyższony"
        case .serious: "wysoki"
        case .critical: "krytyczny"
        @unknown default: "—"
        }
    }
}

private struct MetricRow: View {
    let title: String
    let value: String
    let share: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value).monospacedDigit()
            }
            .font(.callout.weight(.medium))
            ProgressView(value: min(max(share ?? 0, 0), 1))
                .progressViewStyle(.linear)
        }
    }
}

private func detail(_ text: String) -> some View {
    Text(text)
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
}

private func percent(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
}

private func degrees(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return "\(Int(value.rounded()))°C"
}

private func bytes(_ value: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .memory)
}
