import SwiftUI

/// The "i" next to a metric: a click opens the definition in a bubble. No hover tooltip on top of it:
/// with both, the same text showed twice (the bubble at once, the tooltip a moment later).
struct InfoButton: View {
    let text: String
    @State private var isShown = false

    var body: some View {
        Button {
            isShown.toggle()
        } label: {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        // Without this the first "i" gets a focus ring every time the panel opens.
        .focusEffectDisabled()
        .accessibilityLabel("Wyjaśnienie")
        .popover(isPresented: $isShown, arrowEdge: .trailing) {
            Text(text)
                .font(.callout)
                .frame(width: 280, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        }
    }
}
