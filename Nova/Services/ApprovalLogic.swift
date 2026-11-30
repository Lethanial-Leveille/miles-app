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
    }

    // What the phone can tell about a call that did not succeed
    enum Failure: Equatable {
        // The Pi answered 4xx and said why
        case rejected(String)
        // Anything else: no answer, a dropped connection, a Pi error. It may or may not have landed.
        case unknown
    }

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

    // The call failed. A 4xx rolls back; anything else is unknown and must be read back.
    static func failed(_ failure: Failure) -> CardState? {
        switch failure {
        case .rejected(let message): return .rejected(message)
        case .unknown: return nil
        }
    }

    // After the read back: settle to what the Pi has. A request the Pi still has pending did not
    // land, so it is waiting again. No answer at all is "not sure".
    static func readBack(_ decision: ApprovalDecision, _ read: Approval?) -> CardState {
        guard let read else { return .unsure }
        if read.status == "pending" { return .rejected(stillWaitingLine) }
        return settledState(decision, from: read, choice: nil)
    }

    // A request as the Pi now has it, in words
    private static func settledState(_ decision: ApprovalDecision, from a: Approval, choice: String?) -> CardState {
        switch a.status {
        case "done":
            let line = a.result.flatMap { $0.isEmpty ? nil : $0 } ?? doneLine(decision, a, choice)
            return .settled(Settled(kind: decision == .skip ? .skipped : .approved, line: line))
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
            return .settled(Settled(kind: decision == .skip ? .skipped : .approved,
                                    line: decision == .skip ? "Skipped." : "Approved. Your Mac will do it now."))
        }
    }

    private static func doneLine(_ decision: ApprovalDecision, _ a: Approval, _ choice: String?) -> String {
        if case .choose(let c) = decision { return Approval.confirmation(choice: choice ?? c, returned: a) }
        return decision == .skip ? "Skipped." : "Done."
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
    }

    // The drafts a Send all sends: those shown and still waiting at the moment of the tap, in
    // list order. Anything already decided, in flight or unsettled is left out.
    static func sendAllPlan(shown: [Int], state: (Int) -> CardState) -> [Int] {
        shown.filter {
            switch state($0) {
            case .idle, .rejected: return true
            case .sending, .checking, .settled, .unsure: return false
            }
        }
    }

    // How a draft ended, from its card's final state. Nil while it is still undecided.
    static func draftResult(_ state: CardState) -> DraftResult? {
        switch state {
        case .settled(let s):
            switch s.kind {
            case .approved, .answered: return .sent
            case .expired: return .expired
            case .failed: return .failed(s.line)
            case .skipped: return .failed(s.line)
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
    static func summary(_ results: [DraftResult]) -> String {
        guard !results.isEmpty else { return "Nothing to send" }
        let sent = results.filter { $0 == .sent }.count
        let expired = results.filter { $0 == .expired }.count
        let unsure = results.filter { $0 == .unsure }.count
        let failed = results.count - sent - expired - unsure
        var parts: [String] = []
        if sent > 0 { parts.append("\(sent) sent") }
        if expired > 0 { parts.append("\(expired) expired") }
        if failed > 0 { parts.append("\(failed) failed") }
        if unsure > 0 { parts.append("\(unsure) not sure") }
        return parts.joined(separator: ", ")
    }

    // The success haptic is only for a Send all where every draft went
    static func allSent(_ results: [DraftResult]) -> Bool {
        !results.isEmpty && results.allSatisfy { $0 == .sent }
    }

    // MARK: Reading a request

    // Which requests the review screen holds: pending texts to a chat. Never an Evallo change.
    static func isReviewable(_ a: Approval) -> Bool { a.isPending && a.isText }

    // Two or more waiting texts become one "Review drafts" card; a single one stays a normal card
    static let reviewFrom = 2

    // The newest waiting request, the one pinned in Talk and Chat
    static func newest(_ pending: [Approval]) -> Approval? {
        pending.filter(\.isPending).max { $0.id < $1.id }
    }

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
