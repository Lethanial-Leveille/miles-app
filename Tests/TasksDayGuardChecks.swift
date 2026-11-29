import Foundation

// This standalone executable links the real task model, state and API service.
// It has no production host, stored credentials, or network transport.
enum Constants { enum API { static let baseURL = "https://tasks-fixture.invalid" } }
enum AuthService { static func getValidAccessToken() async throws -> String { "synthetic-login" } }
struct DeviceTokenResponse: Decodable { let accessToken: String }
enum DeviceToken {
    static var current: String? { nil }
    static func forget() {}
}

private final class TasksFixtureProtocol: URLProtocol, @unchecked Sendable {
    nonisolated override class func canInit(with request: URLRequest) -> Bool { true }
    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    nonisolated override func stopLoading() {}

    nonisolated private func bodyData(for request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { return nil }
            if count == 0 { return body }
            body.append(contentsOf: buffer.prefix(count))
        }
    }

    nonisolated override func startLoading() {
        guard let url = request.url,
              url.host == "tasks-fixture.invalid",
              request.httpMethod == "POST",
              request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-login" else {
            preconditionFailure("Unexpected synthetic request")
        }
        if url.path == "/chat/stream" {
            sendChatFixture(url)
            return
        }
        if url.path == "/tasks/7/backlog" {
            precondition(request.httpBody == nil && request.httpBodyStream == nil)
        } else {
            precondition(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            let body = bodyData(for: request).flatMap {
                (try? JSONSerialization.jsonObject(with: $0)) as? [String: String]
            }
            precondition(body == ["day": "2026-11-25"], "Rendered day was not sent verbatim")
        }

        let status: Int
        let body: String
        switch url.path {
        case "/tasks/7/complete", "/tasks/7/reopen":
            status = 409
            body = """
            {"detail":"Fixture day notice","code":"day_changed","today":"2026-11-26"}
            """
        case "/tasks/8/complete", "/tasks/8/reopen", "/tasks/7/backlog":
            // Legacy server accepts the payload and returns its existing response shape.
            status = 200
            body = """
            {"completed":true,"day":"2026-11-26","task":{"id":8,"title":"Fixture","daily":true,
            "status":"pending","must_do":false,"overdue":false,"has_block":false}}
            """
        case "/tasks/9/reopen":
            status = 409
            body = """
            {"detail":"That task is not done today","code":"not_done"}
            """
        case "/tasks/10/complete":
            status = 401
            body = """
            {"detail":"Unauthorized"}
            """
        default:
            preconditionFailure("Unexpected synthetic path")
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    nonisolated private func sendChatFixture(_ url: URL) {
        let body = bodyData(for: request).flatMap {
            (try? JSONSerialization.jsonObject(with: $0)) as? [String: String]
        } ?? [:]
        let receipt = "00000000-0000-4000-8000-000000000001"
        precondition(body["conversation_id"].flatMap(UUID.init(uuidString:)) != nil)
        precondition(body["request_id"].flatMap(UUID.init(uuidString:)) != nil)
        precondition(body["channel"] == "text")
        let payload: String
        switch body["message"] {
        case "Propose":
            precondition(body["proposal_receipt"] == nil)
            payload = #"{"text":"Create the synthetic event?","proposal_receipt":"\#(receipt)"}"#
        case "Yes":
            precondition(body["proposal_receipt"] == receipt)
            payload = #"{"text":"Event created."}"#
        case "Drop":
            // Words arrive, then the body ends with no final frame
            payload = #"{"text":"Done. I saved the task."}"#
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                           headerFields: ["Content-Type": "text/event-stream"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("event: delta\ndata: \(payload)\n\n".utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        default:
            preconditionFailure("Unexpected chat fixture message")
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil,
                                       headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("event: done\ndata: \(payload)\n\n".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

}

@main
@MainActor
struct TasksDayGuardChecks {
    private static let oldDay = "2026-11-25"
    private static let newDay = "2026-11-26"

    private static func task(_ id: Int = 7, done: Bool = false) -> NovaTask {
        NovaTask(id: id, title: "Fixture", shortTitle: nil, notes: nil, daily: true,
                 status: done ? "done" : "pending", mustDo: false, scheduledFor: nil,
                 dueDate: nil, overdue: false, hasBlock: false, source: nil)
    }

    private static func overview(_ today: String) -> TasksOverview {
        TasksOverview(today: today, days: [
            TaskDayGroup(date: today, label: "Today", tasks: [task()]),
            TaskDayGroup(date: "2026-11-27", label: "Later", tasks: [task(8, done: true)]),
        ], backlog: [task(11)])
    }

    static func main() async throws {
        precondition(URLProtocol.registerClass(TasksFixtureProtocol.self))
        defer { URLProtocol.unregisterClass(TasksFixtureProtocol.self) }
        try await checkWireContract()
        let chat = ChatService()
        let question = await chat.send(text: "Propose")
        let outcome = await chat.send(text: "Yes")
        precondition(question == "Create the synthetic event?" && outcome == "Event created.")
        let dropped = await chat.send(text: "Drop")
        precondition(dropped == nil)
        precondition(chat.errorMessage == ChatService.droppedStreamMessage)
        precondition(!chat.messages.contains { $0.text == "Done. I saved the task." })
        await checkOldRowsAcrossBoundary()
        await checkOverlappingRefreshesAndRepeatedTaps()
        await checkNoticeSurvivesFailedRefresh()
        print("Tasks day guard checks passed")
    }

    private static func checkWireContract() async throws {
        for kind in [TaskRowAction.Kind.complete, .reopen] {
            do {
                _ = try await APIService.applyTaskAction(.init(taskID: 7, day: oldDay, kind: kind))
                preconditionFailure("Expected typed day_changed")
            } catch APIError.dayChanged {
                precondition(APIError.dayChanged.localizedDescription == "The day changed at 4 a.m. Nothing was changed.")
            }
            let result = try await APIService.applyTaskAction(.init(taskID: 8, day: oldDay, kind: kind))
            precondition(result.task.id == 8 && result.changeId == nil)
        }
        do {
            _ = try await APIService.applyTaskAction(.init(taskID: 9, day: oldDay, kind: .reopen))
            preconditionFailure("Expected ordinary conflict")
        } catch APIError.rejected(let detail) {
            precondition(detail == "That task is not done today")
        }
        var expired = 0
        APIService.onUnauthorized = { expired += 1 }
        defer { APIService.onUnauthorized = nil }
        do {
            _ = try await APIService.applyTaskAction(.init(taskID: 10, day: oldDay, kind: .complete))
            preconditionFailure("Expected unauthorized")
        } catch APIError.unauthorized {
            precondition(expired == 1)
        }
        _ = try await APIService.backlogTask(id: 7)
    }

    private static func checkOldRowsAcrossBoundary() async {
        for done in [false, true] {
            var fetches = 0
            var sent: [TaskRowAction] = []
            var feedback = 0
            let state = TasksTabState(fetchOverview: {
                fetches += 1
                // 23:59, 00:00, 03:59, then the first overview at 04:00.
                return overview(fetches < 4 ? oldDay : newDay)
            }, applyAction: { action in
                sent.append(action)
                throw APIError.dayChanged
            })
            await state.load()
            let oldRow = state.overview!.action(for: task(done: done))
            await state.load()
            precondition(state.overview!.today == oldDay)
            await state.load()
            precondition(state.overview!.today == oldDay)
            await state.load()
            precondition(state.overview!.today == newDay)
            await state.toggle(oldRow) { feedback += 1 }
            precondition(sent == [.init(taskID: 7, day: oldDay, kind: done ? .reopen : .complete)])
            precondition(fetches == 5 && feedback == 0)
            precondition(state.overview!.today == newDay && state.busy.isEmpty)
            precondition(state.message == APIError.dayChanged.localizedDescription)
            precondition(state.overview!.action(for: task(done: done)).day == newDay)
        }
        let snapshot = overview(oldDay)
        precondition(snapshot.action(for: snapshot.days[1].tasks[0]).day == oldDay)
        precondition(snapshot.action(for: snapshot.backlog[0]).day == oldDay)
    }

    private static func checkOverlappingRefreshesAndRepeatedTaps() async {
        let firstLoad = Pause<TasksOverview>()
        let firstStarted = Pause<Void>()
        let action = Pause<TaskActionResponse>()
        let actionStarted = Pause<Void>()
        var fetches = 0
        var sent: [TaskRowAction] = []
        var feedback = 0
        let state = TasksTabState(fetchOverview: {
            fetches += 1
            switch fetches {
            case 1: return overview(oldDay)
            case 2:
                firstStarted.resume(())
                return await firstLoad.wait()
            default: return overview(newDay)
            }
        }, applyAction: { mutation in
            sent.append(mutation)
            actionStarted.resume(())
            return await action.wait()
        })
        await state.load()
        let oldRow = state.overview!.action(for: task())
        let earlier = Task { await state.load() }
        await firstStarted.wait()
        let mutation = Task { await state.toggle(oldRow) { feedback += 1 } }
        await actionStarted.wait()
        await state.load()
        let refreshed = state.overview!.action(for: task())
        await state.toggle(refreshed)
        precondition(state.busy == [7] && sent == [oldRow])
        firstLoad.resume(overview(oldDay))
        await earlier.value
        precondition(state.overview!.today == newDay)
        action.resume(TaskActionResponse(task: task(done: true)))
        await mutation.value
        precondition(sent == [oldRow] && feedback == 1 && state.busy.isEmpty)
        precondition(fetches == 4 && state.message == nil && !state.isLoading)
    }

    private static func checkNoticeSurvivesFailedRefresh() async {
        var calls = 0
        var fetches = 0
        let state = TasksTabState(fetchOverview: {
            fetches += 1
            if fetches == 2 { throw APIError.serverError(503) }
            return overview(fetches == 1 ? oldDay : newDay)
        }, applyAction: { _ in
            calls += 1
            throw APIError.dayChanged
        })
        await state.load()
        await state.toggle(state.overview!.action(for: task()))
        precondition(calls == 1)
        precondition(state.message?.contains(APIError.dayChanged.localizedDescription) == true)
        precondition(state.message?.contains("503") == true)
        await state.load()
        precondition(state.message == APIError.dayChanged.localizedDescription)
        state.dismissMessage()
        precondition(state.message == nil)
    }
}

@MainActor
private final class Pause<Value: Sendable> {
    private var value: Value?
    private var waiting: CheckedContinuation<Value, Never>?

    func wait() async -> Value {
        if let value { return value }
        return await withCheckedContinuation { waiting = $0 }
    }

    func resume(_ result: Value) {
        value = result
        waiting?.resume(returning: result)
        waiting = nil
    }
}
