import Foundation

// Standalone checks for the push tap route table and the held tap. Compiled with
// Nova/Services/PushRoute.swift alone (Foundation only); fakes only.

private func input(_ info: [AnyHashable: Any], category: String = "", action: String = PushIDs.defaultAction,
                   thread: String = "", title: String = "Alex", body: String = "body") -> PushInput {
    PushInput(userInfo: info, category: category, actionID: action, threadID: thread, title: title, body: body)
}

private func route(_ info: [AnyHashable: Any], category: String = "", action: String = PushIDs.defaultAction,
                   thread: String = "") -> PushRoute {
    PushRouting.route(input(info, category: category, action: action, thread: thread))
}

@main
struct PushRouteChecks {
    // Hevy and coach cards (review B1, backend 1808c65): MILES_REVIEW has no buttons and a tap opens
    // the card; a lock screen Approve on an old category push is sent only for a Mac request the
    // phone could read, never for a Pi card or an unread one
    static func checkReviewCategory() {
        precondition(PushIDs.reviewCategory == "MILES_REVIEW")
        precondition(route(["kind": "approval", "approval_id": 15], category: PushIDs.reviewCategory)
                     == .openApproval(id: 15))
        // Even with no kind, and with an error level, a review push opens the card
        precondition(route(["approval_id": 16, "level": "error"], category: PushIDs.reviewCategory)
                     == .openApproval(id: 16))
        // Any button id on it (none is registered) never decides
        for action in [PushIDs.approveAction, PushIDs.skipAction, "com.apple.UNNotificationDismissActionIdentifier"] {
            precondition(route(["kind": "approval", "approval_id": 15], category: PushIDs.reviewCategory, action: action)
                         == .none, action)
        }
        // The old category's Approve still routes to a decision; the decision itself reads first
        precondition(route(["kind": "approval", "approval_id": 15], category: PushIDs.approvalCategory,
                           action: PushIDs.approveAction) == .decide(approvalID: 15, .approve))
        precondition(PushRouting.lockScreenApprove(kind: "hevy_routine_edit") == .open(note: PushRouting.piCardNote))
        precondition(PushRouting.lockScreenApprove(kind: "coach_note") == .open(note: PushRouting.piCardNote))
        precondition(PushRouting.lockScreenApprove(kind: nil) == .open(note: PushRouting.unreadNote))
        for kind in ["imessage", "evallo_edit", "session_status", "reschedule_offer"] {
            precondition(PushRouting.lockScreenApprove(kind: kind) == .send, kind)
        }
        // The words never say the Mac did a card the Pi applies
        precondition(PushRouting.approvedLine(kind: "imessage") == "Approved. The Mac will do it now.")
        for kind in PushIDs.piCardKinds {
            precondition(!PushRouting.approvedLine(kind: kind).contains("Mac"), kind)
        }
    }

    static func main() {
        checkReviewCategory()
        // Plain taps
        precondition(route(["kind": "approval", "approval_id": 7], category: PushIDs.statusCategory, thread: "approval")
                     == .openApproval(id: 7))
        precondition(route(["kind": "approval", "approval_id": NSNumber(value: 8)], category: PushIDs.yesNoCategory)
                     == .openApproval(id: 8))
        precondition(route(["kind": "approval", "approval_id": 9], category: PushIDs.approvalCategory)
                     == .openApproval(id: 9))
        precondition(route(["aps": [:]], thread: "approval") == .openApproval(id: nil))
        precondition(route(["kind": "agent", "level": "error", "approval_id": 3])
                     == .errorNote(title: "Alex", detail: "body", approvalID: 3))
        precondition(route(["kind": "agent", "detail": "long text"]) == .openApproval(id: nil))
        precondition(route(["kind": "watchdog", "level": "error", "approval_id": 5])
                     == .errorNote(title: "Alex", detail: "body", approvalID: 5))
        precondition(route(["watchdog_id": 2], category: PushIDs.watchdogCategory)
                     == .errorNote(title: "Alex", detail: "body", approvalID: nil))
        precondition(route(["kind": "login"]) == .openApproval(id: nil))
        precondition(route(["kind": "login", "level": "error"])
                     == .errorNote(title: "Alex", detail: "body", approvalID: nil))
        precondition(route(["kind": "session", "session_id": 12]) == .session(id: 12))
        precondition(route(["kind": "session"]) == .sessionList)
        precondition(route([:], thread: "session") == .sessionList)
        // Reminders, timers and dismissals open nothing
        precondition(route(["kind": "reminder"]) == .none)
        precondition(route([:], thread: "timer") == .none)
        precondition(route([:]) == .none)
        precondition(route(["kind": "approval", "approval_id": 1],
                           action: "com.apple.UNNotificationDismissActionIdentifier") == .none)

        // Lock screen buttons
        let status = PushIDs.statusCategory
        let data: [AnyHashable: Any] = ["kind": "approval", "approval_id": 21]
        precondition(route(data, category: status, action: PushIDs.statusCompletedAction)
                     == .decide(approvalID: 21, .choose("Completed")))
        precondition(route(data, category: status, action: PushIDs.statusCanceledAction)
                     == .decide(approvalID: 21, .choose("Canceled")))
        precondition(route(data, category: status, action: PushIDs.statusSkipAction)
                     == .decide(approvalID: 21, .skip))
        precondition(route(data, category: PushIDs.yesNoCategory, action: PushIDs.yesAction)
                     == .decide(approvalID: 21, .choose("Yes")))
        precondition(route(data, category: PushIDs.yesNoCategory, action: PushIDs.noAction)
                     == .decide(approvalID: 21, .choose("No")))
        precondition(route(data, category: PushIDs.approvalCategory, action: PushIDs.approveAction)
                     == .decide(approvalID: 21, .approve))
        precondition(route(data, category: PushIDs.approvalCategory, action: PushIDs.skipAction)
                     == .decide(approvalID: 21, .skip))
        // A button in the wrong category, or with no request id, does nothing
        precondition(route(data, category: status, action: PushIDs.approveAction) == .none)
        precondition(route(data, category: PushIDs.yesNoCategory, action: PushIDs.statusCanceledAction) == .none)
        // A status or yes/no button on a push with no approval_id shows a note instead of nothing
        precondition(route(["kind": "approval"], category: status, action: PushIDs.statusCompletedAction)
                     == .localNote("That request could not be found."))
        precondition(route([:], category: PushIDs.yesNoCategory, action: PushIDs.noAction)
                     == .localNote("That request could not be found."))
        precondition(route([:], category: status, action: PushIDs.approveAction) == .none)
        precondition(PushPresentation.from(.localNote("x")) == nil)
        let wd: [AnyHashable: Any] = ["watchdog_id": 4]
        precondition(route(wd, category: PushIDs.watchdogCategory, action: PushIDs.retryAction)
                     == .watchdog(alertID: 4, decision: "retry"))
        precondition(route(wd, category: PushIDs.watchdogCategory, action: PushIDs.remindAction)
                     == .watchdog(alertID: 4, decision: "remind"))
        precondition(route(wd, category: PushIDs.watchdogCategory, action: PushIDs.skipTonightAction)
                     == .watchdog(alertID: 4, decision: "skip"))
        precondition(route([:], category: PushIDs.watchdogCategory, action: PushIDs.retryAction) == .none)

        // Presentations: one value for the three sheets
        precondition(PushPresentation.from(.openApproval(id: 1)) == .approvals)
        precondition(PushPresentation.from(.session(id: 3)) == .session(id: 3))
        precondition(PushPresentation.from(.decide(approvalID: 1, .skip)) == nil)
        precondition(PushPresentation.from(.sessionList) == nil)

        // Held tap: cold launch, before the home shell exists
        var hold = PushHold()
        hold.store(.openApproval(id: 7))
        precondition(hold.consume() == nil)              // login or home shell not up: kept
        precondition(hold.presented == nil)
        hold.tabAppeared()
        precondition(hold.consume() == .openApproval(id: 7))
        precondition(hold.presented == .approvals)
        precondition(hold.consume() == nil)              // exactly once
        // A second tap while the sheet is open switches, never stacks
        hold.store(.session(id: 12))
        precondition(hold.consume() == .session(id: 12))
        precondition(hold.presented == .session(id: 12))
        hold.store(.errorNote(title: "Jordan", detail: "d", approvalID: 5))
        precondition(hold.consume() != nil)
        precondition(hold.presented == .error(title: "Jordan", detail: "d", approvalID: 5))
        hold.store(.openApproval(id: 5))
        _ = hold.consume()
        precondition(hold.presented == .approvals)
        // none never replaces a waiting tap
        hold.tabGone()
        precondition(hold.presented == nil && !hold.tabReady)
        hold.store(.openApproval(id: 9))
        hold.store(.none)
        precondition(hold.consume() == nil)
        hold.tabAppeared()
        precondition(hold.consume() == .openApproval(id: 9))
        // The newest waiting tap wins
        hold.tabGone()
        hold.store(.openApproval(id: 1))
        hold.store(.session(id: 2))
        hold.tabAppeared()
        precondition(hold.consume() == .session(id: 2))
        // The Sessions tab request clears any sheet and asks for the tab
        hold.store(.sessionList)
        _ = hold.consume()
        precondition(hold.presented == nil && hold.wantsList)
        hold.listShown()
        precondition(!hold.wantsList)
        // Swiping the sheet away
        hold.store(.openApproval(id: 4))
        _ = hold.consume()
        hold.dismiss()
        precondition(hold.presented == nil)
        // A late dismissal from an older sheet must not clear a newer presentation
        hold.store(.openApproval(id: 5))
        _ = hold.consume()
        let oldSeq = hold.presentationSeq
        hold.store(.openApproval(id: 6))
        _ = hold.consume()
        hold.dismiss(ifSeq: oldSeq)
        precondition(hold.presented == .approvals)
        hold.dismiss(ifSeq: hold.presentationSeq)
        precondition(hold.presented == nil)
        print("PushRouteChecks passed")
    }
}
