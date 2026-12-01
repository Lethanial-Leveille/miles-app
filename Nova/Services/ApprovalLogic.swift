import Foundation

// What happens to a request when he decides it, as pure functions so every outcome can be checked
// without a phone or a server (Tests/ApprovalEngineChecks.swift). Foundation only, with the
// Approval model and PushRoute's ApprovalDecision (approve, skip, choose).
//
// The contract (docs/work/nova-redesign-plan.md, 7.1 and 7.2):
// - A rejected call (the Pi answered 4xx) rolls back with the Pi's words.
// - An unknown outcome (timeout, lost connection, a Pi failure) is not a failure. The card locks as
//   "Checking", reads the request back from the Pi and settles to what the Pi has. If that read
//   fails too, the card says it is not sure, and offers no resend.
// - A request whose outcome is not settled is locked app wide, so no second send leaves any screen.
// - Send all sends only what is shown and not decided at that moment, one at a time in order; a
//   failure on one never stops the rest.

enum ApprovalLogic {

    // MARK: One card

    // What a card shows
    enum CardState: Equatable {
        // Waiting on his tap
        case idle
        // His tap, shown at once as "Sending", until the Pi answers
        case sending(ApprovalDecision)
        // The outcome was unknown; the request is being read back from the Pi
        case checking(ApprovalDecision)
        // The Pi's answer. Nothing more to decide.
        case settled(Settled)
        // The Pi refused; the card is back to waiting, with the Pi's words
        case rejected(String)
        // The read back failed too. Locked, with no resend.
        case unsure

        // Not settled either way: nobody may send this request again from any screen
        var isLocked: Bool {
            switch self {
            case .sending, .checking, .unsure: return true
            case .idle, .settled, .rejected: return false
            }
        }

        // What the Pi did with it, once it has settled
        var settled: Settled? {
            if case .settled(let s) = self { return s }
            return nil
        }
    }

    struct Settled: Equatable {
        enum Kind: Equatable { case approved, skipped, answered, expired, failed }
        var kind: Kind
        var line: String
        // A Hevy card a newer one replaced: the waiting list is read again for the new card. A
        // flag, not the words, so a wording change cannot stop the refresh (review N2).
        var replaced = false
    }

    // What the phone can tell about a call that did not succeed. Neither is believed on its own:
    // either may have landed, so the request is always read back before the card says anything.
    enum Failure: Equatable {
        // The Pi answered with an error and maybe said why (a 4xx, or any answer with a reason)
        case refused(String)
        // No answer, a dropped connection, a timeout (408), too many requests (429), a reply the
        // app could not read
        case unknown
        // A Hevy card's approve or skip answered 410: the Pi wrote nothing. Either the card's time
        // ran out, or a newer card replaced it (a second edit in the same turn expires the shown
        // card early, backend 40891d8).
        case gone
    }

    static let cardReplacedLine = "This card was replaced by a newer one."

    // A 410 on a Hevy card, from the card as the Pi now has it (or as it was shown, when the read
    // back failed): before its own expiry it can only have been replaced, so it says so and the
    // list is read again for the new card; after it, it expired. Either way nothing was written,
    // and it is said with the warning symbol.
    // The phone's clock can run behind the Pi's: within this margin of its expiry a 410 reads as
    // expired, not replaced (review N3)
    static let expiryMargin: TimeInterval = 120

    static func goneState(_ a: Approval, now: Date) -> CardState {
        if let expires = a.expiresDate, expires <= now.addingTimeInterval(expiryMargin) {
            return .settled(Settled(kind: .expired, line: cardExpiredLine))
        }
        return .settled(Settled(kind: .expired, line: cardReplacedLine, replaced: true))
    }

    // Whether a settled card should make the waiting list be read again (a replacement is waiting)
    static func isReplaced(_ state: CardState) -> Bool {
        state.settled?.replaced == true
    }

    // Which status codes are the Pi refusing, and which are "no real answer". 408 and 429 say
    // nothing about whether the call landed.
    static func isUnknownStatus(_ code: Int) -> Bool { code == 408 || code == 429 }

    // The words the card uses
    static let sendingLine = "Sending"
    static let skippingLine = "Skipping"
    static let checkingLine = "Checking"
    static let unsureLine = "Not sure this went through. Pull to check."
    static let stillWaitingLine = "That did not go through. It is still waiting on you."

    // The line shown while a decision is in flight
    static func inFlightLine(_ decision: ApprovalDecision) -> String {
        decision == .skip ? skippingLine : sendingLine
    }

    // The call went through. Settle to what the Pi returned (a choose route answers with the
    // request as it now stands), never to what he tapped.
    static func accepted(_ decision: ApprovalDecision, returned: Approval?) -> CardState {
        // A Hevy card or coach note answers with what the Pi did, result sentence and all
        if let returned, returned.isPiCard { return cardSettled(returned) }
        if case .choose(let choice) = decision, let returned {
            return settledState(decision, from: returned, choice: choice)
        }
        switch decision {
        case .approve:
            return .settled(Settled(kind: .approved, line: "Approved. Your Mac will do it now."))
        case .skip:
            return .settled(Settled(kind: .skipped, line: "Skipped."))
        case .choose(let choice):
            return .settled(Settled(kind: .answered, line: "\(choice). Recorded."))
        }
    }

    // The call failed, and the request has been read back (nil: the read failed). What the Pi has
    // wins: a request it no longer has pending settles to its status, whatever the call said. One
    // it still has pending did not land: refused calls roll back with the Pi's words, unknown
    // ones with ours. No read at all is "not sure".
    // A 410 on a Hevy card is the one answer believed without a read: the Pi wrote nothing, so the
    // card says replaced or expired (from the read, else from the card as shown).
    static func afterFailure(_ decision: ApprovalDecision, _ failure: Failure, read: Approval?,
                             shown: Approval? = nil, now: Date = Date()) -> CardState {
        if failure == .gone, let card = read ?? shown { return goneState(card, now: now) }
        guard let read else { return .unsure }
        if read.status == "pending" {
            if case .refused(let message) = failure, !message.isEmpty { return .rejected(message) }
            return .rejected(stillWaitingLine)
        }
        if read.isPiCard { return cardSettled(read) }
        return settledState(decision, from: read, choice: nil)
    }

    // A Hevy card or coach note as the Pi now has it. The Pi applies the card before it answers,
    // so done and failed carry the sentence to show ("Updated Lift L1. Refresh routines in the
    // Hevy app.", "Your routine changed in Hevy since this was proposed. Nothing was changed. I
    // can propose it again.", or the per routine report); a failure keeps the Pi's own words,
    // with the warning symbol, never "Failed:" in front of them.
    static let cardAppliedLine = "Done. Refresh routines in the Hevy app."
    static let cardApplyingLine = "Approved. The Pi is applying it in Hevy."
    static let cardExpiredLine = "Nothing was changed. That card expired."
    static let noteDoneLine = "Noted."

    static func cardSettled(_ a: Approval) -> CardState {
        let said = a.result.flatMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            // A note's OK is stored as "ok", which is not a sentence
            return trimmed.isEmpty || trimmed.lowercased() == "ok" ? nil : trimmed
        }
        switch a.status {
        case "done":
            if a.isCoachNote { return .settled(Settled(kind: .approved, line: said ?? noteDoneLine)) }
            return .settled(Settled(kind: .approved, line: said ?? cardAppliedLine))
        case "failed":
            return .settled(Settled(kind: .failed, line: said ?? "Hevy didn't take the change. Check the routine in the Hevy app."))
        case "skipped":
            return .settled(Settled(kind: .skipped, line: a.isCoachNote ? "Skipped." : "Skipped. Nothing was changed in Hevy."))
        case "expired":
            return .settled(Settled(kind: .expired, line: cardExpiredLine))
        default:
            // Approved or claimed: the Pi stopped between the tap and the apply, and its timer
            // applies it next. Earlier reads it again for the result.
            return .settled(Settled(kind: .approved, line: cardApplyingLine))
        }
    }

    // After a read back with no failure to speak of: the same, in our own words
    static func readBack(_ decision: ApprovalDecision, _ read: Approval?) -> CardState {
        afterFailure(decision, .unknown, read: read)
    }

    // A request as the Pi now has it, in words. The words come from the Pi's status, never from
    // the button he tapped (a Skip that lost to an Approve says it was approved); the tap only
    // chooses the wording of an answer to a question.
    private static func settledState(_ decision: ApprovalDecision, from a: Approval, choice: String?) -> CardState {
        switch a.status {
        case "done":
            if case .choose(let c) = decision, a.result.flatMap({ $0.isEmpty ? nil : $0 }) == nil {
                return .settled(Settled(kind: .answered, line: Approval.confirmation(choice: choice ?? c, returned: a)))
            }
            let line = a.result.flatMap { $0.isEmpty ? nil : $0 } ?? "Done."
            return .settled(Settled(kind: .approved, line: line))
        case "skipped":
            return .settled(Settled(kind: .skipped, line: "Skipped."))
        case "expired":
            return .settled(Settled(kind: .expired, line: "Expired. Nothing was done."))
        case "failed":
            let why = a.result.flatMap { $0.isEmpty ? nil : $0 }
            return .settled(Settled(kind: .failed, line: why.map { "Failed: \($0)" } ?? "Failed."))
        default:
            // Approved and waiting for the Mac, or a status this app does not know yet
            if case .choose(let c) = decision {
                return .settled(Settled(kind: .answered,
                                        line: Approval.confirmation(choice: choice ?? c, returned: a)))
            }
            return .settled(Settled(kind: .approved, line: "Approved. Your Mac will do it now."))
        }
    }

    // MARK: Locks

    // The ids whose outcome is not settled, for the whole app
    struct Locks: Equatable {
        private(set) var ids: Set<Int> = []

        // True if this call may go ahead; false if the id is already in flight or unsettled
        mutating func acquire(_ id: Int) -> Bool { ids.insert(id).inserted }
        mutating func release(_ id: Int) { ids.remove(id) }
        func contains(_ id: Int) -> Bool { ids.contains(id) }
    }

    // MARK: Send all

    // What happened to one draft in a Send all
    enum DraftResult: Equatable {
        case sent
        case expired
        case failed(String)
        // The outcome could not be confirmed
        case unsure
        // He skipped it himself (before or while the Send all ran). Its own result, not a failure,
        // and not part of the summary.
        case skipped
        // Another path (a second screen, the lock screen) had it in flight when its turn came, so
        // this Send all did not send it. Said, never silently dropped.
        case held
    }

    // Whether a request may be sent right now: still waiting on him, with no answer pending
    static func isEligible(_ state: CardState) -> Bool {
        switch state {
        case .idle, .rejected: return true
        case .sending, .checking, .settled, .unsure: return false
        }
    }

    // The drafts a Send all sends: those shown and still waiting at the moment of the tap, in
    // list order. Anything already decided, in flight or unsettled is left out.
    static func sendAllPlan(shown: [Int], state: (Int) -> CardState) -> [Int] {
        shown.filter { isEligible(state($0)) }
    }

    // A draft whose turn has come, checked again right before it goes: a draft skipped while the
    // Send all ran is its own result, and one held by another path is reported. Nil: send it.
    static func skippedOrHeld(_ state: CardState) -> DraftResult? {
        if isEligible(state) { return nil }
        if case .settled(let s) = state, s.kind == .skipped { return .skipped }
        return .held
    }

    // How a draft ended, from its card's final state. Nil while it is still undecided.
    static func draftResult(_ state: CardState) -> DraftResult? {
        switch state {
        case .settled(let s):
            switch s.kind {
            case .approved, .answered: return .sent
            case .expired: return .expired
            case .failed: return .failed(s.line)
            case .skipped: return .skipped
            }
        case .rejected(let message):
            return isExpiry(message) ? .expired : .failed(message)
        case .unsure: return .unsure
        case .idle, .sending, .checking: return nil
        }
    }

    // The Pi says a request is past its time in words ("This request has expired")
    static func isExpiry(_ message: String) -> Bool {
        message.lowercased().contains("expire")
    }

    // The button after a Send all: "2 sent, 1 expired". Only what happened is named.
    // A draft he skipped is his own choice, not an outcome, so it is left out.
    static func summary(_ all: [DraftResult]) -> String {
        let results = all.filter { $0 != .skipped }
        guard !results.isEmpty else { return "Nothing to send" }
        let sent = results.filter { $0 == .sent }.count
        let expired = results.filter { $0 == .expired }.count
        let unsure = results.filter { $0 == .unsure }.count
        let held = results.filter { $0 == .held }.count
        let failed = results.count - sent - expired - unsure - held
        var parts: [String] = []
        if sent > 0 { parts.append("\(sent) sent") }
        if expired > 0 { parts.append("\(expired) expired") }
        if failed > 0 { parts.append("\(failed) failed") }
        if unsure > 0 { parts.append("\(unsure) not sure") }
        if held > 0 { parts.append("\(held) held") }
        return parts.joined(separator: ", ")
    }

    // The success haptic is only for a Send all where every draft that was not skipped went
    static func allSent(_ all: [DraftResult]) -> Bool {
        let results = all.filter { $0 != .skipped }
        return !results.isEmpty && results.allSatisfy { $0 == .sent }
    }

    // MARK: Reading a request

    // Which requests the review screen holds: pending texts to a chat. Never an Evallo change, a
    // Hevy card or a coach note.
    static func isReviewable(_ a: Approval) -> Bool { a.isPending && a.isText }

    // Two or more waiting texts become one "Review drafts" card; a single one stays a normal card
    static let reviewFrom = 2

    // The newest waiting request, the one pinned in Talk and Chat. One past its expiry is never
    // pinned: the Pi would refuse it.
    static func newest(_ pending: [Approval], now: Date) -> Approval? {
        pending.filter { a in
            a.isPending && (a.expiresDate.map { $0 > now } ?? true)
        }.max { $0.id < $1.id }
    }

    // The words shown for a settled line: failed and expired are said with the warning symbol,
    // everything else with a tick
    static func isWarning(_ kind: Settled.Kind) -> Bool { kind == .failed || kind == .expired }
    static func isWarning(status: String) -> Bool { status == "failed" || status == "expired" }

    // "Expires in 2 hours", from the soonest real expiry. Nil with no expiry known.
    static func expiresIn(_ dates: [Date], now: Date) -> String? {
        guard let soonest = dates.min() else { return nil }
        let seconds = soonest.timeIntervalSince(now)
        if seconds <= 0 { return "Expired" }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return "Expires in \(minutes) \(minutes == 1 ? "minute" : "minutes")" }
        let hours = Int((Double(minutes) / 60).rounded())
        return "Expires in \(hours) \(hours == 1 ? "hour" : "hours")"
    }

    // MARK: Earlier

    // The title of a decided request in the Earlier list
    static func earlierTitle(_ a: Approval, choice: String? = nil) -> String {
        if a.isText { return "Reminder to \(a.chatName ?? "a chat")" }
        if a.isStatus || a.isRescheduleOffer {
            let name = a.firstName ?? "the student"
            if let choice = choice ?? a.choice {
                return a.isStatus ? "Marked \(name)'s session \(choice)" : "Answered \(choice) about \(name)'s session"
            }
            return a.isStatus ? "\(name)'s session" : "Reschedule \(name)'s session"
        }
        return a.summary
    }

    // The status line under it: the Mac's own result when it has one
    static func earlierLine(_ a: Approval) -> String {
        if a.isPiCard, a.status != "pending", let settled = cardSettled(a).settled { return settled.line }
        if let result = a.result, !result.isEmpty { return result }
        switch a.status {
        case "done": return "Done"
        case "skipped": return "Skipped"
        case "expired": return "Expired"
        case "failed": return "Failed"
        case "pending": return "Waiting on you"
        default: return "Approved. Waiting for your Mac."
        }
    }

    // Whether a decided request is still waiting on the Mac, so Earlier reads it again
    static func needsMacResult(status: String) -> Bool {
        !["done", "skipped", "expired", "failed"].contains(status)
    }
}
