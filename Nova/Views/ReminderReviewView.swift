import SwiftUI

// Batch2: the reminder texts waiting on his tap, read only, checked together. It has no route of
// its own: it is the pending `imessage` approvals, nothing else, never an Evallo change.
//
// Decision 6.1 and contract 7.2. Each draft has Skip. One "Send all N" sends exactly the drafts
// shown and not decided at that moment, one at a time in list order; a failure or an expiry on
// one does not stop the rest. Each draft shows its own result, the button then reads the summary
// ("2 sent, 1 expired"), and anything still waiting stays actionable. The success haptic is only
// for a Send all where every draft went. All of it goes through the shared ApprovalEngine.
struct ReminderReviewView: View {
    @EnvironmentObject private var engine: ApprovalEngine

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    content
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await engine.refresh() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Reminder drafts", padded: false) }
            .novaMessageBar { footer }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            engine.holdSettled(true)
            engine.clearReport()
            await engine.refresh()
        }
        .onDisappear { engine.holdSettled(false) }
    }

    // The drafts: waiting texts, and those he has just decided, which keep their result in place
    // until he leaves
    private var drafts: [Approval] { engine.waiting.filter(\.isText) }

    private func isActionable(_ a: Approval) -> Bool {
        switch engine.state(a.id) {
        case .idle, .rejected: return true
        case .sending, .checking, .settled, .unsure: return false
        }
    }

    @ViewBuilder
    private var content: some View {
        if engine.pending.isFirstLoad {
            Card { PlaceholderMenuRow() }
        } else if let failure = engine.pending.failure {
            SectionFailure(message: "Could not load your drafts. \(failure)") {
                Task { await engine.retry() }
            }
        } else if drafts.isEmpty {
            Text("No reminders waiting on you.")
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
                .padding(.vertical, Theme.Space.gap)
        } else {
            let waiting = drafts.filter(isActionable).count
            Text(subtitle(waiting))
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
                .accessibilityIdentifier("review.subtitle")
            ForEach(drafts) { draft in
                DraftRow(draft: draft, canSkip: isActionable(draft))
                    .transition(.opacity)
            }
            if engine.pending.refreshFailed {
                NoticeLine(text: "Could not refresh")
            }
        }
    }

    private func subtitle(_ waiting: Int) -> String {
        let noun = drafts.count == 1 ? "reminder" : "reminders"
        return "\(drafts.count) \(noun). Check them, then send."
    }

    // MARK: Footer

    // Send all N, then the summary. The line under it is the soonest real expiry.
    private var footer: some View {
        let actionable = drafts.filter(isActionable)
        return VStack(spacing: Theme.Space.buttonGap) {
            if engine.sendAllRunning {
                PillButton("Sending", size: .large) {}
                    .disabled(true)
            } else if let report = engine.report {
                Text(report.summary)
                    .novaText(Theme.TypeSize.buttonLarge, weight: .semibold)
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.buttonLarge)
                    .accessibilityIdentifier("review.summary")
                if !actionable.isEmpty {
                    PillButton("Send the rest, \(actionable.count)", kind: .secondary) {
                        Task { await engine.sendAll(drafts) }
                    }
                }
            } else if !actionable.isEmpty {
                PillButton("Send all \(actionable.count)", size: .large) {
                    Task { await engine.sendAll(drafts) }
                }
            }
            if let expires = ApprovalLogic.expiresIn(actionable.compactMap(\.expiresDate), now: Date()) {
                Text("Sends from your Mac. \(expires).")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .animation(Theme.Motion.quick, value: engine.report)
        .animation(Theme.Motion.quick, value: engine.sendAllRunning)
    }
}

// One draft: whose chat and when it stops being sendable, Skip, the words as they will arrive
// (read only), and its own result once it was sent or decided.
private struct DraftRow: View {
    let draft: Approval
    let canSkip: Bool

    @EnvironmentObject private var engine: ApprovalEngine
    private var state: ApprovalLogic.CardState { engine.state(draft.id) }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                HStack(alignment: .top, spacing: Theme.Space.gap) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(draft.chatName ?? "A chat")
                            .novaText(Theme.TypeSize.body, weight: .medium)
                            .foregroundStyle(Theme.textPrimary)
                        Text(caption)
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if canSkip {
                        Button {
                            Task { await engine.decide(draft, .skip) }
                        } label: {
                            Text("Skip")
                                .novaText(Theme.TypeSize.control)
                                .foregroundStyle(Theme.textMuted)
                                .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Skip \(draft.chatName ?? "this draft")")
                    }
                }
                ForEach(Array(draft.messages.enumerated()), id: \.offset) { _, part in
                    Text(part)
                        .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                        .foregroundStyle(Theme.textPrimary)
                        .textSelection(.enabled)
                        .lineLimit(Theme.Decision.draftLines)
                        .padding(.horizontal, Theme.Space.gap)
                        .padding(.vertical, Theme.Space.buttonGap)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.background,
                                    in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous)
                                .strokeBorder(Theme.border, lineWidth: Theme.Size.hairline)
                        }
                }
                result
            }
        }
        .accessibilityIdentifier("review.draft.\(draft.id)")
    }

    // Who it goes to, and when it stops being sendable
    private var caption: String {
        // The chat is the row's title; the time is when it stops being sendable
        guard let expires = draft.expiresDate else { return "Waiting on you" }
        return "Expires \(expires.formatted(date: .omitted, time: .shortened))"
    }

    // Its own result: Sending, Checking, Sent, Expired, or why it failed. A draft that did not go
    // can be sent again from here.
    @ViewBuilder
    private var result: some View {
        switch state {
        case .idle:
            EmptyView()
        case .sending(let decision):
            StatusLine(text: ApprovalLogic.inFlightLine(decision), id: draft.id)
        case .checking:
            StatusLine(text: ApprovalLogic.checkingLine, id: draft.id)
        case .settled(let settled):
            StatusLine(text: line(settled), mark: ApprovalLogic.isWarning(settled.kind) ? .warning : .tick, id: draft.id)
        case .rejected(let message):
            VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                NoticeLine(text: ApprovalLogic.isExpiry(message) ? "Expired. \(message)" : "Failed. \(message)")
                    .accessibilityIdentifier("approval.status.\(draft.id)")
                if !ApprovalLogic.isExpiry(message) {
                    PillButton("Send again", kind: .secondary, fillsWidth: false) {
                        Task { await engine.decide(draft, .approve) }
                    }
                }
            }
        case .unsure:
            NoticeLine(text: ApprovalLogic.unsureLine)
                .accessibilityIdentifier("approval.status.\(draft.id)")
        }
    }

    private func line(_ settled: ApprovalLogic.Settled) -> String {
        // Until the Mac reports back, "sent" means handed to the Mac, which sends it
        settled.kind == .approved && settled.line.hasPrefix("Approved.")
            ? "Sent. Your Mac will deliver it." : settled.line
    }
}
