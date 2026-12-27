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
            ForEach(metrics, id: \.self) { metric in
                HStack {
                    Text(Self.name(metric))
                    Spacer()
                    Picker(Self.name(metric), selection: $model.menuBarLayout[metric]) {
                        Text("Zawsze").tag(MenuBarLayout.Visibility.always)
                        Text("Przy alercie").tag(MenuBarLayout.Visibility.onAlert)
                        Text("Ukryte").tag(MenuBarLayout.Visibility.hidden)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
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
            Toggle("Zmniejszaj, gdy brakuje miejsca", isOn: $model.fitsMenuBar)
        }
        .controlSize(.small)
    }

    /// No battery row on a Mac without one.
    private var metrics: [Metric] {
        Metric.allCases.filter { $0 != .battery || model.reading?.battery != nil }
    }

    private static func name(_ metric: Metric) -> String {
        switch metric {
        case .cpu: "CPU"
        case .memory: "RAM"
        case .temperature: "Temperatura"
        case .battery: "Bateria"
        case .disk: "Wolne miejsce na dysku"
        }
    }
}
