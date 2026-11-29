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

    var isDone: Bool { status == "done" }
    var isTrack: Bool { track != nil }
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

// A row's or a reply's link: {"url", "kind", "label"}. kind is "youtube", "apple_podcasts"
// or "app" (ibooks://, kindle://, libby://).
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

    // "2026-11-30" becomes "Mon Nov 30" in any device time zone. Anything unparseable is
    // returned as it came.
    static func display(_ day: String) -> String {
        guard let date = parser.date(from: day) else { return day }
        return shower.string(from: date)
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
