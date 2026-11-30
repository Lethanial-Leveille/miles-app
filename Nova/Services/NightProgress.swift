import Foundation

// The nightly review's live progress (contract 7.8), as pure functions so they can be checked
// without a screen. It counts every task row Today shows for the Pi's day, which is the first day
// of GET /tasks/overview, and says how many are done.
//
//   no answer yet          the line waits, nothing is claimed
//   the read failed        "Could not load today's tasks" (no numbers, no bar)
//   no tasks today         "No tasks today", and the bar is hidden
//   some tasks             "3 of 4 done" and the bar
//
// A task being finished or reopened is counted at once by the state it is heading to (`heading`,
// from the tasks store), so unticking lowers the count in the same frame; the Pi's answer, read
// right after, replaces it. A failed refresh over rows already read keeps the numbers.
enum NightProgress: Equatable {
    case loading
    case failed(String)
    case noTasks
    case counted(done: Int, total: Int)

    static let noTasksLine = "No tasks today"
    static let failedLine = "Could not load today's tasks"

    // Today's rows: the overview's first day, which is the Pi's today even just after midnight
    // when its date is still yesterday's
    static func todaysTasks(_ overview: TasksOverview?) -> [NovaTask]? {
        overview?.days.first?.tasks
    }

    static func state(overview: TasksOverview?, loadError: String?,
                      heading: [Int: Bool] = [:]) -> NightProgress {
        guard let tasks = todaysTasks(overview) else {
            if let loadError { return .failed(loadError) }
            // An overview with no day at all is an answer the app cannot read as "no tasks"
            if overview != nil { return .failed("The Pi sent no day.") }
            return .loading
        }
        guard !tasks.isEmpty else { return .noTasks }
        let done = tasks.filter { heading[$0.id] ?? $0.isDone }.count
        return .counted(done: done, total: tasks.count)
    }

    // The bar is drawn only when there is something to count
    var showsBar: Bool {
        if case .counted = self { return true }
        return false
    }

    // 0 to 1; 0 when there is nothing to count
    var fraction: Double {
        guard case .counted(let done, let total) = self, total > 0 else { return 0 }
        return min(max(Double(done) / Double(total), 0), 1)
    }

    // The line on the right of the bar's label
    var line: String {
        switch self {
        case .loading: return ""
        case .failed: return Self.failedLine
        case .noTasks: return Self.noTasksLine
        case .counted(let done, let total): return "\(done) of \(total) done"
        }
    }

    // What VoiceOver reads for the bar
    var spoken: String {
        switch self {
        case .loading: return "Loading today's tasks"
        case .failed: return Self.failedLine
        case .noTasks: return Self.noTasksLine
        case .counted(let done, let total): return "\(done) of \(total) tasks done"
        }
    }

    // The next moment the Pi's day turns over: its day starts at 4am local time, so the first 4am
    // after `date`. The review reads the tasks again then, so a screen left open past that hour
    // shows the new day's rows.
    static func nextDayStart(after date: Date, startHour: Int = 4,
                             calendar: Calendar = .current) -> Date {
        let start = DateComponents(hour: startHour, minute: 0, second: 0)
        return calendar.nextDate(after: date, matching: start, matchingPolicy: .nextTime) ?? date.addingTimeInterval(3600)
    }
}
