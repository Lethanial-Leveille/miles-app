import SwiftUI

// The Chat side of the home shell. HomeShell owns the ChatService, so Talk Mode talks into the
// same conversation, and keeps this view mounted when Talk is showing, so the scroll position and
// a half written message survive any number of switches. The shell's glass header sits above it;
// the conversation scrolls under that header and fades out before it.
struct ChatView: View {
    @ObservedObject var service: ChatService
    // False while Talk is showing. Chat's mic only works while Chat is the visible side.
    var isVisible: Bool = true
    @StateObject private var speech  = SpeechService()
    @AppStorage("autoSendOnStop") private var autoSend = false

    @State private var inputText = ""
    // Set when covering Chat stops the mic, so the stop is not taken for his own and never
    // auto sends; the words stay in the field as a draft. Consumed by the next stop.
    @State private var stoppedByCover = false
    @FocusState private var typing: Bool

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(service.messages) { message in
                                ThreadMessage(message: message)
                                    .id(message.id)
                            }

                            if service.isTyping {
                                NovaTypingIndicator(startedAt: service.turnStartedAt ?? Date(), stage: service.stage)
                                    .id("typing")
                            }

                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(.top, 12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // Return sends rather than closing the keyboard, so a tap on the conversation
                    // is the quick way to put it away and get the tab bar back
                    .onTapGesture { typing = false }
                    .onChange(of: service.messages.count) {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom") }
                    }
                    .onChange(of: service.isTyping) {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("bottom") }
                    }
                    // A streaming reply grows in place without changing the count, so follow its text.
                    // No animation: one per token would queue up and lag behind the words.
                    .onChange(of: service.messages.last?.text) {
                        proxy.scrollTo("bottom")
                    }
                    // Content passes under the glass header and fades out before it
                    .novaScrollEdgeFade()
                    #if DEBUG
                    // -novaChatScrollTo 6 holds the thread with that message at the top edge,
                    // so a screenshot can show one passing under the header
                    .onChange(of: service.messages.count) { _, count in
                        guard let index = DebugLaunch.chatScrollIndex, count > index else { return }
                        Task {
                            try? await Task.sleep(for: .milliseconds(400))
                            proxy.scrollTo(service.messages[index].id, anchor: .top)
                        }
                    }
                    #endif
                }

                if service.connection == .offline {
                    offlineLine
                }

                if let error = service.errorMessage {
                    Text(error)
                        .novaFont(12, design: .monospaced)
                        .foregroundColor(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }

                if speech.permissionDenied {
                    Text("Microphone or speech recognition permission denied. Enable in Settings.")
                        .novaFont(11, design: .monospaced)
                        .foregroundColor(Theme.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }

                inputBar
            }
        }
        .task {
            await service.checkConnection()
            await service.loadRecentConversation()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: service.replyCount)
        // Leaving Chat for Talk puts the keyboard and the mic away; the draft stays
        .onChange(of: isVisible) { _, visible in
            guard !visible else { return }
            typing = false
            if speech.isRecording {
                stoppedByCover = true
                speech.stopRecording()
            }
        }
        // Keep inputText in sync with the live speech transcript
        .onChange(of: speech.transcript) { _, newValue in
            inputText = newValue
        }
        // If auto-send is on, send the moment recording stops
        .onChange(of: speech.isRecording) { _, nowRecording in
            if !nowRecording && stoppedByCover {
                stoppedByCover = false
                return
            }
            if !nowRecording && autoSend && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sendMessage()
            }
        }
    }

    // MARK: Connection

    // The old header's online and offline light is gone with the header. Offline is the only
    // state that needs saying, in words with the warning symbol, and tapping it checks again.
    private var offlineLine: some View {
        Button {
            Task { await service.checkConnection() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: Theme.warningSymbol)
                    .fontWeight(Theme.Icon.weight)
                    .accessibilityHidden(true)
                Text("Cannot reach Nova. Tap to try again.")
                    .multilineTextAlignment(.leading)
            }
            .novaCaption()
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch, alignment: .leading)
            .padding(.horizontal, Theme.Space.margin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

    // MARK: Input bar

    private var canSend: Bool {
        !service.isResponding && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            // Only while typing: puts the keyboard away without sending
            if typing {
                Button {
                    typing = false
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .novaFont(14, weight: .medium)
                        .foregroundColor(Theme.textMuted)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Theme.textMuted.opacity(0.4), lineWidth: 1))
                }
                .accessibilityLabel("Hide keyboard")
                .transition(.opacity)
            }

            // Mic button — left of the text field
            Button {
                Task { await speech.toggleRecording() }
            } label: {
                // A ring that lights cyan while recording: recording is listening
                Image(systemName: speech.isRecording ? "mic.fill" : "mic")
                    .novaFont(15, weight: .medium)
                    .foregroundColor(speech.isRecording ? Theme.listening : Theme.textMuted)
                    .frame(width: 38, height: 38)
                    .overlay(
                        Circle().stroke(
                            speech.isRecording ? Theme.listening : Theme.textMuted.opacity(0.4),
                            lineWidth: speech.isRecording ? 1.5 : 1
                        )
                    )
                    .shadow(color: speech.isRecording ? Theme.accentGlow : .clear, radius: 10)
                    .animation(.easeInOut(duration: 0.25), value: speech.isRecording)
            }

            TextField("", text: $inputText, prompt: Text("Message Nova").foregroundColor(Theme.textMuted), axis: .vertical)
                .lineLimit(1...5)
                .focused($typing)
                .novaFont(15)
                .foregroundColor(Theme.textPrimary)
                .tint(Theme.accent)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Theme.surface)
                // Half the one line height, so it is a pill on one line and rounds off when it grows
                .clipShape(RoundedRectangle(cornerRadius: 19))
                .overlay(
                    RoundedRectangle(cornerRadius: 19)
                        .stroke(
                            speech.isRecording ? Theme.listening.opacity(0.6) : Theme.textMuted.opacity(0.25),
                            lineWidth: 1
                        )
                )
                .animation(.easeInOut(duration: 0.25), value: speech.isRecording)
                // onSubmit also fired when the field lost focus, so switching tabs sent a half
                // written message. In a vertical field the return key types a newline instead,
                // and exactly one newline typed at the end is the return key and nothing else:
                // a tab switch adds no character, and a paste adds more than one.
                .onChange(of: inputText) { oldValue, newValue in
                    guard newValue.count == oldValue.count + 1, newValue.hasSuffix("\n") else { return }
                    inputText = String(newValue.dropLast())
                    sendMessage()
                }

            Button(action: sendMessage) {
                Image(systemName: "arrow.up")
                    .novaFont(14, weight: .bold)
                    .foregroundColor(Theme.onAccent)
                    .frame(width: 38, height: 38)
                    .background(Theme.accent)
                    .clipShape(Circle())
                    .shadow(color: canSend ? Theme.accentGlow : .clear, radius: 6)
                    // Dim when there is nothing to send, so the button says whether it will work
                    .opacity(canSend ? 1 : 0.35)
            }
            .disabled(!canSend)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .animation(.easeOut(duration: 0.2), value: typing)
    }

    // MARK: Actions

    private func sendMessage() {
        // One turn at a time: a calendar change waits for the very next message to be
        // its yes or no, so overlapping sends could answer the wrong question
        guard canSend else { return }
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        if speech.isRecording { speech.stopRecording() }
        inputText = ""
        Task { await service.send(text: text) }
    }
}

