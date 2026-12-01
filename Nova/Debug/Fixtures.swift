#if DEBUG
import Foundation

// Debug builds only. The whole file is inside #if DEBUG, so none of it, and none of its strings,
// exists in a Release build.
//
// -novaFixtures        starts the app signed in with made up data and no network at all
// -novaFixturesEmpty   the same, with every list empty, for the empty states
// -novaFixturesFail    the same, with every request failing, for the failed states
//
// How it keeps the real server out of reach: every request the app makes goes through
// URLSession.shared (APIService and AuthService build no other session; both only ever call
// URLSession.shared). A URLProtocol is registered for that session before anything runs, and its
// canInit answers true for every request while fixtures are on, whatever the host. It answers
// from the canned JSON below and fails anything it has no answer for, loudly: a log line, and an
// error the screen shows. Nothing is ever passed on to the network.
//
// It also starts "signed in" without reading or writing the Keychain: AuthManager sets
// isAuthenticated itself, and AuthService hands out a placeholder instead of looking one up.
// Push registration, Health sync and location are switched off.
//
// Everyone in here is made up: Alex, Jordan and Sam.

enum NovaFixtures {
    nonisolated enum Mode: Equatable { case full, empty, fail }

    nonisolated static let mode: Mode? = {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-novaFixturesFail") { return .fail }
        if args.contains("-novaFixturesEmpty") { return .empty }
        if args.contains("-novaFixtures") { return .full }
        return nil
    }()

    nonisolated static var isActive: Bool { mode != nil }

    // What stands in for a login while fixtures are on. It is not a credential for anything.
    nonisolated static let placeholderLogin = "fixtures"

    @MainActor
    static func install() {
        guard isActive else { return }
        URLProtocol.registerClass(FixtureURLProtocol.self)
        NSLog("[NovaFixtures] on: \(String(describing: mode)). Every request is answered locally.")
    }
}

// Other launch arguments for reaching a screen without driving the simulator
//
// -novaStartScreen talk|chat|menu|today|calendar|approvals|review|memory|lists|reminders|sessions|settings|history
//                  |system|night|day|memorydetail|listdetail
// -novaTasksDone "1,2,4" starts those fixture tasks finished (default 1), for the nightly bar
// -novaChatScrollTo 6    holds Chat with that message at the top edge
// -novaStartDay 1        opens Today on that day of the strip
// -novaScrollToEnd       scrolls Today and Menu to their last row
// -novaFixturesBacklog 7 how many backlog tasks the fixtures hold (default 3)
// -novaReportSwipe       logs whether the edge swipe back would begin, a second after each screen
// -novaDriveSwitch       switches Talk and Chat on a timer, both ways and interrupted, for videos
// -novaDriveTalk         taps Talk through one turn on a timer (listen, send), for videos
// The Talk fakes (-novaFakeTalk and friends) are listed in FakeTalk.swift
enum DebugLaunch {
    static var startScreen: String? { UserDefaults.standard.string(forKey: "novaStartScreen") }

    static var chatScrollIndex: Int? {
        UserDefaults.standard.string(forKey: "novaChatScrollTo").flatMap(Int.init)
    }

    static var startDay: Int { UserDefaults.standard.string(forKey: "novaStartDay").flatMap(Int.init) ?? 0 }
    static var scrollsToEnd: Bool { ProcessInfo.processInfo.arguments.contains("-novaScrollToEnd") }
    nonisolated static var backlogCount: Int { UserDefaults.standard.string(forKey: "novaFixturesBacklog").flatMap(Int.init) ?? 3 }
    static var reportsSwipe: Bool { ProcessInfo.processInfo.arguments.contains("-novaReportSwipe") }
}

// MARK: Unlock

// -novaUnlock                  with -novaFixtures: starts on the lock screen instead of signed in
// -novaUnlockFaceID match      how Face ID answers: match (default), fail, or real (the real
//                              LocalAuthentication prompt, matched from the Mac with the
//                              simulator's own notification:
//                              xcrun simctl spawn <udid> notifyutil -p com.apple.BiometricKit_Sim.pearl.match)
// -novaUnlockDelay 1           how long the fake Face ID takes to answer, in seconds
// -novaUnlockStart password|refused|failed  opens on the password, a refused password, or the
//                              launch's Face ID failure said in words (screenshots); typed opens
//                              on the password with something typed and the keyboard up
// -novaUnlockLoseSession 0.3   the session is lost that long after the first login (a 401 mid unlock)
// -novaPushRoutes "approval:13@0,session:3@6"
//                              push taps delivered that many seconds after launch, before or after
//                              the unlock (approval:<id>, approvals, session:<id>, sessions; and
//                              button:<id>:approve|skip[:review] or tap:<id>:review, a lock
//                              screen button or tap run through PushService.handle)
// The password that opens the fixtures is the one below; any other is refused as incorrect.
// Nothing here reads or writes the Keychain or reaches the network.
enum FixtureUnlock {
    static var isOn: Bool { NovaFixtures.isActive && ProcessInfo.processInfo.arguments.contains("-novaUnlock") }
    static var faceID: String { UserDefaults.standard.string(forKey: "novaUnlockFaceID") ?? "match" }
    static var delay: Double { UserDefaults.standard.string(forKey: "novaUnlockDelay").flatMap(Double.init) ?? 1 }
    // -novaUnlockStart password|refused|failed: the lock screen opens on the password field, on a
    // refused password, or with the launch's Face ID failure said, for the screenshots
    static var start: String? { UserDefaults.standard.string(forKey: "novaUnlockStart") }
    // -novaUnlockLoseSession 0.3: the session is lost that long after the first login, as a 401
    // in the middle of the unlock would (AuthManager.signedIn)
    static var loseSessionAfter: Double? {
        UserDefaults.standard.string(forKey: "novaUnlockLoseSession").flatMap(Double.init)
    }
    static var lostSession = false
    // Made up, and opens nothing but the fixtures
    static let password = "open sesame"

    static func biometrics() async throws {
        switch faceID {
        case "real":
            try await AuthService.authenticateWithBiometrics()
        case "fail":
            try await Task.sleep(for: .seconds(delay))
            throw AuthError.biometricsFailed
        default:
            try await Task.sleep(for: .seconds(delay))
        }
    }

    static func login(password given: String) async throws {
        try await Task.sleep(for: .seconds(0.4))
        guard given == password else { throw AuthError.invalidCredentials }
    }

    // The taps -novaPushRoutes asks for, each at its moment after launch
    static func deliverRoutesIfAsked() async {
        guard NovaFixtures.isActive, let spec = UserDefaults.standard.string(forKey: "novaPushRoutes") else { return }
        let launched = Date()
        for item in spec.split(separator: ",") {
            let parts = item.split(separator: "@").map(String.init)
            guard route(parts[0]) != nil || button(parts[0]) != nil else { continue }
            let at = parts.count > 1 ? Double(parts[1]) ?? 0 : 0
            let wait = launched.addingTimeInterval(at).timeIntervalSinceNow
            if wait > 0 {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            NSLog("[NovaFixtures] push tap delivered: \(parts[0])")
            if let input = button(parts[0]) {
                await PushService.handle(input)
            } else if let route = route(parts[0]) {
                PushRouter.shared.deliver(route)
            }
        }
    }

    // "button:15:approve" is a lock screen Approve (or skip) on an approval push of the old
    // category, MILES_APPROVAL; "button:15:approve:review" the same on MILES_REVIEW; "tap:15:review"
    // a plain tap on a MILES_REVIEW push. All go through PushService.handle, as a real tap does.
    private static func button(_ text: String) -> PushInput? {
        let parts = text.split(separator: ":").map(String.init)
        guard parts.count >= 3, ["button", "tap"].contains(parts[0]), let id = Int(parts[1]) else { return nil }
        let review = parts.count > 3 ? parts[3] == "review" : parts[2] == "review"
        let action: String
        switch (parts[0], parts[2]) {
        case ("button", "approve"): action = PushIDs.approveAction
        case ("button", "skip"): action = PushIDs.skipAction
        default: action = PushIDs.defaultAction
        }
        return PushInput(userInfo: ["kind": "approval", "approval_id": id],
                         category: review ? PushIDs.reviewCategory : PushIDs.approvalCategory,
                         actionID: action, threadID: "", title: "Approve?", body: "A made up request")
    }

    private static func route(_ text: String) -> PushRoute? {
        if text.hasPrefix("button:") || text.hasPrefix("tap:") { return nil }
        let parts = text.split(separator: ":").map(String.init)
        let id = parts.count > 1 ? Int(parts[1]) : nil
        switch parts[0] {
        case "approval":  return .openApproval(id: id)
        case "approvals": return .openApproval(id: nil)
        case "session":   return id.map { .session(id: $0) }
        case "sessions":  return .sessionList
        default:          return nil
        }
    }
}

// MARK: The protocol

nonisolated final class FixtureURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { NovaFixtures.isActive }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let client else { return }
        let method = request.httpMethod ?? "GET"
        let path = url.path
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let body = Self.bodyData(of: request)

        guard let answer = FixtureData.answer(method: method, path: path, query: query, body: body) else {
            NSLog("[NovaFixtures] UNEXPECTED REQUEST, nothing sent: \(method) \(path)")
            client.urlProtocol(self, didFailWithError: NSError(
                domain: "NovaFixtures", code: 404,
                userInfo: [NSLocalizedDescriptionKey:
                            "Fixtures have no answer for \(method) \(path). Nothing was sent."]))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": answer.contentType])!
        let deliver = {
            client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(self, didLoad: answer.body)
            client.urlProtocolDidFinishLoading(self)
        }
        let fail = {
            client.urlProtocol(self, didFailWithError: URLError(answer.failure ?? .timedOut))
        }
        let act = answer.failure == nil ? deliver : fail
        // -novaFixturesTurnDelay 2: a chat turn that takes that long, for Talk's Thinking rules
        var delay = answer.delay
        if path == "/chat/stream", let turn = Self.turnDelay, turn > 0 { delay = turn }
        if delay > 0 {
            // The loading system keeps this protocol and its client alive until it finishes
            let later = Later(run: act)
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) { later.run() }
        } else {
            act()
        }
    }

    private static var turnDelay: Double? {
        UserDefaults.standard.string(forKey: "novaFixturesTurnDelay").flatMap(Double.init)
    }

    // URLSession moves a request's body into a stream, so it is read back from there
    private static func bodyData(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

// A delivery handed to another queue. URLProtocol's client is safe to call from any thread.
private struct Later: @unchecked Sendable {
    let run: () -> Void
}

// MARK: Canned answers

nonisolated struct FixtureAnswer {
    var status = 200
    var contentType = "application/json"
    var body: Data
    // The request fails the way a dead connection does, instead of answering
    var failure: URLError.Code?
    // Seconds before it answers or fails
    var delay: Double = 0
}

nonisolated enum FixtureData {
    // Changed by taps while the app runs, so finishing a task shows after the reload
    private static let lock = NSLock()
    // -novaTasksDone "1,2,4" starts those tasks finished (default: only the first), so the nightly
    // review's bar can be shown at any count
    nonisolated(unsafe) private static var finished: Set<Int> = {
        guard let spec = UserDefaults.standard.string(forKey: "novaTasksDone") else { return [1] }
        return Set(spec.split(separator: ",").compactMap { Int($0) })
    }()
    nonisolated(unsafe) private static var added: [[String: Any]] = []
    // Seeded day tasks the swipe sent to the backlog
    nonisolated(unsafe) private static var movedToBacklog: Set<Int> = []
    // Every chat turn sent, in order, for the Talk probe the UI tests read
    nonisolated(unsafe) private static var chatMessages: [String] = []
    // What the approval routes hold: each request's status, the Mac's result line, the answer
    // chosen on a follow up, and every call received
    nonisolated(unsafe) private static var approvalStatus: [Int: String] = [:]
    nonisolated(unsafe) private static var approvalResult: [Int: String] = [:]
    nonisolated(unsafe) private static var approvalChoice: [Int: String] = [:]
    nonisolated(unsafe) private static var approvalLog: [String] = []

    static var sentChat: [String] {
        lock.lock(); defer { lock.unlock() }
        return chatMessages
    }

    static func answer(method: String, path: String, query: [URLQueryItem], body: Data) -> FixtureAnswer? {
        guard let mode = NovaFixtures.mode else { return nil }
        if mode == .fail {
            return json(["detail": "The Pi did not answer."], status: 500)
        }
        let empty = mode == .empty
        func q(_ name: String) -> String? { query.first { $0.name == name }?.value }

        switch (method, path) {
        case ("GET", "/status"):
            return json(["status": "ok", "version": "fixtures"])
        case ("GET", "/status/details"):
            return json(["uptime_hours": 52.5, "turns_served": 140, "median_latency_ms": 820.0,
                         "whisper_model": "base", "active_memories": 4, "core_temp_f": 118.4,
                         "voice_service_restarts": 0, "git_commit": "fixture",
                         "services": ["voice": true, "api": true]])
        case ("GET", "/history"):
            let all = empty ? [] : history()
            let limit = Int(q("limit") ?? "50") ?? 50
            let offset = Int(q("offset") ?? "0") ?? 0
            let end = max(all.count - offset, 0)
            let start = max(end - limit, 0)
            return json(Array(all[start..<end]))
        case ("GET", "/approvals"):
            return json(["approvals": empty ? [] : approvalList()])
        case ("GET", "/tasks/overview"):
            return json(tasksOverview(empty: empty))
        case ("GET", "/calendar/events"):
            return json(["events": empty ? [] : events(), "unreadable": []])
        case ("GET", "/lists"):
            return json(empty ? [] : [["id": 1, "name": "Grocery", "unchecked": 2],
                                      ["id": 2, "name": "Hardware store", "unchecked": 1]])
        case ("GET", "/reminders"):
            return json(empty ? [] : reminders())
        case ("GET", "/sessions"):
            return json(["sessions": empty ? [] : sessions(openOnly: q("status") == "open")])
        case ("GET", "/memories"):
            let known = empty ? [] : memories()
            return json(["total": known.count, "memories": known])
        case ("GET", "/memories/pending"):
            lock.lock(); defer { lock.unlock() }
            let waiting = empty || memoryDecided.contains(9) ? [] : [pendingMemory]
            return json(waiting)
        case ("GET", "/memories/similar"):
            lock.lock(); defer { lock.unlock() }
            let judged = empty || memoryDismissed || memoryDeleted.contains(1) || memoryDeleted.contains(7)
            return json(["pairs": judged ? [] : [["a": ["id": 1, "content": "Alex prefers evening sessions"],
                                                  "b": ["id": 7, "content": "Alex likes his tutoring sessions in the evening"]]]])
        case ("POST", "/memories/similar/dismiss"):
            lock.lock(); defer { lock.unlock() }
            memoryDismissed = true
            return FixtureAnswer(status: 204, body: Data())
        case ("POST", "/memories"):
            return FixtureAnswer(status: 204, body: Data())
        case ("POST", "/tasks"):
            let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let title = (object?["title"] as? String) ?? "New task"
            lock.lock(); defer { lock.unlock() }
            let id = 100 + added.count
            var task = taskObject(id: id, title: title, done: false)
            // "daily" or "repeat" with weekdays make a repeating task on today's list
            switch object?["where"] as? String {
            case "daily":
                task["daily"] = true
                task["repeat_label"] = "Daily"
            case "repeat":
                let days = (object?["weekdays"] as? [Int]) ?? []
                task["daily"] = true
                task["weekdays"] = days
                task["repeat_label"] = weekdayLabel(days)
            default:
                break
            }
            added.append(task)
            return json(["task": task])
        case ("POST", "/chat/stream"):
            let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let message = (object?["message"] as? String) ?? ""
            lock.lock()
            chatMessages.append(message)
            lock.unlock()
            // Says back what it was asked, so a test can tell one turn's reply from another's
            return stream(["You asked: \(message). ",
                           "This is a made up reply from the fixtures, so nothing here came from the Pi."])
        case ("POST", "/chat"):
            return json(["response": "This is a made up reply from the fixtures."])
        case ("PATCH", _) where path.hasPrefix("/calendar/events/"):
            return json(["result": "Updated the event (fixtures, nothing changed)."])
        case ("DELETE", _) where path.hasPrefix("/calendar/events/"):
            return json(["result": "Deleted the event (fixtures, nothing changed)."])
        default:
            break
        }

        let parts = path.split(separator: "/").map(String.init)
        // The pause, schedules and coach backend (FixturesBackend.swift)
        if method == "POST", parts.count == 3, parts[0] == "pauses", parts[2] == "resume", let id = Int(parts[1]) {
            let (status, object) = BackendFixtures.resume(pause: id)
            return json(object, status: status)
        }
        if parts.count >= 2, parts[0] == "approvals", let id = Int(parts[1]), BackendFixtures.handles(id) {
            guard let (status, object) = BackendFixtures.approvalRoute(method: method, id: id,
                                                                      action: parts.count > 2 ? parts[2] : nil,
                                                                      body: body) else { return nil }
            return json(object, status: status)
        }
        if method == "POST", parts.count == 3, parts[0] == "tasks", let id = Int(parts[1]),
           let (status, object) = BackendFixtures.taskAction(id: id, action: parts[2]) {
            return json(object, status: status)
        }
        if method == "POST", parts.count == 4, parts[0] == "tasks", parts[1] == "changes", let id = Int(parts[2]),
           let (status, object) = BackendFixtures.undo(change: id) {
            return json(object, status: status)
        }
        if parts.count >= 2, parts[0] == "approvals", let id = Int(parts[1]) {
            return approvalRoute(method: method, id: id, action: parts.count > 2 ? parts[2] : nil, body: body)
        }
        if method == "POST", parts.count == 3, parts[0] == "tasks", parts[2] == "backlog", let id = Int(parts[1]) {
            lock.lock(); defer { lock.unlock() }
            movedToBacklog.insert(id)
            return json(["task": taskObject(id: id, title: taskTitle(id), done: false)])
        }
        // /tasks/<id>/complete and /reopen. A finish can be undone.
        if method == "POST", parts.count == 3, parts[0] == "tasks", let id = Int(parts[1]) {
            lock.lock(); defer { lock.unlock() }
            var change: Any = NSNull()
            switch parts[2] {
            case "complete":
                change = recordChange("Reopened \(renamed[id] ?? taskTitle(id)).")
                finished.insert(id)
            case "reopen":
                finished.remove(id)
            default:
                return nil
            }
            return json(["task": taskObject(id: id, title: taskTitle(id), done: finished.contains(id)),
                         "change_id": change])
        }
        // Rename, change the days, stop a repeat, delete, undo
        if method == "PATCH" || method == "DELETE" || (method == "POST" && parts.first == "tasks") {
            lock.lock(); defer { lock.unlock() }
            if let answer = taskEdit(method: method, parts: parts, body: body) { return answer }
        }
        // Memory: approve and delete change the fixture's own state only
        if parts.count >= 2, parts[0] == "memories", let id = Int(parts[1]) {
            lock.lock(); defer { lock.unlock() }
            switch (method, parts.count > 2 ? parts[2] : "") {
            case ("POST", "approve"):
                memoryDecided.insert(id)
                return FixtureAnswer(status: 204, body: Data())
            case ("DELETE", ""):
                // Discarding the pending memory decides it; deleting a known one removes it
                memoryDeleted.insert(id)
                if id == 9 { memoryDecided.insert(id) }
                return FixtureAnswer(status: 204, body: Data())
            case ("GET", "history"):
                // The first memory has been reworded once, so the history screen has something
                // to show; the others have never changed
                let now = naive(Date())
                let before = naive(at(day: -20, hour: 9))
                var chain: [[String: Any]] = [["id": id, "content": memoryContent(id), "status": "active",
                                               "created_at": now, "superseded_by": NSNull(), "superseded_at": NSNull()]]
                if id == 1 {
                    chain.append(["id": 40, "content": "Alex prefers sessions after school", "status": "superseded",
                                  "created_at": before, "superseded_by": id, "superseded_at": now])
                }
                return json(chain)
            default:
                return nil
            }
        }
        if method == "GET", parts.count == 3, parts[0] == "lists", parts[2] == "items" {
            return json(empty ? [] : [["id": 11, "text": "Eggs", "checked": false, "checked_at": NSNull(),
                                       "created_at": naive(Date())],
                                      ["id": 12, "text": "Oat milk", "checked": false, "checked_at": NSNull(),
                                       "created_at": naive(Date())]])
        }
        if method == "GET", parts.count == 2, parts[0] == "sessions", let id = Int(parts[1]) {
            // The opening line is saved by the Pi and can be out of date (it says 1/4 here even
            // when more are done): the live bar above it is the number to trust
            let opening = at(day: 0, hour: 21, minute: 31)
            return json(["session": sessionObject(id: id, open: id != 2),
                         "messages": [["id": 1, "role": "assistant",
                                       "text": "Good evening, Lethanial. Today 1/4 so far. Stretching is still open. Move it to tomorrow?",
                                       "created_at": naive(opening)],
                                      ["id": 2, "role": "user",
                                       "text": "Yes, and keep the afternoon free to study.",
                                       "created_at": naive(opening.addingTimeInterval(60))],
                                      ["id": 3, "role": "assistant",
                                       "text": "Done. Tomorrow afternoon stays clear for studying.",
                                       "created_at": naive(opening.addingTimeInterval(75))]]])
        }
        return nil
    }

    // MARK: Pieces

    private static func json(_ object: Any, status: Int = 200) -> FixtureAnswer {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        return FixtureAnswer(status: status, body: data)
    }

    private static func stream(_ pieces: [String]) -> FixtureAnswer {
        func event(_ kind: String, _ text: String) -> String {
            let data = (try? JSONSerialization.data(withJSONObject: ["text": text])) ?? Data()
            return "event: \(kind)\ndata: \(String(decoding: data, as: UTF8.self))\n\n"
        }
        let text = pieces.map { event("delta", $0) }.joined() + event("done", pieces.joined())
        return FixtureAnswer(contentType: "text/event-stream", body: Data(text.utf8))
    }

    // Local time with no offset, the way the Pi writes history and reminders
    private static func naive(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.string(from: date)
    }

    // With the phone's offset, the way the calendar route writes a timed event
    private static func withOffset(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    private static func plainDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func at(day offset: Int, hour: Int, minute: Int = 0) -> Date {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: Date()))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    // MARK: History

    private static func history() -> [[String: Any]] {
        func row(_ day: Int, _ hour: Int, _ minute: Int, _ role: String, _ text: String,
                 device: String = "app") -> [String: Any] {
            ["role": role, "content": text, "created_at": naive(at(day: day, hour: hour, minute: minute)),
             "source_device": device]
        }
        return [
            row(-4, 18, 2, "user", "Can you move Jordan's session to Thursday at 5?"),
            row(-4, 18, 2, "assistant", "I can do that. I have asked for your approval first, since it changes the schedule."),
            row(-4, 18, 9, "user", "Thanks."),
            row(-2, 9, 12, "user", "What did I plan for the weekend?", device: "pi"),
            row(-2, 9, 12, "assistant", "Gym on Saturday afternoon, and the grocery run on Sunday.", device: "pi"),
            row(-1, 20, 40, "user", "Remind me to email Alex about the practice test tomorrow morning."),
            row(-1, 20, 40, "assistant", "Done. I will remind you at 8 AM tomorrow."),
            row(-1, 21, 31, "assistant", "Time for the nightly review. Want to start with what went well today?"),
            row(-1, 21, 35, "user", "The session with Sam went really well."),
            row(-1, 21, 35, "assistant", "That is good to hear. I will note that Sam is ready for the next unit."),
            row(0, 8, 5, "user", "What's on my list today?"),
            row(0, 8, 5, "assistant", "Three things left: **Reading**, **Stretching**, and **Water the cactus**."),
            row(0, 8, 20, "user", "Plan my afternoon around the session with Alex."),
            row(0, 8, 20, "assistant", "Here is a plan that works around your 4:15 PM session with Alex.\n\n- 1:00 PM: lunch and a short walk\n- 2:00 PM: gym, push day\n- 3:30 PM: set up for the session\n- 4:15 PM: session with Alex\n\nThe evening is open until the nightly review at 9:30 PM. I kept it light because you said Thursday felt rushed. If you want the gym moved to the morning instead, say so and I will ask for approval before changing anything."),
            row(0, 12, 44, "user", "Add oat milk to the grocery list."),
            row(0, 12, 44, "assistant", "Added oat milk to Grocery."),
            row(0, 17, 5, "user", "How long is my session with Alex tonight?"),
            row(0, 17, 5, "assistant", "It runs 90 minutes, from 4:15 PM to 5:45 PM, on Zoom."),
            row(0, 18, 13, "user", "Thanks. Anything I should prepare?"),
            row(0, 18, 13, "assistant", "Alex wanted to go over the practice test. The answer key is in your notes from last week."),
        ]
    }

    // MARK: Approvals, memories, lists, sessions

    // The requests waiting in the fixtures: a plain Evallo change, a follow up question, and three
    // reminder drafts, by id. Nothing is ever sent; a decision only changes the fixture's own state.
    //   10 plain Evallo change   11 follow up (Completed or Canceled)   12 to 14 reminders (Alex,
    //   Jordan, Sam)
    private static let approvalSeeds: [Int] = [10, 11, 12, 13, 14]
    private static let approvalMade = Date()

    private static func approvalObject(_ id: Int) -> [String: Any] {
        let expires = ISO8601DateFormatter().string(from: approvalMade.addingTimeInterval(2 * 3600))
        var object: [String: Any] = ["id": id, "kind": "imessage", "summary": "", "text": NSNull(),
                                     "chat_name": NSNull(), "status": approvalStatus[id] ?? "pending",
                                     "expires_at": expires,
                                     "result": approvalResult[id].map { $0 as Any } ?? NSNull()]
        func draft(_ name: String, _ words: String) {
            object["summary"] = "Reminder text to \(name)"
            object["text"] = words
            object["chat_name"] = name
            object["payload"] = ["parts": [words, "https://zoom.example.com/j/0000000000"]]
        }
        switch id {
        case 10:
            object["kind"] = "evallo_edit"
            object["summary"] = "Move Jordan's session on Thursday to 5:00 PM in Evallo"
        case 11:
            object["kind"] = "evallo_status"
            object["summary"] = "Session follow up for Alex"
            let start = at(day: 0, hour: 16, minute: 15)
            object["payload"] = ["first_name": "Alex", "start": withOffset(start),
                                 "end": withOffset(start.addingTimeInterval(90 * 60)),
                                 "options": ["Completed", "Canceled"]]
            if let choice = approvalChoice[id] {
                var payload = object["payload"] as? [String: Any] ?? [:]
                payload["choice"] = choice
                object["payload"] = payload
            }
        case 12: draft("Alex", "Hi Alex, a reminder that we meet tomorrow at 4:15 PM on Zoom.")
        case 13: draft("Jordan", "Hi Jordan, see you tomorrow at 6:00 PM. Bring the practice set from last time.")
        default: draft("Sam", "Hey Sam, just a reminder that your session is tomorrow at 7:30 PM.")
        }
        return object
    }

    // -novaFixturesNoApprovals: nothing waiting, so Talk has no pinned card (the Talk rule tests)
    private static func approvalList() -> [[String: Any]] {
        guard !ProcessInfo.processInfo.arguments.contains("-novaFixturesNoApprovals") else { return [] }
        // -novaFixturesHevy: the Pi's Hevy cards instead of the Mac's requests
        if BackendFixtures.hevyIDs != nil { return BackendFixtures.approvals() ?? [] }
        let extra = BackendFixtures.approvals() ?? []
        lock.lock(); defer { lock.unlock() }
        if !extra.isEmpty {
            return approvalSeeds.filter { (approvalStatus[$0] ?? "pending") == "pending" }.map(approvalObject) + extra
        }
        return approvalSeeds.filter { (approvalStatus[$0] ?? "pending") == "pending" }.map(approvalObject)
    }

    // How the next approve or answer ends, from -novaApprovalOutcome: ok (default), reject (the Pi
    // answers 409), timeout (the call times out, but the Pi did get it; reading it back answers
    // after a pause), timeoutLost (the call and the read back both time out).
    // -novaApprovalExpired 12,13 makes those ids answer 410, expired.
    // -novaApprovalDelay 1.5 makes an approve answer that late.
    private static var approvalOutcome: String {
        UserDefaults.standard.string(forKey: "novaApprovalOutcome") ?? "ok"
    }

    private static var approvalExpired: Set<Int> {
        Set((UserDefaults.standard.string(forKey: "novaApprovalExpired") ?? "")
            .split(separator: ",").compactMap { Int($0) })
    }

    // The calls the fixtures received, for the UI tests ("approve 14")
    static var approvalCalls: [String] {
        lock.lock(); defer { lock.unlock() }
        return approvalLog
    }

    private static func approvalRoute(method: String, id: Int, action: String?, body: Data) -> FixtureAnswer? {
        guard approvalSeeds.contains(id) else {
            return json(["detail": "No such request."], status: 404)
        }
        lock.lock(); defer { lock.unlock() }
        let outcome = approvalOutcome

        if method == "GET", action == nil {
            if outcome == "timeoutLost" && approvalStatus[id] != nil {
                return FixtureAnswer(body: Data(), failure: .timedOut, delay: 1)
            }
            // The Mac reports back on the first read after an approve
            if approvalStatus[id] == "approved" {
                approvalStatus[id] = "done"
                approvalResult[id] = id == 10 || id == 11 ? "Done in Evallo, just now"
                                                         : "Sent from your Mac, just now"
            }
            // A read back after a timeout takes its time, so the card is seen saying Checking
            var answer = json(approvalObject(id))
            if outcome == "timeout" || outcome == "timeoutLost" { answer.delay = 1.5 }
            return answer
        }
        guard method == "POST", let action, ["approve", "skip", "choose"].contains(action) else { return nil }

        approvalLog.append("\(action) \(id)")
        if (approvalStatus[id] ?? "pending") != "pending" {
            return json(["detail": "This request was already decided."], status: 409)
        }
        if action != "skip" {
            if approvalExpired.contains(id) {
                return json(["detail": "This request has expired."], status: 410)
            }
            if outcome == "reject" {
                return json(["detail": "The Mac already handled this request."], status: 409)
            }
        }
        if action == "choose" {
            let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let choice = (object?["choice"] as? String) ?? ""
            approvalChoice[id] = choice
            approvalStatus[id] = "done"
            approvalResult[id] = "Marked \(choice) in Evallo, just now"
        } else {
            approvalStatus[id] = action == "skip" ? "skipped" : "approved"
        }
        if outcome == "timeout" || outcome == "timeoutLost", action != "skip" {
            return FixtureAnswer(body: Data(), failure: .timedOut, delay: 0.3)
        }
        var answer = action == "choose" ? json(approvalObject(id)) : json(["status": approvalStatus[id] ?? ""])
        // -novaApprovalDelay 1.5: an approve answers that many seconds late, so a Send all takes
        // long enough for a tap to land while it runs
        if action == "approve" {
            answer.delay = UserDefaults.standard.string(forKey: "novaApprovalDelay").flatMap(Double.init) ?? 0
        }
        return answer
    }

    // Memory state the routes change: a decided pending memory, one deleted, a pair kept apart
    nonisolated(unsafe) private static var memoryDecided: Set<Int> = []
    nonisolated(unsafe) private static var memoryDeleted: Set<Int> = []
    nonisolated(unsafe) private static var memoryDismissed = false

    // Three categories (tutoring, health, school) and one memory with none, so the chips show;
    // id 7 reads like id 1, which makes the possible duplicate pair
    private static let memorySeeds: [(id: Int, content: String, category: String?)] = [
        (1, "Alex prefers evening sessions", "tutoring"),
        (2, "Jordan is studying for a chemistry quiz", "tutoring"),
        (3, "Lethanial lifts on Monday, Wednesday and Saturday", "health"),
        (4, "Sam is moving to the next unit in two weeks", "tutoring"),
        (5, "Linear algebra exam is on Monday evening", "school"),
        (6, "Likes oat milk in coffee", nil),
        (7, "Alex likes his tutoring sessions in the evening", "tutoring"),
    ]

    private static func memoryContent(_ id: Int) -> String {
        memorySeeds.first { $0.id == id }?.content ?? "A memory"
    }

    // The one memory waiting on a Keep or Discard
    private static var pendingMemory: [String: Any] {
        ["id": 9, "content": "Jordan has a chemistry quiz on Friday",
         "category": "school", "source": "chat", "confidence": "medium"]
    }

    private static func memories() -> [[String: Any]] {
        lock.lock(); defer { lock.unlock() }
        var known = memorySeeds.filter { !memoryDeleted.contains($0.id) }.map { seed -> [String: Any] in
            var row: [String: Any] = ["id": seed.id, "content": seed.content, "source": "chat",
                                      "confidence": seed.id == 4 ? "medium" : "high", "status": "active"]
            if let category = seed.category { row["category"] = category }
            return row
        }
        if memoryDecided.contains(9), !memoryDeleted.contains(9) {
            var kept = pendingMemory
            kept["status"] = "active"
            known.append(kept)
        }
        return known
    }

    private static func reminders() -> [[String: Any]] {
        [["id": 1, "content": "Call Jordan back", "due_at": naive(at(day: 0, hour: 18)),
          "created_at": naive(Date()), "kind": "reminder"],
         ["id": 2, "content": "Laundry", "due_at": naive(Date().addingTimeInterval(1500)),
          "created_at": naive(Date()), "kind": "timer"]]
    }

    private static func sessionObject(id: Int, open: Bool) -> [String: Any] {
        ["id": id, "type": "nightly_review", "title": NSNull(),
         "purpose": "Review the day and plan tomorrow", "status": open ? "open" : "closed",
         "for_day": plainDay(Date()), "created_at": naive(at(day: 0, hour: 21, minute: 31)),
         "opened_at": NSNull(), "last_message_at": NSNull(), "closed_at": NSNull(), "summary": NSNull()]
    }

    private static func sessions(openOnly: Bool) -> [[String: Any]] {
        var all = [sessionObject(id: 3, open: true)]
        if !openOnly {
            var closed = sessionObject(id: 2, open: false)
            closed["for_day"] = plainDay(at(day: -1, hour: 12))
            closed["created_at"] = naive(at(day: -1, hour: 21, minute: 30))
            closed["summary"] = "Went through the day. Planned a lighter Thursday."
            all.append(closed)
        }
        return all
    }

    // MARK: Tasks

    private static let seedTasks: [(id: Int, title: String, day: Int)] = [
        (1, "Order the NVMe drive", 0), (2, "Reading", 0), (3, "Stretching", 0),
        (4, "Water the cactus", 0), (5, "Email Jordan the notes", 1), (6, "Plan the week", 1),
        (7, "Pick up groceries", 2),
    ]

    private static let backlogTitles = ["Sort the garage", "Renew the library card", "Back up old photos",
                                        "Call the landlord", "Fix the bike light", "Read the paper on sleep",
                                        "Order new running shoes", "Clean the desk"]

    private static func backlogSeeds() -> [(id: Int, title: String)] {
        let count = min(DebugLaunch.backlogCount, backlogTitles.count)
        return (0..<count).map { (20 + $0, backlogTitles[$0]) }
    }

    private static func taskTitle(_ id: Int) -> String {
        seedTasks.first { $0.id == id }?.title
            ?? backlogSeeds().first { $0.id == id }?.title
            ?? added.first { ($0["id"] as? Int) == id }?["title"] as? String ?? "Task"
    }

    // Reading comes from a track (its title cannot be edited and it cannot be deleted), and
    // Stretching repeats on chosen days with a link, so Today shows a repeat badge, a track
    // and a link button
    nonisolated(unsafe) private static let seedExtras: [Int: [String: Any]] = [
        2: ["daily": true, "repeat_label": "Daily", "weekdays": NSNull(),
            "track": ["id": 1, "name": "Book", "kind": "book"]],
        3: ["daily": true, "repeat_label": "Mon, Wed, Fri", "weekdays": [1, 3, 5],
            "link": ["url": "https://www.example.com/stretching", "kind": "youtube", "label": "Watch the routine"]],
    ]

    // What the task editing routes changed while the app runs
    nonisolated(unsafe) private static var renamed: [Int: String] = [:]
    nonisolated(unsafe) private static var deleted: Set<Int> = []
    nonisolated(unsafe) private static var stoppedRepeat: Set<Int> = []
    nonisolated(unsafe) private static var changedDays: [Int: [Int]] = [:]
    // The newest change, and how things stood before it, for the undo toast
    private struct TaskSnapshot {
        let finished: Set<Int>, renamed: [Int: String], deleted: Set<Int>
        let stoppedRepeat: Set<Int>, changedDays: [Int: [Int]]
        let said: String
    }
    nonisolated(unsafe) private static var lastChange: (id: Int, before: TaskSnapshot)?
    nonisolated(unsafe) private static var changeCount = 700

    // Call with the lock held
    private static func recordChange(_ said: String) -> Int {
        changeCount += 1
        lastChange = (changeCount, TaskSnapshot(finished: finished, renamed: renamed, deleted: deleted,
                                                stoppedRepeat: stoppedRepeat, changedDays: changedDays,
                                                said: said))
        return changeCount
    }

    private static func weekdayLabel(_ days: [Int]) -> String {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return days.count == 7 ? "Daily" : days.sorted().map { names[$0 - 1] }.joined(separator: ", ")
    }

    private static func taskObject(id: Int, title: String, done: Bool) -> [String: Any] {
        var object: [String: Any] = ["id": id, "title": renamed[id] ?? title, "short_title": NSNull(),
                                     "notes": NSNull(), "daily": false,
                                     "status": done ? "done" : "pending", "must_do": false, "scheduled_for": NSNull(),
                                     "due_date": NSNull(), "overdue": false, "has_block": false, "source": "fixtures"]
        if let extras = seedExtras[id], !stoppedRepeat.contains(id) {
            object.merge(extras) { $1 }
            if let days = changedDays[id] {
                object["weekdays"] = days
                object["repeat_label"] = weekdayLabel(days)
            }
        }
        // A task made with a repeat in the add sheet
        if let made = added.first(where: { ($0["id"] as? Int) == id }), made["daily"] as? Bool == true,
           !stoppedRepeat.contains(id) {
            object["daily"] = true
            object["repeat_label"] = made["repeat_label"]
            object["weekdays"] = changedDays[id] ?? made["weekdays"] ?? NSNull()
            if let days = changedDays[id] { object["repeat_label"] = weekdayLabel(days) }
        }
        return object
    }

    // PATCH and DELETE /tasks/<id>, POST /tasks/changes/<id>/undo. Call with the lock held.
    private static func taskEdit(method: String, parts: [String], body: Data) -> FixtureAnswer? {
        let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        if method == "POST", parts.count == 4, parts[0] == "tasks", parts[1] == "changes", parts[3] == "undo",
           let id = Int(parts[2]) {
            guard let change = lastChange, change.id == id else {
                return json(["detail": "Only the newest change can be undone."], status: 409)
            }
            finished = change.before.finished
            renamed = change.before.renamed
            deleted = change.before.deleted
            stoppedRepeat = change.before.stoppedRepeat
            changedDays = change.before.changedDays
            lastChange = nil
            return json(["said": change.before.said, "task": NSNull(), "calendar": NSNull()])
        }
        guard parts.count == 2, parts[0] == "tasks", let id = Int(parts[1]) else { return nil }
        let title = renamed[id] ?? taskTitle(id)
        switch method {
        case "PATCH":
            if let newTitle = object["title"] as? String {
                renamed[id] = newTitle
                return json(["task": taskObject(id: id, title: newTitle, done: finished.contains(id)),
                             "change_id": NSNull(), "calendar": NSNull()])
            }
            if let days = object["weekdays"] as? [Int] {
                let change = recordChange("Put back the days of \(title).")
                changedDays[id] = days
                return json(["task": taskObject(id: id, title: title, done: finished.contains(id)),
                             "change_id": change, "calendar": NSNull()])
            }
            if object["repeat"] as? Bool == false {
                let change = recordChange("\(title) repeats again.")
                stoppedRepeat.insert(id)
                return json(["task": NSNull(), "change_id": change, "calendar": NSNull()])
            }
            return json(["detail": "Nothing to change."], status: 422)
        case "DELETE":
            let change = recordChange("Put back \(title).")
            deleted.insert(id)
            return json(["change_id": change])
        default:
            return nil
        }
    }

    private static func tasksOverview(empty: Bool) -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        let labelFormatter = DateFormatter()
        labelFormatter.locale = Locale(identifier: "en_US_POSIX")
        labelFormatter.dateFormat = "EEEE MMM d"
        var days: [[String: Any]] = []
        for offset in 0..<3 {
            let date = at(day: offset, hour: 12)
            var tasks: [[String: Any]] = []
            if !empty {
                tasks = seedTasks.filter { $0.day == offset && !movedToBacklog.contains($0.id) && !deleted.contains($0.id) }.map {
                    taskObject(id: $0.id, title: $0.title, done: finished.contains($0.id))
                }
                if offset == 0 {
                    tasks += added.filter { !deleted.contains($0["id"] as! Int) }.map {
                        taskObject(id: $0["id"] as! Int, title: $0["title"] as! String,
                                   done: finished.contains($0["id"] as! Int))
                    }
                }
            }
            days.append(["date": plainDay(date),
                         "label": offset == 0 ? "Today" : labelFormatter.string(from: date),
                         "tasks": tasks])
        }
        var backlog: [[String: Any]] = []
        if !empty {
            backlog = backlogSeeds().filter { !deleted.contains($0.id) }.map {
                taskObject(id: $0.id, title: $0.title, done: finished.contains($0.id))
            }
            backlog += seedTasks.filter { movedToBacklog.contains($0.id) && !deleted.contains($0.id) }.map {
                taskObject(id: $0.id, title: $0.title, done: false)
            }
        }
        var overview: [String: Any] = ["today": plainDay(Date()), "days": days, "backlog": backlog]
        if !empty { BackendFixtures.extendOverview(&overview) }
        return overview
    }

    // MARK: Calendar

    private static func events() -> [[String: Any]] {
        func timed(_ id: String, _ calendar: String, _ title: String, day: Int, hour: Int, minute: Int = 0,
                   minutes: Int, editable: Bool) -> [String: Any] {
            let start = at(day: day, hour: hour, minute: minute)
            return ["id": id, "calendar": calendar, "title": title, "start": withOffset(start),
                    "end": withOffset(start.addingTimeInterval(Double(minutes) * 60)),
                    "all_day": false, "mine": editable, "editable": editable, "repeating": false]
        }
        return [
            ["id": "e0", "calendar": "Family", "title": "Sam's birthday", "start": plainDay(at(day: 0, hour: 12)),
             "end": plainDay(at(day: 1, hour: 12)), "all_day": true, "mine": false, "editable": false,
             "repeating": false],
            timed("e1", "MILES", "Gym, push day", day: 0, hour: 14, minutes: 60, editable: true),
            timed("e2", "Tutoring", "Session with Alex", day: 0, hour: 16, minute: 15, minutes: 90, editable: false),
            timed("e3", "MILES", "Nightly review", day: 0, hour: 21, minute: 30, minutes: 30, editable: true),
            timed("e4", "Personal", "Dentist", day: 1, hour: 10, minutes: 45, editable: false),
            timed("e5", "Tutoring", "Session with Jordan", day: 1, hour: 18, minutes: 60, editable: false),
            timed("e6", "MILES", "Study block", day: 2, hour: 13, minutes: 90, editable: true),
            timed("e7", "Tutoring", "Session with Sam", day: 4, hour: 15, minutes: 60, editable: false),
        ]
    }
}

extension ApprovalEngine {
    // -novaDecide "14:approve,13:skip,11:Completed": decides those fixture requests at launch, so
    // a screenshot can show Earlier and the settled states without tapping
    func decideIfAsked() async {
        guard NovaFixtures.isActive, let spec = UserDefaults.standard.string(forKey: "novaDecide") else { return }
        for _ in 0..<50 where pending.value == nil { try? await Task.sleep(for: .milliseconds(100)) }
        for item in spec.split(separator: ",") {
            let pair = item.split(separator: ":").map(String.init)
            guard pair.count == 2, let id = Int(pair[0]), let request = waiting.first(where: { $0.id == id })
            else { continue }
            switch pair[1] {
            case "approve": await decide(request, .approve)
            case "skip": await decide(request, .skip)
            default: await decide(request, .choose(pair[1]))
            }
        }
    }
}
#endif
