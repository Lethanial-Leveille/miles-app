import SwiftUI

// More2: the Chats section (the conversation log, one row per day) and the Nova section. Every
// row pushes an existing screen on the shell's one stack. There is no New chat: the backend has
// no chat threads yet, so it is hidden rather than invented.
struct MenuView: View {
    @EnvironmentObject private var menu: MenuStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    SectionLabel("Chats")
                    chats

                    // Always there, whatever state the days are in
                    CardGroup {
                        row("Search all messages", "Every message, with search", .history)
                    }

                    SectionLabel("Nova")
                        .padding(.top, Theme.Space.gap)
                    CardGroup {
                        row("Approvals", menu.approvalsDetail, .approvals, failed: menu.failedApprovals)
                        row("Memory", "What Nova knows about you", .memory)
                        row("Lists", menu.listsDetail, .lists, failed: menu.failedLists)
                        row("Reminders", "Reminders and timers", .reminders)
                        row("Sessions", menu.sessionsDetail, .sessions)
                        row("Settings", "Voice, notifications, connections", .settings)
                    }
                    .animation(Theme.Motion.standard, value: menu.approvalsDetail)
                    .animation(Theme.Motion.standard, value: menu.listsDetail)
                    .animation(Theme.Motion.standard, value: menu.sessionsDetail)
                    .id("end")
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await menu.loadAll() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Menu", padded: false) }
            #if DEBUG
            .task {
                guard DebugLaunch.scrollsToEnd else { return }
                try? await Task.sleep(for: .seconds(1.5))
                proxy.scrollTo("end", anchor: .bottom)
            }
            #endif
            }
        }
        .task { await menu.loadAll() }
    }

    private func row(_ title: String, _ detail: String, _ route: ShellRoute, failed: Bool = false) -> some View {
        NavigationLink(value: route) {
            MenuRowLabel(title: title, detail: detail, detailFailed: failed)
        }
        .buttonStyle(MenuRowStyle())
    }

    // MARK: Chats

    // First load, loaded, empty and failed, each in its own words. A failed refresh over days
    // already shown keeps them and adds one quiet line.
    @ViewBuilder
    private var chats: some View {
        let history = menu.history
        if history.isFirstLoad {
            CardGroup {
                ForEach(0..<Theme.Rows.placeholderRows, id: \.self) { _ in PlaceholderMenuRow() }
            }
        } else if let failure = history.failure {
            SectionFailure(message: "Could not load your chats. \(failure)") {
                Task { await menu.retryHistory() }
            }
        } else {
            let sections = DaySection.group(history.value ?? [])
            if sections.isEmpty {
                Text("No conversations yet. Say something to Nova and it will show here.")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .padding(.vertical, Theme.Space.gap)
            } else {
                CardGroup {
                    ForEach(sections) { section in
                        NavigationLink(value: ShellRoute.day(section.key)) {
                            MenuRowLabel(title: section.menuTitle, detail: caption(section))
                        }
                        .buttonStyle(MenuRowStyle())
                        .transition(.opacity)
                    }
                    if menu.hasMoreHistory {
                        Button {
                            Task { await menu.loadMoreHistory() }
                        } label: {
                            MenuRowLabel(title: menu.isLoadingMore ? "Loading" : "Earlier days",
                                         showsChevron: false)
                        }
                        .buttonStyle(MenuRowStyle())
                    }
                }
                .animation(Theme.Motion.standard, value: sections.count)
            }
            if history.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
        }
    }

    // "12 messages, last at 6:13 PM"
    private func caption(_ section: DaySection) -> String {
        let count = section.messages.count
        let noun = count == 1 ? "message" : "messages"
        guard let last = section.messages.compactMap(\.date).max() else { return "\(count) \(noun)" }
        return "\(count) \(noun), last at \(last.formatted(date: .omitted, time: .shortened))"
    }
}
