import Foundation

// Standalone checks for Tasks editing (piece 3). Links the real task model, state and API
// service against a synthetic host and login, with an in process URL protocol. Fake data only.
enum Constants { enum API { static let baseURL = "https://tasks-fixture.invalid" } }
enum AuthService { static func getValidAccessToken() async throws -> String { "synthetic-login" } }
struct DeviceTokenResponse: Decodable { let accessToken: String }
enum DeviceToken {
    static var current: String? { nil }
    static func forget() {}
}

// One request as the fixture saw it
struct SeenRequest: Sendable {
    let method: String
    let path: String
    let key: String?
    let body: String
}

// What the fixture answers: a status and JSON, or a dropped connection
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

private final class EditingFixtureProtocol: URLProtocol, @unchecked Sendable {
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

private let plainTask = """
{"id":7,"title":"Call the bank","short_title":null,"notes":null,"daily":false,"status":"pending",
"must_do":false,"scheduled_for":"2026-11-29","due_date":null,"start_date":null,"overdue":false,
"has_block":false,"source":"manual","weekdays":null,"repeat_label":null,"track":null,
"assignment":null,"link":null}
"""

private let trackTask = """
{"id":12,"title":"Read Book A chapter 4","short_title":null,"notes":null,"daily":true,"status":"pending",
"must_do":false,"scheduled_for":null,"due_date":null,"start_date":null,"overdue":false,
"has_block":false,"source":"track","weekdays":[1,4],"repeat_label":"Mon, Thu",
"track":{"id":3,"name":"Reading","kind":"book"},"assignment":"book:12:ch4",
"link":{"url":"kindle://","kind":"app","label":"Open Kindle"}}
"""

@main
@MainActor
struct TasksEditingChecks {
    static let day = "2026-11-29"

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: Data(json.utf8))
    }

    static func task(_ id: Int = 7, title: String = "Call the bank", daily: Bool = false,
                     track: TaskTrack? = nil, assignment: String? = nil) -> NovaTask {
        NovaTask(id: id, title: title, shortTitle: nil, notes: nil, daily: daily, status: "pending",
                 mustDo: false, scheduledFor: nil, dueDate: nil, overdue: false, hasBlock: false,
                 source: nil, weekdays: daily ? [7] : nil, repeatLabel: daily ? "Sundays" : nil,
                 track: track, assignment: assignment)
    }

    static func overview(_ tasks: [NovaTask]) -> TasksOverview {
        TasksOverview(today: day, days: [TaskDayGroup(date: day, label: "Today", tasks: tasks)], backlog: [])
    }

    static func json(_ text: String) -> [String: AnyHashable] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: AnyHashable] ?? [:]
    }

    static func main() async throws {
        precondition(URLProtocol.registerClass(EditingFixtureProtocol.self))
        defer { URLProtocol.unregisterClass(EditingFixtureProtocol.self) }
        try checkDecoding()
        checkRequestBodies()
        try await checkWireBodies()
        try await checkKeyReuse()
        checkToastMachine()
        await checkToastInState()
        try await checkUndoRefusals()
        try await checkAssignmentChanged()
        checkLinkRules()
        try await checkChatLink()
        print("Tasks editing checks passed")
    }

    // Task decoding: the new fields null, present, and absent from an older backend
    static func checkDecoding() throws {
        let plain = try decode(NovaTask.self, plainTask)
        precondition(plain.weekdays == nil && plain.repeatLabel == nil && plain.track == nil)
        precondition(plain.assignment == nil && plain.link == nil && plain.startDate == nil && !plain.isTrack)

        let track = try decode(NovaTask.self, trackTask)
        precondition(track.weekdays == [1, 4] && track.repeatLabel == "Mon, Thu")
        precondition(track.track == TaskTrack(id: 3, name: "Reading", kind: "book") && track.isTrack)
        precondition(track.assignment == "book:12:ch4")
        precondition(track.link == TaskLink(url: "kindle://", kind: "app", label: "Open Kindle"))

        let legacy = try decode(NovaTask.self, """
        {"id":8,"title":"Show B","daily":true,"status":"done","must_do":false,"overdue":false,"has_block":false}
        """)
        precondition(legacy.weekdays == nil && legacy.track == nil && legacy.link == nil)

        let complete = try decode(TaskActionResponse.self, #"{"completed":true,"day":"2026-11-29","task":\#(plainTask),"change_id":41}"#)
        precondition(complete.changeId == 41)
        let repeatDone = try decode(TaskActionResponse.self, #"{"completed":true,"day":"2026-11-29","task":\#(plainTask),"change_id":null}"#)
        precondition(repeatDone.changeId == nil)
        let stopped = try decode(TaskPatchResponse.self, #"{"task":null,"change_id":42,"calendar":null}"#)
        precondition(stopped.task == nil && stopped.changeId == 42 && stopped.calendar == nil)
        let moved = try decode(TaskPatchResponse.self, #"{"task":\#(plainTask),"change_id":43,"calendar":"not_moved"}"#)
        precondition(moved.task?.id == 7 && moved.calendar == "not_moved")
        let deleted = try decode(TaskDeleteResponse.self, #"{"change_id":44}"#)
        precondition(deleted.changeId == 44)
        let undone = try decode(TaskUndoResponse.self, #"{"said":"Undid deleting Call the bank.","task":\#(plainTask),"calendar":null}"#)
        precondition(undone.said == "Undid deleting Call the bank." && undone.task?.id == 7)
    }

    // PATCH validation shapes, complete with assignment, repeat create
    static func checkRequestBodies() {
        precondition(TaskPatch.title("  Call the bank  ").body as? [String: String] == ["title": "Call the bank"])
        precondition(TaskPatch.title("   ").body == nil)
        precondition(TaskPatch.title(String(repeating: "a", count: 201)).body == nil)
        precondition(TaskPatch.title(String(repeating: "a", count: 200)).body != nil)
        precondition(TaskPatch.weekdays([4, 1]).body?["weekdays"] as? [Int] == [1, 4])
        precondition(TaskPatch.weekdays([]).body == nil)
        precondition(TaskPatch.weekdays([1, 1]).body == nil)
        precondition(TaskPatch.weekdays([0]).body == nil && TaskPatch.weekdays([8]).body == nil)
        let stop = TaskPatch.stopRepeat.body
        precondition(stop?.count == 1 && stop?["repeat"] as? Bool == false)

        let complete = TaskRowAction(taskID: 12, day: day, kind: .complete, assignment: "book:12:ch4")
        precondition(complete.body == ["day": day, "assignment": "book:12:ch4"])
        precondition(TaskRowAction(taskID: 7, day: day, kind: .complete).body == ["day": day])
        // The reopen route refuses any key but day
        precondition(TaskRowAction(taskID: 12, day: day, kind: .reopen, assignment: "x").body == ["day": day])
        let snapshot = overview([task(12, track: TaskTrack(id: 3, name: "Reading", kind: "book"), assignment: "book:12:ch4")])
        precondition(snapshot.action(for: snapshot.days[0].tasks[0]).assignment == "book:12:ch4")

        let none = TaskRepeat.none.createBody(title: "Call the bank", place: "backlog", dueDate: "2026-12-01")
        precondition(none?["where"] as? String == "backlog" && none?["due_date"] as? String == "2026-12-01")
        precondition(none?["weekdays"] == nil)
        let daily = TaskRepeat.daily.createBody(title: "Show B", place: "today", dueDate: "2026-12-01")
        precondition(daily?.count == 2 && daily?["where"] as? String == "daily")
        let weekly = TaskRepeat.weekdays([7, 4]).createBody(title: "Show B", place: "today", dueDate: nil)
        precondition(weekly?["where"] as? String == "repeat" && weekly?["weekdays"] as? [Int] == [4, 7])
        precondition(weekly?["due_date"] == nil)
        precondition(TaskRepeat.weekdays([]).createBody(title: "Show B", place: "today", dueDate: nil) == nil)
    }

    // The bytes that reach the Pi, each with an Idempotency-Key
    static func checkWireBodies() async throws {
        APIService.WriteKeys.reset()
        Script.shared.set("PATCH", "/tasks/7", [.json(200, #"{"task":\#(plainTask),"change_id":1,"calendar":null}"#)])
        _ = try await APIService.patchTask(id: 7, .title(" Call the bank "))
        Script.shared.set("POST", "/tasks/12/complete", [.json(200, #"{"completed":true,"day":"2026-11-29","task":\#(trackTask),"change_id":2}"#)])
        let done = try await APIService.applyTaskAction(.init(taskID: 12, day: day, kind: .complete, assignment: "book:12:ch4"))
        precondition(done.changeId == 2 && done.task.isTrack)
        Script.shared.set("POST", "/tasks", [.json(201, #"{"task":\#(trackTask)}"#)])
        _ = try await APIService.createTask(title: "Show B", repeat: .weekdays([4, 1]), where: "today", dueDate: nil)
        Script.shared.set("DELETE", "/tasks/7", [.json(200, #"{"change_id":3}"#)])
        let deleted = try await APIService.deleteTask(id: 7)
        precondition(deleted.changeId == 3)
        Script.shared.set("POST", "/tasks/changes/3/undo", [.json(200, #"{"said":"Undid deleting Call the bank.","task":\#(plainTask),"calendar":null}"#)])
        let undone = try await APIService.undoChange(id: 3)
        precondition(undone.said == "Undid deleting Call the bank.")

        let seen = Script.shared.take()
        precondition(seen.map(\.body) == [
            #"{"title":"Call the bank"}"#,
            #"{"assignment":"book:12:ch4","day":"2026-11-29"}"#,
            #"{"title":"Show B","weekdays":[1,4],"where":"repeat"}"#,
            "", "",
        ])
        let keys = seen.compactMap(\.key)
        precondition(keys.count == 5 && Set(keys).count == 5, "Every write carries its own key")
        precondition(APIService.WriteKeys.pending == 0)
    }

    // A retry after a lost answer sends the same key; a success ends it
    static func checkKeyReuse() async throws {
        APIService.WriteKeys.reset()
        let action = TaskRowAction(taskID: 7, day: day, kind: .complete)
        let ok = Reply.json(200, #"{"completed":true,"day":"2026-11-29","task":\#(plainTask),"change_id":5}"#)
        Script.shared.set("POST", "/tasks/7/complete", [.drop, .json(503, #"{"detail":"Busy"}"#), ok, ok])
        Script.shared.set("POST", "/tasks", [.drop])
        do {
            _ = try await APIService.applyTaskAction(action)
            preconditionFailure("Expected a dropped connection")
        } catch is URLError {}
        // A create that is still unsettled is another scope and keeps its key
        do {
            _ = try await APIService.createTask(title: "Call the bank", where: "today", dueDate: nil)
            preconditionFailure("Expected a dropped connection")
        } catch is URLError {}
        do {
            _ = try await APIService.applyTaskAction(action)
            preconditionFailure("Expected a server error")
        } catch APIError.rejected(let detail) {
            precondition(detail == "Busy")
        }
        _ = try await APIService.applyTaskAction(action)
        precondition(APIService.WriteKeys.pending == 1, "The create's key is kept for its retry")
        // The same action later is a new action with a new key
        _ = try await APIService.applyTaskAction(action)
        let seen = Script.shared.take()
        let complete = seen.filter { $0.path == "/tasks/7/complete" }.compactMap(\.key)
        precondition(complete.count == 4 && complete[0] == complete[1] && complete[1] == complete[2])
        precondition(complete[3] != complete[0])
        let create = seen.first { $0.path == "/tasks" }!.key!
        Script.shared.set("POST", "/tasks", [.json(201, #"{"task":\#(plainTask)}"#)])
        _ = try await APIService.createTask(title: "Call the bank", where: "today", dueDate: nil)
        precondition(Script.shared.take().first!.key == create, "The create retry reuses its key")
        precondition(APIService.WriteKeys.pending == 0)
    }

    static func checkToastMachine() {
        var toast = UndoToastMachine()
        precondition(toast.phase == .hidden && toast.beginUndo() == nil)
        precondition(toast.offer(changeID: nil, text: "Completed Call the bank") == nil && toast.phase == .hidden)
        let first = toast.offer(changeID: 1, text: "Completed Call the bank")!
        precondition(toast.offer?.changeID == 1)
        let second = toast.offer(changeID: 2, text: "Deleted Show B")!
        toast.expire(token: first)
        precondition(toast.offer?.changeID == 2, "An old timer cannot hide a newer toast")
        toast.expire(token: second)
        precondition(toast.phase == .hidden)
        let third = toast.offer(changeID: 3, text: "Deleted Show B")!
        precondition(toast.beginUndo() == 3 && toast.isUndoing)
        precondition(toast.beginUndo() == nil, "One undo per toast")
        toast.expire(token: third)
        precondition(toast.isUndoing, "The timer does not hide a running undo")
        precondition(toast.offer(changeID: 4, text: "x") == nil)
        toast.finishUndo()
        precondition(toast.phase == .hidden)
        _ = toast.offer(changeID: 5, text: "x")
        toast.dismiss()
        precondition(toast.phase == .hidden)
        precondition(UndoToastMachine.seconds == 5)
    }

    // The tab state shows the toast after delete and complete, hides it after 5 seconds,
    // and an undo shows the Pi's sentence and reloads
    static func checkToastInState() async {
        let timer = Gate()
        var slept: [Double] = []
        var fetches = 0
        var undone: [Int] = []
        let state = TasksTabState(fetchOverview: {
            fetches += 1
            return overview([task()])
        }, applyAction: { action in
            TaskActionResponse(task: task(action.taskID), changeId: 21)
        }, deleteTask: { _ in TaskDeleteResponse(changeId: 22) },
           undoChange: { id in
            undone.append(id)
            return TaskUndoResponse(said: "Undid deleting Call the bank.", task: task(), calendar: nil)
        }, sleep: { seconds in
            slept.append(seconds)
            await timer.wait()
        })
        await state.load()
        await state.toggle(state.overview!.action(for: task()), title: "Call the bank")
        precondition(state.toast.offer == .init(changeID: 21, text: "Completed Call the bank", token: 1))
        await state.delete(task())
        precondition(state.toast.offer?.changeID == 22 && state.toast.offer?.text == "Deleted Call the bank")
        await state.undo()
        precondition(undone == [22] && state.toast.phase == .hidden)
        precondition(state.message == "Undid deleting Call the bank." && fetches == 4)
        // A track task is never deleted from the app
        await state.delete(task(12, track: TaskTrack(id: 3, name: "Reading", kind: "book")))
        precondition(fetches == 4 && state.toast.phase == .hidden)
        await state.delete(task())
        await Task.yield()
        precondition(slept.allSatisfy { $0 == 5 } && !slept.isEmpty)
        timer.open()
        for _ in 0..<5 { await Task.yield() }
        precondition(state.toast.phase == .hidden, "The toast goes after 5 seconds")
    }

    // A 409 or 410 from undo shows the reason and reloads
    static func checkUndoRefusals() async throws {
        Script.shared.set("POST", "/tasks/changes/30/undo", [
            .json(409, #"{"detail":"Nothing was changed. Only the newest change can be undone.","code":"not_newest"}"#)])
        Script.shared.set("POST", "/tasks/changes/31/undo", [
            .json(410, #"{"detail":"Nothing was changed. That change is more than 30 minutes old.","code":"expired"}"#)])
        for (id, reason) in [(30, "Only the newest change"), (31, "more than 30 minutes")] {
            var fetches = 0
            let state = TasksTabState(fetchOverview: {
                fetches += 1
                return overview([task()])
            }, deleteTask: { _ in TaskDeleteResponse(changeId: id) }, sleep: { _ in await Gate.never.wait() })
            await state.load()
            await state.delete(task())
            await state.undo()
            precondition(state.message?.contains(reason) == true)
            precondition(state.toast.phase == .hidden && fetches == 3)
        }
        _ = Script.shared.take()
    }

    // assignment_changed: the notice, a reload, and no retry
    static func checkAssignmentChanged() async throws {
        Script.shared.set("POST", "/tasks/12/complete", [
            .json(409, #"{"detail":"Nothing was changed.","code":"assignment_changed","task":\#(trackTask)}"#)])
        do {
            _ = try await APIService.applyTaskAction(.init(taskID: 12, day: day, kind: .complete, assignment: "book:12:ch3"))
            preconditionFailure("Expected assignment_changed")
        } catch APIError.assignmentChanged {}
        precondition(Script.shared.take().count == 1)

        var calls = 0
        var fetches = 0
        var feedback = 0
        let row = task(12, daily: true, track: TaskTrack(id: 3, name: "Reading", kind: "book"), assignment: "book:12:ch3")
        let state = TasksTabState(fetchOverview: {
            fetches += 1
            return overview([row])
        }, applyAction: { _ in
            calls += 1
            throw APIError.assignmentChanged
        }, sleep: { _ in })
        await state.load()
        await state.toggle(state.overview!.action(for: row)) { feedback += 1 }
        precondition(calls == 1 && fetches == 2 && feedback == 0)
        precondition(state.message == "This changed since the list loaded")
        precondition(state.toast.phase == .hidden && state.busy.isEmpty)
        // A track title is never sent for a rename
        let renamed = await state.rename(row, to: "Show B")
        precondition(!renamed && fetches == 2)
    }

    static func checkLinkRules() {
        let yes: (URL) -> Bool = { _ in true }
        let no: (URL) -> Bool = { _ in false }
        let video = TaskLink(url: "https://www.youtube.com/watch?v=fake0000001", kind: "youtube", label: "Watch on YouTube")
        precondition(video.presentation(canOpen: no) == .button(URL(string: video.url)!), "Web links skip canOpenURL")
        let podcast = TaskLink(url: "https://podcasts.apple.com/us/podcast/podcast-c/id1", kind: "apple_podcasts", label: "Open in Apple Podcasts")
        precondition(podcast.presentation(canOpen: no) != .plainText)
        precondition(TaskLink(url: "http://example.com", kind: "youtube", label: "x").presentation(canOpen: yes) == .plainText)
        precondition(TaskLink(url: "", kind: "youtube", label: "x").presentation(canOpen: yes) == .plainText)
        for scheme in ["ibooks://", "kindle://", "libby://"] {
            let app = TaskLink(url: scheme, kind: "app", label: "Open")
            precondition(app.presentation(canOpen: yes) == .button(URL(string: scheme)!))
            precondition(app.presentation(canOpen: no) == .plainText)
        }
        var asked: [String] = []
        let other = TaskLink(url: "otherapp://", kind: "app", label: "Open")
        precondition(other.presentation(canOpen: { asked.append($0.absoluteString); return true }) == .plainText)
        precondition(asked.isEmpty, "An undeclared scheme is never queried")
        precondition(TaskLink(json: ["url": "kindle://", "kind": "app", "label": "Open Kindle"]) != nil)
        precondition(TaskLink(json: ["url": "kindle://"]) == nil && TaskLink(json: nil) == nil)
    }

    // The /chat/stream done event's link lands on the reply
    static func checkChatLink() async throws {
        precondition(URLProtocol.registerClass(ChatLinkProtocol.self))
        defer { URLProtocol.unregisterClass(ChatLinkProtocol.self) }
        let chat = ChatService()
        let reply = await chat.send(text: "Recommend a podcast")
        precondition(reply == "Try Podcast C.")
        precondition(chat.messages.last?.link?.label == "Open in Apple Podcasts")
    }
}

// Answers only /chat/stream with one done event carrying a link
private final class ChatLinkProtocol: URLProtocol, @unchecked Sendable {
    nonisolated override class func canInit(with request: URLRequest) -> Bool { request.url?.path == "/chat/stream" }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    nonisolated override func stopLoading() {}
    nonisolated override func startLoading() {
        let payload = #"{"text":"Try Podcast C.","link":{"url":"https://podcasts.apple.com/us/podcast/podcast-c/id1","kind":"apple_podcasts","label":"Open in Apple Podcasts"}}"#
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                                       headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("event: done\ndata: \(payload)\n\n".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

// Every sleeper waits until open. Gate.never stands in for a toast timer that never fires.
@MainActor
private final class Gate {
    static let never = Gate()
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
