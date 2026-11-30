import SwiftUI
import UIKit

// A task's or a reply's link. Web links open with UIApplication.open, which hands Apple
// Podcasts and YouTube links to their apps when installed. An app link (ibooks://, kindle://,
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
                    Image(systemName: link.kind == "app" ? "book" : "play.circle")
                        .novaFont(10)
                    Text(link.label)
                        .novaFont(11, weight: .medium, design: .monospaced)
                        .lineLimit(1)
                }
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .overlay(Capsule().stroke(Theme.accent.opacity(0.5), lineWidth: 1))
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
                .novaFont(11, design: .monospaced)
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
        }
    }
}
