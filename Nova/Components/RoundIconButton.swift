import SwiftUI

// The 44 point round button in headers: Today, Menu, Back. The symbol keeps its size at every
// text size because the circle does; a long press shows it large for anyone who needs that.
struct RoundIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    init(_ systemName: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.systemName = systemName
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .resizable()
                .scaledToFit()
                .fontWeight(.regular)
                .frame(width: Theme.Size.iconSymbol, height: Theme.Size.iconSymbol)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: Theme.Size.iconButton, height: Theme.Size.iconButton)
                .background(Theme.surface, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Label(accessibilityLabel, systemImage: systemName)
        }
    }
}
