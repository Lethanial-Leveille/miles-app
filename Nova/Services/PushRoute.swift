import Foundation
import os

// Where a tapped notification goes, decided by pure functions so every kind of push can be
// checked without a phone. Foundation only: Tests/PushRouteChecks.swift compiles this file alone.

// The ids the Pi's pushes and Nova's lock screen buttons share.
nonisolated enum PushIDs {
    static let approvalCategory = "MILES_APPROVAL"
    static let approveAction = "APPROVE"
    static let skipAction = "SKIP"

    static let statusCategory = "MILES_SESSION_STATUS"
    static let statusCompletedAction = "STATUS_COMPLETED"
    static let statusCanceledAction = "STATUS_CANCELED"
    static let statusSkipAction = "STATUS_SKIP"

    static let yesNoCategory = "MILES_YESNO"
    static let yesAction = "YESNO_YES"
    static let noAction = "YESNO_NO"

    static let watchdogCategory = "MILES_WATCHDOG"
    static let retryAction = "WATCHDOG_RETRY"
    static let remindAction = "WATCHDOG_REMIND"
    static let skipTonightAction = "WATCHDOG_SKIP"

    // Hevy and coach cards (backend 1808c65): no lock screen buttons, a tap opens the card in
    // Approvals, so a routine change is never approved without its whole before and after on screen
    static let reviewCategory = "MILES_REVIEW"
    // The kinds the Pi makes and applies itself. The same strings as Approval.hevyKind and
    // Approval.coachNoteKind (checked in Tests/HevyCardChecks.swift).
    static let piCardKinds: Set<String> = ["hevy_routine_edit", "coach_note"]

    static let defaultAction = "com.apple.UNNotificationDefaultActionIdentifier"
}

// What one tap on a request's button does to that request.
nonisolated enum ApprovalDecision: Equatable, Sendable {
    case approve
    case skip
    case choose(String)
}

nonisolated enum PushRoute: Equatable, Sendable {
    // The approvals sheet, on that request (nil: the whole list)
    case openApproval(id: Int?)
    // A problem in full
    case errorNote(title: String, detail: String, approvalID: Int?)
    // One session, or the Sessions list when the push did not say which
    case session(id: Int)
    case sessionList
    // A lock screen button on a missed job
    case watchdog(alertID: Int, decision: String)
    // A lock screen button on a request: decide it, then open it
    case decide(approvalID: Int, ApprovalDecision)
    // Reminders, timers, dismissals, anything that is not MILES business
    case none
    // A status or yes/no button on a push that named no request: shown as a local note
    case localNote(String)

    var name: String {
        switch self {
        case .openApproval: return "openApproval"
        case .errorNote: return "errorNote"
        case .session: return "session"
        case .sessionList: return "sessionList"
        case .watchdog: return "watchdog"
        case .decide: return "decide"
        case .none: return "none"
        case .localNote: return "localNote"
        }
    }
}

// The parts of a tapped notification the routing looks at, read once from the raw payload. No
// message text is kept except what the error screen shows.
nonisolated struct PushInput: Sendable {
    var kind: String?
    var level: String?
    var approvalID: Int?
    var watchdogID: Int?
    var sessionID: Int?
    var category: String
    var actionID: String
    var title: String
    var detail: String

    init(userInfo: [AnyHashable: Any], category: String, actionID: String, threadID: String,
         title: String, body: String) {
        func int(_ key: String) -> Int? {
            (userInfo[key] as? Int) ?? (userInfo[key] as? NSNumber)?.intValue
        }
        let sent = userInfo["kind"] as? String
        // The thread id is the fallback kind, as before
        kind = sent ?? (threadID.isEmpty ? nil : threadID)
        level = userInfo["level"] as? String
        approvalID = int("approval_id")
        watchdogID = int("watchdog_id")
        sessionID = int("session_id")
        self.category = category
        self.actionID = actionID
        self.title = title
        detail = (userInfo["detail"] as? String) ?? body
    }
}

nonisolated enum PushRouting {

    static let requestCategories: Set<String> = [
        PushIDs.approvalCategory, PushIDs.statusCategory, PushIDs.yesNoCategory,
    ]

    // The decision a button stands for, only inside the category that offers it
    static func decision(category: String, actionID: String) -> ApprovalDecision? {
        switch (category, actionID) {
        case (PushIDs.approvalCategory, PushIDs.approveAction): return .approve
        case (PushIDs.approvalCategory, PushIDs.skipAction): return .skip
        case (PushIDs.statusCategory, PushIDs.statusCompletedAction): return .choose("Completed")
        case (PushIDs.statusCategory, PushIDs.statusCanceledAction): return .choose("Canceled")
        case (PushIDs.statusCategory, PushIDs.statusSkipAction): return .skip
        case (PushIDs.yesNoCategory, PushIDs.yesAction): return .choose("Yes")
        case (PushIDs.yesNoCategory, PushIDs.noAction): return .choose("No")
        default: return nil
        }
    }

    // What a lock screen Approve on an old category push may do, from the request as the Pi has it
    // (kind nil: the read failed). A Hevy card or coach note is never approved from the lock
    // screen: it opens in Approvals with its whole card, and so does anything that could not be read.
    enum LockScreenApprove: Equatable, Sendable {
        case send
        case open(note: String)
    }

    static let piCardNote = "Not approved yet. Open it in Nova to see the whole card before approving."
    static let unreadNote = "Not approved yet. Nova could not read that request, so it is open for you to check."

    static func lockScreenApprove(kind: String?) -> LockScreenApprove {
        guard let kind else { return .open(note: unreadNote) }
        if PushIDs.piCardKinds.contains(kind) { return .open(note: piCardNote) }
        return .send
    }

    // The note after a lock screen Approve went through. Only a Mac request is sent from there, but
    // the words never say the Mac did a card the Pi applies.
    static func approvedLine(kind: String?) -> String {
        if let kind, PushIDs.piCardKinds.contains(kind) { return "Approved. Open Nova for the Pi's answer." }
        return "Approved. The Mac will do it now."
    }

    static func route(_ input: PushInput) -> PushRoute {
        // A Hevy or coach card: a tap opens it in Approvals; it has no buttons, so nothing else
        // (a dismiss) ever decides it
        if input.category == PushIDs.reviewCategory {
            return input.actionID == PushIDs.defaultAction ? .openApproval(id: input.approvalID) : .none
        }
        if input.actionID != PushIDs.defaultAction {
            // A lock screen button. Anything else (dismiss, a custom action) does nothing.
            if input.category == PushIDs.watchdogCategory, let id = input.watchdogID {
                let decision = [PushIDs.retryAction: "retry", PushIDs.remindAction: "remind",
                                PushIDs.skipTonightAction: "skip"][input.actionID]
                if let decision { return .watchdog(alertID: id, decision: decision) }
            }
            if requestCategories.contains(input.category), let id = input.approvalID,
               let decision = decision(category: input.category, actionID: input.actionID) {
                return .decide(approvalID: id, decision)
            }
            if requestCategories.contains(input.category), input.approvalID == nil,
               decision(category: input.category, actionID: input.actionID) != nil {
                return .localNote("That request could not be found.")
            }
            return .none
        }
        // A plain tap on a MILES push (not a timer or reminder)
        // A session push (the nightly review and its reminder) opens that session
        if input.kind == "session" {
            if let id = input.sessionID { return .session(id: id) }
            return .sessionList
        }
        let isWatchdogCategory = input.category == PushIDs.watchdogCategory
        guard ["approval", "agent", "watchdog", "login"].contains(input.kind ?? "") || isWatchdogCategory
        else { return .none }
        // A problem opens in full; anything else opens Approvals on the request it was about
        if input.level == "error" || isWatchdogCategory {
            return .errorNote(title: input.title, detail: input.detail, approvalID: input.approvalID)
        }
        return .openApproval(id: input.approvalID)
    }
}

// What is on screen over the home shell. One value, so two sheets can never be asked for at once:
// a new request replaces the old one.
nonisolated enum PushPresentation: Equatable, Identifiable, Sendable {
    case approvals
    case error(title: String, detail: String, approvalID: Int?)
    case session(id: Int)

    var id: String {
        switch self {
        case .approvals: return "approvals"
        // A second problem about another request replaces the first
        case .error(_, _, let approvalID): return "error-\(approvalID.map(String.init) ?? "none")"
        case .session(let id): return "session-\(id)"
        }
    }

    // For the log: the kind of screen, nothing else
    var name: String {
        switch self {
        case .approvals: return "approvals"
        case .error: return "error"
        case .session: return "session"
        }
    }

    static func from(_ route: PushRoute) -> PushPresentation? {
        switch route {
        case .openApproval: return .approvals
        case .errorNote(let title, let detail, let id): return .error(title: title, detail: detail, approvalID: id)
        case .session(let id): return .session(id: id)
        case .sessionList, .watchdog, .decide, .none, .localNote: return nil
        }
    }
}

// A tap is stored and consumed once, when the home shell is on screen. A tap that arrives on a
// cold launch, before the login or before the home shell exists, waits here instead of being lost.
nonisolated struct PushHold: Equatable {
    private(set) var held: PushRoute?
    private(set) var tabReady = false
    private(set) var presented: PushPresentation?
    // Counts presentations, so a late dismissal of an older sheet can be told from the current one
    private(set) var presentationSeq = 0
    // Set when a push asked for the Sessions tab; the home shell opens Menu, then Sessions, and clears it
    private(set) var wantsList = false

    // The newest tap wins; none never replaces one that is waiting
    mutating func store(_ route: PushRoute) {
        guard route != .none else { return }
        held = route
    }

    // Returns the route it applied, nil when nothing was waiting or the home shell is not up
    @discardableResult
    mutating func consume() -> PushRoute? {
        guard tabReady, let route = held else { return nil }
        held = nil
        if route == .sessionList {
            presented = nil
            wantsList = true
        } else if let next = PushPresentation.from(route) {
            presented = next
            presentationSeq += 1
        }
        return route
    }

    mutating func tabAppeared() { tabReady = true }

    // The home shell left (logout, an expired login): its sheet went with it
    mutating func tabGone() {
        tabReady = false
        presented = nil
    }

    mutating func dismiss() { presented = nil }

    // A dismissal that belongs to an older sheet is ignored
    mutating func dismiss(ifSeq seq: Int) {
        if seq == presentationSeq { presented = nil }
    }
    mutating func listShown() { wantsList = false }
}

// One line per hop, so a tap can be followed from the phone's log: received, route chosen,
// stored, consumed, presented. Never the message text; the subsystem is the bundle id.
nonisolated enum PushLog {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.Lethanial.Nova", category: "push")

    static func received(_ input: PushInput) {
        logger.notice("received kind=\(input.kind ?? "none", privacy: .public) category=\(input.category, privacy: .public) action=\(input.actionID, privacy: .public) hasApprovalID=\(input.approvalID != nil, privacy: .public)")
    }

    static func chosen(_ route: PushRoute) {
        logger.notice("route chosen=\(route.name, privacy: .public)")
    }

    static func stored(_ route: PushRoute, tabReady: Bool) {
        logger.notice("stored route=\(route.name, privacy: .public) tabReady=\(tabReady, privacy: .public)")
    }

    static func consumed(_ route: PushRoute) {
        logger.notice("consumed route=\(route.name, privacy: .public)")
    }

    static func presented(_ what: String) {
        logger.notice("presented \(what, privacy: .public)")
    }

    static func note(_ text: StaticString) {
        logger.notice("\(text, privacy: .public)")
    }
}
