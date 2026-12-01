import Foundation

// Standalone checks for the pause, schedules and coach backend on Today (migrations 054 and 055):
// decoding with and without the new fields, the lines a row shows, the resume request on the wire
// (empty body, Idempotency-Key, 404 and 409 in words) and what the tasks state does with each
// answer, the steps row's 409, and YouVersion links. Links the real task model, state and API
// service against a synthetic host and login, with an in process URL protocol (the multi source
// command in docs/tasks-day-guard.md). Fake data only: Skill A, Run B.
enum Constants { enum API { static let baseURL = "https://tasks-fixture.invalid" } }
enum AuthService { static func getValidAccessToken() async throws -> String { "synthetic-login" } }
struct DeviceTokenResponse: Decodable { let accessToken: String }
enum DeviceToken {
    static var current: String? { nil }
    static func forget() {}
}

struct SeenRequest: Sendable {
    let method: String
    let path: String
    let key: String?
    let body: String
}

enum Reply: Sendable {
    case json(Int, String)
    case drop
}

final class Script: @unchecked Sendable {
    static let shared = Script()
    private let lock = NSLock()
    private var replies: [String: [Reply]] = [:]
    private var seen: [SeenRequest] = []

    func set(_ method: String, _ path: String, _ answers: [Reply]) {
        lock.lock(); defer { lock.unlock() }
        replies["\(method) \(path)"] = answers
    }

    func next(for request: SeenRequest) -> Reply {
        lock.lock(); defer { lock.unlock() }
        seen.append(request)
        let id = "\(request.method) \(request.path)"
        guard var queue = replies[id], !queue.isEmpty else { preconditionFailure("Unexpected \(id)") }
        let reply = queue.removeFirst()
        replies[id] = queue
        return reply
    }

    func take() -> [SeenRequest] {
        lock.lock(); defer { lock.unlock() }
        let all = seen
        seen = []
        return all
    }
}

private final class BackendFixtureProtocol: URLProtocol, @unchecked Sendable {
    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    nonisolated override func stopLoading() {}

    nonisolated private func bodyData() -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { return body }
            body.append(contentsOf: buffer.prefix(count))
        }
    }

    nonisolated override func startLoading() {
        guard let url = request.url, url.host == "tasks-fixture.invalid",
              request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-login" else {
            preconditionFailure("Unexpected synthetic request")
        }
        let seen = SeenRequest(method: request.httpMethod ?? "GET", path: url.path,
                               key: request.value(forHTTPHeaderField: "Idempotency-Key"),
                               body: String(decoding: bodyData(), as: UTF8.self))
        switch Script.shared.next(for: seen) {
        case .drop:
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
        case .json(let status, let body):
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                           headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

// A task as an older backend (053) sends it: none of the new keys
private let oldTask = """
{"id":7,"title":"Call the bank","short_title":null,"notes":null,"daily":false,"status":"pending",
"must_do":false,"scheduled_for":"2026-11-29","due_date":null,"start_date":null,"overdue":false,
"has_block":false,"source":"manual","weekdays":null,"repeat_label":null,"track":null,
"assignment":null,"link":null}
"""

// Every new key present and null, as the 054 backend sends an ordinary task
private let nullTask = """
{"id":7,"title":"Call the bank","short_title":null,"notes":null,"daily":false,"status":"pending",
"must_do":false,"scheduled_for":"2026-11-29","due_date":null,"start_date":null,"overdue":false,
"has_block":false,"source":"manual","weekdays":null,"repeat_label":null,"track":null,
"assignment":null,"link":null,"schedule":null,"category":null,"intensity":null,"week_count":null,
"carried_from":null,"schedule_note":null,"paused_until":null,"pause_id":null,"placement_note":null}
"""

private let weeklyTask = """
{"id":30,"title":"Workout","daily":true,"status":"pending","must_do":false,"overdue":false,
"has_block":true,"repeat_label":"3× a week",
"schedule":{"kind":"per_week","n":3,"days":[1,3,5]},"category":"workout","intensity":"hard",
"week_count":{"done":1,"of":3},"carried_from":"2026-11-29","schedule_note":"This breaks the no hard session before legs rule.",
"placement_note":"Couldn't find a time today.","paused_until":null,"pause_id":null}
"""

private let pausedTask = """
{"id":41,"title":"Run B","daily":true,"status":"pending","must_do":false,"overdue":false,
"has_block":false,"paused_until":"2026-12-04","pause_id":52}
"""

private let stepsTask = """
{"id":33,"title":"Steps: 5,200 of 8,000","daily":true,"status":"pending","must_do":false,"overdue":false,
"has_block":false,"track":{"id":9,"name":"Steps","kind":"metric"},"assignment":null,"category":"other"}
"""

@main
@MainActor
struct TasksBackendChecks {
    static let day = "2026-11-30"

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    static func main() async throws {
        precondition(URLProtocol.registerClass(BackendFixtureProtocol.self))
        defer { URLProtocol.unregisterClass(BackendFixtureProtocol.self) }
        try checkDecoding()
        checkLines()
        try checkResumeAnswers()
        checkPausedGroups()
        try await checkResumeOnTheWire()
        await checkResumeInState()
        try await checkSteps()
        checkLinks()
        try await checkCardDecisionOnTheWire()
        print("Tasks backend checks passed")
    }

    // A Hevy card's approve answers the row with its sentence; a 410 (expired, or replaced by a
    // newer card in the same turn) is its own error, so the engine never treats it as a refusal
    // to roll back from. Both through APIService.decideCard, the one place.
    static func checkCardDecisionOnTheWire() async throws {
        let row = #"{"id":15,"kind":"hevy_routine_edit","summary":"Add a set","status":"done","expires_at":"2026-12-01T00:00:00+00:00","result":"Updated Routine A. Refresh routines in the Hevy app.","payload":{"routines":["Routine A"]},"detail":"Add a set"}"#
        Script.shared.set("POST", "/approvals/15/approve", [.json(200, row)])
        let done = try await APIService.decideCard(id: 15, approve: true)
        expect(done.status == "done" && done.result == "Updated Routine A. Refresh routines in the Hevy app.", "row")
        Script.shared.set("POST", "/approvals/16/skip", [.json(410, #"{"detail":"Nothing was changed. That card expired."}"#)])
        do {
            _ = try await APIService.decideCard(id: 16, approve: false)
            preconditionFailure("Expected 410")
        } catch APIError.cardGone(let words) {
            expect(words == "Nothing was changed. That card expired.", words)
        }
        Script.shared.set("POST", "/approvals/17/approve", [.json(409, #"{"detail":"Nothing was changed. That card was already used."}"#)])
        do {
            _ = try await APIService.decideCard(id: 17, approve: true)
            preconditionFailure("Expected 409")
        } catch APIError.rejected(let words) {
            expect(words == "Nothing was changed. That card was already used.", "409 stays a refusal")
        }
        // The swap card's choice takes the same rules (review S4); a Mac request's choose does not
        Script.shared.set("POST", "/approvals/18/choose", [.json(410, #"{"detail":"Nothing was changed. That card expired."}"#)])
        do {
            _ = try await APIService.chooseApproval(id: 18, choice: "Lift L1 tempo", card: true)
            preconditionFailure("Expected 410")
        } catch APIError.cardGone(let words) {
            expect(words == "Nothing was changed. That card expired.", words)
        }
        Script.shared.set("POST", "/approvals/12/choose", [.json(410, #"{"detail":"That request expired, so nothing was done."}"#)])
        do {
            _ = try await APIService.chooseApproval(id: 12, choice: "Yes")
            preconditionFailure("Expected 410")
        } catch APIError.cardGone {
            preconditionFailure("a Mac request's 410 is not a card's")
        } catch {}
        let seen = Script.shared.take()
        expect(seen.map(\.path) == ["/approvals/15/approve", "/approvals/16/skip", "/approvals/17/approve",
                                    "/approvals/18/choose", "/approvals/12/choose"], "paths")
        expect(seen.last.map { $0.body.contains("Yes") } == true, "the choice is sent")
    }

    // An older backend decodes with every feature hidden; the new one decodes every field
    static func checkDecoding() throws {
        for json in [oldTask, nullTask] {
            let task = try decode(NovaTask.self, json)
            expect(task.weekCount == nil && task.carriedFrom == nil && task.placementNote == nil, "hidden")
            expect(task.pausedUntil == nil && task.pauseId == nil && !task.isMetric, "hidden")
            expect(task.weekCountLine == nil && task.carriedFromLine == nil, "no lines")
        }
        let weekly = try decode(NovaTask.self, weeklyTask)
        expect(weekly.weekCount == WeekCount(done: 1, of: 3), "week count")
        expect(weekly.carriedFrom == "2026-11-29", "carried day")
        expect(weekly.placementNote == "Couldn't find a time today.", "placement note")
        let paused = try decode(NovaTask.self, pausedTask)
        expect(paused.pausedUntil == "2026-12-04" && paused.pauseId == 52, "pause fields")
        let steps = try decode(NovaTask.self, stepsTask)
        expect(steps.isMetric && steps.isTrack, "the steps row is a metric track")

        let old = try decode(TasksOverview.self, #"{"today":"2026-11-30","days":[{"date":"2026-11-30","label":"Today","tasks":[\#(oldTask)]}],"backlog":[]}"#)
        expect(old.paused == nil, "an older backend has no paused list")
        let none = try decode(TasksOverview.self, #"{"today":"2026-11-30","days":[],"backlog":[],"upcoming_daily":[],"paused":[]}"#)
        expect(none.paused?.isEmpty == true, "an empty paused list")
        let some = try decode(TasksOverview.self, #"{"today":"2026-11-30","days":[],"backlog":[],"paused":[\#(pausedTask)]}"#)
        expect(some.paused?.first?.pauseId == 52, "a paused row")
    }

    static func checkLines() {
        var task = NovaTask(id: 1, title: "Workout", shortTitle: nil, notes: nil, daily: true, status: "pending",
                            mustDo: false, scheduledFor: nil, dueDate: nil, overdue: false, hasBlock: false,
                            source: nil)
        task.weekCount = WeekCount(done: 0, of: 2)
        expect(task.weekCountLine == "0 of 2 this week", task.weekCountLine ?? "nil")
        task.weekCount = WeekCount(done: 2, of: 0)
        expect(task.weekCountLine == nil, "a week with nothing left to count says nothing")
        task.carriedFrom = "2026-11-29"
        expect(task.carriedFromLine == "From Sunday", task.carriedFromLine ?? "nil")
        task.carriedFrom = "2026-12-02"
        expect(task.carriedFromLine == "From Wednesday", task.carriedFromLine ?? "nil")
        task.carriedFrom = "not a day"
        expect(task.carriedFromLine == nil, "an unreadable day is not shown")
        expect(TaskDate.weekday("2026-11-30") == "Monday", "Monday")
        expect(task.pausedLine == "Paused", "no end")
        task.pausedUntil = "2026-12-04"
        expect(task.pausedLine == "Paused until Fri Dec 4", task.pausedLine)
        task.pausedUntil = ""
        expect(task.pausedLine == "Paused", "an empty day is no end")
    }

    static func checkResumeAnswers() throws {
        let ended = try decode(PauseResumeResponse.self, #"{"task":\#(pausedTask),"change_id":61}"#)
        expect(ended.outcome == .resumed(task: try decode(NovaTask.self, pausedTask), changeID: 61), "resumed")
        let group = try decode(PauseResumeResponse.self, #"{"task":null,"change_id":62}"#)
        expect(group.outcome == .resumed(task: nil, changeID: 62), "a group pause has no task")
        let approval = try decode(PauseResumeResponse.self, #"{"approval_id":19}"#)
        expect(approval.outcome == .throughApproval(19), "through an approval")
        let empty = try decode(PauseResumeResponse.self, "{}")
        expect(empty.outcome == nil, "an answer with neither is not acted on")
        // A task the app cannot read does not turn a real resume into a failure (N4)
        let odd = try decode(PauseResumeResponse.self, #"{"task":{"id":"x"},"change_id":63}"#)
        expect(odd.outcome == .resumed(task: nil, changeID: 63), "the change still counts")
    }

    // Today's Paused section, one row per pause (review S2, S3)
    static func checkPausedGroups() {
        func row(_ id: Int, _ title: String, pause: Int?, category: String? = "workout",
                 track: TaskTrack? = nil) -> NovaTask {
            NovaTask(id: id, title: title, shortTitle: nil, notes: nil, daily: true, status: "pending",
                     mustDo: false, scheduledFor: nil, dueDate: nil, overdue: false, hasBlock: false, source: nil,
                     track: track, pausedUntil: "2026-12-04", pauseId: pause, category: category)
        }
        // Run B under its own pause 52 and under the workouts group 54, with Lift day and Easy ride
        let paused = [row(41, "Run B", pause: 52), row(41, "Run B", pause: 54), row(43, "Lift day", pause: 54),
                      row(44, "Easy ride", pause: 54, category: "cardio"), row(43, "Lift day", pause: 54)]
        let groups = PausedGroup.groups(paused)
        expect(groups.map(\.id) == ["pause-52", "pause-54"], "\(groups.map(\.id))")
        expect(Set(groups.map(\.id)).count == groups.count, "unique keys for the ForEach")
        expect(groups[1].items.map(\.id) == [41, 43, 44], "each item once under its pause")
        expect(groups[0].title == "Run B" && !groups[0].isGroup && groups[0].itemsLine == nil, "one item")
        expect(groups[1].title == "Workouts" && groups[1].isGroup, groups[1].title)
        expect(groups[1].itemsLine == "Run B, Lift day and Easy ride", groups[1].itemsLine ?? "")
        expect(groups[1].pausedLine == "Paused until Fri Dec 4", groups[1].pausedLine)
        expect(PausedGroup.itemCount(paused) == 3, "the count names each item once")
        // The toast names what really resumed: the answer to a group has no task
        expect(groups[1].resumedLine(answer: nil) == "Resumed your workouts", groups[1].resumedLine(answer: nil))
        expect(groups[0].resumedLine(answer: paused[0]) == "Resumed Run B", "a task pause")
        let single = PausedGroup.groups([row(43, "Lift day", pause: 55)])[0]
        expect(single.resumedLine(answer: nil) == "Resumed your workouts", "a group of one is still the group")
        // A track pause: the track's name
        let track = TaskTrack(id: 3, name: "Proverbs", kind: "proverbs")
        let reading = PausedGroup.groups([row(60, "Proverbs 1", pause: 70, category: nil, track: track),
                                          row(61, "Proverbs 2", pause: 70, category: nil, track: track)])[0]
        expect(reading.title == "Proverbs" && reading.resumedLine(answer: paused[0]) == "Resumed Proverbs", reading.title)
        // Mixed items with no shared name
        let mixed = PausedGroup.groups([row(1, "A", pause: 80, category: nil), row(2, "B", pause: 80, category: nil)])[0]
        expect(mixed.title == "2 items" && mixed.itemsLine == "A and B", mixed.title)
        // A row with no pause id stands alone, keyed by its task
        expect(PausedGroup.groups([row(9, "C", pause: nil)]).map(\.id) == ["task-9"], "no pause id")
    }

    // POST /pauses/{id}/resume: no body, a key that a retry reuses, refusals in words
    static func checkResumeOnTheWire() async throws {
        APIService.WriteKeys.reset()
        Script.shared.set("POST", "/pauses/52/resume", [.drop, .json(200, #"{"task":\#(pausedTask),"change_id":61}"#)])
        do {
            _ = try await APIService.resumePause(id: 52)
            preconditionFailure("Expected a dropped connection")
        } catch is URLError {}
        let ended = try await APIService.resumePause(id: 52)
        expect(ended == .resumed(task: try decode(NovaTask.self, pausedTask), changeID: 61), "ended")
        var seen = Script.shared.take()
        expect(seen.count == 2 && seen.allSatisfy { $0.method == "POST" && $0.body.isEmpty }, "empty body")
        expect(seen[0].key != nil && seen[0].key == seen[1].key, "the retry reuses the key")
        expect(APIService.WriteKeys.pending == 0, "a success ends the key")

        Script.shared.set("POST", "/pauses/51/resume", [.json(200, #"{"approval_id":19}"#)])
        expect(try await APIService.resumePause(id: 51) == .throughApproval(19), "approval")

        Script.shared.set("POST", "/pauses/9/resume", [.json(404, #"{"detail":"No pause with that id"}"#)])
        do {
            _ = try await APIService.resumePause(id: 9)
            preconditionFailure("Expected 404")
        } catch APIError.rejected(let words) {
            expect(words == APIService.pauseGoneMessage, words)
        }
        Script.shared.set("POST", "/pauses/53/resume", [
            .json(409, #"{"detail":"Nothing was changed. Run B isn't paused.","code":"not_paused"}"#),
            .json(409, #"{"code":"not_paused"}"#),
        ])
        for expected in ["Nothing was changed. Run B isn't paused.", APIService.notPausedMessage] {
            do {
                _ = try await APIService.resumePause(id: 53)
                preconditionFailure("Expected 409")
            } catch APIError.rejected(let words) {
                expect(words == expected, words)
            }
        }
        Script.shared.set("POST", "/pauses/51/resume", [
            .json(503, #"{"detail":"Nothing was changed. Hevy didn't answer in time.","code":"hevy_unavailable"}"#),
        ])
        do {
            _ = try await APIService.resumePause(id: 51)
            preconditionFailure("Expected 503")
        } catch APIError.rejected(let words) {
            expect(words == "Nothing was changed. Hevy didn't answer in time.", words)
        }
        seen = Script.shared.take()
        expect(seen.allSatisfy { $0.key != nil }, "every resume carries a key")
    }

    static func checkResumeInState() async {
        let paused = NovaTask(id: 41, title: "Run B", shortTitle: nil, notes: nil, daily: true, status: "pending",
                              mustDo: false, scheduledFor: nil, dueDate: nil, overdue: false, hasBlock: false,
                              source: nil, pausedUntil: "2026-12-04", pauseId: 52)
        var answers: [Result<PauseResume, Error>] = [
            .success(.resumed(task: paused, changeID: 61)),
            .success(.throughApproval(19)),
            .failure(APIError.rejected("Nothing was changed. Run B isn't paused.")),
            .success(.resumed(task: nil, changeID: 62)),
        ]
        let one = PausedGroup.groups([paused])[0]
        var fetches = 0
        var asked: [Int] = []
        let state = TasksTabState(fetchOverview: {
            fetches += 1
            return TasksOverview(today: day, days: [], backlog: [], paused: [paused])
        }, resumePause: { id in
            asked.append(id)
            return try answers.removeFirst().get()
        }, sleep: { _ in })

        await state.resume(one)
        expect(asked == [52] && fetches == 1, "one resume, then the list is read again")
        expect(state.toast.offer?.changeID == 61 && state.toast.offer?.text == "Resumed Run B", "undo offered")
        expect(state.message == nil && state.approvalToOpen == nil, "nothing else said")
        expect(state.resuming.isEmpty, "not resuming after the answer")

        await state.resume(one)
        expect(state.approvalToOpen == 19, "the approval is handed to Today")
        expect(state.message == TasksTabState.throughApprovalMessage("Run B") && !state.messageIsWarning,
               "said as news, not a failure")
        state.approvalOpened()
        expect(state.approvalToOpen == nil, "opened once")

        await state.resume(one)
        expect(state.message == "Nothing was changed. Run B isn't paused." && state.messageIsWarning,
               "a refusal is a failure in words")
        expect(fetches == 3, "read again after a refusal too")

        // A group pause: one Resume for its items, and the toast names the group (review S2)
        let lift = NovaTask(id: 43, title: "Lift day", shortTitle: nil, notes: nil, daily: true, status: "pending",
                            mustDo: false, scheduledFor: nil, dueDate: nil, overdue: false, hasBlock: false,
                            source: nil, pausedUntil: nil, pauseId: 54, category: "workout")
        var runB = paused
        runB.category = "workout"
        runB.pauseId = 54
        let workouts = PausedGroup.groups([runB, lift])[0]
        await state.resume(workouts)
        expect(asked.last == 54 && asked.count == 4, "one request for the group")
        expect(state.toast.offer?.changeID == 62 && state.toast.offer?.text == "Resumed your workouts",
               state.toast.offer?.text ?? "no toast")

        // A row with no pause id has no Resume to send
        var noPause = paused
        noPause.pauseId = nil
        await state.resume(PausedGroup.groups([noPause])[0])
        expect(asked.count == 4, "nothing sent without a pause id")
    }

    // The steps row: a tap says the sentence without a request; a 409 metric from the Pi is the
    // same sentence, as news, and nothing is retried
    static func checkSteps() async throws {
        let state = TasksTabState(fetchOverview: { TasksOverview(today: day, days: [], backlog: []) }, sleep: { _ in })
        state.explainMetric()
        expect(state.message == TasksTabState.metricMessage && !state.messageIsWarning, "a tap says why")

        Script.shared.set("POST", "/tasks/33/complete", [
            .json(409, #"{"detail":"This one checks itself from your Oura ring.","code":"metric","task":\#(stepsTask)}"#),
        ])
        let wired = TasksTabState(fetchOverview: { TasksOverview(today: day, days: [], backlog: []) }, sleep: { _ in })
        await wired.toggle(TaskRowAction(taskID: 33, day: day, kind: .complete), title: "Steps")
        expect(wired.message == "This one checks itself from your Oura ring." && !wired.messageIsWarning,
               wired.message ?? "nil")
        expect(wired.toast.offer == nil, "nothing to undo")
        expect(Script.shared.take().count == 1, "sent once, never retried")
    }

    static func checkLinks() {
        let chapter = TaskLink(url: "https://www.bible.com/bible/116/PRO.30.NLT", kind: "youversion", label: "Open in YouVersion")
        expect(chapter.presentation(canOpen: { _ in false }) == .button(URL(string: chapter.url)!),
               "a YouVersion chapter is a button whether or not the app is there (Safari opens it)")
        let search = TaskLink(url: "https://www.youtube.com/results?search_query=BibleProject+overview+Acts",
                              kind: "youtube", label: "Find on YouTube")
        expect(search.presentation(canOpen: { _ in false }) == .button(URL(string: search.url)!), "search link")
        let plain = TaskLink(url: "http://www.bible.com/bible/116/PRO.30.NLT", kind: "youversion", label: "x")
        expect(plain.presentation(canOpen: { _ in true }) == .plainText, "only https is opened")
    }
}
