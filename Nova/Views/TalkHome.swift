import SwiftUI

// The Talk side of the home shell. The whole area below the header is one target (T9): a tap
// moves the conversation along (TalkRules) and a long press stops everything (T5). The bar is
// not drawn here: this view leaves its slot, and HomeShell's one BarLayer draws the bar there,
// so the same bar can travel to Chat.
//
// The words under the bar (his request, Nov 30): every line fades in and out at one fixed spot
// under the bar, and nothing slides.
// - Ready: the greeting and "Tap anywhere to talk".
// - Listening: his words as they arrive, small and dim; only the newest lines stay in view.
// - Thinking: his words dimmed to a caption. The bar's travelling light says she is working.
// - Speaking: her reply as subtitles, two lines at a time, following her voice and crossfading
//   in place. Never cut with an ellipsis; the whole reply is in Chat. Off in Settings, only the
//   bar shows.
struct TalkHome: View {
    @ObservedObject var session: TalkSession
    @ObservedObject var chat: ChatService
    // "Connected to your Pi" under the greeting, only once the Pi has answered since login (the
    // status read Chat makes when Home comes up, or a turn that went through; gap 5.8). Hidden
    // while unknown, and again the moment a request finds the Pi out of reach.
    private var isConnected: Bool { chat.connection == .online }

    @AppStorage(Self.captionsKey) private var captionsOn = true
    @Environment(\.openURL) private var openURL
    // The Talk area's size, which places the bar and sets the width the words wrap to
    @State private var size: CGSize = .zero

    // Settings binds the same key
    static let captionsKey = "talkCaptions"

    #if DEBUG
    // How often Talk's own view has redrawn, for the UI test that the level reaches the bar alone
    static var bodyCount = 0
    #endif

    private var barTop: CGFloat { Self.barTop(height: size.height) }

    // Where the top of the bar's frame sits in a Talk area this tall. The lock screen places its
    // sleeping bar with the same rule, so the bar does not move when Home takes over.
    static func barTop(height: CGFloat) -> CGFloat {
        max(Theme.Space.gap, height * Theme.Talk.barHeightFraction)
    }
    private var wordsWidth: CGFloat { max(0, size.width - 2 * Theme.Talk.sideInset) }

    var body: some View {
        #if DEBUG
        let _ = Self.bodyCount += 1
        #endif
        VStack(spacing: 0) {
            // The bar holds one place in every state
            Color.clear.frame(height: barTop)
            Color.clear
                .frame(width: Theme.Bar.glowWidth, height: LightBar.frameHeight)
                .barSlot(.talk)
                #if DEBUG
                // Where Talk's bar is on screen, held against where the lock screen's slept
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    UnlockRecorder.shared.talkBarLaidOut(LightBar.barRect(in: frame))
                }
                #endif

            // The one spot every line fades in at, top aligned so nothing moves when a line
            // grows or changes
            ZStack(alignment: .top) {
                words
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.horizontal, Theme.Talk.sideInset)
            .padding(.top, Theme.Talk.barToText)
            .animation(Theme.Motion.talkWords, value: session.phase)

            Spacer(minLength: Theme.Space.gap)

            // Notes and the hint fade in place at the bottom
            ZStack {
                if let note = session.note {
                    noteLine(note).transition(.opacity)
                }
            }
            .padding(.horizontal, Theme.Space.margin)
            .padding(.bottom, Theme.Space.gap)
            .animation(Theme.Motion.talkWords, value: session.note)

            ZStack {
                if let hint {
                    Text(hint)
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.center)
                        .id(hint)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: Theme.Talk.hintHeight)
            .padding(.horizontal, Theme.Space.margin)
            .padding(.bottom, Theme.Talk.hintBottom)
            .animation(Theme.Motion.talkWords, value: hint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // "Needs your tap": drawn over the band above the hint, which is Theme.Talk.pinnedReserve
        // tall, so the card fades in and out where it is and nothing else moves. It is an overlay,
        // not a row of the stack, so it adds no height of its own: the words keep their room and a
        // keyboard squeezing Chat's side cannot overflow Talk. A larger text size grows it upward
        // (and from accessibility sizes it is a label and one button). Its buttons take their own
        // taps; the rest of Talk is still one target.
        .overlay(alignment: .bottom) {
            PinnedApprovalCard(inTalk: true)
                .frame(minHeight: Theme.Talk.pinnedReserve, alignment: .bottom)
                .padding(.horizontal, Theme.Space.margin)
                .padding(.bottom, Theme.Talk.hintHeight + Theme.Talk.hintBottom + Theme.Space.gap)
        }
        // Never animated: a size measured inside someone else's animation (the lock screen's
        // controls fading as Home arrives) would otherwise slide the bar's slot into place
        .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { size = new }
        }
        // The whole area below the header is the target, not only the bar (T9)
        .contentShape(Rectangle())
        .onTapGesture { session.tap() }
        .onLongPressGesture(minimumDuration: Theme.Talk.longPress) { session.longPress() }
    }

    // MARK: Words

    @ViewBuilder
    private var words: some View {
        switch session.phase {
        case .ready:
            VStack(spacing: 14) {
                Text(Greeting.line())
                    .novaDisplay(Theme.TypeSize.talkLine)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .reportsMessageText(talk: true)
                Text("Tap anywhere to talk")
                    .novaText(Theme.TypeSize.lead, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textSecondary)
                    .reportsMessageText(talk: true)
                if isConnected {
                    Text("Connected to your Pi")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.center)
                        .reportsMessageText(talk: true)
                        .transition(.opacity)
                }
            }
            .animation(Theme.Motion.talkWords, value: isConnected)
            .accessibilityElement(children: .combine)
            .talkButton(hint: "Starts listening", session: session)
            .transition(.opacity)

        case .listening:
            TalkLine(text: heardTail, style: .live)
                .accessibilityLabel(session.heard.isEmpty ? "Listening" : session.heard)
                .talkButton(hint: "Sends what you said", session: session)
                .transition(.opacity)

        case .thinking:
            TalkLine(text: session.said, style: .settled, lineLimit: Theme.Talk.settledLines)
                .accessibilityLabel("Nova is working on: \(session.said)")
                .talkButton(hint: "Listens again", session: session)
                .transition(.opacity)

        case .speaking:
            Group {
                if captionsOn {
                    TalkSubtitles(session: session, reply: session.reply, width: wordsWidth)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Nova is speaking")
            .talkButton(hint: "Stops Nova and listens", session: session)
            .transition(.opacity)
        }
    }

    // His newest words, as many lines as fit, never cut mid word or with an ellipsis. Until the
    // mic is really open it says so, so no words are spoken into a mic that is not hearing.
    private var heardTail: String {
        guard !session.heard.isEmpty else { return session.micReady ? "" : "One moment" }
        return TalkCaptions.tail(session.heard, lines: Theme.Talk.liveLines,
                                 width: Double(wordsWidth * Theme.Talk.wrapSafety),
                                 measure: TalkLine.measure(style: .live))
    }

    // How to move on from here, at the bottom
    private var hint: String? {
        switch session.phase {
        case .ready:     return nil
        case .listening: return "Tap when you're done. Hold to stop."
        case .thinking:  return "Tap to talk again. Hold to stop."
        case .speaking:  return "Tap to cut in. Hold to stop."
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

// One group of Talk's words in one of its looks
struct TalkLine: View {
    enum Style {
        // His words while he speaks: small and dim
        case live
        // His words while she works: dimmer, caption size
        case settled
        // Her subtitles
        case subtitle
    }

    let text: String
    let style: Style
    var lineLimit: Int? = nil

    var body: some View {
        Text(text)
            .novaText(Self.size(style), lineHeight: Theme.LineHeight.card)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            // The text's own frame, not the full width it is centred in
            .reportsMessageText(talk: true)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(style == .subtitle ? "talk.caption" : "talk.words")
    }

    private var color: Color {
        switch style {
        case .live:     return Theme.textMuted
        case .settled:  return Theme.textMuted.opacity(Theme.Talk.settledOpacity)
        case .subtitle: return Theme.textSecondary
        }
    }

    static func size(_ style: Style) -> CGFloat {
        style == .settled ? Theme.TypeSize.caption : Theme.TypeSize.lead
    }

    // Measures a line as the view draws it: Inter Regular at this style's size, scaled for the
    // reader's text size the way the view scales it
    static func measure(style: Style) -> (String) -> Double {
        let base = size(style)
        let scaled = UIFontMetrics(forTextStyle: UIFont.TextStyle(novaTextStyle(near: base))).scaledValue(for: base)
        let font = UIFont(name: Theme.FontName.regular, size: scaled) ?? .systemFont(ofSize: scaled)
        return { Double(($0 as NSString).size(withAttributes: [.font: font]).width) }
    }
}

// Her reply as subtitles. Its own view reading her voice's progress on a timer, so Talk itself
// does not redraw while she speaks; each caption crossfades in place.
private struct TalkSubtitles: View {
    let session: TalkSession
    let reply: String
    let width: CGFloat

    var body: some View {
        let captions = TalkCaptions.captions(reply, width: Double(width * Theme.Talk.wrapSafety),
                                             perCaption: Theme.Talk.captionLines,
                                             measure: TalkLine.measure(style: .subtitle))
        TimelineView(.periodic(from: .now, by: Theme.Talk.captionRefresh)) { _ in
            let index = TalkCaptions.index(of: captions, elapsed: session.voiceElapsed,
                                           total: session.voiceTotal,
                                           charactersPerSecond: Theme.Talk.speechRate)
            ZStack(alignment: .top) {
                if index < captions.count {
                    TalkLine(text: captions[index], style: .subtitle)
                        .id(index)
                        .transition(.opacity)
                }
            }
            .animation(Theme.Motion.caption, value: index)
        }
    }
}

private extension View {
    // VoiceOver hears the words as one button that does what a tap does
    func talkButton(hint: String, session: TalkSession) -> some View {
        accessibilityAddTraits(.isButton)
            .accessibilityHint(hint)
            .accessibilityAction { session.tap() }
            .accessibilityAction(named: "Stop") { session.longPress() }
    }
}

private extension UIFont.TextStyle {
    init(_ style: Font.TextStyle) {
        switch style {
        case .largeTitle:  self = .largeTitle
        case .title:       self = .title1
        case .title2:      self = .title2
        case .title3:      self = .title3
        case .headline:    self = .headline
        case .subheadline: self = .subheadline
        case .callout:     self = .callout
        case .footnote:    self = .footnote
        case .caption:     self = .caption1
        case .caption2:    self = .caption2
        default:           self = .body
        }
    }
}
