import SwiftUI
import SystemVitalsCore

/// "Pasek menu" at the bottom of the panel: which values the bar shows and how they are labelled.
struct MenuBarSettings: View {
    @Bindable var model: VitalsModel
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            MenuBarSettingsRows(model: model).padding(.top, 6)
        } label: {
            HStack {
                Text("Pasek menu")
                InfoButton(text: Glossary.menuBar)
            }
        }
    }
}

struct MenuBarSettingsRows: View {
    @Bindable var model: VitalsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Pokazuj")
                Spacer()
                Picker("Pokazuj", selection: $model.barMode) {
                    ForEach(BarMode.allCases, id: \.self) { Text(Self.name($0)).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            Text(Self.explanation(model.barMode))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: metrics.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(metrics[start..<min(start + 2, metrics.count)], id: \.self) { metric in
                            Toggle(Self.name(metric), isOn: $model.menuBarLayout[metric])
                        }
                    }
                }
            }
            // Alerts decide there, not the choice of values.
            .disabled(model.barMode == .alertsOnly)
            HStack {
                Text("Etykiety")
                Spacer()
                Picker("Etykiety", selection: $model.labelStyle) {
                    Text("Tekst").tag(LabelStyle.text)
                    Text("Ikony").tag(LabelStyle.icons)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .controlSize(.small)
    }

    /// No battery row on a Mac without one.
    private var metrics: [Metric] {
        Metric.allCases.filter { $0 != .battery || model.reading?.battery != nil }
    }

    private static func name(_ mode: BarMode) -> String {
        switch mode {
        case .fixed: "Zawsze wszystkie"
        case .alertsOnly: "Tylko alerty"
        case .important: "Dopasuj: najważniejsze"
        case .rotating: "Dopasuj: na przemian"
        }
    }

    private static func explanation(_ mode: BarMode) -> String {
        switch mode {
        case .fixed: "Stała szerokość. Gdy brakuje miejsca, macOS może schować całość."
        case .alertsOnly: "Sama ikona, a przy alercie wartość, której dotyczy."
        case .important: "Gdy brakuje miejsca, zostają najważniejsze: najpierw te z alertem, potem RAM i bateria."
        case .rotating: "Gdy brakuje miejsca, wartości zmieniają się co 4 sekundy."
        }
    }

    private static func name(_ metric: Metric) -> String {
        switch metric {
        case .cpu: "CPU"
        case .memory: "RAM"
        case .temperature: "Temperatura"
        case .battery: "Bateria"
        case .disk: "Wolny dysk"
        }
    }
}
