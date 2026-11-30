import Foundation

// Standalone checks for the approval decision logic: outcome to card state, the lock set, Send
// all's plan and summary. Compiled with Nova/Models/Approval.swift, Nova/Services/PushRoute.swift
// and Nova/Services/ApprovalLogic.swift (Foundation only). Made up people only.

typealias L = ApprovalLogic

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

private func approval(_ id: Int, kind: String = "imessage", status: String = "pending",
                      result: String? = nil, chat: String? = "Alex",
                      payload: [String: Any]? = nil) -> Approval {
    var object: [String: Any] = ["id": id, "kind": kind, "summary": "Summary \(id)", "status": status,
                                 "expires_at": "2026-11-30T21:00:00+00:00"]
    if let chat { object["chat_name"] = chat }
    if let result { object["result"] = result }
    if let payload { object["payload"] = payload }
    let data = try! JSONSerialization.data(withJSONObject: object)
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try! decoder.decode(Approval.self, from: data)
}

@main
struct ApprovalEngineChecks {
    static func main() {
        // A call that went through settles to what it did, never ahead of the Pi
        do {
            let approved = L.accepted(.approve, returned: nil)
            expect(approved.settled?.kind == .approved && !approved.isLocked, "approve accepted")
            let skipped = L.accepted(.skip, returned: nil)
            expect(skipped.settled?.kind == .skipped, "skip accepted")
            // A Yes that came back skipped reads as skipped, not as added
            let yesLost = approval(7, kind: "reschedule_offer", status: "skipped")
            let lost = L.accepted(.choose("Yes"), returned: yesLost)
            expect(lost.settled?.kind == .skipped, "lost Yes: \(lost)")
            let yesFailed = approval(7, kind: "reschedule_offer", status: "failed")
            expect(L.accepted(.choose("Yes"), returned: yesFailed).settled?.kind == .failed, "failed Yes")
            let completed = L.accepted(.choose("Completed"),
                                       returned: approval(8, kind: "evallo_status", status: "approved"))
            expect(completed.settled?.line == "Completed. The Mac will mark it in Evallo.", "\(completed)")
        }

        // Rejected: a 4xx rolls back with the Pi's words, unlocked, so it can be tried again
        do {
            let rolled = L.failed(.rejected("This request has expired."))
            expect(rolled == .rejected("This request has expired."), "rejected")
            expect(rolled?.isLocked == false, "rejection unlocks")
            expect(rolled?.settled == nil, "rejection is not settled")
        }

        // Unknown: not a failure. It is read back; there is no card state to show before that.
        do {
            expect(L.failed(.unknown) == nil, "unknown has no state of its own")
            let checking = L.CardState.checking(.approve)
            expect(checking.isLocked && L.CardState.sending(.skip).isLocked && L.CardState.unsure.isLocked, "locks")
            expect(!L.CardState.idle.isLocked && !L.CardState.rejected("x").isLocked, "unlocked")
        }

        // The read back settles to what the Pi has
        do {
            let done = L.readBack(.approve, approval(1, status: "done", result: "Sent from your Mac, just now"))
            expect(done.settled?.line == "Sent from your Mac, just now" && done.settled?.kind == .approved, "done")
            expect(L.readBack(.approve, approval(1, status: "failed", result: "Mac offline"))
                    .settled?.line == "Failed: Mac offline", "failed with reason")
            expect(L.readBack(.approve, approval(1, status: "expired")).settled?.kind == .expired, "expired")
            expect(L.readBack(.skip, approval(1, status: "skipped")).settled?.kind == .skipped, "skipped")
            // Still pending: it did not land, so it waits again with the words for it
            expect(L.readBack(.approve, approval(1, status: "pending")) == .rejected(L.stillWaitingLine), "pending")
            // Approved and waiting for the Mac
            expect(L.readBack(.approve, approval(1, status: "approved")).settled?.kind == .approved, "approved")
            // The read failed too: not sure, locked, and no resend
            let unsure = L.readBack(.approve, nil)
            expect(unsure == .unsure && unsure.isLocked, "unsure")
            expect(L.unsureLine == "Not sure this went through. Pull to check.", "words")
        }

        // The lock set: unresolved ids are locked app wide; a second send is refused
        do {
            var locks = L.Locks()
            expect(locks.acquire(12), "first send")
            expect(!locks.acquire(12), "second send from another screen is refused")
            expect(locks.acquire(13), "another request is free")
            locks.release(12)
            expect(locks.acquire(12), "released after it settled")
            expect(locks.contains(13) && locks.contains(12), "contains")
        }

        // Send all: only drafts shown and still waiting, in list order
        do {
            let states: [Int: L.CardState] = [
                1: .idle, 2: .settled(L.Settled(kind: .skipped, line: "Skipped.")), 3: .rejected("Try again"),
                4: .sending(.approve), 5: .unsure, 6: .idle,
            ]
            let plan = L.sendAllPlan(shown: [1, 2, 3, 4, 5, 6]) { states[$0] ?? .idle }
            expect(plan == [1, 3, 6], "plan \(plan)")
            expect(L.sendAllPlan(shown: [], state: { _ in .idle }).isEmpty, "empty")
        }

        // Each draft's result, and the summary the button becomes
        do {
            let sent = L.draftResult(L.accepted(.approve, returned: nil))
            expect(sent == .sent, "sent")
            expect(L.draftResult(.rejected("This request has expired.")) == .expired, "expired")
            expect(L.draftResult(.rejected("Mac said no")) == .failed("Mac said no"), "failed")
            expect(L.draftResult(.unsure) == .unsure, "unsure")
            expect(L.draftResult(.idle) == nil && L.draftResult(.sending(.approve)) == nil, "still open")

            expect(L.summary([.sent, .sent, .expired]) == "2 sent, 1 expired", L.summary([.sent, .sent, .expired]))
            expect(L.summary([.sent, .sent]) == "2 sent", "all sent")
            expect(L.summary([.sent, .failed("x"), .unsure]) == "1 sent, 1 failed, 1 not sure", "mixed")
            expect(L.summary([.expired]) == "1 expired", "one expired")
            expect(L.summary([]) == "Nothing to send", "nothing")
            // The success haptic only when every draft went
            expect(L.allSent([.sent, .sent]), "all")
            expect(!L.allSent([.sent, .expired]) && !L.allSent([]), "not all")
        }

        // A failure on one draft does not stop the rest: the plan is fixed at the tap, so the
        // drafts after a failed one are still in it
        do {
            var states: [Int: L.CardState] = [10: .idle, 11: .idle, 12: .idle]
            let plan = L.sendAllPlan(shown: [10, 11, 12]) { states[$0] ?? .idle }
            expect(plan == [10, 11, 12], "all three")
            states[10] = .rejected("This request has expired.")
            states[11] = .settled(L.Settled(kind: .approved, line: "Approved."))
            states[12] = L.readBack(.approve, nil)
            let results = plan.compactMap { L.draftResult(states[$0] ?? .idle) }
            expect(results == [.expired, .sent, .unsure], "\(results)")
            expect(L.summary(results) == "1 sent, 1 expired, 1 not sure", L.summary(results))
        }

        // Which requests the review screen holds: waiting texts only, never an Evallo change
        do {
            expect(L.isReviewable(approval(1)), "waiting text")
            expect(!L.isReviewable(approval(2, kind: "evallo_update", chat: nil)), "Evallo change")
            expect(!L.isReviewable(approval(3, kind: "evallo_status", chat: nil)), "follow up")
            expect(!L.isReviewable(approval(4, status: "done")), "decided text")
            // The newest waiting request is pinned
            let list = [approval(5), approval(9, kind: "evallo_update", chat: nil), approval(7), approval(11, status: "done")]
            expect(L.newest(list)?.id == 9, "newest \(String(describing: L.newest(list)?.id))")
            expect(L.newest([]) == nil, "none")
        }

        // "Expires in", from the soonest real expiry
        do {
            let now = Date(timeIntervalSince1970: 1_000_000)
            func at(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }
            expect(L.expiresIn([at(7200), at(9000)], now: now) == "Expires in 2 hours", "two hours")
            expect(L.expiresIn([at(7200), at(1800)], now: now) == "Expires in 30 minutes", "soonest wins")
            expect(L.expiresIn([at(3600)], now: now) == "Expires in 1 hour", "one hour")
            expect(L.expiresIn([at(20)], now: now) == "Expires in 1 minute", "a minute")
            expect(L.expiresIn([at(-5)], now: now) == "Expired", "past")
            expect(L.expiresIn([], now: now) == nil, "no expiry known")
        }

        // Earlier: the title and the Mac's own line
        do {
            expect(L.earlierTitle(approval(1, chat: "Sam")) == "Reminder to Sam", "text title")
            let followUp = approval(2, kind: "evallo_status", chat: nil, payload: ["first_name": "Jordan"])
            expect(L.earlierTitle(followUp, choice: "Completed") == "Marked Jordan's session Completed", "follow up")
            expect(L.earlierLine(approval(1, status: "done", result: "Sent from your Mac, just now"))
                    == "Sent from your Mac, just now", "result line")
            expect(L.earlierLine(approval(1, status: "skipped")) == "Skipped", "skipped line")
            expect(L.needsMacResult(status: "approved") && !L.needsMacResult(status: "done"), "mac result")
        }

        print("ApprovalEngineChecks: all passed")
    }
}
