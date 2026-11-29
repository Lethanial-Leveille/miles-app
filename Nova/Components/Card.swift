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

// Something waiting on his tap: the dark teal card with the cyan hairline and a cyan label.
// Always solid, never glass, in a list or pinned above the message bar (see
// novaMessageBar(pinned:) for the pinned layout). Its two buttons, if given, sit side by side and
// stack once they no longer fit.
struct ApprovalCard<Content: View, Actions: View>: View {
    let label: String
    // Pinned above the message bar on Talk or Chat. Same solid surface; the layout around it
    // keeps the scroll area above it.
    var pinned: Bool = false
    @ViewBuilder var content: () -> Content
    @ViewBuilder var actions: () -> Actions

    init(label: String, pinned: Bool = false, @ViewBuilder content: @escaping () -> Content,
         @ViewBuilder actions: @escaping () -> Actions) {
        self.label = label
        self.pinned = pinned
        self.content = content
        self.actions = actions
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel(label, tint: Theme.accent)
            content()
            actions()
        }
        .padding(Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.approvalBackground, in: shape)
        .overlay {
            shape.strokeBorder(Theme.approvalBorder, lineWidth: Theme.Size.hairline)
        }
    }
}

extension ApprovalCard where Actions == EmptyView {
    init(label: String, pinned: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.init(label: label, pinned: pinned, content: content) { EmptyView() }
    }
}

extension ApprovalCard where Actions == PillButtonPair<PillButton, PillButton> {
    // The usual pair: a primary action (Approve) and a secondary one (Skip)
    init(label: String, pinned: Bool = false, primary: String, secondary: String,
         onPrimary: @escaping () -> Void, onSecondary: @escaping () -> Void,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(label: label, pinned: pinned, content: content) {
            PillButtonPair {
                PillButton(primary, action: onPrimary)
            } second: {
                PillButton(secondary, kind: .secondary, action: onSecondary)
            }
        }
    }
}
