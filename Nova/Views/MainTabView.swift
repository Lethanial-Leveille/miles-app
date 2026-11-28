import SwiftUI

struct MainTabView: View {
    @ObservedObject private var push = PushRouter.shared
    @ObservedObject private var sessions = SessionRouter.shared

    enum Tab: Hashable {
        case chat, sessions, tasks, history, settings
    }

    @State private var tab: Tab = .chat

    var body: some View {
        TabView(selection: $tab) {
            ChatView()
                .tabItem {
                    Label("Chat", systemImage: "bubble.left.fill")
                }
                .tag(Tab.chat)

            SessionsListView()
                .tabItem {
                    Label("Sessions", systemImage: "moon.stars.fill")
                }
                .tag(Tab.sessions)

            TasksTabView()
                .tabItem {
                    Label("Tasks", systemImage: "checkmark.circle.fill")
                }
                .tag(Tab.tasks)

            HistoryView()
                .tabItem {
                    Label("History", systemImage: "clock.fill")
                }
                .tag(Tab.history)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "slider.horizontal.3")
                }
                .tag(Tab.settings)
        }
        .tint(Theme.accent)
        // A tap on a MILES push, or nova://session/<id>, lands here: the request, the problem in
        // full, or the session. One sheet, held by PushRouter until this view is on screen.
        .sheet(item: push.presentedBinding) { shown in
            switch shown {
            case .approvals:
                ApprovalsView()
            case .error(let title, let detail, let approvalID):
                let note = PushNote(title: title, detail: detail, approvalID: approvalID)
                ErrorDetailView(note: note)
            case .session(let id):
                SessionView(sessionID: id)
            }
        }
        .task { await push.tabAppeared() }
        .onDisappear { push.tabGone() }
        // nova://sessions. Checked on appear too, for a link that arrived before the login did.
        .onAppear { showListIfAsked() }
        .onChange(of: sessions.wantsList) { showListIfAsked() }
    }

    private func showListIfAsked() {
        guard sessions.wantsList else { return }
        tab = .sessions
        sessions.wantsList = false
    }
}
