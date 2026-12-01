import SwiftUI
import UIKit

// A task's or a reply's link. Web links open with UIApplication.open, which hands Apple
// Podcasts, YouTube and YouVersion (bible.com, a universal link) to their apps when installed,
// and Safari opens them otherwise. An app link (ibooks://, kindle://,
// libby://) is a button only when that app is installed; otherwise the label is plain text.
struct TaskLinkButton: View {
    let link: TaskLink

    // Swapped by the debug UI test fake so a tap is recorded, not followed
    static var open: (URL) -> Void = { UIApplication.shared.open($0) }

    var body: some View {
        switch link.presentation(canOpen: { UIApplication.shared.canOpenURL($0) }) {
        case .button(let url):
            Button {
                TaskLinkButton.open(url)
            } label: {
                HStack(spacing: 4) {
                    // Reading opens a book glyph (an app, or a YouVersion chapter); a show plays
                    Image(systemName: link.kind == "app" || link.kind == "youversion" ? "book" : "play.circle")
                        .fontWeight(Theme.Icon.weight)
                        .accessibilityHidden(true)
                    // One line until the accessibility sizes, where a long label wraps instead
                    Text(link.label)
                        .lineLimit(wraps ? nil : 1)
                        .minimumScaleFactor(wraps ? 1 : Theme.Pill.titleMinScale)
                        .multilineTextAlignment(.leading)
                }
                .novaText(Theme.TypeSize.caption, weight: .medium)
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                // A capsule on one line; a rounded card once the label wraps
                .overlay {
                    if wraps {
                        RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous)
                            .stroke(Theme.border, lineWidth: Theme.Size.hairline)
                    } else {
                        Capsule().stroke(Theme.border, lineWidth: Theme.Size.hairline)
                    }
                }
                // The button is 44pt tall with room around the capsule, so a thumb near it
                // reaches it and never the title above
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(link.label)
        case .plainText:
            Text(link.label)
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
                .lineLimit(wraps ? nil : 1)
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    private var wraps: Bool { typeSize.isAccessibilitySize }
}
