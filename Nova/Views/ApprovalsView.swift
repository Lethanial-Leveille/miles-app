import Combine
import SwiftUI

// Where a tapped MILES push lands: the approvals sheet on that request, or the error screen. Also
// tells an open screen to reload after a decision made from the lock screen.
@MainActor
final class ApprovalRouter: ObservableObject {
    static let shared = ApprovalRouter()
    @Published var revision = 0
    // The request the push was about; the sheet scrolls to it and marks it.
    @Published var selectedID: Int?

    // Both go through PushRouter, which shows them once the home shell is on screen
    func open(approvalID: Int? = nil) {
        PushRouter.shared.deliver(.openApproval(id: approvalID))
    }

    func showError(_ note: PushNote) {
        PushRouter.shared.deliver(.errorNote(title: note.title, detail: note.detail,
                                             approvalID: note.approvalID))
    }

    // Called by PushRouter when the approvals sheet is really being shown
    func select(_ approvalID: Int?) {
        selectedID = approvalID
        revision += 1
    }

    nonisolated func refresh() { Task { @MainActor in self.revision += 1 } }
}

// Approvals2: everything the Mac is waiting on, each with the exact words and the chat they go to,
// then Earlier, the requests decided in this launch with what the Mac did. One tap approves one
// request; the only batch is the review of reminder texts (ReminderReviewView), never an Evallo
// change. Every decision goes through the shared ApprovalEngine, so a card reads the same here as
// pinned in Talk or Chat.
struct ApprovalsView: View {
    @EnvironmentObject private var engine: ApprovalEngine
    @Environment(\.approvalNav) private var nav
    @ObservedObject private var router = ApprovalRouter.shared
    // The tapped request when it is no longer waiting (done, failed, skipped, expired).
    @State private var settled: Approval?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.gap) {
                        waitingSection
                        earlierSection
                    }
                    .padding(.horizontal, Theme.Space.margin)
                }
                .refreshable { await engine.refresh(); await engine.refreshEarlier() }
                .novaScrollEdgeFade()
                .novaHeaderBar { ScreenHeader(title: "Approvals", padded: false) }
                .onAppear { scrollToSelected(proxy) }
                .onChange(of: engine.waiting.map(\.id)) { _, _ in scrollToSelected(proxy) }
                .onChange(of: router.selectedID) { _, _ in scrollToSelected(proxy) }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: router.revision) {
            await engine.refresh()
            await loadSettled()
        }
        .task { await engine.refreshEarlier() }
    }

    private func scrollToSelected(_ proxy: ScrollViewProxy) {
        guard let id = router.selectedID, engine.waiting.contains(where: { $0.id == id }) else { return }
        withAnimation(Theme.Motion.standard) { proxy.scrollTo(id, anchor: .top) }
    }

    // MARK: Waiting

    @ViewBuilder
    private var waitingSection: some View {
        SectionLabel("Waiting on you")
        if engine.pending.isFirstLoad {
            CardGroup {
                ForEach(0..<Theme.Rows.placeholderRows, id: \.self) { _ in PlaceholderMenuRow() }
            }
        } else if let failure = engine.pending.failure {
            SectionFailure(message: "Could not load your approvals. \(failure)") {
                Task { await engine.retry() }
            }
        } else {
            let waiting = engine.waiting
            // Two or more waiting texts are checked together; one stays a card of its own
            let drafts = waiting.filter {
                ApprovalLogic.isReviewable($0) && engine.state($0.id).settled == nil && !engine.state($0.id).isLocked
            }
            let grouped = drafts.count >= ApprovalLogic.reviewFrom
            if waiting.isEmpty && settled == nil {
                Text("Nothing waiting on you.")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .padding(.vertical, Theme.Space.gap)
            }
            if let settled { settledCard(settled) }
            ForEach(waiting) { approval in
                if grouped && drafts.contains(where: { $0.id == approval.id }) {
                    if approval.id == drafts.first?.id { reviewCard(drafts) }
                } else {
                    ApprovalCardView(approval: approval, isSelected: router.selectedID == approval.id)
                        .id(approval.id)
                        .transition(.opacity)
                }
            }
            if engine.pending.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
        }
    }

    // "3 reminders for tomorrow": the one card that leads to the review screen
    private func reviewCard(_ drafts: [Approval]) -> some View {
        let names = drafts.compactMap(\.chatName)
        return ApprovalCard(label: "\(drafts.count) reminders") {
            Text(draftsLine(names))
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                .foregroundStyle(Theme.textPrimary)
        } actions: {
            PillButton("Review drafts") { nav.openReview() }
        }
        .id("review")
        .transition(.opacity)
    }

    // "Drafts for Alex, Jordan and Sam are ready to check."
    private func draftsLine(_ names: [String]) -> String {
        switch names.count {
        case 0: return "Drafts are ready to check."
        case 1: return "A draft for \(names[0]) is ready to check."
        default:
            let head = names.dropLast().joined(separator: ", ")
            return "Drafts for \(head) and \(names[names.count - 1]) are ready to check."
        }
    }

    // A request opened from a push that is no longer waiting: what became of it
    private func settledCard(_ a: Approval) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(ApprovalLogic.earlierTitle(a))
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                Text(ApprovalLogic.earlierLine(a))
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .textSelection(.enabled)
                Text("Nothing to decide: this request is \(a.status).")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .id("settled")
    }

    // MARK: Earlier

    @ViewBuilder
    private var earlierSection: some View {
        if !engine.earlier.isEmpty {
            SectionLabel("Earlier")
                .padding(.top, Theme.Space.gap)
            CardGroup {
                ForEach(engine.earlier) { entry in
                    EarlierRow(entry: entry)
                        .transition(.opacity)
                }
            }
            .animation(Theme.Motion.standard, value: engine.earlier)
        }
    }

    // The tapped request, when the Pi no longer lists it as waiting
    private func loadSettled() async {
        guard let id = router.selectedID, !engine.waiting.contains(where: { $0.id == id }) else {
            settled = nil
            return
        }
        settled = try? await APIService.fetchApproval(id: id)
    }
}

// One decided request: a tick, what it was, and what the Mac did ("Sent from your Mac, yesterday
// 7:02 PM"). This line replaces the old "Your Mac will send shortly" banner.
private struct EarlierRow: View {
    let entry: DecidedApproval

    @ScaledMetric(relativeTo: .body) private var minHeight = Theme.Rows.menu - 4

    var body: some View {
        HStack(spacing: Theme.Space.gap) {
            // A tick for what went through; a failure or an expiry gets the warning symbol in
            // primary text, never a cyan tick
            let warns = ApprovalLogic.isWarning(status: entry.status)
            Image(systemName: warns ? Theme.warningSymbol : Theme.Decision.tick)
                .font(.system(size: Theme.Decision.chipSymbol, weight: Theme.Icon.weight))
                .foregroundStyle(warns ? Theme.textPrimary : Theme.accent)
                .frame(width: Theme.Decision.chip, height: Theme.Decision.chip)
                .background(Theme.surfaceRaised, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .novaText(Theme.TypeSize.card)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(entry.line)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.buttonGap)
        .frame(minHeight: minHeight)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("approval.earlier.\(entry.id)")
    }
}
