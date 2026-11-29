import Combine
import Foundation

// In memory results for Menu and Today. HomeShell owns them, so they live exactly as long as
// the signed in shell does: a logout or a 401 returns to the login screen, the shell goes, and
// every cache goes with it. Nothing here is written to disk, so a student's name never lands in
// a file. A screen shows the last result at once and refreshes quietly; the shaped placeholders
// are only for the first load of a launch.

// One read and everything a section needs to say about it: the value so far, why it could not
// be had, or that a refresh failed over a value it already shows.
struct Fetched<Value> {
    var value: Value?
    // Set only while there is no value to show: the section's failed state, with Try again
    var failure: String?
    // A refresh failed but the value on screen is still the last good one
    var refreshFailed = false

    // Nothing yet, and nothing has gone wrong yet: the shaped placeholder
    var isFirstLoad: Bool { value == nil && failure == nil }

    mutating func succeed(_ value: Value) {
        self.value = value
        failure = nil
        refreshFailed = false
    }

    mutating func fail(_ error: Error) {
        if value == nil {
            failure = error.localizedDescription
        } else {
            refreshFailed = true
        }
    }

    // Try again: back to the placeholder until the next answer
    mutating func restart() {
        if value == nil { failure = nil }
    }
}

// GET /calendar/events for Today. The route starts at the start of today, so the strip shows
// today and the next six days.
@MainActor
final class ScheduleStore: ObservableObject {
    static let days = 7

    @Published private(set) var week = Fetched<CalendarWeek>()
    private var generation = 0

    func retry() async {
        week.restart()
        await load()
    }

    func load() async {
        generation += 1
        let mine = generation
        do {
            let fresh = try await APIService.fetchCalendar(days: Self.days)
            guard mine == generation else { return }
            week.succeed(fresh)
        } catch {
            guard mine == generation else { return }
            week.fail(error)
        }
    }
}

// What Menu shows: the days of conversation, and a line under Approvals, Lists and Sessions.
@MainActor
final class MenuStore: ObservableObject {
    // Newest first, like the log
    @Published private(set) var history = Fetched<[Message]>()
    @Published private(set) var hasMoreHistory = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var approvals = Fetched<Int>()
    @Published private(set) var lists = Fetched<ListsSummary>()
    @Published private(set) var sessions = Fetched<[Session]>()

    struct ListsSummary {
        let lists: Int
        let left: Int
    }

    // Matches the server's default, so a short page reliably means the end
    private let pageSize = 50
    private var generations: [String: Int] = [:]

    func loadAll() async {
        async let h: Void = loadHistory()
        async let a: Void = loadApprovals()
        async let l: Void = loadLists()
        async let s: Void = loadSessions()
        _ = await (h, a, l, s)
    }

    func retryHistory() async {
        history.restart()
        await loadHistory()
    }

    private func begin(_ key: String) -> Int {
        let next = (generations[key] ?? 0) + 1
        generations[key] = next
        return next
    }

    private func isCurrent(_ key: String, _ mine: Int) -> Bool { generations[key] == mine }

    func loadHistory() async {
        let mine = begin("history")
        do {
            let batch = try await APIService.fetchHistory(limit: pageSize, offset: 0)
            guard isCurrent("history", mine) else { return }
            // Each page arrives oldest first; the log reads newest first
            history.succeed(Array(batch.reversed()))
            hasMoreHistory = batch.count == pageSize
        } catch {
            guard isCurrent("history", mine) else { return }
            history.fail(error)
        }
    }

    // The next, older page. The server counts offset back from the newest message, so
    // everything already here is exactly what to skip.
    func loadMoreHistory() async {
        guard !isLoadingMore, hasMoreHistory, let have = history.value else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let batch = try await APIService.fetchHistory(limit: pageSize, offset: have.count)
            history.succeed(have + batch.reversed())
            hasMoreHistory = batch.count == pageSize
        } catch {
            // The days already shown stay; the row stays to be tapped again
            history.refreshFailed = true
        }
    }

    func loadApprovals() async {
        let mine = begin("approvals")
        do {
            let waiting = try await APIService.fetchApprovals().filter(\.isPending).count
            guard isCurrent("approvals", mine) else { return }
            approvals.succeed(waiting)
        } catch {
            guard isCurrent("approvals", mine) else { return }
            approvals.fail(error)
        }
    }

    func loadLists() async {
        let mine = begin("lists")
        do {
            let all = try await APIService.fetchLists()
            guard isCurrent("lists", mine) else { return }
            lists.succeed(ListsSummary(lists: all.count, left: all.reduce(0) { $0 + $1.unchecked }))
        } catch {
            guard isCurrent("lists", mine) else { return }
            lists.fail(error)
        }
    }

    func loadSessions() async {
        let mine = begin("sessions")
        do {
            let open = try await APIService.fetchSessions(status: "open")
            guard isCurrent("sessions", mine) else { return }
            sessions.succeed(open)
        } catch {
            guard isCurrent("sessions", mine) else { return }
            sessions.fail(error)
        }
    }

    // MARK: Lines under the Menu rows

    var approvalsDetail: String {
        if approvals.failure != nil || approvals.refreshFailed { return "Could not check" }
        switch approvals.value {
        case nil:      return "Requests waiting on you"
        case 0?:       return "Nothing waiting"
        case let n?:   return "\(n) waiting"
        }
    }

    var listsDetail: String {
        if lists.failure != nil || lists.refreshFailed { return "Could not check" }
        guard let summary = lists.value else { return "Grocery and every other list" }
        let listWord = summary.lists == 1 ? "list" : "lists"
        let itemWord = summary.left == 1 ? "item" : "items"
        return "\(summary.lists) \(listWord), \(summary.left) \(itemWord) to get"
    }

    // The nightly review's time is only known when one is open now: its own start time
    var sessionsDetail: String {
        let review = sessions.value?.first { $0.type == "nightly_review" && $0.isOpen }
        guard let started = review?.created else { return "Nightly review" }
        return "Nightly review, open since \(started.formatted(date: .omitted, time: .shortened))"
    }

    var failedApprovals: Bool { approvals.failure != nil || approvals.refreshFailed }
    var failedLists: Bool { lists.failure != nil || lists.refreshFailed }
}
