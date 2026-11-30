import SwiftUI

// Night2: one session as a conversation, drawn like Chat (Nova's lines with their small lit marks,
// his replies as raised bubbles) under a glass header with Close. For the nightly review a live
// progress bar sits under the header: done over all of today's task rows, the same rows Today
// shows (contract 7.8). While it is open he can reply or close it; once it is closed or missed it
// is read only, with the summary on top of the thread.
//
// "Tomorrow's must dos" and Confirm plan are hidden: the Pi has no structured plan route, so the
// plan stays in the conversation (gap 5.6). Close is the existing close and summarize.
struct SessionView: View {
    @StateObject private var service: SessionService
    @EnvironmentObject private var tasks: TasksTabState
    @State private var inputText = ""
    @State private var confirmingClose = false
    @FocusState private var typing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(sessionID: Int) {
        _service = StateObject(wrappedValue: SessionService(sessionID: sessionID))
    }

    private var isNightly: Bool { service.session?.type == "nightly_review" }

    // Counted from the tasks store, so a finish or an untick made anywhere in the app changes it
    private var progress: NightProgress {
        NightProgress.state(overview: tasks.overview, loadError: tasks.loadError, heading: tasks.heading)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            threadView
                .novaScrollEdgeFade()
                .novaHeaderBar { header }
                .novaMessageBar { bottomBar }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await service.load() }
        // Every load of today's tasks: when the review opens, when the app comes back, after each
        // reply (Nova may have finished something), and when the Pi's day turns over
        .task(id: isNightly) {
            guard isNightly else { return }
            await tasks.load()
        }
        .task(id: isNightly) {
            guard isNightly else { return }
            await reloadAtEachNewDay()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, isNightly { Task { await tasks.load() } }
        }
        .onChange(of: service.turnCount) { _, _ in
            if isNightly { Task { await tasks.load() } }
        }
        .confirmationDialog("Close this session?", isPresented: $confirmingClose, titleVisibility: .visible) {
            Button("Close and summarize") {
                Task { await service.close() }
            }
            Button("Keep it open", role: .cancel) {}
        } message: {
            Text("Nova writes a summary and the session becomes read only.")
        }
    }

    // The Pi's day starts at 4am. A review left open past it reads the new day's rows.
    private func reloadAtEachNewDay() async {
        while !Task.isCancelled {
            let next = NightProgress.nextDayStart(after: Date())
            let wait = max(next.timeIntervalSinceNow, 1)
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            await tasks.load()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            ScreenHeader(title: service.session?.typeTitle ?? "Session", padded: false) {
                if service.isOpen {
                    PillButton(service.isClosing ? "Closing" : "Close", kind: .secondary, fillsWidth: false) {
                        confirmingClose = true
                    }
                    .disabled(service.isClosing || service.isResponding)
                    .accessibilityIdentifier("session.close")
                }
            }
            if isNightly {
                NightProgressView(state: progress, refreshFailed: tasks.refreshFailed) {
                    Task { await tasks.retry() }
                }
                .padding(.horizontal, Theme.Space.cardPadding / 2)
                .padding(.top, Theme.Space.buttonGap - 2)
            }
        }
    }

    // MARK: Thread

    private var threadView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.Chat.rowSpacing) {
                    if let session = service.session {
                        purpose(session)
                        if !session.isOpen || service.refusedAsClosed {
                            summaryCard(session)
                        }
                    }

                    let messages = service.messages
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        if ChatTimestamp.startsGroup(message, after: index > 0 ? messages[index - 1] : nil) {
                            ChatTimestamp(date: message.timestamp)
                        }
                        ChatMessageRow(message: message)
                            .id(message.id)
                    }

                    if service.isTyping {
                        ChatWorkingRow(startedAt: service.turnStartedAt ?? Date(), stage: service.stage)
                            .id("typing")
                    }

                    if service.isLoading {
                        // First load of this session: the shape of Nova's first line
                        VStack(alignment: .leading, spacing: 10) {
                            PlaceholderBar(width: 240)
                            PlaceholderBar(width: 170)
                        }
                        .padding(.leading, Theme.Chat.textLeading - Theme.Chat.sideInset)
                    }

                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, Theme.Chat.sideInset)
            }
            .scrollDismissesKeyboard(.interactively)
            .onTapGesture { typing = false }
            .onChange(of: service.messages.count) { follow(proxy) }
            .onChange(of: service.isTyping) { follow(proxy) }
            .onChange(of: service.messages.last?.text) { proxy.scrollTo("bottom") }
        }
    }

    private func follow(_ proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo("bottom")
        } else {
            withAnimation(Theme.Motion.quick) { proxy.scrollTo("bottom") }
        }
    }

    // What the session is for, and the day it covers
    private func purpose(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title = session.title {
                Text(title)
                    .novaText(Theme.TypeSize.body, weight: .medium)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text(session.purpose)
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
            if let day = session.forDay {
                Text(SessionTime.dayText(day))
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // What the close wrote, kept at the top where a read only session starts
    private func summaryCard(_ session: Session) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(session.status == "missed" ? "Missed" : "Summary")
                    Spacer(minLength: Theme.Space.gap)
                    if let closed = session.closed {
                        Text(SessionTime.momentText(closed))
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }
                }
                if let summary = session.summary, !summary.isEmpty {
                    MarkdownText(source: summary)
                        .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.accent)
                } else {
                    Text(session.status == "missed" ? "Nothing was said in this one." : "No summary was written.")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
    }

    // MARK: Bottom bar

    private var readOnlyLabel: String {
        service.session?.status == "missed" ? "Missed. Read only." : "Closed. Read only."
    }

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: Theme.Space.gap) {
            if let error = service.errorMessage {
                NoticeLine(text: error)
            }
            if service.isOpen {
                if trimmedInput.unicodeScalars.count > SessionService.maxLength {
                    NoticeLine(text: "\(trimmedInput.unicodeScalars.count) of \(SessionService.maxLength) characters")
                }
                inputBar
            } else if !service.isLoading {
                Text(readOnlyLabel)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch)
            }
        }
    }

    private var trimmedInput: String {
        inputText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSend: Bool {
        service.isOpen && !service.isResponding && !service.isClosing
            && !trimmedInput.isEmpty && trimmedInput.unicodeScalars.count <= SessionService.maxLength
    }

    private var inputBar: some View {
        NovaGlassGroup {
            GlassInputBar {
                TextField("", text: $inputText,
                          prompt: Text("Reply to Nova").foregroundStyle(Theme.textMuted),
                          axis: .vertical)
                    .lineLimit(1...5)
                    .focused($typing)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                    .tint(Theme.accent)
                    .accessibilityIdentifier("session.field")
                    // Same return key rule as the main chat: one newline typed at the end sends
                    .onChange(of: inputText) { oldValue, newValue in
                        guard newValue.count == oldValue.count + 1, newValue.hasSuffix("\n") else { return }
                        inputText = String(newValue.dropLast())
                        sendMessage()
                    }

                RoundIconButton(.send, accessibilityLabel: "Send", style: .prominent, action: sendMessage)
                    .opacity(canSend ? 1 : Theme.Chat.sendDisabledOpacity)
                    .disabled(!canSend)
            }
        }
    }

    private func sendMessage() {
        guard canSend else { return }
        let text = trimmedInput
        inputText = ""
        Task { await service.send(text: text) }
    }
}

// The live progress bar of the nightly review: "Today" on the left, "3 of 4 done" on the right,
// and a 6 point bar with a cyan fill and glow under them. With nothing to count the bar is
// hidden and the line says so; a failed read says it in words with the warning symbol and Try
// again. The bar itself is one accessibility element that reads the count.
struct NightProgressView: View {
    let state: NightProgress
    // A refresh failed over numbers that are still on screen
    var refreshFailed = false
    var retry: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch state {
            case .loading:
                labelRow(right: nil)
                PlaceholderBar(width: nil)
            case .failed:
                labelRow(right: nil)
                NoticeLine(text: NightProgress.failedLine)
                PillButton("Try again", kind: .secondary, fillsWidth: false, action: retry)
            case .noTasks:
                labelRow(right: state.line)
                if refreshFailed {
                    NoticeLine(text: "Could not refresh")
                }
            case .counted:
                labelRow(right: state.line)
                bar
                if refreshFailed {
                    NoticeLine(text: "Could not refresh")
                }
            }
        }
        .animation(reduceMotion ? nil : Theme.Motion.standard, value: state)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("night.progress")
    }

    private func labelRow(right: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.gap) {
            Text("Today")
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: Theme.Space.gap)
            if let right {
                Text(right)
                    .novaCaption()
                    .foregroundStyle(state == .noTasks ? Theme.textMuted : Theme.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("night.progress.line")
            }
        }
    }

    private var bar: some View {
        Capsule()
            .fill(Theme.surfaceRaised)
            .frame(height: Theme.Night.barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: max(proxy.size.width * state.fraction, state.fraction > 0 ? Theme.Night.barHeight : 0))
                        .shadow(color: Theme.accent.opacity(Theme.Night.glowOpacity), radius: Theme.Night.glowRadius)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.spoken)
            .accessibilityIdentifier("night.progress.bar")
    }
}
