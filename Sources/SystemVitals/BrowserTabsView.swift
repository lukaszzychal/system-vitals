import SwiftUI
import SystemVitalsCore

/// Tabs of a browser, from the System Vitals extension, inside its expanded row.
struct BrowserTabsView: View {
    static let idleMinutes = 30
    private static let maxRows = 15

    let report: TabReport
    /// The app list's CPU / memory choice, so tabs follow the same order.
    let sort: AppListQuery.Sort
    let sleep: ([Int]) -> Void
    @State private var requested: Set<Int> = []

    var body: some View {
        let now = Date().timeIntervalSince1970
        let summary = report.summary
        let idle = TabSleep.idleCandidates(report.tabs, now: now, idleAfter: Double(Self.idleMinutes * 60))
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("Karty: \(summary.count) · uśpione: \(summary.asleep) · ciężkie: \(summary.heavy)")
                    .font(.caption.weight(.semibold))
                InfoButton(text: Glossary.browserTabs)
            }
            // The browser gives extensions only the JavaScript heap; its own number is often several times higher.
            Text("Cała karta zajmuje więcej, dokładnie: Shift+Esc w przeglądarce.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if report.isStale(now: now) {
                Text(
                    "Dane z \(Date(timeIntervalSince1970: report.time), format: .dateTime.hour().minute()): przeglądarka jest zamknięta albo rozszerzenie nie działa."
                )
                .font(.caption).foregroundStyle(.secondary)
            }
            if !idle.isEmpty {
                Button("Uśpij nieużywane od ponad \(Self.idleMinutes) min (\(idle.count))") {
                    requested.formUnion(idle)
                    sleep(idle)
                }
                .controlSize(.small)
            }
            ForEach(TabWeight.sorted(report.tabs, by: sort).prefix(Self.maxRows)) { tab in
                TabRow(tab: tab, requested: requested.contains(tab.id)) {
                    requested.insert(tab.id)
                    sleep([tab.id])
                }
            }
            if report.tabs.count > Self.maxRows {
                Text("… i \(report.tabs.count - Self.maxRows) mniej wymagających lub uśpionych").font(.caption)
                    .foregroundStyle(
                        .secondary)
            }
        }
    }
}

private struct TabRow: View {
    let tab: BrowserTab
    let requested: Bool
    let sleep: () -> Void

    var body: some View {
        let weight = TabWeight.of(tab)
        HStack(spacing: 6) {
            Circle().fill(color(weight)).frame(width: 7, height: 7)
                .accessibilityLabel(name(weight))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    if tab.pinned { Image(systemName: "pin.fill").help("Przypięta") }
                    if tab.audible { Image(systemName: "speaker.wave.2.fill").help("Gra dźwięk") }
                    Text(tab.title.isEmpty ? tab.host : tab.title).lineLimit(1).truncationMode(.tail)
                }
                Text(details(weight)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            if tab.discarded {
                Image(systemName: "moon.zzz").foregroundStyle(.secondary).help("Uśpiona")
            } else if requested {
                ProgressView().controlSize(.mini).help("Usypianie… stan odświeży się w ciągu 30 s")
            } else {
                Button(action: sleep) { Image(systemName: "moon") }
                    .buttonStyle(.borderless)
                    .disabled(tab.active || tab.audible)
                    .help(
                        tab.active
                            ? "Aktywnej karty nie da się uśpić" : tab.audible ? "Karta gra dźwięk" : "Uśpij kartę")
            }
        }
        .font(.caption)
        .help(
            "Sam JavaScript: tylko ta część pamięci karty, cała zajmuje więcej (szacunek; karty jednej witryny mogą "
                + "ją dzielić). "
                + "Elementy strony: liczba elementów HTML. CPU: część czasu, w której strona blokowała procesor.")
    }

    private func details(_ weight: TabWeight) -> String {
        var parts = [tab.host]
        if let heap = tab.jsHeapBytes {
            parts.append(
                "sam JavaScript ~\(ByteFormat.memory(heap, decimalSeparator: Locale.current.decimalSeparator ?? ","))")
        }
        if let nodes = tab.domNodes {
            let count = nodes >= 1000 ? "\(Int((Double(nodes) / 1000).rounded())) tys." : "\(nodes)"
            parts.append("\(count) elementów strony")
        }
        if let busy = tab.busyShare, busy >= 0.005 { parts.append("CPU \(Int((busy * 100).rounded()))%") }
        return parts.joined(separator: " · ")
    }

    private func color(_ weight: TabWeight) -> Color {
        switch weight {
        case .heavy: .red
        case .medium: .orange
        case .light: .green
        case .asleep, .unknown: .gray
        }
    }

    private func name(_ weight: TabWeight) -> String {
        switch weight {
        case .heavy: "ciężka"
        case .medium: "średnia"
        case .light: "lekka"
        case .asleep: "uśpiona"
        case .unknown: "bez pomiaru"
        }
    }
}
