import Combine
import Foundation

// The routes the engine calls, so they are one place and the live ones are the existing
// APIService routes. Nothing here is new on the wire.
struct ApprovalAPI {
    var fetchAll: () async throws -> [Approval]
    var fetchOne: (Int) async throws -> Approval
    var decide: (Int, Bool) async throws -> Void
    var choose: (Int, String) async throws -> Approval
    // Approve or skip a Hevy card or coach note: the Pi applies it before answering and returns the
    // request with its result sentence
    var decideCard: (Int, Bool) async throws -> Approval
    // The swap card's choice: the same route as choose, with the Hevy card rules (410 is cardGone)
    var chooseCard: (Int, String) async throws -> Approval

    static let live = ApprovalAPI(
        fetchAll: { try await APIService.fetchApprovals() },
        fetchOne: { try await APIService.fetchApproval(id: $0) },
        decide: { try await APIService.decideApproval(id: $0, approve: $1) },
        choose: { try await APIService.chooseApproval(id: $0, choice: $1) },
        decideCard: { try await APIService.decideCard(id: $0, approve: $1) },
        chooseCard: { try await APIService.chooseApproval(id: $0, choice: $1, card: true) })
}

// The app's one set of requests whose outcome is not settled. The engine and the lock screen path
// both go through it.
@MainActor
final class ApprovalLockBox {
    static let shared = ApprovalLockBox()
    private var locks = ApprovalLogic.Locks()

    // True if this call may go ahead; false if the request is already in flight or unsettled
    func acquire(_ id: Int) -> Bool { locks.acquire(id) }
    func release(_ id: Int) { locks.release(id) }
    func contains(_ id: Int) -> Bool { locks.contains(id) }
}

// A request decided in this launch, for Approvals, Earlier (it is empty after a relaunch: the Pi
// lists only what is pending)
struct DecidedApproval: Identifiable, Equatable {
    let id: Int
    var title: String
    var line: String
    var status: String
}

// What Send all did, kept for the review screen
struct SendAllReport: Equatable {
    var results: [Int: ApprovalLogic.DraftResult]
    var summary: String
    var allSent: Bool
}

// The one place that approves, skips or answers a request. Approvals, Reminder review, the pinned
// card in Talk and in Chat, and the push sheet all go through it, so a request can never be sent
// twice from two screens and every outcome reads the same everywhere. HomeShell owns it, so it
// lives as long as the signed in shell and nothing is written to disk. The decisions are pure
// (ApprovalLogic); this carries them out.
@MainActor
final class ApprovalEngine: ObservableObject {
    // What is waiting on him, as the Pi last said
    @Published private(set) var pending = Fetched<[Approval]>()
    @Published private(set) var states: [Int: ApprovalLogic.CardState] = [:]
    @Published private(set) var earlier: [DecidedApproval] = []
    @Published private(set) var report: SendAllReport?
    @Published private(set) var sendAllRunning = false
    // Bumped when a decision should be felt as a success: an Approve that went through, or a
    // Send all where every draft went
    @Published private(set) var successTick = 0

    private let api: ApprovalAPI
    // One lock set for the whole app, shared with the lock screen buttons (PushService.decide), so
    // an in app send and a lock screen tap on the same request never both go out
    private var locks: ApprovalLockBox { .shared }
    private var refreshingEarlier = false
    private var earlierDirty = false
    private var decisions: [Int: ApprovalDecision] = [:]
    // Settled requests that have left the waiting list
    private var retired: Set<Int> = []
    // While the review screen shows its drafts' results, settled ones stay where they are
    private var holding = false
    private var held: Set<Int> = []
    private var generation = 0
    private var observer: AnyCancellable?

    init(api: ApprovalAPI? = nil) {
        self.api = api ?? .live
        // A decision made from the lock screen, or a tapped push, asks open screens to reload
        observer = ApprovalRouter.shared.$revision.dropFirst().sink { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func state(_ id: Int) -> ApprovalLogic.CardState { states[id] ?? .idle }

    // The waiting list: settled ones stay until their status line has had its moment
    var waiting: [Approval] { (pending.value ?? []).filter { !retired.contains($0.id) } }

    // The newest request waiting on him, pinned in Talk and Chat. Nil until the Pi has answered.
    // One past its expiry is never pinned.
    var pinned: Approval? { ApprovalLogic.newest(waiting, now: Date()) }

    // MARK: Reading

    // The list from the Pi, then any request whose outcome was unknown is read again ("pull to
    // check")
    func refresh() async {
        generation += 1
        let mine = generation
        do {
            let fresh = try await api.fetchAll()
            guard mine == generation else { return }
            // A request shown settling keeps its place until it has had its moment, and one whose
            // outcome is not known stays where he can see it, locked, whatever the list now says
            let stillShowing = (pending.value ?? []).filter { old in
                let shown = state(old.id)
                return !retired.contains(old.id) && (shown.settled != nil || shown.isLocked)
                    && !fresh.contains { $0.id == old.id }
            }
            pending.succeed(fresh.filter { !retired.contains($0.id) } + stillShowing)
        } catch {
            guard mine == generation else { return }
            pending.fail(error)
        }
        for (id, state) in states where state == .unsure { await recheck(id) }
    }

    func retry() async {
        pending.restart()
        await refresh()
    }

    // Asks the Pi again for a request whose outcome could not be confirmed
    func recheck(_ id: Int) async {
        guard state(id) == .unsure, let decision = decisions[id] else { return }
        set(id, .checking(decision))
        let read = try? await api.fetchOne(id)
        finish(id, decision, ApprovalLogic.readBack(decision, read))
    }

    // Earlier shows the Mac's own result line; read again any that was still waiting on it
    // One pass at a time: a call while one is running asks for another pass after it, instead of
    // starting a second set of reads
    func refreshEarlier() async {
        if refreshingEarlier { earlierDirty = true; return }
        refreshingEarlier = true
        defer { refreshingEarlier = false }
        repeat {
            earlierDirty = false
            for entry in earlier where ApprovalLogic.needsMacResult(status: entry.status) {
                guard let read = try? await api.fetchOne(entry.id) else { continue }
                guard let index = earlier.firstIndex(where: { $0.id == entry.id }) else { continue }
                earlier[index].line = ApprovalLogic.earlierLine(read)
                earlier[index].status = read.status
            }
        } while earlierDirty
    }

    // MARK: Deciding

    // One approve, skip or answer. Shows "Sending" at once; settles to the Pi's answer; a 4xx rolls
    // back with the Pi's words; an unknown outcome is read back. A second call for a request
    // that is not settled does nothing, from any screen.
    func decide(_ a: Approval, _ decision: ApprovalDecision, celebrate: Bool = true) async {
        // Never for a request that already settled, and never twice for one in flight anywhere
        guard state(a.id).settled == nil, locks.acquire(a.id) else { return }
        decisions[a.id] = decision
        set(a.id, .sending(decision))
        let outcome: ApprovalLogic.CardState
        do {
            var returned: Approval?
            switch decision {
            case .approve where a.isPiCard: returned = try await api.decideCard(a.id, true)
            case .skip where a.isPiCard: returned = try await api.decideCard(a.id, false)
            case .approve: try await api.decide(a.id, true)
            case .skip: try await api.decide(a.id, false)
            case .choose(let choice) where a.isPiCard: returned = try await api.chooseCard(a.id, choice)
            case .choose(let choice): returned = try await api.choose(a.id, choice)
            }
            outcome = ApprovalLogic.accepted(decision, returned: returned)
        } catch {
            // Neither a refusal nor a silence is believed on its own (7.1): the request is read
            // back first, and the card says what the Pi has
            let failure = Self.failure(of: error)
            set(a.id, .checking(decision))
            let read = try? await api.fetchOne(a.id)
            outcome = ApprovalLogic.afterFailure(decision, failure, read: read, shown: a)
        }
        finish(a.id, decision, outcome, request: a, celebrate: celebrate)
        // A card replaced by a newer one: read the list again so the new card shows
        if ApprovalLogic.isReplaced(outcome) { await refresh() }
    }

    // Send all: exactly the drafts shown and still waiting at the moment of the tap, one at a time
    // in list order. A failure or expiry on one never stops the rest.
    func sendAll(_ shown: [Approval]) async {
        guard !sendAllRunning else { return }
        let plan = ApprovalLogic.sendAllPlan(shown: shown.map(\.id), state: { self.state($0) })
        guard !plan.isEmpty else { return }
        sendAllRunning = true
        report = nil
        var results: [Int: ApprovalLogic.DraftResult] = [:]
        for id in plan {
            guard let draft = shown.first(where: { $0.id == id }) else { continue }
            // Checked again right before it goes: a draft skipped while this ran is never
            // approved, and one another path holds is reported, not dropped
            if let result = ApprovalLogic.skippedOrHeld(state(id)) {
                results[id] = result
                continue
            }
            await decide(draft, .approve, celebrate: false)
            if let r = ApprovalLogic.draftResult(state(id)) { results[id] = r }
        }
        let ordered = plan.compactMap { results[$0] }
        let all = ApprovalLogic.allSent(ordered)
        report = SendAllReport(results: results, summary: ApprovalLogic.summary(ordered), allSent: all)
        if all { successTick += 1 }
        sendAllRunning = false
    }

    func clearReport() { report = nil }

    // The review screen shows each draft's result where it is; leaving it lets them go
    func holdSettled(_ on: Bool) {
        holding = on
        guard !on else { return }
        for id in held { retire(id) }
        held = []
    }

    // MARK: Private

    private func set(_ id: Int, _ state: ApprovalLogic.CardState) {
        states[id] = state
    }

    private func finish(_ id: Int, _ decision: ApprovalDecision, _ outcome: ApprovalLogic.CardState,
                        request: Approval? = nil, celebrate: Bool = false) {
        // A late answer never overwrites a request that already settled
        guard state(id).settled == nil else {
            locks.release(id)
            return
        }
        set(id, outcome)
        if !outcome.isLocked { locks.release(id) }
        guard let settled = outcome.settled else { return }
        if celebrate, decision == .approve, settled.kind == .approved { successTick += 1 }
        record(id, decision, settled, request: request ?? (pending.value ?? []).first { $0.id == id })
        scheduleRetire(id)
    }

    private func record(_ id: Int, _ decision: ApprovalDecision, _ settled: ApprovalLogic.Settled,
                        request: Approval?) {
        var choice: String?
        if case .choose(let c) = decision { choice = c }
        let title = request.map { ApprovalLogic.earlierTitle($0, choice: choice) } ?? "Request \(id)"
        let status: String
        switch settled.kind {
        case .approved, .answered: status = "approved"
        case .skipped: status = "skipped"
        case .expired: status = "expired"
        case .failed: status = "failed"
        }
        let entry = DecidedApproval(id: id, title: title, line: settled.line, status: status)
        earlier.removeAll { $0.id == id }
        earlier.insert(entry, at: 0)
        Task { await refreshEarlier() }
    }

    private func scheduleRetire(_ id: Int) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Theme.Decision.dwell))
            if holding { held.insert(id) } else { retire(id) }
        }
    }

    private func retire(_ id: Int) {
        guard state(id).settled != nil else { return }
        retired.insert(id)
        if var list = pending.value {
            list.removeAll { $0.id == id }
            pending.succeed(list)
        }
    }

    // What the call said. APIService turns any non 2xx answer that carries a reason into
    // `.rejected`, 5xx included (Tasks relies on that, so it is left alone), so neither a refusal
    // nor a silence is believed on its own: decide always reads the request back before it rolls
    // back or settles. 408 and 429 are read as no answer at all.
    static func failure(of error: Error) -> ApprovalLogic.Failure {
        switch error as? APIError {
        case .rejected(let message): return .refused(message)
        case .cardGone: return .gone
        case .notFound: return .refused("That request is not on the Pi any more.")
        case .unauthorized: return .refused(error.localizedDescription)
        case .serverError(let code):
            return ApprovalLogic.isUnknownStatus(code) ? .unknown : .refused(error.localizedDescription)
        default: return .unknown
        }
    }
}
