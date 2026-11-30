#if DEBUG
import SwiftUI
import Combine

// Debug builds only. Launched with `-NovaUITestTasks`, the app shows the Tasks tab on a
// local fake: no network, no login, no real host. NovaUITests drives it. Fake data only.
@MainActor
final class FakeTasksBackend: ObservableObject {
    // One line per write the tab sent, shown in the tiny "fake.log" label for the UI test
    @Published private(set) var log: [String] = []
    private var tasks: [NovaTask]
    private var backlog: [NovaTask] = []
    private let day = "2026-11-29"

    init() {
        // The owner's real Today shape, with fake titles: a one time task, then seven track
        // rows (links on three, a repeat badge on each), then Journal. Backlog has one task.
        func task(_ id: Int, _ title: String, track: String? = nil, link: TaskLink? = nil,
                  label: String = "Daily", daily: Bool = false) -> NovaTask {
            let daily = daily || track != nil
            return NovaTask(id: id, title: title, shortTitle: nil, notes: nil, daily: daily,
                     status: "pending", mustDo: false, scheduledFor: nil, dueDate: nil,
                     overdue: false, hasBlock: false, source: nil,
                     weekdays: nil, repeatLabel: daily ? label : nil,
                     track: track.map { TaskTrack(id: id, name: $0.capitalized, kind: $0) }, link: link)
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
    }

    private func overview() -> TasksOverview {
        TasksOverview(today: day, days: [TaskDayGroup(date: day, label: "Today", tasks: tasks)], backlog: backlog)
    }

    func makeState() -> TasksTabState {
        TasksTabState(
            fetchOverview: { [self] in overview() },
            applyAction: { [self] action in
                log.append("\(action.kind.rawValue) \(action.taskID)")
                return TaskActionResponse(task: tasks.first { $0.id == action.taskID } ?? tasks[0], changeId: nil)
            },
            backlogTask: { [self] id in
                log.append("backlog \(id)")
                return tasks.first { $0.id == id } ?? tasks[0]
            },
            patchTask: { [self] id, patch in
                guard case .title(let title) = patch, let index = tasks.firstIndex(where: { $0.id == id }) else {
                    return TaskPatchResponse(task: nil, changeId: nil, calendar: nil)
                }
                log.append("PATCH \(id) title=\(title.trimmingCharacters(in: .whitespacesAndNewlines))")
                let old = tasks[index]
                tasks[index] = NovaTask(id: old.id, title: title, shortTitle: nil, notes: nil, daily: old.daily,
                                        status: old.status, mustDo: false, scheduledFor: nil, dueDate: nil,
                                        overdue: false, hasBlock: false, source: nil,
                                        weekdays: old.weekdays, repeatLabel: old.repeatLabel, track: old.track, link: old.link)
                return TaskPatchResponse(task: tasks[index], changeId: nil, calendar: nil)
            },
            deleteTask: { [self] id in
                log.append("DELETE \(id)")
                return TaskDeleteResponse(changeId: nil)
            },
            undoChange: { _ in throw APIError.rejected("Fake backend: nothing to undo.") })
    }
}

struct UITestTasksHarness: View {
    // One backend and one state for the whole run, however often the root view is rebuilt
    private static let shared = FakeTasksBackend()
    private static let sharedState = shared.makeState()

    @ObservedObject private var backend = UITestTasksHarness.shared
    private let state = UITestTasksHarness.sharedState

    var body: some View {
        VStack(spacing: 0) {
            TasksTabView(state: state)
            Text(backend.log.joined(separator: "\n"))
                .font(.system(size: 8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                .accessibilityIdentifier("fake.log")
                .accessibilityLabel(backend.log.joined(separator: "\n"))
        }
        .background(Theme.background)
    }
}
#endif
