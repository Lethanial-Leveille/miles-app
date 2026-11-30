import Combine
import Foundation

// The in memory last result of every screen that has no store of its own (Memory, Lists,
// Reminders, Sessions, Diagnostics, the history search). HomeShell owns one, so it lives exactly as
// long as the signed in shell does: a logout or a 401 takes the shell away and every result with
// it. Nothing is written to disk, so a student's name never lands in a file.
//
// A screen asks for its slot by name, shows what is there at once and refreshes quietly. The four
// states of contract 7.5 are the slot's Fetched: first load (nothing yet), loaded, failed with no
// value (Try again), and a failed refresh over a value that stays on screen.
@MainActor
final class ScreenCache: ObservableObject {
    @Published private var slots: [String: Any] = [:]
    // A newer load for the same slot makes an older answer that arrives late go unused
    private var generations: [String: Int] = [:]

    func fetched<Value>(_ key: String, as type: Value.Type = Value.self) -> Fetched<Value> {
        slots[key] as? Fetched<Value> ?? Fetched<Value>()
    }

    // Reads the slot again. A failure keeps what is there and says the refresh failed.
    func load<Value>(_ key: String, as type: Value.Type = Value.self,
                     _ work: () async throws -> Value) async {
        let mine = (generations[key] ?? 0) + 1
        generations[key] = mine
        do {
            let fresh = try await work()
            guard generations[key] == mine else { return }
            var slot = fetched(key, as: Value.self)
            slot.succeed(fresh)
            slots[key] = slot
        } catch is CancellationError {
            return
        } catch {
            guard generations[key] == mine else { return }
            var slot = fetched(key, as: Value.self)
            slot.fail(error)
            slots[key] = slot
        }
    }

    // Try again from a failed slot: back to the placeholder until the next answer
    func retry<Value>(_ key: String, as type: Value.Type = Value.self,
                      _ work: () async throws -> Value) async {
        var slot = fetched(key, as: Value.self)
        slot.restart()
        slots[key] = slot
        await load(key, as: Value.self, work)
    }

    // An edit the screen made at once, such as a row moved or removed, before the Pi has answered
    func update<Value>(_ key: String, as type: Value.Type = Value.self, _ change: (inout Value) -> Void) {
        var slot = fetched(key, as: Value.self)
        guard var value = slot.value else { return }
        change(&value)
        slot.value = value
        slots[key] = slot
        // A read already in flight began before this edit and may still hold the row that was
        // just removed, so its answer is not used. Whoever edits reads again after the Pi answers.
        generations[key] = (generations[key] ?? 0) + 1
    }

    // Marks a refresh as failed with the app's own words, over a value that stays
    func noteRefreshFailed<Value>(_ key: String, as type: Value.Type = Value.self) {
        var slot = fetched(key, as: Value.self)
        guard slot.value != nil else { return }
        slot.refreshFailed = true
        slots[key] = slot
    }

    func forget(_ key: String) {
        slots[key] = nil
        generations[key] = nil
    }
}
