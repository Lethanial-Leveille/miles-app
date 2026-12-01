import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case unauthorized
    case notFound
    case serverError(Int)
    case decodingError(String)
    case streamEndedEarly
    // The server refused and said why, like "That memory is already stored"
    case rejected(String)
    case dayChanged
    // A session route answered 409: the session is closed or missed, so it is read only now
    case notOpen(String)
    // A track row's assignment moved on since the list loaded; nothing was changed
    case assignmentChanged
    // The undo route refused (409 or 410) and said why
    case undoRefused(String)
    // Complete or reopen on the daily steps row (409 metric): it checks itself from the ring
    case metricTask(String)
    // A Hevy card's approve or skip answered 410: nothing was written. The card expired, or (since
    // the review fixes, backend 40891d8) a newer card in the same turn replaced it.
    case cardGone(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:               return "Internal error: bad URL."
        case .unauthorized:             return "Session expired. Please log in again."
        case .notFound:                 return "Resource not found."
        case .serverError(let code):    return "Server error (\(code))."
        case .decodingError(let msg):   return "Data error: \(msg)"
        case .streamEndedEarly:         return "The reply stopped partway through."
        case .rejected(let reason):     return reason
        case .dayChanged:                return "The day changed at 4 a.m. Nothing was changed."
        case .notOpen(let reason):      return reason
        case .assignmentChanged:        return "This changed since the list loaded"
        case .undoRefused(let reason):  return reason
        case .metricTask(let reason):   return reason
        case .cardGone(let reason):     return reason
        }
    }
}

enum APIService {

    // Set by AuthManager.init() — called whenever any request gets a 401
    static var onUnauthorized: (() -> Void)?

    // A chat turn blocks until every tool call finishes, which can outlast URLSession's
    // 60 second default
    private static let chatTimeout: TimeInterval = 180
    // Synthesis runs about a second to first audio, then streams the rest
    private static let speakTimeout: TimeInterval = 60
    // How much /speak audio to gather before handing it on: about 130 ms of 64kbps mp3
    private static let speakChunkSize = 1024

    // MARK: Public endpoints

    // Uptime, temperature, latency and whether each service runs
    static func fetchStatusDetails() async throws -> SystemDetails {
        let request = try await authenticatedRequest(path: "/status/details")
        return try await perform(request)
    }

    static func fetchStatus() async throws -> SystemStatus {
        let request = try await authenticatedRequest(path: "/status")
        return try await perform(request)
    }

    static func fetchMemories(limit: Int = 50, offset: Int = 0) async throws -> MemoryPage {
        let request = try await authenticatedRequest(path: "/memories?limit=\(limit)&offset=\(offset)")
        return try await perform(request)
    }

    // Memories Nova inferred on her own and is holding until they are approved
    static func fetchPendingMemories() async throws -> [Memory] {
        let request = try await authenticatedRequest(path: "/memories/pending")
        return try await perform(request)
    }

    static func approveMemory(id: Int) async throws {
        var request = try await authenticatedRequest(path: "/memories/\(id)/approve")
        request.httpMethod = "POST"
        try await performNoContent(request)
    }

    // Stored exactly as typed, explicit and active. The server answers 409 for a duplicate.
    static func addMemory(content: String) async throws {
        let request = try await jsonRequest(path: "/memories", method: "POST", body: ["content": content])
        try await performNoContent(request)
    }

    // An edit supersedes the memory rather than rewriting it, so the id can change and the
    // old wording stays readable through fetchMemoryHistory. Editing a pending one approves it.
    static func editMemory(id: Int, content: String) async throws -> MemoryEdit {
        let request = try await jsonRequest(path: "/memories/\(id)", method: "PATCH", body: ["content": content])
        return try await perform(request)
    }

    // What the memory says now and every wording it replaced, newest first
    static func fetchMemoryHistory(id: Int) async throws -> [MemoryVersion] {
        let request = try await authenticatedRequest(path: "/memories/\(id)/history")
        return try await perform(request)
    }

    // Pairs of stored memories that read alike, closest first. Pairs already judged
    // "keep both" never come back.
    static func fetchSimilarMemories() async throws -> [MemoryPair] {
        let request = try await authenticatedRequest(path: "/memories/similar")
        let answer: MemoryPairs = try await perform(request)
        return answer.pairs
    }

    // Remembers that these two are different facts, so the pair is never offered again.
    // Order does not matter.
    static func dismissSimilar(aID: Int, bID: Int) async throws {
        let request = try await jsonRequest(path: "/memories/similar/dismiss", method: "POST",
                                            body: ["a_id": aID, "b_id": bID])
        try await performNoContent(request)
    }

    // One sentence holding both, written by Claude on the Pi. Stores nothing, and takes a
    // few seconds.
    static func draftMerge(aID: Int, bID: Int) async throws -> MergeDraft {
        let request = try await jsonRequest(path: "/memories/merge/draft", method: "POST",
                                            body: ["a_id": aID, "b_id": bID])
        return try await perform(request)
    }

    // keep is superseded by content, so its history keeps the old wording, and drop is
    // deleted. All or nothing on the Pi. The result has a new id, so reload rather than patch.
    static func mergeMemories(keepID: Int, dropID: Int, content: String) async throws -> MergeResult {
        let request = try await jsonRequest(path: "/memories/merge", method: "POST",
                                            body: ["keep_id": keepID, "drop_id": dropID, "content": content])
        return try await perform(request)
    }

    // Requests waiting on his tap: texts to students' chats and Evallo edits
    static func fetchApprovals() async throws -> [Approval] {
        let request = try await authenticatedRequest(path: "/approvals")
        let list: ApprovalList = try await perform(request)
        return list.approvals
    }

    // Approves or skips exactly one request. The Pi refuses an expired one (410).
    // One request whatever its status, for a push about a request already decided or done.
    static func fetchApproval(id: Int) async throws -> Approval {
        let request = try await authenticatedRequest(path: "/approvals/\(id)")
        return try await perform(request)
    }

    static func decideApproval(id: Int, approve: Bool) async throws {
        var request = try await authenticatedRequest(path: "/approvals/\(id)/\(approve ? "approve" : "skip")")
        request.httpMethod = "POST"
        try await performNoContent(request)
    }

    // A Hevy card (hevy_routine_edit) or a coach note (coach_note): the Pi applies the card
    // before it answers, so the answer is the request as it now stands, with the result sentence
    // to show. The one place this request is made: a later field on it (for example the revision
    // of the card that was on screen) is added here.
    static func decideCard(id: Int, approve: Bool) async throws -> Approval {
        var request = try await authenticatedRequest(path: "/approvals/\(id)/\(approve ? "approve" : "skip")")
        request.httpMethod = "POST"
        return try await perform(request, rules: .card)
    }

    // A follow up question has no approve: the answer is one of the request's own options
    // ("Completed", "Canceled", "Yes", "No"). Full login only; the Pi refuses a second answer.
    // Returns the request as the Pi now has it: a Yes that lost to a Skip, or whose task could
    // not be added, comes back skipped or failed, not done.
    // card: the request is a Hevy card (the variation swap), so it takes the Hevy card rules: a 410
    // is APIError.cardGone (replaced before its expiry, or expired), as decideCard's is (review S4).
    @discardableResult
    static func chooseApproval(id: Int, choice: String, card: Bool = false) async throws -> Approval {
        var request = try await authenticatedRequest(path: "/approvals/\(id)/choose")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["choice": choice])
        return try await perform(request, rules: card ? .card : .standard)
    }

    // The Mac missed a job: "retry", "remind" (7 AM) or "skip". Returns the Pi's one-line answer.
    static func decideWatchdog(id: Int, decision: String) async throws -> String {
        var request = try await authenticatedRequest(path: "/watchdog/\(id)/\(decision)")
        request.httpMethod = "POST"
        let answer: WatchdogAnswer = try await perform(request)
        return answer.message
    }

    // Timers and reminders together, soonest first, told apart by kind
    static func fetchReminders() async throws -> [Reminder] {
        let request = try await authenticatedRequest(path: "/reminders")
        return try await perform(request)
    }

    static func cancelReminder(id: Int) async throws {
        var request = try await authenticatedRequest(path: "/reminders/\(id)")
        request.httpMethod = "DELETE"
        try await performNoContent(request)
    }

    // Every list by name, with how many items are still unchecked
    static func fetchLists() async throws -> [ShoppingList] {
        let request = try await authenticatedRequest(path: "/lists")
        return try await perform(request)
    }

    // Unchecked items in the order added. With includeChecked, the purchase history follows,
    // most recently checked first.
    static func fetchListItems(listID: Int, includeChecked: Bool = false) async throws -> [ListItem] {
        let request = try await authenticatedRequest(path: "/lists/\(listID)/items?include_checked=\(includeChecked)")
        return try await perform(request)
    }

    // Both are safe to repeat: checking a checked item is still 200 and keeps its first
    // checked_at. Only an item that no longer exists is a 404.
    static func checkListItem(id: Int) async throws {
        var request = try await authenticatedRequest(path: "/lists/items/\(id)/check")
        request.httpMethod = "POST"
        try await performNoContent(request)
    }

    static func uncheckListItem(id: Int) async throws {
        var request = try await authenticatedRequest(path: "/lists/items/\(id)/uncheck")
        request.httpMethod = "POST"
        try await performNoContent(request)
    }

    // Today, the next days and the backlog in one answer. The Pi's day starts at 4am.
    static func fetchTasksOverview(days: Int = 3) async throws -> TasksOverview {
        let request = try await authenticatedRequest(path: "/tasks/overview?days=\(days)")
        return try await perform(request)
    }

    // repeat none puts it in "today" or "backlog" with an optional yyyy-MM-dd due date;
    // daily and weekdays make a repeating task
    static func createTask(title: String, repeat choice: TaskRepeat = .none, where place: String,
                           dueDate: String?) async throws -> NovaTask {
        guard let body = choice.createBody(title: title, place: place, dueDate: dueDate) else {
            throw APIError.rejected("Pick at least one day.")
        }
        let response: TaskResponse = try await write(path: "/tasks", method: "POST", body: body,
                                                     scope: "create")
        return response.task
    }

    static func applyTaskAction(_ action: TaskRowAction) async throws -> TaskActionResponse {
        try await write(path: "/tasks/\(action.taskID)/\(action.kind.rawValue)", method: "POST",
                        body: action.body, scope: "task:\(action.taskID)", rules: .taskDayGuard)
    }

    // Clears the day and must do, and the Pi removes the task's MILES calendar block
    static func backlogTask(id: Int) async throws -> NovaTask {
        let response: TaskResponse = try await write(path: "/tasks/\(id)/backlog", method: "POST",
                                                     body: nil, scope: "task:\(id)")
        return response.task
    }

    static func patchTask(id: Int, _ patch: TaskPatch) async throws -> TaskPatchResponse {
        guard let body = patch.body else { throw APIError.rejected("Nothing was changed.") }
        return try await write(path: "/tasks/\(id)", method: "PATCH", body: body, scope: "task:\(id)")
    }

    // Archives the task, keeping its history; undoable for 30 minutes
    static func deleteTask(id: Int) async throws -> TaskDeleteResponse {
        try await write(path: "/tasks/\(id)", method: "DELETE", body: nil, scope: "task:\(id)")
    }

    // Only the newest change can be undone. A refusal is undoRefused with the reason.
    static func undoChange(id: Int) async throws -> TaskUndoResponse {
        try await write(path: "/tasks/changes/\(id)/undo", method: "POST", body: nil,
                        scope: "undo:\(id)", rules: .undo)
    }

    // Ends a pause today. The body is empty, with an Idempotency-Key, so a retry after a lost
    // answer replays the Pi's answer instead of acting twice. A 404 or a 409 not_paused is a
    // refusal in words; nothing was changed.
    static func resumePause(id: Int) async throws -> PauseResume {
        let response: PauseResumeResponse = try await write(path: "/pauses/\(id)/resume", method: "POST",
                                                            body: nil, scope: "pause:\(id)", rules: .pause)
        guard let outcome = response.outcome else {
            throw APIError.decodingError("The resume answer had neither a task nor an approval")
        }
        return outcome
    }

    // MARK: Idempotency-Key

    // Every Tasks write carries an Idempotency-Key. A key lives from the first attempt of an
    // action until a write on the same scope (one task, the plus sheet, one undo) succeeds,
    // so a retry after a lost answer sends the same key and the Pi replays what it did
    // instead of acting twice. The Pi stores only successes, so reusing a key after a
    // refusal runs the request again with every check.
    enum WriteKeys {
        private static var keys: [String: (scope: String, key: String)] = [:]
        // Swapped by the checks to see which key a request got
        static var make: () -> String = { UUID().uuidString }

        static func key(for fingerprint: String, scope: String) -> String {
            if let existing = keys[fingerprint] { return existing.key }
            let key = make()
            keys[fingerprint] = (scope, key)
            return key
        }

        static func succeeded(scope: String) {
            keys = keys.filter { $0.value.scope != scope }
        }

        static var pending: Int { keys.count }
        static func reset() { keys = [:] }
    }

    // A keyed write. The body is serialized with sorted keys so a retry sends the same bytes,
    // which the Pi hashes to match the stored answer.
    private static func write<T: Decodable>(path: String, method: String, body: [String: Any]?,
                                            scope: String, rules: StatusRules = .standard) async throws -> T {
        var request = try await authenticatedRequest(path: path)
        request.httpMethod = method
        var bytes = Data()
        if let body {
            bytes = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = bytes
        }
        let fingerprint = "\(method) \(path)\n" + String(decoding: bytes, as: UTF8.self)
        request.setValue(WriteKeys.key(for: fingerprint, scope: scope), forHTTPHeaderField: "Idempotency-Key")
        let result: T = try await perform(request, rules: rules)
        WriteKeys.succeeded(scope: scope)
        return result
    }

    // The Pi sends this phone its reminder and timer pushes once it knows the token
    static func registerPushDevice(token: String, environment: String, deviceName: String) async throws {
        let request = try await jsonRequest(
            path: "/push/register", method: "POST",
            body: ["token": token, "environment": environment, "device_name": deviceName])
        try await performNoContent(request)
    }

    static func unregisterPushDevice(token: String) async throws {
        var request = try await jsonRequest(path: "/push/unregister", method: "POST", body: ["token": token])
        // Logging out waits on this, and an offline phone should not wait a minute to sign out
        request.timeoutInterval = 5
        try await performNoContent(request)
    }

    // The Pi answers 503 with what it is missing, or 502 when Apple refuses, and either sentence
    // is what the caller shows
    static func sendTestPush() async throws -> Int {
        let request = try await jsonRequest(path: "/push/test", method: "POST", body: [:])
        let result: PushTestResult = try await perform(request)
        return result.sent
    }

    // The long lived token for background writes. Asked for with a full login.
    static func fetchDeviceToken() async throws -> String {
        var request = try await authenticatedRequest(path: "/auth/device")
        request.httpMethod = "POST"
        let result: DeviceTokenResponse = try await perform(request)
        return result.accessToken
    }

    // A geofence crossing, sent with the device token because it usually runs with the phone in a
    // pocket and no live login. It skips checkStatus on purpose: a refusal here is about the device
    // token, and must not log him out of the app the way a refused login does.
    static func reportPresence(state: String, at date: Date) async throws {
        guard let token = DeviceToken.current else { throw APIError.unauthorized }
        guard let url = URL(string: "\(Constants.API.baseURL)/presence/phone") else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["state": state, "at": ISO8601DateFormatter().string(from: date)])

        let (_, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 {
            // Expired or revoked: drop it, and the next login fetches a new one
            DeviceToken.forget()
            throw APIError.unauthorized
        }
        guard (200...299).contains(code) else { throw APIError.serverError(code) }
    }

    // Sent whole each time, since the Pi replaces every day it is given
    static func syncHealth(_ payload: HealthSyncPayload) async throws {
        var request = try await authenticatedRequest(path: "/health/sync")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(payload)
        try await performNoContent(request)
    }

    // From the start of today, so this morning's events still show
    static func fetchCalendar(days: Int = 7) async throws -> CalendarWeek {
        let request = try await authenticatedRequest(path: "/calendar/events?days=\(days)")
        return try await perform(request)
    }

    // MILES calendar events only; anything else is a 404. A new start alone keeps the length.
    // Returns the sentence the Pi wrote about what changed.
    static func changeEvent(id: String, title: String? = nil, start: Date? = nil, end: Date? = nil) async throws -> String {
        var body: [String: Any] = [:]
        if let title { body["title"] = title }
        // With the phone's offset, so the Pi never has to guess which timezone was meant
        if let start { body["start"] = eventTimeFormatter.string(from: start) }
        if let end { body["end"] = eventTimeFormatter.string(from: end) }
        let request = try await jsonRequest(path: "/calendar/events/\(pathSegment(id))", method: "PATCH", body: body)
        let answer: CalendarResult = try await perform(request)
        return answer.result
    }

    static func deleteEvent(id: String) async throws -> String {
        var request = try await authenticatedRequest(path: "/calendar/events/\(pathSegment(id))")
        request.httpMethod = "DELETE"
        let answer: CalendarResult = try await perform(request)
        return answer.result
    }

    // Deletes active and pending memories alike, so it doubles as "reject"
    static func deleteMemory(id: Int) async throws {
        var request = try await authenticatedRequest(path: "/memories/\(id)")
        request.httpMethod = "DELETE"
        try await performNoContent(request)
    }

    // offset 0 is the newest `limit` messages; rows inside a page arrive oldest first
    static func fetchHistory(limit: Int = 50, offset: Int = 0) async throws -> [Message] {
        let request = try await authenticatedRequest(path: "/history?limit=\(limit)&offset=\(offset)")
        return try await perform(request)
    }

    // How the reply will be rendered, not which device asked. The Pi decides whether to play
    // a reply in the room from the device, so an app turn on voice stays silent there.
    enum Channel: String {
        case text     // written for a screen, markdown allowed
        case voice    // written to be heard: no markdown, symbols spelled out
    }

    struct ChatTurn {
        let text: String
        let channel: Channel
        let conversationID: UUID
        let requestID: UUID
        let proposalReceipt: String?

        var body: [String: Any] {
            var body = ["message": text, "channel": channel.rawValue,
                        "conversation_id": conversationID.uuidString,
                        "request_id": requestID.uuidString]
            body["proposal_receipt"] = proposalReceipt
            return body
        }
    }

    static func chat(_ turn: ChatTurn) async throws -> (text: String, proposalReceipt: String?, link: TaskLink?) {
        var request = try await authenticatedRequest(path: "/chat")
        request.httpMethod = "POST"
        request.timeoutInterval = chatTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: turn.body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try checkStatus(response, data: data)

        // Server returns {"response": "..."}
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let text = json["response"] as? String {
            return (text, json["proposal_receipt"] as? String, TaskLink(json: json["link"]))
        }
        throw APIError.decodingError("Unexpected response format from /chat.")
    }

    // One piece of a streamed turn. The kind rides in the SSE "event:" line rather than
    // inside the JSON, and every payload is {"text": ...}, errors included.
    enum ChatEvent: Sendable {
        case delta(String)    // reply text as Nova writes it
        case stage(String)    // what Nova is doing while a tool runs, "Checking your calendar"
        case reset            // drop everything streamed so far and start the reply over
        case closed(String)   // a session closed during this turn, with its summary; before done
        // the whole reply, exactly as the Pi saved it to history, and a recommendation's link
        case done(String, proposalReceipt: String?, link: TaskLink?)
        case failure(String)  // the turn broke on the Pi. It is finished either way.
    }

    // The same turn as chat(text:), delivered as it is written. The Pi runs the turn to the
    // end whatever happens to this connection, so a dropped stream is a lost view of a turn
    // that still happened, never a turn that did not run.
    static func chatStream(_ turn: ChatTurn) -> AsyncThrowingStream<ChatEvent, Error> {
        eventStream(path: "/chat/stream", body: turn.body)
    }

    // Reads one streamed turn from any route that speaks the chat stream's events. rules is how
    // a refusal before the stream starts becomes an error, so a route can give its own status
    // codes their own meaning. Only a session turn sends closed; the main chat never does.
    private static func eventStream(
        path: String,
        body: [String: Any],
        rules: StatusRules = .standard
    ) -> AsyncThrowingStream<ChatEvent, Error> {
        AsyncThrowingStream<ChatEvent, Error> { continuation in
            let work = Task {
                do {
                    var request = try await authenticatedRequest(path: path)
                    request.httpMethod = "POST"
                    request.timeoutInterval = chatTimeout
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    // A refusal is a short JSON body, not a stream, so read it whole for its reason
                    if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                        if path == "/chat/stream", http.statusCode == 404 {
                            throw APIError.notFound
                        }
                        var body = Data()
                        for try await byte in bytes { body.append(byte) }
                        try check(response, data: body, rules: rules)
                    }

                    // The kind named by the last "event:" line, which the next "data:" line belongs to
                    var kind = ""
                    for try await line in bytes.lines {
                        // A blank line ends one event, and a line opening with a colon is a
                        // comment: the server sends ": keep-alive" every 15 seconds so a long
                        // tool call cannot look like a dead connection to Cloudflare.
                        if line.isEmpty { kind = ""; continue }
                        if line.hasPrefix(":") { continue }

                        if line.hasPrefix("event:") {
                            kind = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                            continue
                        }
                        guard line.hasPrefix("data:") else { continue }

                        let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                        guard let object = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                              let value = object["text"] as? String else { continue }

                        switch kind {
                        case "delta":
                            continuation.yield(.delta(value))
                        case "stage":
                            continuation.yield(.stage(value))
                        case "reset":
                            continuation.yield(.reset)
                        case "closed":
                            continuation.yield(.closed(value))
                        case "done":
                            continuation.yield(.done(value, proposalReceipt: object["proposal_receipt"] as? String,
                                                     link: TaskLink(json: object["link"])))
                            continuation.finish()
                            return
                        case "error":
                            continuation.yield(.failure(value))
                            continuation.finish()
                            return
                        default:
                            continue
                        }
                    }

                    // The body ended without done or error, so the reply was cut off in transit
                    continuation.finish(throwing: APIError.streamEndedEarly)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            // Leaving the chat screen mid turn closes the connection instead of reading
            // a reply into a stream nobody is consuming
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    // MARK: Sessions

    // status is "open", "closed", "missed" or "all". Newest activity first.
    static func fetchSessions(status: String = "open") async throws -> [Session] {
        let request = try await authenticatedRequest(path: "/sessions?status=\(status)")
        let list: SessionList = try await perform(request)
        return list.sessions
    }

    // The session and its messages. The first call marks it opened on the Pi.
    static func fetchSession(id: Int) async throws -> SessionDetail {
        let request = try await authenticatedRequest(path: "/sessions/\(id)")
        return try await perform(request)
    }

    // Starts one by hand. For a once a day type that already has today's, the Pi answers 200
    // with that one instead of a second, so this is safe to tap twice.
    static func startSession(type: String) async throws -> SessionDetail {
        let request = try await jsonRequest(path: "/sessions", method: "POST", body: ["type": type])
        return try await perform(request, rules: .session)
    }

    // One turn, streamed with the chat's events plus closed. A session that is not open is a
    // 409 before the stream starts, thrown as notOpen.
    static func sessionTurn(id: Int, text: String) -> AsyncThrowingStream<ChatEvent, Error> {
        eventStream(path: "/sessions/\(id)/turns", body: ["message": text], rules: .session)
    }

    // Closes it now; the session comes back closed with its summary written
    static func closeSession(id: Int) async throws -> Session {
        var request = try await authenticatedRequest(path: "/sessions/\(id)/close")
        request.httpMethod = "POST"
        let answer: SessionEnvelope = try await perform(request, rules: .session)
        return answer.session
    }

    // How a status code reads. On the session routes a 409 means one thing, the session is not
    // open, and the screen turns read only on it. Every other status means what it does
    // everywhere else.
    private enum StatusRules {
        case standard, session, taskDayGuard, undo, pause, card
    }

    static let pauseGoneMessage = "Nothing was changed. That pause is not on the Pi any more."
    static let notPausedMessage = "Nothing was changed. It isn't paused any more."

    private static func check(_ response: URLResponse, data: Data, rules: StatusRules) throws {
        if rules == .card, let http = response as? HTTPURLResponse, http.statusCode == 410 {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw APIError.cardGone((object?["detail"] as? String) ?? "")
        }
        if rules == .pause, let http = response as? HTTPURLResponse, [404, 409].contains(http.statusCode) {
            if http.statusCode == 404 { throw APIError.rejected(pauseGoneMessage) }
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let detail = (object?["detail"] as? String) ?? ""
            throw APIError.rejected(detail.isEmpty ? notPausedMessage : detail)
        }
        if rules == .undo, let http = response as? HTTPURLResponse, [409, 410].contains(http.statusCode) {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let detail = (object?["detail"] as? String) ?? ""
            throw APIError.undoRefused(detail.isEmpty ? "Nothing was changed. That can't be undone now." : detail)
        }
        if rules != .standard, rules != .undo, let http = response as? HTTPURLResponse, http.statusCode == 409 {
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            if rules == .session {
                let detail = (object?["detail"] as? String) ?? ""
                throw APIError.notOpen(detail.isEmpty ? "This session is no longer open." : detail)
            }
            if object?["code"] as? String == "day_changed" {
                throw APIError.dayChanged
            }
            if object?["code"] as? String == "assignment_changed" {
                throw APIError.assignmentChanged
            }
            if rules == .taskDayGuard, object?["code"] as? String == "metric" {
                let detail = (object?["detail"] as? String) ?? ""
                throw APIError.metricTask(detail.isEmpty ? "This one checks itself from your Oura ring." : detail)
            }
        }
        try checkStatus(response, data: data)
    }

    // A finished reply in Nova's own voice, as mp3. The Pi renders it with the same voice,
    // model and pronunciation table as the room speaker, and synthesizes the whole reply in
    // one request because eleven_v3 voices each request separately: sentence by sentence she
    // would sound like a different speaker partway through. 413 over 2000 characters, 502
    // when ElevenLabs fails. The audio streams: the Pi fetches the first chunk before it
    // answers, so a refusal is a real status code thrown here, and the mp3 is handed on in
    // pieces as it arrives so she can start talking long before the file is complete.
    static func speak(text: String) async throws -> AsyncThrowingStream<Data, Error> {
        var request = try await jsonRequest(path: "/speak", method: "POST", body: ["text": text])
        request.timeoutInterval = speakTimeout
        request.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            var body = Data()
            for try await byte in bytes { body.append(byte) }
            try checkStatus(response, data: body)
        }

        return AsyncThrowingStream<Data, Error> { continuation in
            let work = Task {
                do {
                    var chunk = Data()
                    for try await byte in bytes {
                        chunk.append(byte)
                        if chunk.count >= speakChunkSize {
                            continuation.yield(chunk)
                            chunk = Data()
                        }
                    }
                    if !chunk.isEmpty { continuation.yield(chunk) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            // Cutting Nova off drops the rest of the download
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    // MARK: Private helpers

    private struct CalendarResult: Decodable {
        let result: String
    }

    private static let eventTimeFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter
    }()

    // Google event ids are letters and digits today, but an id is not ours to trust in a path
    private static func pathSegment(_ raw: String) -> String {
        raw.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? raw
    }

    // A request carrying a JSON body, for the routes that create or change something
    private static func jsonRequest(path: String, method: String, body: [String: Any]) async throws -> URLRequest {
        var request = try await authenticatedRequest(path: path)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // Builds a GET URLRequest with the Authorization header already attached
    private static func authenticatedRequest(path: String) async throws -> URLRequest {
        guard let url = URL(string: "\(Constants.API.baseURL)\(path)") else {
            throw APIError.invalidURL
        }

        let token = try await AuthService.getValidAccessToken()

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    // Sends a request and decodes the JSON response body into type T
    private static func perform<T: Decodable>(_ request: URLRequest, rules: StatusRules = .standard) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)

        try check(response, data: data, rules: rules)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            let reason = "\(error)"
            print("[Nova] Decode error for \(T.self): \(reason)")
            throw APIError.decodingError(reason)
        }
    }

    // Sends a request whose response body the app has no use for, and only checks status
    private static func performNoContent(_ request: URLRequest) async throws {
        let (data, response) = try await URLSession.shared.data(for: request)
        try checkStatus(response, data: data)
    }

    // Converts HTTP status codes into typed errors. FastAPI puts its reason in "detail",
    // and that sentence is more use on screen than a bare status code.
    private static func checkStatus(_ response: URLResponse, data: Data? = nil) throws {
        guard let http = response as? HTTPURLResponse else { return }

        switch http.statusCode {
        case 200...299:     return
        case 401:
            onUnauthorized?()
            throw APIError.unauthorized
        default:
            if let data,
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = object["detail"] as? String, !detail.isEmpty {
                throw APIError.rejected(detail)
            }
            if http.statusCode == 404 { throw APIError.notFound }
            throw APIError.serverError(http.statusCode)
        }
    }
}
