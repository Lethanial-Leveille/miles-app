import Foundation
import Combine

// The undo toast after a delete, a complete or a repeat edit. A plain value so its rules can
// be checked without a clock: offer shows it, expire hides only the offer it was armed for,
// and beginUndo hands out the change id once.
struct UndoToastMachine: Equatable {
    struct Offer: Equatable {
        let changeID: Int
        let text: String
        let token: Int
    }

    enum Phase: Equatable {
        case hidden
        case offered(Offer)
        case undoing(Offer)
    }

    static let seconds: Double = 5

    private(set) var phase: Phase = .hidden
    private var nextToken = 0

    var offer: Offer? {
        switch phase {
        case .hidden: return nil
        case .offered(let offer), .undoing(let offer): return offer
        }
    }

    var isUndoing: Bool {
        if case .undoing = phase { return true }
        return false
    }

    // A newer change replaces the toast: only the newest change can be undone. A nil change
    // id (nothing changed, as on a repeat) shows nothing. Returns the token to expire.
    @discardableResult
    mutating func offer(changeID: Int?, text: String) -> Int? {
        guard let changeID, !isUndoing else { return nil }
        nextToken += 1
        phase = .offered(Offer(changeID: changeID, text: text, token: nextToken))
        return nextToken
    }

    // The 5 seconds ran out. A toast offered since, or an undo already running, stays.
    mutating func expire(token: Int) {
        if case .offered(let offer) = phase, offer.token == token { phase = .hidden }
    }

    // The tap on Undo. Returns the change to undo, once.
    mutating func beginUndo() -> Int? {
        guard case .offered(let offer) = phase else { return nil }
        phase = .undoing(offer)
        return offer.changeID
    }

    mutating func finishUndo() {
        phase = .hidden
    }

    mutating func dismiss() {
        if case .offered = phase { phase = .hidden }
    }
}

@MainActor
final class TasksTabState: ObservableObject {
    @Published private(set) var overview: TasksOverview?
    @Published private(set) var isLoading = true
    @Published private(set) var loadError: String?
    // A refresh failed over a snapshot that is still on screen; Today says so quietly
    @Published private(set) var refreshFailed = false
    @Published private(set) var busy: Set<Int> = []
    // Where a finish or reopen that the Pi has not answered yet is heading (task id to done).
    // The nightly review counts these at once, so unticking lowers its bar in the same frame;
    // the read after the Pi's answer replaces them.
    @Published private(set) var heading: [Int: Bool] = [:]
    @Published private(set) var toast = UndoToastMachine()
    // Pauses whose Resume the Pi has not answered yet (pause ids)
    @Published private(set) var resuming: Set<Int> = []
    // An approval a Resume handed over (Skill A comes back through its Hevy card). Today opens it
    // in Approvals once and then clears it.
    @Published private(set) var approvalToOpen: Int?

    // Any new message is a problem to say with the warning symbol, except the Pi's sentence
    // after an undo went through, which undo() marks as news
    @Published private var errorMessage: String? {
        didSet { messageIsNews = false }
    }
    @Published private var messageIsNews = false
    @Published private var dayChanged = false
    private var loadSequence = 0

    private let fetchOverview: () async throws -> TasksOverview
    private let applyAction: (TaskRowAction) async throws -> TaskActionResponse
    private let backlogTask: (Int) async throws -> NovaTask
    private let patchTask: (Int, TaskPatch) async throws -> TaskPatchResponse
    private let deleteTask: (Int) async throws -> TaskDeleteResponse
    private let undoChange: (Int) async throws -> TaskUndoResponse
    private let resumePause: (Int) async throws -> PauseResume
    private let sleep: (Double) async -> Void

    static let assignmentChangedMessage = "This changed since the list loaded"

    init(fetchOverview: @escaping () async throws -> TasksOverview = { try await APIService.fetchTasksOverview() },
         applyAction: @escaping (TaskRowAction) async throws -> TaskActionResponse = APIService.applyTaskAction,
         backlogTask: @escaping (Int) async throws -> NovaTask = APIService.backlogTask(id:),
         patchTask: @escaping (Int, TaskPatch) async throws -> TaskPatchResponse = { try await APIService.patchTask(id: $0, $1) },
         deleteTask: @escaping (Int) async throws -> TaskDeleteResponse = APIService.deleteTask(id:),
         undoChange: @escaping (Int) async throws -> TaskUndoResponse = APIService.undoChange(id:),
         resumePause: @escaping (Int) async throws -> PauseResume = APIService.resumePause(id:),
         sleep: @escaping (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.fetchOverview = fetchOverview
        self.applyAction = applyAction
        self.backlogTask = backlogTask
        self.patchTask = patchTask
        self.deleteTask = deleteTask
        self.undoChange = undoChange
        self.resumePause = resumePause
        self.sleep = sleep
    }

    // The daily steps row's one sentence: it is never ticked by hand
    static let metricMessage = "This one checks itself from your Oura ring."

    // A paused item's Resume. The pause ended: the list is read again and Undo is offered. It
    // comes back through an approval: say so, and Today opens that card in Approvals. A refusal
    // (404, 409 not_paused, Hevy not answering) is said in words with the warning symbol; the list
    // is read again either way.
    // A group pause is one Resume for all its items, and the toast names what really resumed.
    func resume(_ group: PausedGroup) async {
        guard let pauseID = group.pauseId, resuming.insert(pauseID).inserted else { return }
        defer { resuming.remove(pauseID) }
        dismissMessage()
        do {
            switch try await resumePause(pauseID) {
            case .resumed(let answer, let changeID):
                offerUndo(changeID, group.resumedLine(answer: answer))
            case .throughApproval(let id):
                errorMessage = Self.throughApprovalMessage(group.title)
                messageIsNews = true
                approvalToOpen = id
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    static func throughApprovalMessage(_ title: String) -> String {
        "\(title) comes back through a Hevy card. It's in Approvals."
    }

    // Today has opened the approval a Resume handed over
    func approvalOpened() {
        approvalToOpen = nil
    }

    // A tap on the steps row's circle area: no request, only the sentence, as news
    func explainMetric() {
        dismissMessage()
        errorMessage = Self.metricMessage
        messageIsNews = true
    }

    var message: String? {
        if dayChanged {
            return [APIError.dayChanged.localizedDescription, errorMessage]
                .compactMap { $0 }.joined(separator: "\n")
        }
        return errorMessage
    }

    // True when the message is a failure or a warning (Today puts the warning symbol beside it);
    // false for the Pi's own sentence after an undo it carried out
    var messageIsWarning: Bool { dayChanged || !messageIsNews }

    func dismissMessage() {
        dayChanged = false
        errorMessage = nil
    }

    // Try again from the failed state: back to the placeholder until the next answer
    func retry() async {
        if overview == nil {
            loadError = nil
            isLoading = true
        }
        await load()
    }

    func load() async {
        // A delayed response from an earlier refresh cannot replace the current snapshot.
        loadSequence += 1
        let mine = loadSequence
        do {
            let fresh = try await fetchOverview()
            guard mine == loadSequence else { return }
            overview = fresh
            loadError = nil
            refreshFailed = false
            // A good read is the Pi's own answer: heldover headings (from a failed read after a
            // finish) are done with, except for a change still on its way
            heading = heading.filter { busy.contains($0.key) }
            if dayChanged { errorMessage = nil }
        } catch {
            guard mine == loadSequence else { return }
            // A read that was cancelled (the screen went away) is not a failure
            if error is CancellationError { return }
            if (error as? URLError)?.code == .cancelled { return }
            if overview == nil {
                loadError = error.localizedDescription
            } else {
                errorMessage = error.localizedDescription
                refreshFailed = true
            }
        }
        isLoading = false
    }

    func toggle(_ action: TaskRowAction, title: String = "the task", onComplete: () -> Void = {}) async {
        guard busy.insert(action.taskID).inserted else { return }
        defer { busy.remove(action.taskID) }
        heading[action.taskID] = action.kind == .complete
        // Cleared after the read below, so the count never flickers back between the answer and
        // the new snapshot. If the Pi took the change but that read fails, it stays while the
        // refresh is marked failed, so the nightly bar does not go back to the old count; the
        // next good read replaces it.
        var applied = false
        defer { if !(applied && refreshFailed) { heading[action.taskID] = nil } }
        dismissMessage()
        do {
            let result = try await applyAction(action)
            applied = true
            if action.kind == .complete {
                onComplete()
                offerUndo(result.changeId, "Completed \(title)")
            }
        } catch APIError.dayChanged {
            dayChanged = true
            errorMessage = nil
        } catch APIError.assignmentChanged {
            // The track moved on since this row was drawn. Never retried: the reload shows
            // what today asks for now.
            errorMessage = Self.assignmentChangedMessage
        } catch APIError.metricTask(let sentence) {
            // The steps row reached the Pi anyway (an older row, a swipe): nothing changed, and
            // the Pi's sentence is said as it is, the same as a tap on its circle area
            errorMessage = sentence
            messageIsNews = true
        } catch {
            errorMessage = error.localizedDescription
        }
        // Read after either result. A refreshed day is for a new tap only.
        await load()
    }

    func moveToBacklog(id: Int) async {
        guard busy.insert(id).inserted else { return }
        defer { busy.remove(id) }
        dismissMessage()
        do {
            _ = try await backlogTask(id)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    // Returns false when nothing was saved, so the row puts the old title back
    @discardableResult
    func rename(_ task: NovaTask, to title: String) async -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isTrack, trimmed != task.title, TaskPatch.title(trimmed).body != nil else { return false }
        guard busy.insert(task.id).inserted else { return false }
        defer { busy.remove(task.id) }
        dismissMessage()
        var saved = false
        do {
            let result = try await patchTask(task.id, .title(trimmed))
            saved = true
            showCalendar(result.calendar)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
        return saved
    }

    func delete(_ task: NovaTask) async {
        guard !task.isTrack, busy.insert(task.id).inserted else { return }
        defer { busy.remove(task.id) }
        dismissMessage()
        do {
            let result = try await deleteTask(task.id)
            offerUndo(result.changeId, "Deleted \(task.displayTitle)")
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    // The detail sheet: new weekdays, or stop the repeat. Returns true when it was saved.
    @discardableResult
    func editRepeat(_ task: NovaTask, _ patch: TaskPatch) async -> Bool {
        guard task.isRecurring, patch.body != nil, busy.insert(task.id).inserted else { return false }
        defer { busy.remove(task.id) }
        dismissMessage()
        var saved = false
        do {
            let result = try await patchTask(task.id, patch)
            saved = true
            let words = patch == .stopRepeat ? "Stopped \(task.displayTitle)" : "Changed the days of \(task.displayTitle)"
            offerUndo(result.changeId, words)
            showCalendar(result.calendar)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
        return saved
    }

    // The toast's Undo. A 409 or 410 shows the Pi's reason; the list is read again either way.
    func undo() async {
        guard let changeID = toast.beginUndo() else { return }
        dismissMessage()
        do {
            let result = try await undoChange(changeID)
            errorMessage = result.said
            messageIsNews = true
        } catch {
            errorMessage = error.localizedDescription
        }
        toast.finishUndo()
        await load()
    }

    func dismissToast() {
        toast.dismiss()
    }

    private func offerUndo(_ changeID: Int?, _ text: String) {
        guard let token = toast.offer(changeID: changeID, text: text) else { return }
        Task {
            await sleep(UndoToastMachine.seconds)
            toast.expire(token: token)
        }
    }

    // PATCH says only "not_moved" or "unknown" about a block; these are the backend's own
    // words for those outcomes (tasks_view.block_sentence), without the day it cannot name.
    static func calendarSentence(_ calendar: String?) -> String? {
        switch calendar {
        case "not_moved": return "Its calendar block is still on its old day; I couldn't move it."
        case "unknown": return "I couldn't confirm whether its calendar block moved; check your calendar."
        default: return nil
        }
    }

    private func showCalendar(_ calendar: String?) {
        if let sentence = Self.calendarSentence(calendar) { errorMessage = sentence }
    }
}
