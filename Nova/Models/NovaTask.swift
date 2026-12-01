import Foundation

// A task as the Pi describes it (docs/TASKS_CONTRACT.md). Dates are plain "yyyy-MM-dd"
// strings and stay strings: they are shown, never converted to a time zone.
struct NovaTask: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String
    let shortTitle: String?
    let notes: String?
    let daily: Bool
    // "pending" or "done"
    let status: String
    let mustDo: Bool
    let scheduledFor: String?
    let dueDate: String?
    let overdue: Bool
    let hasBlock: Bool
    let source: String?
    // Migration 053 and 054. Absent on an older backend, so each defaults to nil.
    var startDate: String? = nil
    // ISO weekdays, 7 is Sunday. Null on a recurring task means every day.
    var weekdays: [Int]? = nil
    // "Daily", "Sundays", "Mon, Thu"; null on a one time task
    var repeatLabel: String? = nil
    // Set on a task whose title comes from a track. Its title and repeat cannot be edited
    // and it cannot be deleted.
    var track: TaskTrack? = nil
    // What a track row asks for today, sent back with complete so a stale row is refused
    var assignment: String? = nil
    var link: TaskLink? = nil
    // Migrations 054 and 055 (pauses, schedules, placement). Each is absent on an older backend
    // and then nil, so its line is simply not drawn.
    // {"done": k, "of": n} for a per week item
    var weekCount: WeekCount? = nil
    // yyyy-MM-dd of the missed day a weekly item is carried from
    var carriedFrom: String? = nil
    // "Couldn't find a time today." Not a failure: the item stays on the list.
    var placementNote: String? = nil
    // Set only on a row of the overview's paused list: the day it is back (nil: no end) and the
    // pause that Resume ends
    var pausedUntil: String? = nil
    var pauseId: Int? = nil
    // "workout", "cardio", ... (migration 054). Read only to name a group pause ("Workouts").
    var category: String? = nil

    var isDone: Bool { status == "done" }
    var isTrack: Bool { track != nil }
    // The daily steps row (a metric track). It checks itself from the Oura ring: no circle, and
    // never completed or reopened by hand.
    var isMetric: Bool { track?.kind == "metric" }
    // What the row says under its title for the backend's new fields, in order. Empty on an older
    // backend.
    var weekCountLine: String? {
        guard let weekCount, weekCount.of > 0 else { return nil }
        return "\(weekCount.done) of \(weekCount.of) this week"
    }
    var carriedFromLine: String? {
        guard let carriedFrom, let name = TaskDate.weekday(carriedFrom) else { return nil }
        return "From \(name)"
    }
    // "Paused until Fri Dec 4", or "Paused" when it has no end
    var pausedLine: String {
        guard let pausedUntil, !pausedUntil.isEmpty else { return "Paused" }
        return "Paused until \(TaskDate.display(pausedUntil))"
    }
    var isRecurring: Bool { daily }
    // What the row shows: the short title when there is one
    var displayTitle: String {
        if let short = shortTitle, !short.isEmpty { return short }
        return title
    }
}

// One day of GET /tasks/overview. label is "Today" or e.g. "Thursday Nov 26".
struct TaskDayGroup: Decodable, Identifiable, Hashable {
    let date: String
    let label: String
    let tasks: [NovaTask]

    var id: String { date }
}

// GET /tasks/overview. today is the Pi's 4am day.
struct TasksOverview: Decodable {
    let today: String
    let days: [TaskDayGroup]
    let backlog: [NovaTask]
    // Migration 054: every task under a running pause. Nil from an older backend, which hides
    // the Paused section.
    var paused: [NovaTask]? = nil

    func action(for task: NovaTask) -> TaskRowAction {
        TaskRowAction(taskID: task.id, day: today, kind: task.isDone ? .reopen : .complete,
                      assignment: task.isDone ? nil : task.assignment)
    }
}

struct TaskTrack: Decodable, Hashable {
    let id: Int
    let name: String
    // proverbs, bible, book, series, simple
    let kind: String
}

// The action belongs to the snapshot that rendered the row, even while another overview loads.
struct TaskRowAction: Equatable {
    enum Kind: String {
        case complete, reopen
    }

    let taskID: Int
    let day: String
    let kind: Kind
    // Complete only: the assignment the row showed. nil for an ordinary task.
    var assignment: String? = nil

    // The strict body: day always, assignment only on complete and only when the row had one
    var body: [String: String] {
        var body = ["day": day]
        if kind == .complete, let assignment { body["assignment"] = assignment }
        return body
    }
}

// backlog and create answer with the task as it now stands
struct TaskResponse: Decodable {
    let task: NovaTask
}

// complete and reopen add the change to undo, null when nothing changed (a repeat)
struct TaskActionResponse: Decodable {
    let task: NovaTask
    var changeId: Int? = nil
}

// PATCH /tasks/{id}. task is null after a stop repeat. calendar is "moved", "not_moved",
// "unknown" or null, for a move of a task with a calendar block.
struct TaskPatchResponse: Decodable {
    let task: NovaTask?
    let changeId: Int?
    let calendar: String?
}

// A per week item's count this week. n is after paused days.
struct WeekCount: Decodable, Hashable {
    let done: Int
    let of: Int
}

// POST /pauses/{id}/resume: the pause ended (task is null for a group pause), or the item comes
// back through an approval (Skill A's saved Hevy record), which Nova opens in Approvals.
// One running pause in Today's Paused section. The overview lists every task under a pause, one
// row per task, so a group pause ("workouts") or a track pause sends several rows with the same
// pause_id, and a task under two pauses (its own and its group's: the backend refuses only a
// second pause on the same target) comes once under each. Grouped here by pause, so a group shows
// once with one Resume, and every key is unique (review S2, S3).
struct PausedGroup: Identifiable, Equatable {
    // "pause-52", or "task-41" for a row with no pause id (which has no Resume)
    let id: String
    let pauseId: Int?
    // Each task once, in the Pi's order
    let items: [NovaTask]

    var isGroup: Bool { items.count > 1 }

    // What the row is called: the item's title; for several, the track's name, "Workouts" for the
    // workouts group, else "3 items"
    var title: String {
        guard isGroup, let first = items.first else { return items.first?.displayTitle ?? "" }
        if let track = first.track, items.allSatisfy({ $0.track?.id == track.id }) { return track.name }
        if items.allSatisfy({ Self.workoutCategories.contains($0.category ?? "") }) { return "Workouts" }
        return "\(items.count) items"
    }

    // The items, named under a group's title ("Run B, Lift day and Easy ride")
    var itemsLine: String? {
        guard isGroup else { return nil }
        let names = items.map(\.displayTitle)
        if names.count == 2 { return "\(names[0]) and \(names[1])" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    // Every row of one pause has the same day
    var pausedLine: String { items.first?.pausedLine ?? "Paused" }

    // The workouts group (backend pauses.GROUPS)
    static let workoutCategories: Set<String> = ["workout", "cardio"]

    // The toast after Resume, from the Pi's answer: a group pause answers with no task
    // (a task or track pause answers with one). A group of one still resumed the whole group.
    func resumedLine(answer: NovaTask?) -> String {
        if title == "Workouts" { return "Resumed your workouts" }
        if answer == nil, !isGroup, items.allSatisfy({ Self.workoutCategories.contains($0.category ?? "") }) {
            return "Resumed your workouts"
        }
        return "Resumed \(title)"
    }

    static func groups(_ paused: [NovaTask]) -> [PausedGroup] {
        var order: [String] = []
        var byKey: [String: (pause: Int?, items: [NovaTask])] = [:]
        for task in paused {
            let key = task.pauseId.map { "pause-\($0)" } ?? "task-\(task.id)"
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = (task.pauseId, [])
            }
            // The same task twice under one pause is drawn once
            if !(byKey[key]!.items.contains { $0.id == task.id }) { byKey[key]!.items.append(task) }
        }
        return order.map { PausedGroup(id: $0, pauseId: byKey[$0]!.pause, items: byKey[$0]!.items) }
    }

    // How many items are paused, each counted once
    static func itemCount(_ paused: [NovaTask]) -> Int { Set(paused.map(\.id)).count }
}

enum PauseResume: Equatable {
    case resumed(task: NovaTask?, changeID: Int?)
    case throughApproval(Int)
}

struct PauseResumeResponse: Decodable {
    var task: NovaTask? = nil
    var changeId: Int? = nil
    var approvalId: Int? = nil

    private enum CodingKeys: String, CodingKey { case task, changeId, approvalId }

    // The task is read leniently (review N4): a resume that happened must not read as a failure
    // because the Task shape changed. Only the toast's words use it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        task = try? c.decodeIfPresent(NovaTask.self, forKey: .task)
        changeId = try c.decodeIfPresent(Int.self, forKey: .changeId)
        approvalId = try c.decodeIfPresent(Int.self, forKey: .approvalId)
    }

    // An answer with neither shape is not something the app can act on
    var outcome: PauseResume? {
        if let approvalId { return .throughApproval(approvalId) }
        if task != nil || changeId != nil { return .resumed(task: task, changeID: changeId) }
        return nil
    }
}

// DELETE /tasks/{id}
struct TaskDeleteResponse: Decodable {
    let changeId: Int?
}

// POST /tasks/changes/{id}/undo. said is the sentence to show.
struct TaskUndoResponse: Decodable {
    let said: String
    let task: NovaTask?
    let calendar: String?
}

// The PATCH bodies the app sends. The backend refuses an empty body, weekdays [] or
// duplicates, and repeat false with anything else, so each case is one complete body.
enum TaskPatch: Equatable {
    case title(String)
    case weekdays([Int])
    case stopRepeat

    // nil when the backend would refuse it, so the app never sends it
    var body: [String: Any]? {
        switch self {
        case .title(let raw):
            let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.unicodeScalars.count <= 200 else { return nil }
            return ["title": title]
        case .weekdays(let days):
            guard let clean = TaskRepeat.normalized(days) else { return nil }
            return ["weekdays": clean]
        case .stopRepeat:
            return ["repeat": false]
        }
    }
}

// The plus sheet's Repeat choice
enum TaskRepeat: Equatable {
    case none
    case daily
    case weekdays(Set<Int>)

    // Sorted distinct ISO weekdays 1 to 7, or nil when empty or out of range
    static func normalized(_ days: [Int]) -> [Int]? {
        let clean = Array(Set(days)).sorted()
        guard !clean.isEmpty, clean.count == days.count, clean.allSatisfy({ (1...7).contains($0) }) else {
            return nil
        }
        return clean
    }

    // The POST /tasks body, or nil when the choice cannot be sent (no weekday picked).
    // place is "today" or "backlog" for a one time task; a repeating task has no due date.
    func createBody(title: String, place: String, dueDate: String?) -> [String: Any]? {
        switch self {
        case .none:
            return ["title": title, "where": place, "due_date": dueDate.map { $0 as Any } ?? NSNull()]
        case .daily:
            return ["title": title, "where": "daily"]
        case .weekdays(let days):
            guard let clean = Self.normalized(Array(days)) else { return nil }
            return ["title": title, "where": "repeat", "weekdays": clean]
        }
    }

    // Monday first, as a week reads; the values are ISO weekdays
    static let pickerOrder: [(day: Int, letter: String, name: String)] = [
        (1, "M", "Monday"), (2, "T", "Tuesday"), (3, "W", "Wednesday"), (4, "T", "Thursday"),
        (5, "F", "Friday"), (6, "S", "Saturday"), (7, "S", "Sunday"),
    ]
}

// A row's or a reply's link: {"url", "kind", "label"}. kind is "youtube", "apple_podcasts",
// "youversion" (a bible.com chapter, which the YouVersion app opens when installed and Safari
// otherwise) or "app" (ibooks://, kindle://, libby://). Any other kind is a web link.
struct TaskLink: Decodable, Hashable {
    let url: String
    let kind: String
    let label: String

    init(url: String, kind: String, label: String) {
        self.url = url
        self.kind = kind
        self.label = label
    }

    // From a chat payload read with JSONSerialization
    init?(json: Any?) {
        guard let object = json as? [String: Any],
              let url = object["url"] as? String,
              let kind = object["kind"] as? String,
              let label = object["label"] as? String else { return nil }
        self.init(url: url, kind: kind, label: label)
    }

    enum Presentation: Equatable {
        case button(URL)
        case plainText
    }

    // The app schemes declared in LSApplicationQueriesSchemes. canOpenURL answers false for
    // any other scheme, so nothing else is offered.
    static let appSchemes: Set<String> = ["ibooks", "kindle", "libby"]

    // A web link is a button when it is https. An app link is a button only when its scheme
    // is one of the three and the app is installed; otherwise the label shows as plain text.
    func presentation(canOpen: (URL) -> Bool) -> Presentation {
        guard let parsed = URL(string: url), let scheme = parsed.scheme?.lowercased() else {
            return .plainText
        }
        if kind == "app" {
            guard Self.appSchemes.contains(scheme), canOpen(parsed) else { return .plainText }
            return .button(parsed)
        }
        guard scheme == "https", parsed.host?.isEmpty == false else { return .plainText }
        return .button(parsed)
    }
}

enum TaskDate {
    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let shower: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEE MMM d"
        return formatter
    }()

    private static let weekdayName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEEE"
        return formatter
    }()

    // "2026-11-30" becomes "Mon Nov 30" in any device time zone. Anything unparseable is
    // returned as it came.
    static func display(_ day: String) -> String {
        guard let date = parser.date(from: day) else { return day }
        return shower.string(from: date)
    }

    // "2026-11-29" becomes "Sunday" in any device time zone; nil when it cannot be read
    static func weekday(_ day: String) -> String? {
        guard let date = parser.date(from: day) else { return nil }
        return weekdayName.string(from: date)
    }

    // The yyyy-MM-dd for the calendar day a date picker shows. The picker works in the
    // device's time zone, so the day is read in it, with no zone conversion afterwards.
    static func string(fromPicker date: Date, calendar: Calendar? = nil) -> String {
        // Always Gregorian: a Buddhist or Japanese device calendar would send year 2569 or 8
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .current
        let parts = (calendar ?? gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }
}
