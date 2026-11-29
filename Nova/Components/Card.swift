import SwiftUI

// A group of rows or a block of content on the surface colour
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Space.cardPadding
    @ViewBuilder var content: () -> Content

    init(padding: CGFloat = Theme.Space.cardPadding, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

// Something waiting on his tap: the dark teal card with the cyan hairline and a cyan label
struct ApprovalCard<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    init(label: String, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel(label, tint: Theme.accent)
            content()
        }
        .padding(Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.approvalBackground,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Theme.approvalBorder, lineWidth: Theme.Size.hairline)
        }
    }
}
