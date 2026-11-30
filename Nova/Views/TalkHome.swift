import SwiftUI

// The Talk side of the home shell (Main2, Flow2). The whole area below the header is one target
// (T9): a tap moves the conversation along (TalkRules) and a long press stops everything (T5).
// The bar itself is not drawn here: this view leaves its slot, and HomeShell's one BarLayer draws
// the bar there, so the same bar can travel to Chat.
struct TalkHome: View {
    @ObservedObject var session: TalkSession
    @ObservedObject var chat: ChatService

    @Environment(\.openURL) private var openURL
    // The Talk area's height, which places the bar
    @State private var height: CGFloat = 0

    private var barTop: CGFloat { max(Theme.Space.gap, height * Theme.Talk.barHeightFraction) }

    #if DEBUG
    // How often Talk's own view has redrawn, for the UI test that the level reaches the bar alone
    static var bodyCount = 0
    #endif

    var body: some View {
        #if DEBUG
        let _ = Self.bodyCount += 1
        #endif
        VStack(spacing: 0) {
            // The bar holds one place in every state; only the words under it change
            Color.clear.frame(height: barTop)

            VStack(spacing: Theme.Talk.barToText) {
                // The bar's slot: the full LightBar frame, glow and reflection included
                Color.clear
                    .frame(width: Theme.Bar.glowWidth, height: LightBar.frameHeight)
                    .barSlot(.talk)

                words
                    // VoiceOver hears the words as one button that does what a tap does
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(accessibilityHint)
                    .accessibilityAction { session.tap() }
                    .accessibilityAction(named: "Stop") { session.longPress() }
            }
            .padding(.horizontal, Theme.Talk.sideInset)

            Spacer(minLength: Theme.Space.gap)

            if let note = session.note {
                noteLine(note)
                    .padding(.horizontal, Theme.Space.margin)
                    .padding(.bottom, Theme.Space.gap)
                    .transition(.opacity)
            }

            if let hint {
                Text(hint)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Theme.Space.margin)
                    .padding(.bottom, Theme.Talk.hintBottom)
            }

            // Kept for the pinned "Needs your tap" card, which piece 4 brings
            Color.clear.frame(height: Theme.Talk.pinnedReserve)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        // The whole area below the header is the target, not only the bar (T9)
        .contentShape(Rectangle())
        .onTapGesture { session.tap() }
        .onLongPressGesture(minimumDuration: Theme.Talk.longPress) { session.longPress() }
        .animation(Theme.Motion.standard, value: session.note)
    }

    // MARK: Words

    private var words: some View {
        VStack(spacing: 14) {
            if let label {
                Text(label)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
            Text(big)
                .novaDisplay(Theme.TypeSize.talkLine)
                .foregroundStyle(session.phase == .listening ? Theme.textMuted : Theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(Theme.Talk.bigLines)
                // A long sentence keeps its newest words in view while he speaks
                .truncationMode(session.phase == .listening ? .head : .tail)
                // At the largest sizes his words keep their room; the reply line gives way, and
                // the whole reply is in Chat
                .layoutPriority(1)
                .accessibilityIdentifier("talk.big")
                .reportsMessageText(talk: true)
            if let small {
                Text(small)
                    .novaText(Theme.TypeSize.lead, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(Theme.Talk.smallLines)
                    .accessibilityIdentifier("talk.small")
                    .reportsMessageText(talk: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var label: String? {
        switch session.phase {
        case .ready:              return nil
        case .listening:          return "Listening"
        case .thinking, .speaking: return session.said.isEmpty ? nil : "You said"
        }
    }

    private var big: String {
        switch session.phase {
        case .ready:     return Greeting.line()
        case .listening:
            if !session.heard.isEmpty { return session.heard }
            // Until the mic is really open, no words are asked for
            return session.micReady ? "Go ahead, \(Greeting.name)." : "One moment"
        case .thinking, .speaking:
            return session.said.isEmpty ? "One moment" : session.said
        }
    }

    private var small: String? {
        switch session.phase {
        case .ready:     return "Tap anywhere to talk"
        case .listening: return nil
        case .thinking:  return chat.stage ?? "Nova is thinking"
        case .speaking:  return session.reply
        }
    }

    // How to move on from here, under everything
    private var hint: String? {
        switch session.phase {
        case .ready:     return nil
        case .listening: return "Tap when you're done. Hold to stop."
        case .thinking:  return "Tap to talk again. Hold to stop."
        case .speaking:  return "Tap to cut in. Hold to stop."
        }
    }

    private var accessibilityHint: String {
        switch session.phase {
        case .ready:     return "Starts listening"
        case .listening: return "Sends what you said"
        case .thinking:  return "Listens again"
        case .speaking:  return "Stops Nova and listens"
        }
    }

    // MARK: Notes

    private func noteLine(_ note: TalkNote) -> some View {
        VStack(spacing: Theme.Space.gap) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if note.isWarning {
                    Image(systemName: Theme.warningSymbol)
                        .fontWeight(Theme.Icon.weight)
                        .accessibilityHidden(true)
                }
                Text(note.text)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("talk.note")
            }
            .novaCaption()
            .foregroundStyle(note.isWarning ? Theme.textPrimary : Theme.textSecondary)

            if note.opensSettings {
                PillButton("Open Settings", kind: .secondary, fillsWidth: false) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
