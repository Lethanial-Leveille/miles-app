import SwiftUI

// The small label above a group of rows, or inside a card: Inter 12 semibold, uppercase,
// tracked 0.08em, muted (or cyan inside an approval card).
struct SectionLabel: View {
    let title: String
    var tint: Color = Theme.textMuted
    // The screens from before direction D lay the label out themselves through this
    private let legacyPadding: Bool

    init(_ title: String, tint: Color = Theme.textMuted) {
        self.title = title
        self.tint = tint
        self.legacyPadding = false
    }

    // The older call form, with the spacing those screens were laid out around
    init(title: String) {
        self.title = title
        self.legacyPadding = true
    }

    var body: some View {
        if legacyPadding {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 6)
        } else {
            label
        }
    }

    private var label: some View {
        Text(title)
            .textCase(.uppercase)
            .novaLabel()
            .foregroundStyle(tint)
            .accessibilityAddTraits(.isHeader)
    }
}
