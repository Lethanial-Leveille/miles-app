import SwiftUI

// The app's button: a full pill. Primary is the cyan fill with dark text (Approve is always
// this, never green); secondary is a hairline outline. Large is the one big action on a screen.
struct PillButton: View {
    enum Kind { case primary, secondary }
    enum Size { case regular, large }

    let title: String
    var kind: Kind = .primary
    var size: Size = .regular
    var fillsWidth: Bool = true
    let action: () -> Void

    init(_ title: String, kind: Kind = .primary, size: Size = .regular,
         fillsWidth: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.size = size
        self.fillsWidth = fillsWidth
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .frame(minWidth: Theme.Size.minTouch, maxWidth: fillsWidth ? .infinity : nil)
        }
        .buttonStyle(PillButtonStyle(kind: kind, size: size))
    }
}

// The same look for a button with its own label
struct PillButtonStyle: ButtonStyle {
    var kind: PillButton.Kind = .primary
    var size: PillButton.Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, size: size)
    }

    // A view of its own so it can read the environment
    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: PillButton.Kind
        let size: PillButton.Size

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .novaText(size == .large ? Theme.TypeSize.buttonLarge : Theme.TypeSize.button,
                          weight: kind == .primary ? .semibold : .regular)
                .foregroundStyle(kind == .primary ? Theme.onAccent : Theme.textPrimary)
                .padding(.horizontal, Theme.Pill.horizontalPadding)
                .padding(.vertical, Theme.Pill.verticalPadding)
                .frame(minHeight: size == .large ? Theme.Size.buttonLarge : Theme.Size.button)
                .background {
                    if kind == .primary {
                        Capsule().fill(Theme.accent)
                    } else {
                        Capsule().strokeBorder(Theme.border, lineWidth: Theme.Size.hairline)
                    }
                }
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? Theme.Pill.pressedOpacity : 1)
                                   : Theme.Pill.disabledOpacity)
                .scaleEffect(configuration.isPressed && !reduceMotion ? Theme.Pill.pressedScale : 1)
                .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.press,
                           value: configuration.isPressed)
        }
    }
}
