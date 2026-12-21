import AppKit
import SwiftUI
import SystemVitalsCore

/// Stage 0: an empty panel. Readers (libproc, IOKit) come in stage 1.
struct VitalsPanel: View {
    let snapshot: VitalsSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("System Vitals")
                .font(.headline)
            Text(MenuBarLabel.text(for: snapshot))
                .monospacedDigit()
            Text("Pomiary pojawią się w etapie 1.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Divider()
            Button("Zakończ System Vitals") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }
}
