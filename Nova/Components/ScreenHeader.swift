import SwiftUI

// The header every pushed screen uses: the round glass back button, then a large Space Grotesk
// title (26), and an optional control on the right. The system navigation bar is hidden
// everywhere, so this is the only back control; the edge swipe still works (see
// NavigationSwipeBack). On a scroll screen, hand it to novaHeaderBar with padded: false, since
// that adds the margins itself.
struct ScreenHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var padded: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    init(title: String, padded: Bool = true, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.padded = padded
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: Theme.Space.gap) {
            RoundIconButton(.back, accessibilityLabel: "Back", style: .glass) { dismiss() }

            Text(title)
                .novaDisplay()
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

            trailing()
        }
        .padding(.horizontal, padded ? Theme.Space.margin : 0)
        .padding(.top, padded ? Theme.Glass.headerTop : 0)
        .padding(.bottom, padded ? Theme.Glass.headerBottom : 0)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, padded: Bool = true) {
        self.init(title: title, padded: padded) { EmptyView() }
    }
}
