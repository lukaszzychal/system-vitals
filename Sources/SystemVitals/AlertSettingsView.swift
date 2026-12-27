import SwiftUI
import SystemVitalsCore

/// The "Ustawienia alertów" window: every threshold, duration and switch, plus muted apps.
struct AlertSettingsView: View {
    @Bindable var model: VitalsModel

    var body: some View {
        Form {
            Section {
                rule(.memoryPressure, "Ciśnienie pamięci", "Żółte ciśnienie: ostrzeżenie, czerwone: od razu krytyczne.")
                {
                    MinutesRow(title: "Żółte przez", seconds: duration(\.memoryPressure.warningAfter))
                }
                rule(
                    .swap, "Swap",
                    "Dane zrzucone na dysk, jako część RAM-u (\(ramText)). Tylko przy podwyższonym ciśnieniu pamięci."
                ) {
                    PercentRow(
                        title: "Ostrzeżenie od", share: threshold(\.swap.warning, 0.25), range: 0.05...1,
                        note: gigabytes(model.alertSettings.rules.swap.warning))
                    MinutesRow(title: "trwające", seconds: duration(\.swap.warningAfter))
                    PercentRow(
                        title: "Krytyczne od", share: threshold(\.swap.critical, 0.5), range: 0.1...2,
                        note: gigabytes(model.alertSettings.rules.swap.critical))
                    MinutesRow(title: "trwające", seconds: duration(\.swap.criticalAfter))
                }
                rule(.cpu, "Procesor (całość)", nil) {
                    PercentRow(title: "Ostrzeżenie od", share: threshold(\.cpu.warning, 0.9), range: 0.5...1)
                    MinutesRow(title: "trwające", seconds: duration(\.cpu.warningAfter))
                }
                rule(.thermal, "Temperatura", "Stan termiczny macOS: wysoki to ostrzeżenie, krytyczny to alarm.") {
                    EmptyView()
                }
                if model.reading?.battery != nil {
                    rule(.battery, "Bateria", "Tylko gdy Mac pracuje bez zasilacza.") {
                        PercentRow(
                            title: "Ostrzeżenie przy", share: batteryLeft(\.battery.warning, 0.8), range: 0.05...0.5)
                        PercentRow(
                            title: "Krytyczne przy", share: batteryLeft(\.battery.critical, 0.9), range: 0.05...0.5)
                    }
                    Toggle(isOn: $model.alertSettings.batteryWearNotices) {
                        Text("Zużycie baterii")
                        Text(
                            "Jedno powiadomienie, gdy kondycja spadnie poniżej 80% i 70% albo gdy skończy się limit cykli."
                        )
                    }
                }
                rule(.disk, "Dysk", "Zajęta część dysku systemowego (\(diskText)).") {
                    PercentRow(
                        title: "Ostrzeżenie od", share: threshold(\.disk.warning, 0.9), range: 0.5...0.99, step: 0.01)
                    PercentRow(
                        title: "Krytyczne od", share: threshold(\.disk.critical, 0.95), range: 0.5...0.99, step: 0.01)
                }
            } header: {
                Text("System")
            }

            Section {
                rule(.appMemory, "Pamięć aplikacji", "Udział jednej aplikacji w całym RAM-ie (\(ramText)).") {
                    PercentRow(
                        title: "Ostrzeżenie od", share: threshold(\.appMemory.warning, 0.25), range: 0.05...1,
                        note: gigabytes(model.alertSettings.rules.appMemory.warning))
                    MinutesRow(title: "trwające", seconds: duration(\.appMemory.warningAfter))
                    PercentRow(
                        title: "Krytyczne od", share: threshold(\.appMemory.critical, 0.5), range: 0.1...2,
                        note: gigabytes(model.alertSettings.rules.appMemory.critical))
                    MinutesRow(title: "trwające", seconds: duration(\.appMemory.criticalAfter))
                }
                rule(.appCPU, "Procesor aplikacji", "100% to jeden rdzeń zajęty w całości, jak w Monitorze aktywności.")
                {
                    PercentRow(
                        title: "Ostrzeżenie od", share: threshold(\.appCPU.warning, 1), range: 0.25...8, step: 0.25)
                    MinutesRow(title: "trwające", seconds: duration(\.appCPU.warningAfter))
                }
                rule(.appGrowth, "Przyrost pamięci aplikacji", "Stały wzrost w ciągu godziny: objaw wycieku.") {
                    Stepper(value: threshold(\.appGrowth.warning, Double(4 << 30)), in: gib...(64 * gib), step: gib) {
                        HStack {
                            Text("Ostrzeżenie od")
                            Spacer()
                            Text("+\(Int(((model.alertSettings.rules.appGrowth.warning ?? 0) / gib).rounded())) GB/h")
                                .monospacedDigit()
                        }
                    }
                }
            } header: {
                Text("Pojedyncze aplikacje")
            }

            Section {
                Toggle(isOn: $model.alertSettings.tabAutoSleep.enabled) {
                    Text("Usypiaj nieużywane karty przy alercie pamięci przeglądarki")
                    Text(
                        "Gdy przeglądarka przekroczy próg pamięci aplikacji, System Vitals usypia jej karty "
                            + "nieużywane dłużej niż podany czas. Karta zostaje na pasku i wczytuje się po kliknięciu. "
                            + "Aktywna, przypięta i grająca karta zostaje. Wymaga rozszerzenia System Vitals.")
                }
                Stepper(
                    value: $model.alertSettings.tabAutoSleep.idleMinutes,
                    in: TabAutoSleepSettings.minimumIdleMinutes...240, step: 5
                ) {
                    HStack {
                        Text("Nieużywane dłużej niż")
                        Spacer()
                        Text("\(Int(model.alertSettings.tabAutoSleep.idleMinutes)) min").monospacedDigit()
                    }
                }
                .disabled(!model.alertSettings.tabAutoSleep.enabled)
            } header: {
                Text("Karty przeglądarki")
            }

            Section {
                if model.alertSettings.mutedApps.isEmpty {
                    Text("Brak. Wyciszysz aplikację prawym kliknięciem na liście aplikacji.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.alertSettings.mutedApps.sorted { $0.value < $1.value }, id: \.key) { id, name in
                    LabeledContent(name) {
                        Button("Włącz alerty") { model.alertSettings.mutedApps[id] = nil }
                    }
                }
            } header: {
                Text("Wyciszone aplikacje")
            }

            Section {
                Button("Przywróć domyślne") { model.alertSettings = .defaults }
                Text("Alert gaśnie dopiero wyraźnie poniżej progu (o 10%), żeby nie migał przy wartości na granicy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, idealWidth: 460, minHeight: 420, idealHeight: 760)
    }

    private let gib = Double(1 << 30)

    private var totalMemory: UInt64 { model.reading?.memory?.totalBytes ?? 0 }

    private var ramText: String { totalMemory > 0 ? bytes(totalMemory) : "—" }

    private func gigabytes(_ share: Double?) -> String? {
        guard let share, totalMemory > 0 else { return nil }
        return "≈ \(bytes(UInt64(share * Double(totalMemory))))"
    }

    private func bytes(_ value: UInt64) -> String {
        ByteFormat.memory(value, decimalSeparator: Locale.current.decimalSeparator ?? ",")
    }

    /// A rule's section: an on/off switch, a short explanation and its fields while it is on.
    @ViewBuilder
    private func rule(
        _ metric: AlertMetric, _ title: String, _ note: String?, @ViewBuilder fields: () -> some View
    ) -> some View {
        Toggle(isOn: enabled(metric)) {
            Text(title)
            if let note { Text(note) }
        }
        if !model.alertSettings.disabled.contains(metric) {
            fields().padding(.leading, 16)
        }
    }

    private func enabled(_ metric: AlertMetric) -> Binding<Bool> {
        Binding {
            !model.alertSettings.disabled.contains(metric)
        } set: { isOn in
            if isOn {
                model.alertSettings.disabled.remove(metric)
            } else {
                model.alertSettings.disabled.insert(metric)
            }
        }
    }

    private func threshold(_ path: WritableKeyPath<AlertRules, Double?>, _ fallback: Double) -> Binding<Double> {
        Binding {
            model.alertSettings.rules[keyPath: path] ?? fallback
        } set: { value in
            model.alertSettings.rules[keyPath: path] = value
            model.alertSettings = model.alertSettings.sanitized()
        }
    }

    /// Shown as the level left; the rule holds the part used up, because alerts start above a threshold.
    private func batteryLeft(_ path: WritableKeyPath<AlertRules, Double?>, _ fallback: Double) -> Binding<Double> {
        let used = threshold(path, fallback)
        // Rounded: 1 - 0.8 is not exactly 0.2, and the rule compares whole percents.
        return Binding {
            ((1 - used.wrappedValue) * 100).rounded() / 100
        } set: { left in
            used.wrappedValue = ((1 - left) * 100).rounded() / 100
        }
    }

    private var diskText: String {
        model.reading?.disk.map {
            ByteFormat.disk($0.totalBytes, decimalSeparator: Locale.current.decimalSeparator ?? ",")
        } ?? "—"
    }

    private func duration(_ path: WritableKeyPath<AlertRules, Double>) -> Binding<Double> {
        Binding {
            model.alertSettings.rules[keyPath: path]
        } set: { value in
            model.alertSettings.rules[keyPath: path] = value
        }
    }
}

private struct PercentRow: View {
    let title: String
    @Binding var share: Double
    let range: ClosedRange<Double>
    var step = 0.05
    var note: String?

    var body: some View {
        Stepper(value: $share, in: range, step: step) {
            HStack(spacing: 6) {
                Text(title)
                Spacer()
                if let note { Text(note).foregroundStyle(.secondary) }
                Text("\(Int((share * 100).rounded()))%").monospacedDigit()
            }
        }
    }
}

private struct MinutesRow: View {
    let title: String
    @Binding var seconds: Double

    var body: some View {
        Stepper(value: $seconds, in: 0...3600, step: 60) {
            HStack {
                Text(title)
                Spacer()
                Text(seconds < 60 ? "od razu" : "\(Int(seconds / 60)) min").monospacedDigit()
            }
        }
    }
}
