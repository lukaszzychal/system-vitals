import AppKit
import SwiftUI
import SystemVitalsCore

/// The panel under the menu bar item: CPU, memory and temperatures in detail, plus settings.
struct VitalsPanel: View {
    @Bindable var model: VitalsModel

    /// A popover taller than the screen gets its top cut off: keep a margin under the menu bar.
    private static var maxHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 900) - 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("System Vitals")
                .font(.headline)
            if let reading = model.reading {
                AlertsSection(model: model)
                Divider()
                CPUSection(load: reading.cpu)
                MemorySection(memory: reading.memory, pressure: reading.pressure, swap: reading.swap)
                TemperatureSection(summary: reading.temperatures, thermalState: reading.thermalState)
                Divider()
                AppListSection(model: model)
            } else {
                Text("Pierwszy pomiar…")
                    .foregroundStyle(.secondary)
            }
            Divider()
            if let openHistory = model.openHistory {
                Button {
                    openHistory()
                } label: {
                    Label("Historia i wykresy…", systemImage: "chart.xyaxis.line")
                }
            }
            Picker("Etykiety w pasku", selection: $model.labelStyle) {
                Text("Tekst").tag(LabelStyle.text)
                Text("Ikony").tag(LabelStyle.icons)
            }
            .pickerStyle(.segmented)
            LoginItemToggle(model: model)
            Button("Zakończ System Vitals") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 380, alignment: .leading)
        .frame(maxHeight: Self.maxHeight)
        // Opaque: on macOS 26 the glass popover lets a bright wallpaper wash out the grey details.
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct CPUSection: View {
    let load: CPULoad?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MetricRow(title: "CPU", value: percent(load?.total), share: load?.total, info: Glossary.cpu)
            if let load, let efficiency = load.efficiency, let performance = load.performance {
                HStack(spacing: 4) {
                    detail("Wydajnościowe (P): \(percent(performance)) · energooszczędne (E): \(percent(efficiency))")
                    InfoButton(text: Glossary.cores)
                }
                CoreBars(perCore: load.perCore, efficiencyCoreCount: load.efficiencyCoreCount)
            }
        }
    }
}

/// One thin bar per core, the filled part is that core's load. Efficiency cores first (the kernel's
/// order), then performance cores, each group labelled underneath.
private struct CoreBars: View {
    let perCore: [Double]
    let efficiencyCoreCount: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            group("E", Array(perCore.prefix(efficiencyCoreCount)), help: "Rdzenie energooszczędne (E)")
            group("P", Array(perCore.dropFirst(efficiencyCoreCount)), help: "Rdzenie wydajnościowe (P)")
        }
        .accessibilityHidden(true)
    }

    private func group(_ label: String, _ cores: [Double], help: String) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(cores.enumerated()), id: \.offset) { _, usage in
                    ZStack(alignment: .bottom) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(.tint).frame(height: max(2, 22 * min(max(usage, 0), 1)))
                    }
                    .frame(width: 8, height: 22)
                }
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .help(help)
    }
}

private struct MemorySection: View {
    let memory: MemoryUsage?
    let pressure: MemoryPressure
    let swap: SwapUsage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MetricRow(title: "RAM", value: percent(memory?.usage), share: memory?.usage, info: Glossary.ram)
            if let memory {
                detail(
                    "Użyte \(bytes(memory.usedBytes)) z \(bytes(memory.totalBytes)), wolne \(bytes(memory.availableBytes))"
                )
                HStack(spacing: 4) {
                    detail("Aplikacje \(bytes(memory.appBytes)) · skompresowana \(bytes(memory.compressedBytes))")
                    InfoButton(text: Glossary.compressed)
                }
            }
            HStack(spacing: 6) {
                Circle().fill(pressureColor).frame(width: 8, height: 8)
                Text("Ciśnienie pamięci: \(pressure.displayName)")
                InfoButton(text: Glossary.pressure)
            }
            .font(.caption)
            if let swap, swap.totalBytes > 0 {
                HStack(spacing: 4) {
                    detail("Swap: \(bytes(swap.usedBytes)) z \(bytes(swap.totalBytes))")
                    InfoButton(text: Glossary.swap)
                }
            }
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
                InfoButton(text: Glossary.temperature)
                Spacer()
                Text(degrees(summary?.headline)).monospacedDigit()
            }
            .font(.callout.weight(.medium))
            if let battery = summary?.battery {
                detail("Bateria: \(degrees(battery))")
            }
            HStack(spacing: 4) {
                detail("Stan termiczny systemu: \(thermalName)")
                InfoButton(text: Glossary.thermalState)
            }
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
    let info: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                InfoButton(text: info)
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
    ByteFormat.memory(value, decimalSeparator: Locale.current.decimalSeparator ?? ",")
}

/// "Uruchamiaj przy logowaniu", with a way to System Settings when macOS wants a confirmation there.
private struct LoginItemToggle: View {
    @Bindable var model: VitalsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(
                "Uruchamiaj przy logowaniu",
                isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.launchAtLogin = LoginItem.set($0) }))
            if LoginItem.needsApproval {
                Button("Zatwierdź w Ustawieniach systemowych…") { LoginItem.openSettings() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .onAppear { model.launchAtLogin = LoginItem.isEnabled }
    }
}
