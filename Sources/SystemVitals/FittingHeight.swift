import SwiftUI

/// Keeps the panel on the screen. First the flexible part (the app list) shrinks; when even that is not
/// enough, the whole panel scrolls instead of losing its top and bottom.
struct FittingPanel<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        FittingHeight(maxHeight: maxHeight, mayOverflow: false) {
            ScrollView {
                FittingHeight(maxHeight: maxHeight, mayOverflow: true) { content }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// As tall as its one subview wants, up to `maxHeight`; with `mayOverflow` never below what it needs.
private struct FittingHeight: Layout {
    let maxHeight: CGFloat
    let mayOverflow: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let ideal = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        var height = min(ideal.height, maxHeight)
        if mayOverflow {
            height = max(height, view.sizeThatFits(ProposedViewSize(width: proposal.width, height: 0)).height)
        }
        return CGSize(width: proposal.width ?? ideal.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
