import Foundation
import Combine

@MainActor
final class TasksTabState: ObservableObject {
    @Published private(set) var overview: TasksOverview?
    @Published private(set) var isLoading = true
    @Published private(set) var loadError: String?
    @Published private(set) var busy: Set<Int> = []

    @Published private var errorMessage: String?
    @Published private var dayChanged = false
    private var loadSequence = 0

    private let fetchOverview: () async throws -> TasksOverview
    private let applyAction: (TaskRowAction) async throws -> NovaTask
    private let backlogTask: (Int) async throws -> NovaTask

    init(fetchOverview: @escaping () async throws -> TasksOverview = { try await APIService.fetchTasksOverview() },
         applyAction: @escaping (TaskRowAction) async throws -> NovaTask = APIService.applyTaskAction,
         backlogTask: @escaping (Int) async throws -> NovaTask = APIService.backlogTask(id:)) {
        self.fetchOverview = fetchOverview
        self.applyAction = applyAction
        self.backlogTask = backlogTask
    }

    var message: String? {
        if dayChanged {
            return [APIError.dayChanged.localizedDescription, errorMessage]
                .compactMap { $0 }.joined(separator: "\n")
        }
        return errorMessage
    }

    func dismissMessage() {
        dayChanged = false
        errorMessage = nil
    }

    func load() async {
        // A delayed response from an earlier refresh cannot replace the current snapshot.
        loadSequence += 1
        let mine = loadSequence
        do {
            let fresh = try await fetchOverview()
            guard mine == loadSequence else { return }
            overview = fresh
            loadError = nil
            if dayChanged { errorMessage = nil }
        } catch {
            guard mine == loadSequence else { return }
            if overview == nil {
                loadError = error.localizedDescription
            } else {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }

    func toggle(_ action: TaskRowAction, onComplete: () -> Void = {}) async {
        guard busy.insert(action.taskID).inserted else { return }
        defer { busy.remove(action.taskID) }
        dismissMessage()
        do {
            _ = try await applyAction(action)
            if action.kind == .complete { onComplete() }
        } catch APIError.dayChanged {
            dayChanged = true
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        // Read after either result. A refreshed day is for a new tap only.
        await load()
    }

    func moveToBacklog(id: Int) async {
        guard busy.insert(id).inserted else { return }
        defer { busy.remove(id) }
        dismissMessage()
        do {
            _ = try await backlogTask(id)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }
}
