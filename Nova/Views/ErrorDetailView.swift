import SwiftUI

// A tapped MILES error push in full: the whole message (the lock screen cuts it short) and, when it
// was about a request, what became of that request. The request is the screen's one read, with
// the states of contract 7.5: a placeholder while it loads, the request, or the reason it could
// not be read with Try again. It is shown in a sheet from a push, so it keeps its own state.
struct ErrorDetailView: View {
    let note: PushNote
    @State private var request = Fetched<Approval>()

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            // The warning symbol in primary text, never a colour of its own
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: Theme.warningSymbol)
                                    .fontWeight(Theme.Icon.weight)
                                    .accessibilityHidden(true)
                                Text(note.title)
                                    .novaText(Theme.TypeSize.body, weight: .medium)
                                    .multilineTextAlignment(.leading)
                            }
                            .foregroundStyle(Theme.textPrimary)
                            Text(note.detail)
                                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                                .foregroundStyle(Theme.textPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if let id = note.approvalID { requestSection(id) }
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Problem", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: note.approvalID) { await load() }
    }

    @ViewBuilder
    private func requestSection(_ id: Int) -> some View {
        SectionLabel("The request")
            .padding(.top, Theme.Space.gap / 2)
        SectionBody(fetched: request, failureMessage: "Request \(id) could not be loaded.",
                    retry: { Task { await retry(id) } }, placeholderRows: 2) { approval in
            Card {
                VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                    Text("Request \(approval.id), \(approval.status)")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                    if let chat = approval.chatName {
                        Text("To \(chat)")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }
                    ForEach(Array(approval.messages.enumerated()), id: \.offset) { _, part in
                        Text(part)
                            .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .padding(Theme.Space.buttonGap + 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surfaceRaised,
                                        in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
                    }
                    if let result = approval.result {
                        Text(result)
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                            .textSelection(.enabled)
                    }
                    PillButton("Open in Approvals") { ApprovalRouter.shared.open(approvalID: id) }
                }
            }
        }
        // The request could not be read, but opening Approvals still works
        if request.failure != nil {
            PillButton("Open in Approvals", kind: .secondary) { ApprovalRouter.shared.open(approvalID: id) }
        }
    }

    private func load() async {
        guard let id = note.approvalID else { return }
        do { request.succeed(try await APIService.fetchApproval(id: id)) }
        catch { request.fail(error) }
    }

    private func retry(_ id: Int) async {
        request.restart()
        await load()
    }
}
