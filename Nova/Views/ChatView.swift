import SwiftUI

// The Chat side of the home shell (Chat2). HomeShell owns the ChatService, so Talk talks into the
// same conversation, and keeps this view mounted when Talk is showing, so the scroll position and
// a half written message survive any number of switches. The conversation scrolls under the
// shell's glass header and this view's glass message bar, and fades out before either.
//
// The mark beside Nova's newest message is the one light bar: this view only publishes where it
// goes (BarSlot.marker) and the visible part of the thread (BarSlot.thread).
struct ChatView: View {
    @ObservedObject var service: ChatService
    @EnvironmentObject private var approvals: ApprovalEngine
    // False while Talk is showing or a screen is pushed over Home. Chat's mic only works while
    // Chat is the visible side.
    var isVisible: Bool = true
    @StateObject private var speech  = SpeechService()
    @AppStorage("autoSendOnStop") private var autoSend = false

    @State private var inputText = ""
    // Set when covering Chat stops the mic, so the stop is not taken for his own and never
    // auto sends; the words stay in the field as a draft. Consumed by the next stop.
    @State private var stoppedByCover = false
    @FocusState private var typing: Bool
    // What was in the box when dictation started, kept in front of the words he dictates
    @State private var dictationPrefix = ""
    // Whether he is reading at the newest message. New messages and streamed words follow the
    // bottom only then, so reading further up (or leaving Chat scrolled up for Talk) keeps its
    // place.
    @State private var atBottom = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Chat.rowSpacing) {
                    rows
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .padding(.horizontal, Theme.Chat.sideInset)
            }
            .scrollDismissesKeyboard(.interactively)
            // Return sends rather than closing the keyboard, so a tap on the conversation is the
            // quick way to put it away
            .onTapGesture { typing = false }
            .onScrollGeometryChange(for: ScrollSpot.self) { geometry in
                ScrollSpot(atBottom: geometry.contentOffset.y + geometry.containerSize.height
                               >= geometry.contentSize.height + geometry.contentInsets.bottom - Theme.Chat.followSlack,
                           contentHeight: geometry.contentSize.height,
                           containerHeight: geometry.containerSize.height)
            } action: { old, new in
                // New content growing under him, or the keyboard changing the view's height, is
                // not him scrolling away: only a move with the same content and the same view can
                // take him off the bottom
                if new.contentHeight != old.contentHeight || new.containerHeight != old.containerHeight {
                    if new.atBottom { atBottom = true }
                } else {
                    atBottom = new.atBottom
                }
            }
            .onChange(of: service.messages.count) { _, _ in follow(proxy, animated: true) }
            .onChange(of: service.isTyping) { _, _ in follow(proxy, animated: true) }
            // A streaming reply grows in place without changing the count, so follow its text.
            // No animation: one per token would queue up and lag behind the words.
            .onChange(of: service.messages.last?.text) { _, _ in follow(proxy, animated: false) }
            // Content passes under the glass header and message bar and fades out before them
            .novaScrollEdgeFade()
            // The visible thread, so a bar whose message has scrolled away rests at its edge
            .background { threadSlot }
            // The newest request waiting on his tap sits above the bar, solid; the thread ends
            // above it
            .novaMessageBar(isPinned: approvals.pinned != nil,
                            pinned: {
                                // The bar's content is hoisted out of this view's own hiding, so
                                // Talk's side must not leave a second card to tap or to read
                                if isVisible {
                                    PinnedApprovalCard(inTalk: false)
                                } else {
                                    // Keeps its room, so the thread and the bar's marker do not
                                    // move, but is not there to read or tap
                                    PinnedApprovalCard(inTalk: false).hidden()
                                }
                            },
                            bar: { messageBar })
            #if DEBUG
            // -novaChatScrollTo 6 holds the thread with that message at the top edge, so a
            // screenshot can show one passing under the header
            .onChange(of: service.messages.count) { _, count in
                guard let index = DebugLaunch.chatScrollIndex, count > index else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    proxy.scrollTo(service.messages[index].id, anchor: .top)
                }
            }
            #endif
        }
        .background(Theme.background)
        .task {
            await service.checkConnection()
            await service.loadRecentConversation()
        }
        // Leaving Chat (for Talk, a pushed screen, or the background) puts the keyboard and the
        // mic away, including a mic still starting; the draft stays
        .onChange(of: isVisible) { _, visible in
            guard !visible else { return }
            typing = false
            if speech.isRecording { stoppedByCover = true }
            if speech.isRecording || speech.isStarting { speech.stopRecording() }
        }
        // Words Talk could not send for him arrive here, unsent
        .onChange(of: service.pendingDraft) { _, _ in takeDraft() }
        .onAppear { takeDraft() }
        // Dictation adds to what is already in the box (a draft from Talk, or his own typing)
        // rather than replacing it
        .onChange(of: speech.transcript) { _, newValue in
            guard speech.isRecording else { return }
            inputText = dictationPrefix.isEmpty ? newValue : dictationPrefix + " " + newValue
        }
        // If auto send is on, send the moment he finishes dictating: never after a cover, never
        // after a recognizer failure, and never when he said nothing (the box may hold a draft
        // he has not sent himself)
        .onChange(of: speech.isRecording) { _, nowRecording in
            if nowRecording {
                dictationPrefix = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                return
            }
            if stoppedByCover {
                stoppedByCover = false
                return
            }
            let said = !speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if autoSend && said && !speech.lastStopFailed {
                sendMessage()
            }
        }
    }

    private static let bottom = "bottom"

    private struct ScrollSpot: Equatable {
        var atBottom: Bool
        var contentHeight: CGFloat
        var containerHeight: CGFloat
    }

    // MARK: Thread

    @ViewBuilder
    private var rows: some View {
        let messages = service.messages
        let working = service.isTyping
        let newestNova = messages.last(where: { $0.role == .nova && !$0.text.isEmpty })?.id

        if messages.isEmpty && !working {
            ChatEmptyRow()
        }
        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
            if ChatTimestamp.startsGroup(message, after: index > 0 ? messages[index - 1] : nil) {
                ChatTimestamp(date: message.timestamp)
            }
            ChatMessageRow(message: message, holdsBar: message.id == newestNova && !working)
                .id(message.id)
        }
        if working {
            ChatWorkingRow(startedAt: service.turnStartedAt ?? Date(), stage: service.stage)
                .id("working")
        }
    }

    // Inside the scroll view's safe area, so it is the part of the thread between the header
    // and the message bar
    private var threadSlot: some View {
        Color.clear.barSlot(.thread)
    }

    // MARK: Message bar

    private var canSend: Bool {
        !service.isResponding && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var messageBar: some View {
        VStack(spacing: Theme.Space.gap) {
            if service.connection == .offline {
                offlineLine
            }
            if let error = service.errorMessage {
                NoticeLine(text: error)
            }
            if speech.permissionDenied {
                VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                    NoticeLine(text: "Microphone or speech recognition is off for Nova.")
                    PillButton("Open Settings", kind: .secondary, fillsWidth: false) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }

            NovaGlassGroup {
                GlassInputBar {
                    // Only while typing: puts the keyboard away without sending
                    if typing {
                        barButton("keyboard.chevron.compact.down", label: "Hide keyboard") { typing = false }
                            .transition(.opacity)
                    }

                    TextField("", text: $inputText,
                              prompt: Text("Message Nova").foregroundStyle(Theme.textMuted),
                              axis: .vertical)
                        .lineLimit(1...5)
                        .focused($typing)
                        .novaText(Theme.TypeSize.body)
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.accent)
                        .accessibilityIdentifier("chat.field")
                        // onSubmit also fired when the field lost focus, so switching sides sent a
                        // half written message. In a vertical field the return key types a newline
                        // instead, and exactly one newline typed at the end is the return key and
                        // nothing else: a switch adds no character, and a paste adds more than one.
                        .onChange(of: inputText) { oldValue, newValue in
                            guard newValue.count == oldValue.count + 1, newValue.hasSuffix("\n") else { return }
                            inputText = String(newValue.dropLast())
                            sendMessage()
                        }

                    // Dictation into the field; lit while it is listening
                    barButton(speech.isRecording ? "mic.fill" : "mic",
                              label: speech.isRecording ? "Stop dictation" : "Dictate",
                              lit: speech.isRecording) {
                        guard isVisible else { return }
                        Task { await speech.toggleRecording() }
                    }

                    RoundIconButton(.send, accessibilityLabel: "Send", style: .prominent, action: sendMessage)
                        .opacity(canSend ? 1 : Theme.Chat.sendDisabledOpacity)
                        .disabled(!canSend)
                }
            }
        }
        .animation(Theme.Motion.quick, value: typing)
    }

    private func barButton(_ symbol: String, label: String, lit: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .fontWeight(Theme.Icon.weight)
                .foregroundStyle(lit ? Theme.accent : Theme.textSecondary)
                .frame(width: Theme.Size.minTouch, height: Theme.Size.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // Offline is the one connection state that needs saying, in words with the warning symbol,
    // and tapping it checks again
    private var offlineLine: some View {
        Button {
            Task { await service.checkConnection() }
        } label: {
            NoticeLine(text: "Cannot reach Nova. Tap to try again.")
                .frame(minHeight: Theme.Size.minTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

    // MARK: Actions

    private func follow(_ proxy: ScrollViewProxy, animated: Bool) {
        guard atBottom else { return }
        if animated && !reduceMotion {
            withAnimation(Theme.Motion.quick) { proxy.scrollTo(Self.bottom) }
        } else {
            proxy.scrollTo(Self.bottom)
        }
    }

    private func takeDraft() {
        guard let words = service.pendingDraft else { return }
        service.pendingDraft = nil
        let current = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        inputText = current.isEmpty ? words : current + "\n" + words
    }

    private func sendMessage() {
        // One turn at a time: a calendar change waits for the very next message to be its yes
        // or no, so overlapping sends could answer the wrong question
        guard canSend else { return }
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        if speech.isRecording { speech.stopRecording() }
        inputText = ""
        Task { await service.send(text: text) }
    }
}
