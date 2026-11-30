import Foundation

// Standalone checks for the nightly review's live progress (contract 7.8). Compiled with
// Nova/Models/NovaTask.swift and Nova/Services/NightProgress.swift (Foundation only). Made up
// task names only.

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

private func task(_ id: Int, done: Bool) -> [String: Any] {
    ["id": id, "title": "Task \(id)", "short_title": NSNull(), "notes": NSNull(), "daily": false,
     "status": done ? "done" : "pending", "must_do": false, "scheduled_for": NSNull(),
     "due_date": NSNull(), "overdue": false, "has_block": false, "source": "fixtures"]
}

private func overview(today: [[String: Any]]?, later: [[String: Any]] = [], backlog: [[String: Any]] = []) -> TasksOverview {
    var days: [[String: Any]] = []
    if let today { days.append(["date": "2026-11-30", "label": "Today", "tasks": today]) }
    days.append(["date": "2026-12-01", "label": "Tuesday Dec 1", "tasks": later])
    let object: [String: Any] = ["today": "2026-11-30", "days": days, "backlog": backlog]
    let data = try! JSONSerialization.data(withJSONObject: object)
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try! decoder.decode(TasksOverview.self, from: data)
}

@main
struct NightProgressChecks {
    static func main() {
        typealias P = NightProgress

        // No answer yet: nothing claimed, no bar
        expect(P.state(overview: nil, loadError: nil) == .loading, "loading")
        expect(!P.loading.showsBar && P.loading.line == "", "loading shows nothing")

        // The read failed with nothing on screen: the words, no bar, no numbers
        let failed = P.state(overview: nil, loadError: "The Pi did not answer.")
        expect(failed == .failed("The Pi did not answer."), "failed")
        expect(failed.line == "Could not load today's tasks", failed.line)
        expect(!failed.showsBar && failed.fraction == 0, "failed hides the bar")

        // Zero tasks today: the bar is hidden and the line says so, whatever later days hold
        let none = P.state(overview: overview(today: [], later: [task(5, done: false)]), loadError: nil)
        expect(none == .noTasks, "no tasks")
        expect(none.line == "No tasks today", none.line)
        expect(!none.showsBar && none.fraction == 0, "zero tasks hides the bar")

        // Done over all of today's rows; later days and the backlog never count
        let today = [task(1, done: true), task(2, done: false), task(3, done: true), task(4, done: false)]
        let counted = P.state(overview: overview(today: today, later: [task(9, done: true)],
                                                  backlog: [task(20, done: true)]), loadError: nil)
        expect(counted == .counted(done: 2, total: 4), "\(counted)")
        expect(counted.line == "2 of 4 done", counted.line)
        expect(counted.spoken == "2 of 4 tasks done", counted.spoken)
        expect(counted.showsBar && counted.fraction == 0.5, "half")

        // All done and none done
        let all = P.state(overview: overview(today: [task(1, done: true), task(2, done: true)]), loadError: nil)
        expect(all.fraction == 1 && all.line == "2 of 2 done", all.line)
        let nothing = P.state(overview: overview(today: [task(1, done: false)]), loadError: nil)
        expect(nothing.fraction == 0 && nothing.showsBar && nothing.line == "0 of 1 done", nothing.line)

        // Unticking lowers the count at once: a task heading to open counts as not done even
        // while the snapshot still says done; ticking one raises it the same way
        let snapshot = overview(today: today)
        let unticked = P.state(overview: snapshot, loadError: nil, heading: [1: false])
        expect(unticked == .counted(done: 1, total: 4), "untick \(unticked)")
        let ticked = P.state(overview: snapshot, loadError: nil, heading: [2: true])
        expect(ticked == .counted(done: 3, total: 4), "tick \(ticked)")
        // A heading for a task that is not one of today's rows changes nothing
        let stray = P.state(overview: snapshot, loadError: nil, heading: [99: true])
        expect(stray == .counted(done: 2, total: 4), "stray \(stray)")
        // The Pi's own answer, read after, is the number again
        let reread = P.state(overview: overview(today: [task(1, done: false), task(2, done: false),
                                                          task(3, done: true), task(4, done: false)]),
                             loadError: nil)
        expect(reread == .counted(done: 1, total: 4), "reread \(reread)")

        // A failed refresh over rows already read keeps the numbers (the error is for the
        // screen's quiet line, not for the count)
        let kept = P.state(overview: snapshot, loadError: nil)
        expect(kept == .counted(done: 2, total: 4), "kept")

        // The fraction never leaves 0 to 1
        expect(P.counted(done: 9, total: 4).fraction == 1, "clamped")
        expect(P.counted(done: 0, total: 0).fraction == 0, "empty total")

        // The Pi's day turns over at 4am local time: the next 4am after any moment
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
        }
        expect(P.nextDayStart(after: at(30, 21, 30), calendar: calendar)
               == calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 4))!,
               "evening goes to the next morning")
        expect(P.nextDayStart(after: at(30, 2, 15), calendar: calendar) == at(30, 4),
               "just after midnight waits for the same day's 4am")
        expect(P.nextDayStart(after: at(30, 4), calendar: calendar)
               == calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 4))!,
               "at 4am exactly the next one is a day on")

        print("NightProgressChecks passed")
    }
}
