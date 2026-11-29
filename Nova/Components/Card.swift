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
// Pinned over Talk or Chat it floats, so it sits on glass; in a list it stays matte.
struct ApprovalCard<Content: View>: View {
    let label: String
    var pinned: Bool = false
    @ViewBuilder var content: () -> Content

    init(label: String, pinned: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.pinned = pinned
        self.content = content
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel(label, tint: Theme.accent)
            content()
        }
        .padding(Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(ApprovalSurface(pinned: pinned, shape: shape))
        .overlay {
            shape.strokeBorder(Theme.approvalBorder, lineWidth: Theme.Size.hairline)
        }
    }
}

private struct ApprovalSurface: ViewModifier {
    let pinned: Bool
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if pinned {
            content.novaGlass(in: shape, matte: Theme.approvalBackground)
        } else {
            content.background(Theme.approvalBackground, in: shape)
        }
    }
}
