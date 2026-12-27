import SwiftUI
import SystemVitalsCore

/// Active alerts at the top of the panel, with the switch for macOS notifications.
struct AlertsSection: View {
    @Bindable var model: VitalsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Alerty")
                InfoButton(text: Glossary.alerts(model.alertSettings))
                Button {
                    model.openAlertSettings?()
                } label: {
                    Image(systemName: "gearshape").font(.caption).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("Ustawienia alertów")
                .accessibilityLabel("Ustawienia alertów")
                Spacer()
                Toggle("Powiadomienia", isOn: $model.notificationsEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.caption)
            }
            .font(.callout.weight(.medium))
            if model.notificationsEnabled, model.notificationsAllowed == false {
                HStack(spacing: 4) {
                    Text("macOS blokuje powiadomienia.").foregroundStyle(.secondary)
                    Button("Włącz w Ustawieniach…") { AlertNotifier.openSettings() }.buttonStyle(.link)
                }
                .font(.caption)
            }
            if model.alerts.isEmpty {
                Text("Brak: wszystko w normie.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.alerts) { alert in
                AlertRow(alert: alert)
            }
        }
    }
}

private struct AlertRow: View {
    let alert: ActiveAlert

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(
                systemName: alert.level == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill"
            )
            .foregroundStyle(AlertStyle.color(alert.level))
            .accessibilityLabel(alert.level == .critical ? "Stan krytyczny" : "Ostrzeżenie")
            Text(alert.signal.summary)
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        // One line per alert keeps the panel short; the explanation shows on hover.
        .help(alert.signal.detail)
    }
}

/// One colour per level, shared by the panel and the menu bar.
enum AlertStyle {
    static func color(_ level: AlertLevel) -> Color {
        Color(nsColor: nsColor(level) ?? .labelColor)
    }

    static func nsColor(_ level: AlertLevel) -> NSColor? {
        switch level {
        case .normal: nil
        case .warning: .systemOrange
        case .critical: .systemRed
        }
    }
}
