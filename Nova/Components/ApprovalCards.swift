import SwiftUI

// How the cards that wait on his tap reach other screens: Approvals, and the review of reminder
// drafts. HomeShell sets it for the stack, and again for the push sheet (which closes first).
struct ApprovalNav {
    var openApprovals: () -> Void = {}
    var openReview: () -> Void = {}
}

private struct ApprovalNavKey: EnvironmentKey {
    static let defaultValue = ApprovalNav()
}

extension EnvironmentValues {
    var approvalNav: ApprovalNav {
        get { self[ApprovalNavKey.self] }
        set { self[ApprovalNavKey.self] = newValue }
    }
}

// One request waiting on his tap, as the solid approval card, in Approvals and pinned above the
// message bar in Talk and Chat. Every tap goes through the one ApprovalEngine, so the card says
// the same thing on every screen: Sending, Checking, what the Pi settled to, the Pi's refusal in
// words, or "not sure". The buttons never share the card with a status line.
struct ApprovalCardView: View {
    enum Style {
        // In Approvals: the whole request, every option
        case list
        // Pinned in Talk and Chat: compact, and a follow up question opens Approvals instead
        case pinned
    }

    let approval: Approval
    var style: Style = .list
    var isSelected = false
    // Pinned in Talk (true) or Chat (false): its text joins the frames the bar must not cross
    var reportsInTalk: Bool?

    @EnvironmentObject private var engine: ApprovalEngine
    @Environment(\.approvalNav) private var nav
    // Canceled opens its confirm inside the card, in place of the buttons
    @State private var confirmingCancel = false

    @Environment(\.dynamicTypeSize) private var typeSize

    private var state: ApprovalLogic.CardState { engine.state(approval.id) }
    private var pinned: Bool { style == .pinned }
    // In Talk at accessibility sizes there is no room for the words and both buttons without
    // squeezing Talk's own words, so the card is a label and one button into Approvals
    private var compact: Bool { reportsInTalk == true && typeSize >= Theme.Decision.compactFrom }
    // The pinned card keeps to the band reserved for it in every state: a refusal is the Pi's
    // words (two lines at most) and a way into Approvals, in place of the request's own words
    private var showsWords: Bool {
        if compact { return false }
        if pinned, case .rejected = state { return false }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            // The card's text is what the light bar must never cross (the debug frame check)
            VStack(alignment: .leading, spacing: Theme.Space.gap) {
                SectionLabel(label, tint: Theme.accent)
                if showsWords { words }
            }
            .reportingText(inTalk: reportsInTalk)
            if style == .list, let line = ApprovalCardView.expiresLine(approval.expiresDate), state == .idle {
                Text(line)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
            lower
        }
        .padding(Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.approvalBackground, in: shape)
        .overlay { shape.strokeBorder(Theme.approvalBorder, lineWidth: Theme.Size.hairline) }
        .overlay {
            if isSelected { shape.strokeBorder(Theme.accent, lineWidth: 1.5) }
        }
        .dynamicTypeSize(...(pinned ? Theme.Decision.pinnedMaxTextSize : .accessibility5))
        .animation(Theme.Motion.quick, value: state)
        .animation(Theme.Motion.quick, value: confirmingCancel)
        .sensoryFeedback(.warning, trigger: confirmingCancel) { _, now in now }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("approval.card.\(approval.id)")
        .swallowsTaps(pinned)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
    }

    // "Expires 3:15 PM" today, "Expires Dec 6, 3:15 PM" on a later day (a coach card lasts 7
    // days), and nothing for a card that waits until he acts (the deload return, year 9999)
    static func expiresLine(_ date: Date?, now: Date = .now) -> String? {
        guard let date, date.timeIntervalSince(now) < 366 * 24 * 3600 else { return nil }
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return "Expires \(date.formatted(date: .omitted, time: .shortened))"
        }
        return "Expires \(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))"
    }

    // MARK: Words

    private var label: String {
        if pinned { return "Needs your tap" }
        if approval.isCoachNote || approval.why != nil { return "Coach" }
        if approval.isHevyEdit { return "Hevy" }
        if approval.isText { return "Text to \(approval.chatName ?? "a chat")" }
        if approval.isStatus { return "Session follow up" }
        if approval.isRescheduleOffer { return "Reschedule" }
        return "Evallo"
    }

    @ViewBuilder
    private var words: some View {
        if approval.isPiCard {
            if pinned {
                Text(approval.summary)
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(Theme.Decision.pinnedLines)
            } else {
                HevyCardWords(card: approval.card, id: approval.id)
            }
        } else if approval.isStatus || approval.isRescheduleOffer {
            VStack(alignment: .leading, spacing: 4) {
                let name = approval.firstName ?? "the student"
                Text(approval.isStatus ? "How did \(name)'s session go?" : "Want to reschedule \(name)'s session?")
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(pinned ? Theme.Decision.pinnedLines : nil)
                if let when = approval.sessionWhen {
                    Text(approval.isStatus ? when : "\(when) was canceled.")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
        } else if approval.isText {
            VStack(alignment: .leading, spacing: 8) {
                if pinned {
                    Text(approval.summary)
                        .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if let first = approval.messages.first {
                        Text(first)
                            .novaText(Theme.TypeSize.control, lineHeight: Theme.LineHeight.card)
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(Theme.Decision.pinnedLines)
                    }
                } else {
                    messages
                }
            }
        } else {
            Text(approval.summary)
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(pinned ? Theme.Decision.pinnedLines : nil)
        }
    }

    // Each message as it will arrive, in order: the words, then the Zoom link on its own
    private var messages: some View {
        let parts = approval.messages
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if parts.count > 1 {
                    Text("Message \(index + 1) of \(parts.count)")
                        .textCase(.uppercase)
                        .novaLabel()
                        .foregroundStyle(Theme.textMuted)
                }
                Text(part)
                    .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .padding(Theme.Space.gap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.selected.opacity(0.6),
                                in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
            }
        }
    }

    // MARK: Buttons or status

    // The buttons while it waits; one status line once he has decided. Never both.
    @ViewBuilder
    private var lower: some View {
        switch state {
        case .idle:
            buttons
        case .rejected(let message):
            VStack(alignment: .leading, spacing: Theme.Space.gap) {
                NoticeLine(text: message, lineLimit: pinned ? Theme.Decision.pinnedLines : nil)
                    .accessibilityIdentifier("approval.status.\(approval.id)")
                if pinned && !compact {
                    PillButton("Open Approvals") { nav.openApprovals() }
                } else {
                    buttons
                }
            }
        case .sending(let decision):
            StatusLine(text: ApprovalLogic.inFlightLine(decision), id: approval.id)
        case .checking:
            StatusLine(text: ApprovalLogic.checkingLine, id: approval.id)
        case .settled(let settled):
            StatusLine(text: settled.line,
                       mark: ApprovalLogic.isWarning(settled.kind) ? .warning : .tick,
                       lineLimit: pinned ? Theme.Decision.pinnedLines : nil, id: approval.id)
        case .unsure:
            VStack(alignment: .leading, spacing: Theme.Space.gap) {
                NoticeLine(text: ApprovalLogic.unsureLine, lineLimit: pinned ? Theme.Decision.pinnedLines : nil)
                    .accessibilityIdentifier("approval.status.\(approval.id)")
                if pinned {
                    PillButton("Open Approvals", kind: .secondary) { nav.openApprovals() }
                }
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if compact {
            PillButton("Review") { nav.openApprovals() }
        } else if approval.isCoachNote {
            if pinned && !approval.card.fitsPinned {
                // OK finishes the note for good, so it is tapped only with the whole note (its why
                // and its lines) on screen
                PillButton("Open Approvals") { nav.openApprovals() }
            } else {
                // A note has nothing to change: OK is its only button (approve, which finishes it)
                PillButton("OK") { run(.approve) }
            }
        } else if approval.isHevyEdit {
            if pinned {
                // A routine change is approved only with its whole before and after on screen
                PillButton("Open Approvals") { nav.openApprovals() }
            } else if !approval.options.isEmpty {
                // The variation swap: the choice is the approval
                VStack(spacing: Theme.Space.buttonGap) {
                    ForEach(Array(approval.options.enumerated()), id: \.element) { index, option in
                        PillButton(option, kind: index == 0 ? .primary : .secondary) { run(.choose(option)) }
                    }
                    PillButton("Skip", kind: .secondary) { run(.skip) }
                }
            } else {
                PillButtonPair {
                    PillButton("Approve") { run(.approve) }
                } second: {
                    PillButton("Skip", kind: .secondary) { run(.skip) }
                }
            }
        } else if approval.isStatus || approval.isRescheduleOffer {
            if pinned {
                // A question needs the whole card to answer well, so it opens Approvals
                PillButton("Open Approvals") { nav.openApprovals() }
            } else {
                followUpButtons
            }
        } else {
            PillButtonPair {
                PillButton("Approve") { run(.approve) }
            } second: {
                PillButton("Skip", kind: .secondary) { run(.skip) }
            }
        }
    }

    // The options the request carries, then Skip for now. Canceled emails the family, so it asks
    // first, in the card, in place of this row.
    @ViewBuilder
    private var followUpButtons: some View {
        if confirmingCancel {
            VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                Text("Are you sure? This marks the session Canceled in Evallo, and Evallo emails the family.")
                    .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textPrimary)
                PillButton("Yes, cancel it") {
                    confirmingCancel = false
                    run(.choose("Canceled"))
                }
                PillButton("Go back", kind: .secondary) { confirmingCancel = false }
            }
            .transition(.identity)
        } else {
            VStack(spacing: Theme.Space.buttonGap) {
                ForEach(Array(approval.options.enumerated()), id: \.element) { index, option in
                    if option == "Canceled" {
                        // The words that say it emails the family are in the confirm that opens
                        PillButton("Canceled", kind: .secondary) { confirmingCancel = true }
                    } else {
                        PillButton(option, kind: index == firstPrimary ? .primary : .secondary) {
                            run(.choose(option))
                        }
                    }
                }
                Button { run(.skip) } label: {
                    Text("Skip for now")
                        .novaText(Theme.TypeSize.control)
                        .foregroundStyle(Theme.textMuted)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .transition(.identity)
        }
    }

    // The first option that is not Canceled is the cyan one
    private var firstPrimary: Int {
        approval.options.firstIndex { $0 != "Canceled" } ?? 0
    }

    private func run(_ decision: ApprovalDecision) {
        // Not tied to this view: leaving the screen must not drop a decision half sent
        Task { await engine.decide(approval, decision) }
    }
}

// What a card says once he has decided: Sending, Checking, or what the Pi settled to. It holds
// the buttons' height so the card does not jump when the buttons give way to it.
struct StatusLine: View {
    enum Mark { case none, tick, warning }

    let text: String
    var mark: Mark = .none
    var lineLimit: Int? = nil
    let id: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch mark {
            case .tick:
                Image(systemName: Theme.Decision.tick)
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            case .warning:
                // A failure or an expiry is said in words with the warning symbol, never a tick
                Image(systemName: Theme.warningSymbol)
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityHidden(true)
            case .none:
                EmptyView()
            }
            Text(text)
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Decision.statusMinHeight, alignment: .leading)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("approval.status.\(id)")
    }
}

// The newest request waiting on his tap, pinned in Talk (above the hint) and in Chat (above the
// message bar). It fades in and out where it is; nothing slides. Solid, never glass.
struct PinnedApprovalCard: View {
    // Which side it is pinned on, for the bar's text check
    let inTalk: Bool
    @EnvironmentObject private var engine: ApprovalEngine

    var body: some View {
        ZStack {
            if let approval = engine.pinned {
                ApprovalCardView(approval: approval, style: .pinned, reportsInTalk: inTalk)
                    .id(approval.id)
                    .transition(.opacity)
            } else if engine.pending.failure != nil {
                // Only with no data at all: a refresh that failed over a card already shown keeps
                // the card
                NoticeLine(text: "Could not check your approvals.", lineLimit: Theme.Decision.pinnedLines)
                    .padding(Theme.Space.cardPadding)
                    .transition(.opacity)
            }
        }
        .animation(Theme.Motion.talkWords, value: engine.pinned?.id)
    }
}

private extension View {
    // The pinned card sits over Talk's own tap (start, send, cut in) and long press (stop). A tap
    // or a hold anywhere on the card, its words or its buttons, is the card's and never Talk's:
    // the card answers both with nothing, and its buttons, being nearer, still take their own taps.
    @ViewBuilder
    func swallowsTaps(_ on: Bool) -> some View {
        if on {
            contentShape(Rectangle())
                .onTapGesture {}
                .onLongPressGesture(minimumDuration: Theme.Talk.longPress) {}
        } else {
            self
        }
    }

    // Reports the frame to the bar's text check, only for a pinned card
    @ViewBuilder
    func reportingText(inTalk: Bool?) -> some View {
        if let inTalk { reportsMessageText(talk: inTalk) } else { self }
    }
}
