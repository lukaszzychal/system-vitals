import AppKit
import SwiftUI
import SystemVitalsCore

/// The panel under the menu bar item: CPU, memory, temperatures, battery and disk in detail, plus settings.
struct VitalsPanel: View {
    @Bindable var model: VitalsModel

    /// A popover taller than the screen gets its top cut off: keep a margin under the menu bar.
    private static var maxHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 900) - 24 }

    var body: some View {
        FittingPanel(maxHeight: Self.maxHeight) {
            sections
                .padding(16)
                .frame(width: 380, alignment: .leading)
        }
        .frame(width: 380)
        // Opaque: on macOS 26 the glass popover lets a bright wallpaper wash out the grey details.
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("System Vitals").font(.headline)
                Spacer()
                VersionLink()
            }
            if let reading = model.reading {
                AlertsSection(model: model)
                Divider()
                CPUSection(load: reading.cpu)
                MemorySection(memory: reading.memory, pressure: reading.pressure, swap: reading.swap)
                TemperatureSection(summary: reading.temperatures, thermalState: reading.thermalState)
                if let battery = reading.battery {
                    BatterySection(
                        battery: battery, temperature: reading.temperatures?.battery, consumers: model.batteryConsumers)
                }
                if let disk = reading.disk { DiskSection(disk: disk) }
                Divider()
                AppListSection(model: model)
            } else {
                Text("Pierwszy pomiar…")
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                if let openHistory = model.openHistory {
                    Button {
                        openHistory()
                    } label: {
                        Label("Historia i wykresy…", systemImage: "chart.xyaxis.line")
                    }
                }
                Spacer()
                Button("Zakończ") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q")
                .help("Zakończ System Vitals")
            }
            MenuBarSettings(model: model)
            LoginItemToggle(model: model)
            AboutSection()
        }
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
                    detail("Swap: \(bytes(swap.usedBytes))")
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

private struct BatterySection: View {
    let battery: BatteryStatus
    let temperature: Double?
    let consumers: [BatteryConsumers.App]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MetricRow(
                title: "Bateria", value: percent(battery.charge), share: battery.charge, info: Glossary.battery)
            detail(
                [battery.powerDescription, temperature.map { "temperatura \(degrees($0))" }]
                    .compactMap { $0 }.joined(separator: " · "))
            if let level = battery.healthLevel {
                WearRow(
                    level: level,
                    text: "Kondycja \(percent(battery.health)): \(healthWord(level))", info: Glossary.batteryHealth)
            }
            if let cycles = battery.cycleCount {
                WearRow(
                    level: battery.cycleLevel,
                    text: "Cykle: \(cycles)" + (battery.designCycleCount.map { " z \($0)" } ?? ""),
                    info: Glossary.batteryCycles)
            }
            if !consumers.isEmpty {
                HStack(spacing: 4) {
                    detail("Najwięcej zużywają: \(text(consumers.prefix(2)))").lineLimit(1)
                    InfoButton(text: Glossary.batteryConsumers)
                }
                .help(text(consumers[...]))
            }
        }
    }

    private func healthWord(_ level: WearLevel) -> String {
        if battery.needsService { return "macOS zaleca serwis" }
        return switch level {
        case .good: "dobra"
        case .watch: "blisko progu zużycia"
        case .worn: "zużyta, rozważ wymianę"
        case .critical: "do wymiany"
        }
    }

    private func text(_ apps: ArraySlice<BatteryConsumers.App>) -> String {
        apps.map { "\($0.name) ≈\(percent($0.share))" }.joined(separator: " · ")
    }
}

/// A coloured dot, a text that says the same in words, and what it means behind the "i".
private struct WearRow: View {
    let level: WearLevel?
    let text: String
    let info: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).monospacedDigit()
            InfoButton(text: info)
        }
        .font(.caption)
    }

    private var color: Color {
        switch level {
        case .good: .green
        case .watch: .yellow
        case .worn: .orange
        case .critical: .red
        case nil: .gray
        }
    }
}

/// One line, without a bar: the free space matters more than the share, and the panel is tall already.
private struct DiskSection: View {
    let disk: DiskSpace

    var body: some View {
        HStack {
            Text("Dysk")
            InfoButton(text: Glossary.disk)
            Spacer()
            Text("wolne \(size(disk.availableBytes)) z \(size(disk.totalBytes))").monospacedDigit()
        }
        .font(.callout.weight(.medium))
    }

    private func size(_ value: UInt64) -> String {
        ByteFormat.disk(value, decimalSeparator: Locale.current.decimalSeparator ?? ",")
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
