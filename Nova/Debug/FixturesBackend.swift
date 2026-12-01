#if DEBUG
import Foundation

// Debug builds only, like Fixtures.swift: the pause, schedules and coach backend's fields and
// routes, answered locally. Only the contract's made up names (Skill A, Run B, Lift L1).
//
// -novaFixturesBackend   Today also holds the new rows: a per week workout (1 of 3 this week), a
//                        weekly walk carried from Sunday, a placed task with no time found, the
//                        daily steps row, a Proverbs chapter with its YouVersion link and the
//                        BibleProject overview with its YouTube search; and a Paused section:
//                        Skill A (Resume opens its Hevy card, id 19), Run B (Resume ends the
//                        pause and offers Undo) and Stretch C (Resume answers 409 not_paused).
// -novaResumeGone        every Resume answers 404, an unknown pause
// -novaFixturesGroupPause  the workouts group is paused too (pause 54: Run B, Lift day, Easy ride,
//                        so Run B is under two pauses); its Resume answers with no task
// -novaFixturesHevy "15,16,17,18"   the approvals list holds those Pi cards instead of the Mac's
//                        requests: 15 an edit he asked for, 16 a coach raise with its why,
//                        17 a coach note (OK only), 18 a variation swap with options. 19 (Skill
//                        A's restore) joins after Skill A's Resume. 21 a short coach note with
//                        nothing but its summary (pinned, its OK is in place).
// -novaHevyOutcome ok|changed|replaced   how an approve of a Hevy card ends: applied, "Your
//                        routine changed in Hevy since this was proposed" (failed), or for card 15
//                        a 410 because card 20 replaced it (the backend's supersede, 40891d8);
//                        replaced also makes the swap card 18's choice answer 410 (card 20 shows)
nonisolated enum BackendFixtures {
    private static let lock = NSLock()
    private static var args: [String] { ProcessInfo.processInfo.arguments }
    static var tasksOn: Bool { args.contains("-novaFixturesBackend") }

    // MARK: Today

    nonisolated(unsafe) private static var finished: Set<Int> = []
    // Pause ids ended by Resume, and the change that did it (for Undo)
    nonisolated(unsafe) private static var resumed: Set<Int> = []
    nonisolated(unsafe) private static var lastResume: (change: Int, pause: Int, title: String)?
    nonisolated(unsafe) private static var changeCount = 900
    nonisolated(unsafe) private static var skillAAsked = false

    static let metricID = 33

    private static func day(_ offset: Int) -> String {
        let calendar = Calendar.current
        let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: Date()))!
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    // The most recent Sunday before today, which the carried walk missed
    private static var lastSunday: String {
        let calendar = Calendar(identifier: .gregorian)
        let weekday = calendar.component(.weekday, from: Date())   // 1 is Sunday
        return day(-(weekday == 1 ? 7 : weekday - 1))
    }

    private static func task(_ id: Int, _ title: String, extra: [String: Any]) -> [String: Any] {
        var object: [String: Any] = ["id": id, "title": title, "short_title": NSNull(), "notes": NSNull(),
                                     "daily": true, "status": finished.contains(id) ? "done" : "pending",
                                     "must_do": false, "scheduled_for": NSNull(), "due_date": NSNull(),
                                     "start_date": NSNull(), "overdue": false, "has_block": false,
                                     "source": "fixtures", "weekdays": NSNull(), "repeat_label": "Daily",
                                     "track": NSNull(), "assignment": NSNull(), "link": NSNull(),
                                     "schedule": NSNull(), "category": NSNull(), "intensity": NSNull(),
                                     "week_count": NSNull(), "carried_from": NSNull(), "schedule_note": NSNull(),
                                     "paused_until": NSNull(), "pause_id": NSNull(), "placement_note": NSNull()]
        object.merge(extra) { $1 }
        return object
    }

    private static func todayRows() -> [[String: Any]] {
        [
            task(30, "Workout", extra: ["repeat_label": "3× a week", "category": "workout",
                                        "schedule": ["kind": "per_week", "n": 3, "days": [1, 3, 5]],
                                        "week_count": ["done": 1, "of": 3]]),
            task(31, "Long walk", extra: ["repeat_label": "Sundays", "weekdays": [7],
                                          "schedule": ["kind": "weekdays", "days": [7]],
                                          "carried_from": lastSunday]),
            task(32, "Practice scales", extra: ["placement_note": "Couldn't find a time today."]),
            task(metricID, finished.contains(metricID) ? "Steps: 8,400 of 8,000" : "Steps: 5,200 of 8,000",
                 extra: ["track": ["id": 9, "name": "Steps", "kind": "metric"], "category": "other",
                         "assignment": NSNull()]),
            task(34, "Proverbs 30", extra: ["track": ["id": 5, "name": "Proverbs", "kind": "proverbs"],
                                            "assignment": "proverbs:30",
                                            "link": ["url": "https://www.bible.com/bible/116/PRO.30.NLT",
                                                     "kind": "youversion", "label": "Open in YouVersion"]]),
            task(35, "Watch BibleProject overview: Acts",
                 extra: ["track": ["id": 6, "name": "Bible", "kind": "bible"],
                         "assignment": "bible_overview:c1:Acts",
                         "link": ["url": "https://www.youtube.com/results?search_query=BibleProject+overview+Acts",
                                  "kind": "youtube", "label": "Find on YouTube"]]),
        ]
    }

    private static let pausedSeeds: [(id: Int, pause: Int, title: String, until: Int?)] = [
        (40, 51, "Skill A", 5), (41, 52, "Run B", 3), (42, 53, "Stretch C", nil),
    ]

    // Called by FixtureData.tasksOverview: the extra rows for today, the ones resumed today, and the
    // paused list
    static func extendOverview(_ overview: inout [String: Any]) {
        guard tasksOn else { return }
        lock.lock(); defer { lock.unlock() }
        var days = overview["days"] as? [[String: Any]] ?? []
        if !days.isEmpty {
            var tasks = days[0]["tasks"] as? [[String: Any]] ?? []
            tasks += todayRows()
            tasks += pausedSeeds.filter { resumed.contains($0.pause) }.map {
                task($0.id, $0.title, extra: ["category": "workout"])
            }
            days[0]["tasks"] = tasks
            overview["days"] = days
        }
        var paused = pausedSeeds.filter { !resumed.contains($0.pause) }.map { seed in
            task(seed.id, seed.title, extra: ["category": "workout", "pause_id": seed.pause,
                                              "paused_until": seed.until.map { day($0) as Any } ?? NSNull()])
        }
        // -novaFixturesGroupPause: the workouts group is paused too (pause 54), one row per member
        // as the Pi sends it, Run B a second time (it is under its own pause as well)
        if groupPauseOn, !resumed.contains(groupPause) {
            paused += groupMembers.map { member in
                task(member.id, member.title, extra: ["category": member.category, "pause_id": groupPause,
                                                      "paused_until": day(6)])
            }
        }
        overview["paused"] = paused
    }

    static var groupPauseOn: Bool { args.contains("-novaFixturesGroupPause") }
    static let groupPause = 54
    private static let groupMembers: [(id: Int, title: String, category: String)] = [
        (41, "Run B", "workout"), (43, "Lift day", "workout"), (44, "Easy ride", "cardio"),
    ]

    // POST /tasks/<id>/complete or /reopen for the rows above. Nil: not one of ours.
    static func taskAction(id: Int, action: String) -> (Int, Any)? {
        guard tasksOn, (30...35).contains(id) || (40...42).contains(id) else { return nil }
        lock.lock(); defer { lock.unlock() }
        if id == metricID {
            return (409, ["detail": "This one checks itself from your Oura ring.", "code": "metric"])
        }
        if action == "complete" { finished.insert(id) } else { finished.remove(id) }
        let row = (todayRows() + pausedSeeds.map { task($0.id, $0.title, extra: [:]) })
            .first { ($0["id"] as? Int) == id } ?? [:]
        return (200, ["task": row, "change_id": NSNull(), "completed": action == "complete"])
    }

    // POST /pauses/<id>/resume
    static func resume(pause: Int) -> (Int, Any) {
        lock.lock(); defer { lock.unlock() }
        if pause == groupPause, groupPauseOn, !args.contains("-novaResumeGone") {
            // A group pause ends with no task in the answer, as the Pi's does
            if resumed.contains(pause) {
                return (409, ["detail": "Nothing was changed. Your workouts aren't paused.", "code": "not_paused"])
            }
            resumed.insert(pause)
            changeCount += 1
            lastResume = (changeCount, pause, "your workouts")
            return (200, ["task": NSNull(), "change_id": changeCount])
        }
        guard !args.contains("-novaResumeGone"), let seed = pausedSeeds.first(where: { $0.pause == pause }) else {
            return (404, ["detail": "No pause with that id"])
        }
        if resumed.contains(pause) || pause == 53 {
            return (409, ["detail": "Nothing was changed. \(seed.title) isn't paused.", "code": "not_paused"])
        }
        if pause == 51 {
            // Skill A has a saved Hevy record: it comes back through its restore card
            skillAAsked = true
            return (200, ["approval_id": 19])
        }
        resumed.insert(pause)
        changeCount += 1
        lastResume = (changeCount, pause, seed.title)
        return (200, ["task": task(seed.id, seed.title, extra: ["category": "workout"]), "change_id": changeCount])
    }

    // POST /tasks/changes/<id>/undo for a Resume. Nil: not ours.
    static func undo(change: Int) -> (Int, Any)? {
        lock.lock(); defer { lock.unlock() }
        guard let last = lastResume, last.change == change else { return nil }
        resumed.remove(last.pause)
        lastResume = nil
        return (200, ["said": "Paused \(last.title) again.", "task": NSNull(), "calendar": NSNull()])
    }

    // MARK: Hevy cards

    nonisolated(unsafe) private static var cardStatus: [Int: String] = [:]
    nonisolated(unsafe) private static var cardResult: [Int: String] = [:]
    nonisolated(unsafe) private static var cardChoice: [Int: String] = [:]
    nonisolated(unsafe) private static var cardLog: [String] = []
    nonisolated(unsafe) private static var replacedBy20 = false

    static var hevyIDs: Set<Int>? {
        guard let spec = UserDefaults.standard.string(forKey: "novaFixturesHevy") else { return nil }
        return Set(spec.split(separator: ",").compactMap { Int($0) })
    }

    static func handles(_ id: Int) -> Bool { (15...21).contains(id) }

    private static let made = Date()

    private static func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    // The before and after the Pi would send: every line, "- " removed, "+ " added, two spaces kept
    private static let raiseDiff = """
      Routine: Routine A
      1. Lift L1 (Barbell), rest 2 min
    -    Set 1: 135 lb x 8 to 10
    -    Set 2: 135 lb x 8 to 10
    -    Set 3: 135 lb x 8 to 10
    +    Set 1: 140 lb x 8 to 10
    +    Set 2: 140 lb x 8 to 10
    +    Set 3: 140 lb x 8 to 10
      2. Lift L2 (Dumbbell), rest 90 seconds
         Set 1: 40 lb x 10 to 12
         Set 2: 40 lb x 10 to 12
    """

    private static let editDiff = """
      Routine: Routine A
      1. Lift L1 (Barbell), rest 2 min
         Set 1: 135 lb x 8 to 10
         Set 2: 135 lb x 8 to 10
         Set 3: 135 lb x 8 to 10
    +    Set 4: 135 lb x 8 to 10
      2. Lift L2 (Dumbbell), rest 90 seconds
    -    Notes: slow on the way down
    +    Notes: slow on the way down, pause at the bottom
         Set 1: 40 lb x 10 to 12
         Set 2: 40 lb x 10 to 12

      Routine: Routine B
      1. Run B warm up, rest 1 min
    -    Set 1: 10 min
    +    Set 1: 12 min
    """

    private static let restoreDiff = """
      Routine: Routine A
      1. Lift L1 (Barbell), rest 2 min
         Set 1: 135 lb x 8 to 10
    -  2. Placeholder hold
    -     Set 1: 30 seconds
    +  2. Skill A hold
    +     Set 1: 20 seconds
    +     Set 2: 20 seconds
    """

    private static func card(_ id: Int) -> [String: Any] {
        var object: [String: Any] = ["id": id, "kind": "hevy_routine_edit", "text": NSNull(), "chat_name": NSNull(),
                                     "status": cardStatus[id] ?? "pending",
                                     "result": cardResult[id].map { $0 as Any } ?? NSNull()]
        var payload: [String: Any] = ["card": "edit", "routines": ["Routine A"]]
        let summary: String
        var detailHead: [String] = []
        var body = ""
        switch id {
        case 15, 20:
            // 20 is 15 revised by a second edit in the same turn
            summary = id == 15 ? "Add a fourth set of Lift L1 and change two notes"
                               : "Add a fourth and fifth set of Lift L1 and change two notes"
            payload["routines"] = ["Routine A", "Routine B"]
            body = editDiff
            object["expires_at"] = iso(made.addingTimeInterval(2 * 3600))
        case 16:
            summary = "Raise Lift L1 in Routine A to 140 pounds"
            let why = "You hit the top of 8 to 10 reps on every set of Lift L1 last session."
            payload["card"] = "raise"
            payload["why"] = why
            detailHead = ["Why: \(why)"]
            body = raiseDiff
            object["expires_at"] = iso(made.addingTimeInterval(7 * 24 * 3600))
        case 17:
            object["kind"] = "coach_note"
            summary = "Lift L1 has stalled 3 sessions. Check sleep and food this week."
            let why = "Three sessions at 135 pounds with no rise in total reps."
            payload = ["card": "stall_note", "why": why]
            detailHead = ["Why: \(why)"]
            object["expires_at"] = iso(made.addingTimeInterval(7 * 24 * 3600))
        case 21:
            // A note that is all summary: the pinned card shows it whole, so OK is there
            object["kind"] = "coach_note"
            summary = "Rest day well taken. Back at it tomorrow."
            payload = ["card": "note"]
            object["expires_at"] = iso(made.addingTimeInterval(7 * 24 * 3600))
        case 18:
            summary = "Swap Lift L1 in Routine A for a variation"
            let why = "Lift L1 stalled again after the note."
            payload["card"] = "swap"
            payload["why"] = why
            payload["options"] = ["Lift L1 paused", "Lift L1 tempo"]
            if let choice = cardChoice[id] { payload["choice"] = choice }
            detailHead = ["Why: \(why)", "Approving opens a choice of which one."]
            object["expires_at"] = iso(made.addingTimeInterval(7 * 24 * 3600))
        default:
            summary = "Put Skill A back in your routines"
            payload["card"] = "skill_a_restore"
            body = restoreDiff
            object["expires_at"] = "9999-12-31T00:00:00+00:00"
        }
        object["summary"] = summary
        object["payload"] = payload
        object["detail"] = ([summary] + detailHead).joined(separator: "\n") + (body.isEmpty ? "" : "\n\n" + body)
        return object
    }

    // Called by FixtureData.approvalList: nil leaves the Mac's requests as they are
    static func approvals() -> [[String: Any]]? {
        guard var ids = hevyIDs else {
            lock.lock(); defer { lock.unlock() }
            return skillAAsked && (cardStatus[19] ?? "pending") == "pending" ? [card(19)] : nil
        }
        lock.lock(); defer { lock.unlock() }
        if skillAAsked { ids.insert(19) }
        if replacedBy20 { ids.insert(20) }
        return ids.sorted().filter { (cardStatus[$0] ?? "pending") == "pending" }.map(card)
    }

    static var calls: [String] {
        lock.lock(); defer { lock.unlock() }
        return cardLog
    }

    // GET, approve, skip and choose for ids 15 to 19
    static func approvalRoute(method: String, id: Int, action: String?, body: Data) -> (Int, Any)? {
        lock.lock(); defer { lock.unlock() }
        if method == "GET", action == nil { return (200, card(id)) }
        guard method == "POST", let action, ["approve", "skip", "choose"].contains(action) else { return nil }
        cardLog.append("\(action) \(id)")
        if (cardStatus[id] ?? "pending") == "expired" {
            return (410, ["detail": "Nothing was changed. That card expired."])
        }
        if (cardStatus[id] ?? "pending") != "pending" {
            return (409, ["detail": "Nothing was changed. That card was already used."])
        }
        // -novaHevyOutcome replaced: a second edit in the same turn replaced card 15 with card 20
        // just before the tap, as the Pi's supersede does (the old card expires, 410, nothing written)
        // (and the swap card 18's choice, which takes the same Hevy card rules)
        if UserDefaults.standard.string(forKey: "novaHevyOutcome") == "replaced",
           (id == 15 && action != "choose") || (id == 18 && action == "choose") {
            cardStatus[id] = "expired"
            replacedBy20 = true
            return (410, ["detail": "Nothing was changed. That card expired."])
        }
        let isNote = id == 17 || id == 21
        switch action {
        case "skip":
            cardStatus[id] = "skipped"
        case "choose":
            let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let choice = (object?["choice"] as? String) ?? ""
            cardChoice[id] = choice
            cardStatus[id] = "done"
            cardResult[id] = "Updated Routine A. Refresh routines in the Hevy app."
        default:
            if id == 18 { return (422, ["detail": "Choose one."]) }
            if isNote {
                cardStatus[id] = "done"
                cardResult[id] = "ok"
            } else if UserDefaults.standard.string(forKey: "novaHevyOutcome") == "changed" {
                cardStatus[id] = "failed"
                cardResult[id] = "Your routine changed in Hevy since this was proposed. Nothing was changed. I can propose it again."
            } else {
                cardStatus[id] = "done"
                cardResult[id] = id == 19 ? "Updated Routine A. Refresh routines in the Hevy app."
                                          : "Updated Routine A and Routine B. Refresh routines in the Hevy app."
            }
        }
        return (200, card(id))
    }
}
#endif
