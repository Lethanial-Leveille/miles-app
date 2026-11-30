import Combine
import SwiftUI

// Where a session push, a nova:// link, or a Shortcut lands. Built like ApprovalRouter: one shared
// object the app delegate and onOpenURL can drive from outside SwiftUI, and that HomeShell
// watches. It holds the request until the home shell is on screen, so a cold launch from a push,
// with the login still to come, opens the session once he is in.
@MainActor
final class SessionRouter: ObservableObject {
    static let shared = SessionRouter()

    // Set by nova://sessions; HomeShell opens Menu, then Sessions, and clears it
    @Published var wantsList = false
    // Bumped whenever a session changes, so an open list reloads
    @Published var revision = 0

    func open(sessionID: Int) {
        // PushRouter holds it until the home shell is up and shows one sheet at a time, so a
        // session tap takes the place of an approvals one
        PushRouter.shared.deliver(.session(id: sessionID))
    }

    func openList() {
        PushRouter.shared.deliver(.sessionList)
    }

    // nova://session/12 and nova://sessions. Returns false for anything else.
    @discardableResult
    func handle(url: URL) -> Bool {
        guard url.scheme?.lowercased() == "nova" else { return false }
        // In nova://session/12 the word after the slashes is the host, and 12 is the path
        let host = url.host?.lowercased() ?? ""
        let rest = url.pathComponents.filter { $0 != "/" }
        switch host {
        case "session":
            guard let first = rest.first, let id = Int(first) else { return false }
            open(sessionID: id)
            return true
        case "sessions":
            openList()
            return true
        default:
            return false
        }
    }

    nonisolated func refresh() { Task { @MainActor in self.revision += 1 } }
}

// A session id that can drive sheet(item:)
struct SessionLink: Identifiable, Equatable {
    let id: Int
}

// Sessions the Pi started with a purpose, open ones first. Each can be opened, or closed from
// here, which writes its summary. Each filter is its own read with the four states of contract
// 7.5, and the last result of each is kept in the shell's in memory cache.
struct SessionsListView: View {
    @ObservedObject private var router = SessionRouter.shared
    @EnvironmentObject private var cache: ScreenCache

    enum Filter: String, CaseIterable, Identifiable {
        case open, closed, missed, all
        var id: String { rawValue }

        var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

        // In its own words when nothing matches
        var empty: String {
            switch self {
            case .open:   return "Nothing open. Start tonight's review with the plus button."
            case .closed: return "No closed sessions yet."
            case .missed: return "No missed sessions."
            case .all:    return "No sessions yet."
            }
        }
    }

    @State private var filter: Filter = .open
    @State private var message: String?
    @State private var closing: Set<Int> = []
    @State private var isStarting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func key(_ filter: Filter) -> String { "sessions.\(filter.rawValue)" }
    private var fetched: Fetched<[Session]> { cache.fetched(key(filter), as: [Session].self) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    ChoiceChips(options: Filter.allCases, selection: $filter, title: \.title,
                                identifierPrefix: "sessions.filter")
                        .padding(.top, Theme.Space.gap / 2)
                    if let message {
                        Button { self.message = nil } label: {
                            NoticeLine(text: message)
                                .frame(minHeight: Theme.Size.minTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Dismisses this message")
                    }
                    SectionBody(fetched: fetched, failureMessage: "Could not load your sessions.",
                                retry: { Task { await retry() } }) { sessions in
                        if sessions.isEmpty {
                            EmptyLine(text: filter.empty)
                        } else {
                            ForEach(sessions) { session in
                                sessionCard(session)
                                    .transition(.opacity)
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
                .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.standard,
                           value: fetched.value?.map(\.id))
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar {
                ScreenHeader(title: "Sessions", padded: false) {
                    // Starts tonight's review by hand. The Pi hands back today's if one exists already.
                    RoundIconButton("plus", accessibilityLabel: "Start the nightly review", style: .glass) {
                        Task { await startNightlyReview() }
                    }
                    .disabled(isStarting)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: TaskKey(filter: filter, revision: router.revision)) { await load() }
    }

    private struct TaskKey: Equatable {
        let filter: Filter
        let revision: Int
    }

    private func sessionCard(_ session: Session) -> some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink(value: ShellRoute.session(session.id)) {
                    row(session)
                }
                .buttonStyle(MenuRowStyle())
                .accessibilityIdentifier("session.row.\(session.id)")

                if session.isOpen {
                    PillButton(closing.contains(session.id) ? "Closing" : "Close", kind: .secondary) {
                        Task { await close(session) }
                    }
                    .disabled(closing.contains(session.id))
                    .padding(.horizontal, Theme.Space.cardPadding)
                    .padding(.bottom, Theme.Space.cardPadding)
                    .accessibilityIdentifier("session.closeRow.\(session.id)")
                }
            }
        }
    }

    private func row(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.typeTitle)
                .textCase(.uppercase)
                .novaLabel()
                .foregroundStyle(Theme.textMuted)
            Text(session.title ?? session.purpose)
                .novaText(Theme.TypeSize.body)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
            if session.title != nil {
                Text(session.purpose)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.leading)
            }
            Text("\(whenText(session)), \(session.status)")
                .novaCaption()
                .foregroundStyle(session.isOpen ? Theme.accent : Theme.textMuted)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.cardPadding)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // A nightly review is about a day, so it shows that day; other types show when they began
    private func whenText(_ session: Session) -> String {
        if let day = session.forDay { return SessionTime.dayText(day) }
        if let created = session.created { return SessionTime.momentText(created) }
        return ""
    }

    // MARK: Data

    private func load() async {
        let shown = filter
        await cache.load(key(shown), as: [Session].self) {
            try await APIService.fetchSessions(status: shown.rawValue)
        }
    }

    private func retry() async {
        let shown = filter
        await cache.retry(key(shown), as: [Session].self) {
            try await APIService.fetchSessions(status: shown.rawValue)
        }
    }

    private func close(_ session: Session) async {
        closing.insert(session.id)
        defer { closing.remove(session.id) }
        do {
            let closed = try await APIService.closeSession(id: session.id)
            let summary = closed.summary ?? ""
            message = summary.isEmpty ? "Closed." : "Closed. \(summary)"
        } catch {
            message = "Could not close it. \(error.localizedDescription)"
        }
        await load()
    }

    private func startNightlyReview() async {
        isStarting = true
        defer { isStarting = false }
        do {
            let detail = try await APIService.startSession(type: "nightly_review")
            await load()
            router.open(sessionID: detail.session.id)
        } catch {
            message = "Could not start the review. \(error.localizedDescription)"
        }
    }
}
