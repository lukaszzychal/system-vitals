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
            if model.barMode == .important || model.barMode == .rotating {
                Stepper(value: $model.barValueLimit, in: VitalsModel.barValueLimits) {
                    HStack {
                        Text("Ile wartości naraz")
                        Spacer()
                        Text("\(model.barValueLimit)").monospacedDigit()
                    }
                }
            }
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
        case .fixed: "Wszystkie"
        case .alertsOnly: "Tylko alerty"
        case .important: "Najważniejsze"
        case .rotating: "Na przemian"
        }
    }

    private static func explanation(_ mode: BarMode) -> String {
        switch mode {
        case .fixed: "Wszystkie zaznaczone wartości. Szeroki element może wypchnąć z paska inne ikony."
        case .alertsOnly: "Sama ikona, a przy alercie wartość, której dotyczy."
        case .important: "Najpierw wartości z alertem, potem RAM i bateria. Zostawia miejsce innym ikonom."
        case .rotating: "Zaznaczone wartości zmieniają się co 4 sekundy. Zostawia miejsce innym ikonom."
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
