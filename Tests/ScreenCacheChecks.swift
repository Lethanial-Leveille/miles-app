import Foundation

// Standalone checks for the in memory screen cache and the four states of contract 7.5. Compiled
// with Nova/Services/Fetched.swift and Nova/Services/ScreenCache.swift.

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

private struct Down: LocalizedError {
    var errorDescription: String? { "The Pi did not answer." }
}

@MainActor
private func run() async {
    let cache = ScreenCache()

    // First load: nothing yet, nothing wrong yet
    var slot = cache.fetched("lists", as: [String].self)
    expect(slot.isFirstLoad && slot.value == nil && slot.failure == nil, "first load")

    // Loaded
    await cache.load("lists") { ["Grocery"] }
    slot = cache.fetched("lists", as: [String].self)
    expect(slot.value == ["Grocery"] && !slot.isFirstLoad && !slot.refreshFailed, "loaded")

    // A failed refresh keeps the data and says so
    await cache.load("lists", as: [String].self) { throw Down() }
    slot = cache.fetched("lists", as: [String].self)
    expect(slot.value == ["Grocery"] && slot.failure == nil && slot.refreshFailed, "refresh failed")

    // A good answer clears it
    await cache.load("lists") { ["Grocery", "Hardware"] }
    slot = cache.fetched("lists", as: [String].self)
    expect(slot.value?.count == 2 && !slot.refreshFailed, "recovered")

    // Failed with nothing to show: the words, then Try again goes back to the placeholder
    await cache.load("memory", as: [String].self) { throw Down() }
    slot = cache.fetched("memory", as: [String].self)
    expect(slot.value == nil && slot.failure == "The Pi did not answer.", "failed")
    var sawPlaceholder = false
    await cache.retry("memory", as: [String].self) {
        sawPlaceholder = cache.fetched("memory", as: [String].self).isFirstLoad
        return ["Alex prefers evenings"]
    }
    expect(sawPlaceholder, "Try again shows the placeholder again")
    slot = cache.fetched("memory", as: [String].self)
    expect(slot.value == ["Alex prefers evenings"] && slot.failure == nil, "retried")

    // An edit made at once changes the slot's value only
    cache.update("lists", as: [String].self) { $0.removeAll { $0 == "Grocery" } }
    expect(cache.fetched("lists", as: [String].self).value == ["Hardware"], "edit")
    cache.update("nothing", as: [String].self) { $0.append("x") }
    expect(cache.fetched("nothing", as: [String].self).isFirstLoad, "an edit of an empty slot does nothing")

    // An older read in flight cannot bring back a row that an edit just removed
    cache.update("lists", as: [String].self) { $0 = ["Grocery", "Hardware"] }
    async let stale: Void = cache.load("lists", as: [String].self) {
        try await Task.sleep(for: .milliseconds(200))
        return ["Grocery", "Hardware"]
    }
    try? await Task.sleep(for: .milliseconds(30))
    cache.update("lists", as: [String].self) { $0.removeAll { $0 == "Grocery" } }
    await stale
    expect(cache.fetched("lists", as: [String].self).value == ["Hardware"], "a stale read re-added a row")

    // A refresh that failed in the app's own words keeps the value
    cache.noteRefreshFailed("lists", as: [String].self)
    expect(cache.fetched("lists", as: [String].self).refreshFailed, "noted")
    cache.noteRefreshFailed("nothing", as: [String].self)
    expect(cache.fetched("nothing", as: [String].self).isFirstLoad, "nothing to keep, nothing noted")

    // A slow answer that a newer load has passed is never used
    async let slow: Void = cache.load("race", as: Int.self) {
        try await Task.sleep(for: .milliseconds(200))
        return 1
    }
    try? await Task.sleep(for: .milliseconds(30))
    await cache.load("race", as: Int.self) { 2 }
    await slow
    expect(cache.fetched("race", as: Int.self).value == 2, "the newer answer wins")

    // Slots are separate, and forget empties one
    expect(cache.fetched("lists", as: [String].self).value != nil, "other slots untouched")
    cache.forget("lists")
    expect(cache.fetched("lists", as: [String].self).isFirstLoad, "forgotten")

    // A cancelled load is not a failure
    let task = Task { @MainActor in
        await cache.load("cancel", as: Int.self) {
            try await Task.sleep(for: .seconds(5))
            return 1
        }
    }
    try? await Task.sleep(for: .milliseconds(30))
    task.cancel()
    await task.value
    expect(cache.fetched("cancel", as: Int.self).isFirstLoad, "cancel leaves the slot as it was")

    print("ScreenCacheChecks passed")
}

@main
struct ScreenCacheChecks {
    static func main() async {
        await run()
    }
}
