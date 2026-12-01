#if DEBUG
import SwiftUI
import Combine

// Debug builds only. Launched with `-NovaUITestTasks`, the app shows Today on a local fake: no
// network, no login, no real host. NovaUITests drives it. Fake data only.
@MainActor
final class FakeTasksBackend: ObservableObject {
    // One line per write Today sent, shown in the tiny "fake.log" label for the UI test
    @Published private(set) var log: [String] = []
    // Every VoiceOver announcement Today made, shown in the "fake.announce" label
    @Published private(set) var announced: [String] = []
    private var tasks: [NovaTask]
    private var backlog: [NovaTask] = []
    private let day = "2026-11-29"
    // What each change id would put back, for the undo toast
    private var changes: [Int: (tasks: [NovaTask], backlog: [NovaTask], said: String)] = [:]
    private var nextChange = 500
    private var nextTask = 300

    init() {
        // A made up Today with the shape that matters: a one time task, then seven track rows
        // (links on three, a repeat badge on each), then Journal. Backlog has one task.
        func task(_ id: Int, _ title: String, track: String? = nil, link: TaskLink? = nil,
                  label: String = "Daily", daily: Bool = false) -> NovaTask {
            Self.task(id, title, track: track, link: link, label: label, daily: daily)
        }
        tasks = [
            task(4, "Call the bank"),
            task(14, "Proverbs 29", track: "proverbs"),
            task(15, "Read Acts 1", track: "bible"),
            task(16, "Bible overview", track: "bible", label: "Sundays"),
            task(17, "Read Book A chapter 4", track: "book"),
            task(18, "Listen to Show B", track: "simple",
                 link: TaskLink(url: "https://podcasts.apple.com/fake/show-b", kind: "apple_podcasts", label: "Open in Podcasts")),
            task(19, "Series C episode 2", track: "series",
                 link: TaskLink(url: "https://example.invalid/series-c", kind: "youtube", label: "Watch Series C")),
            task(20, "Series D episode 5", track: "series",
                 link: TaskLink(url: "https://www.youtube.com/watch?v=fake", kind: "youtube", label: "Watch Series D")),
            task(22, "Journal", daily: true),
        ]
        backlog = [task(6, "Order paper")]
        // A tap on a link records the address instead of leaving the app
        TaskLinkButton.open = { [weak self] url in self?.log.append("open \(url.absoluteString)") }
        // What VoiceOver would have announced, for the UI tests
        TodayAnnouncer.heard = { [weak self] text in self?.announced.append(text) }
        // The add sheet writes here instead of to the network
        NewTaskSheet.create = { [weak self] title, choice, place, due in
            self?.create(title: title, choice: choice, place: place, due: due)
        }
    }

    private static func task(_ id: Int, _ title: String, track: String? = nil, link: TaskLink? = nil,
                             label: String = "Daily", daily: Bool = false, status: String = "pending",
                             weekdays: [Int]? = nil) -> NovaTask {
        let daily = daily || track != nil
        return NovaTask(id: id, title: title, shortTitle: nil, notes: nil, daily: daily,
                        status: status, mustDo: false, scheduledFor: nil, dueDate: nil,
                        overdue: false, hasBlock: false, source: nil,
                        weekdays: weekdays, repeatLabel: daily ? label : nil,
                        track: track.map { TaskTrack(id: id, name: $0.capitalized, kind: $0) }, link: link)
    }

    // The same task with some fields changed
    private static func with(_ old: NovaTask, title: String? = nil, status: String? = nil,
                             daily: Bool? = nil, weekdays: [Int]?? = nil, label: String?? = nil) -> NovaTask {
        NovaTask(id: old.id, title: title ?? old.title, shortTitle: nil, notes: nil, daily: daily ?? old.daily,
                 status: status ?? old.status, mustDo: false, scheduledFor: nil, dueDate: nil,
                 overdue: false, hasBlock: false, source: nil,
                 weekdays: weekdays ?? old.weekdays, repeatLabel: label ?? old.repeatLabel,
                 track: old.track, link: old.link)
    }

    private func overview() -> TasksOverview {
        TasksOverview(today: day, days: [TaskDayGroup(date: day, label: "Today", tasks: tasks)], backlog: backlog)
    }

    // Remembers how things stood, so the change can be undone
    private func record(_ said: String) -> Int {
        nextChange += 1
        changes = [nextChange: (tasks, backlog, said)]
        return nextChange
    }

    private func create(title: String, choice: TaskRepeat, place: String, due: String?) {
        let words: String
        switch choice {
        case .none: words = "where=\(place)"
        case .daily: words = "repeat=daily"
        case .weekdays(let days): words = "repeat=\(days.sorted().map(String.init).joined(separator: ","))"
        }
        log.append("POST title=\(title) \(words)")
        nextTask += 1
        let daily = choice != .none
        let new = Self.task(nextTask, title, label: choice == .daily ? "Daily" : "Some days", daily: daily)
        if place == "backlog" && !daily { backlog.append(new) } else { tasks.append(new) }
    }

    private static func weekdayLabel(_ days: [Int]) -> String {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return days.sorted().map { names[$0 - 1] }.joined(separator: ", ")
    }

    func makeState() -> TasksTabState {
        TasksTabState(
            fetchOverview: { [self] in overview() },
            applyAction: { [self] action in
                log.append("\(action.kind.rawValue) \(action.taskID)")
                // Journal, the last row, is refused as if the Pi's day had turned over, so a test
                // can see a failure from far down the list
                if action.taskID == 22 && action.kind == .complete { throw APIError.dayChanged }
                guard let index = tasks.firstIndex(where: { $0.id == action.taskID }) else {
                    return TaskActionResponse(task: tasks[0], changeId: nil)
                }
                let change = record("Reopened \(tasks[index].displayTitle).")
                tasks[index] = Self.with(tasks[index], status: action.kind == .complete ? "done" : "pending")
                return TaskActionResponse(task: tasks[index], changeId: action.kind == .complete ? change : nil)
            },
            backlogTask: { [self] id in
                log.append("backlog \(id)")
                return tasks.first { $0.id == id } ?? tasks[0]
            },
            patchTask: { [self] id, patch in
                guard let index = tasks.firstIndex(where: { $0.id == id }) else {
                    return TaskPatchResponse(task: nil, changeId: nil, calendar: nil)
                }
                let old = tasks[index]
                switch patch {
                case .title(let title):
                    log.append("PATCH \(id) title=\(title.trimmingCharacters(in: .whitespacesAndNewlines))")
                    tasks[index] = Self.with(old, title: title)
                    return TaskPatchResponse(task: tasks[index], changeId: nil, calendar: nil)
                case .weekdays(let days):
                    log.append("PATCH \(id) weekdays=\(days.sorted().map(String.init).joined(separator: ","))")
                    let change = record("Put back the days of \(old.displayTitle).")
                    tasks[index] = Self.with(old, weekdays: .some(days.sorted()), label: .some(Self.weekdayLabel(days)))
                    return TaskPatchResponse(task: tasks[index], changeId: change, calendar: nil)
                case .stopRepeat:
                    log.append("PATCH \(id) repeat=false")
                    let change = record("\(old.displayTitle) repeats again.")
                    tasks.remove(at: index)
                    return TaskPatchResponse(task: nil, changeId: change, calendar: nil)
                }
            },
            deleteTask: { [self] id in
                log.append("DELETE \(id)")
                let title = (tasks + backlog).first { $0.id == id }?.displayTitle ?? "the task"
                let change = record("Put back \(title).")
                tasks.removeAll { $0.id == id }
                backlog.removeAll { $0.id == id }
                return TaskDeleteResponse(changeId: change)
            },
            undoChange: { [self] id in
                log.append("undo \(id)")
                guard let before = changes[id] else { throw APIError.rejected("Fake backend: nothing to undo.") }
                tasks = before.tasks
                backlog = before.backlog
                changes = [:]
                return TaskUndoResponse(said: before.said, task: nil, calendar: nil)
            })
    }
}

struct UITestTasksHarness: View {
    // One backend and one state for the whole run, however often the root view is rebuilt
    private static let shared = FakeTasksBackend()
    private static let sharedState = shared.makeState()
    // Nothing scheduled, read locally
    private static let schedule = ScheduleStore(fetch: { CalendarWeek(events: [], unreadable: []) })

    @ObservedObject private var backend = UITestTasksHarness.shared
    private let state = UITestTasksHarness.sharedState

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                TodayView()
                    .toolbar(.hidden, for: .navigationBar)
            }
            .environmentObject(state)
            .environmentObject(UITestTasksHarness.schedule)
            Text(backend.log.joined(separator: "\n"))
                .font(.system(size: 8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                .accessibilityIdentifier("fake.log")
                .accessibilityLabel(backend.log.joined(separator: "\n"))
            Text(backend.announced.joined(separator: "\n"))
                .font(.system(size: 8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                .accessibilityIdentifier("fake.announce")
                .accessibilityLabel(backend.announced.joined(separator: "\n"))
        }
        .background(Theme.background)
    }
}
#endif
