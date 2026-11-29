import SwiftUI

// The Talk side of the home shell, for now: the light bar at rest, the greeting, and the line
// "Tap anywhere to talk". Until piece 3 wires the real Talk here, a tap anywhere on it opens the
// existing Talk Mode, which carries the mic and the voice, exactly as the waveform button in
// Chat used to. This view itself never starts the microphone or a TalkSession (rule T1: nothing
// ever listens on its own).
struct TalkHome: View {
    // False while Chat is showing; the bar stops its loop then, since nobody can see it
    var isVisible: Bool
    // Nova is still answering a message, so a second turn cannot start yet
    var isBusy: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 44) {
                LightBar(state: isVisible ? .ready : .asleep)

                VStack(spacing: 14) {
                    Text(Greeting.line())
                        .novaDisplay(Theme.TypeSize.talkLine)
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(isBusy ? "Nova is still answering" : "Tap anywhere to talk")
                        .novaText(Theme.TypeSize.lead, lineHeight: Theme.LineHeight.card)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 28)
            // The whole area below the header is the target, not only the bar
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel("\(Greeting.line()). Tap anywhere to talk")
        .accessibilityHint("Opens Talk Mode")
    }
}
