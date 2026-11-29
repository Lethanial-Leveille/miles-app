import SwiftUI

// The 44 point round button in headers: Today, Menu, Back. The symbol keeps its size at every
// text size because the circle does; a long press shows it large for anyone who needs that.
struct RoundIconButton: View {
    enum Style {
        // On the surface colour, inside content
        case matte
        // Floating over content: Today, Menu, Back
        case glass
        // The primary action floating over content, such as Send: cyan tinted glass
        case glassProminent
    }

    let systemName: String
    let accessibilityLabel: String
    var style: Style = .matte
    let action: () -> Void

    init(_ systemName: String, accessibilityLabel: String, style: Style = .matte,
         action: @escaping () -> Void) {
        self.systemName = systemName
        self.accessibilityLabel = accessibilityLabel
        self.style = style
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .resizable()
                .scaledToFit()
                .fontWeight(.regular)
                .frame(width: Theme.Size.iconSymbol, height: Theme.Size.iconSymbol)
                .foregroundStyle(style == .glassProminent ? Theme.onAccent : Theme.textSecondary)
                .frame(width: Theme.Size.iconButton, height: Theme.Size.iconButton)
                .modifier(RoundBackground(style: style))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Label(accessibilityLabel, systemImage: systemName)
        }
    }
}

private struct RoundBackground: ViewModifier {
    let style: RoundIconButton.Style

    func body(content: Content) -> some View {
        switch style {
        case .matte:
            content.background(Theme.surface, in: Circle())
        case .glass:
            content.novaGlass(in: Circle(), matte: Theme.surface, interactive: true)
        case .glassProminent:
            content.novaGlass(in: Circle(), tint: Theme.accent, matte: Theme.accent, interactive: true)
        }
    }
}
