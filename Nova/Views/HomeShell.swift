import SwiftUI

// Where every pushed screen can be reached from. One NavigationStack holds Menu, Today and every
// screen under them, so the edge swipe follows the finger on all of them.
enum ShellRoute: Hashable {
    case menu, today, calendar, system, approvals, memory, lists, reminders, sessions, settings, history
    // One day of the conversation log, by DaySection.key
    case day(Double)
}

// The root after login. No tabs: a glass header (Today, the Talk and Chat switch, Menu) over two
// screens that are both always mounted and crossfade, so Chat keeps its scroll position and its
// draft across any number of switches. Everything else is pushed on the one stack.
//
// HomeShell also owns what used to belong to the tab view: it shows PushRouter's sheet and keeps
// its handshake (tabAppeared and tabGone), so a tapped push or nova:// link waits until this view
// is on screen. nova://sessions opens Menu, then Sessions.
//
// It owns the ChatService (Talk Mode uses the same one) and the in memory stores Menu and Today
// read. They live as long as this view does, and it is gone on logout or a 401, so every cache
// is dropped then.
struct HomeShell: View {
    enum Mode: Hashable { case talk, chat }

    // Whether the app opens on Talk or on Chat. Settings gets its toggle in piece 4; the key is
    // the same one it will bind.
    static let talkOpensFirstKey = "talkOpensFirst"

    @ObservedObject private var push = PushRouter.shared
    @ObservedObject private var sessions = SessionRouter.shared

    @StateObject private var chat = ChatService()
    @StateObject private var tasks = TasksTabState()
    @StateObject private var schedule = ScheduleStore()
    @StateObject private var menu = MenuStore()

    @State private var mode: Mode
    @State private var path: [ShellRoute]
    @State private var talking = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        var mode: Mode = AppStorage(wrappedValue: true, Self.talkOpensFirstKey).wrappedValue ? .talk : .chat
        var path: [ShellRoute] = []
        #if DEBUG
        if let screen = DebugLaunch.startScreen {
            (mode, path) = Self.debugStart(screen, fallback: mode)
        }
        #endif
        _mode = State(initialValue: mode)
        _path = State(initialValue: path)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background.ignoresSafeArea()

                TalkHome(isVisible: mode == .talk && !covered, isBusy: chat.isResponding) { talking = true }
                    .opacity(mode == .talk ? 1 : 0)
                    .animation(fade(reveals: mode == .talk, delayed: Theme.Motion.talkReveal), value: mode)
                    .allowsHitTesting(mode == .talk)
                    .accessibilityHidden(mode != .talk)

                ChatView(service: chat, isVisible: mode == .chat && !covered)
                    .opacity(mode == .chat ? 1 : 0)
                    .animation(fade(reveals: mode == .chat, delayed: Theme.Motion.chatReveal), value: mode)
                    .allowsHitTesting(mode == .chat)
                    .accessibilityHidden(mode != .chat)
            }
            .novaHeaderBar { header }
            .toolbar(.hidden, for: .navigationBar)
            .background(NavigationSwipeBackHook())
            .navigationDestination(for: ShellRoute.self) { route in
                destination(route)
                    .toolbar(.hidden, for: .navigationBar)
                    .background(NavigationSwipeBackHook())
            }
        }
        .environmentObject(chat)
        .environmentObject(tasks)
        .environmentObject(schedule)
        .environmentObject(menu)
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
        // Talk Mode, as the waveform button in Chat used to open it
        .fullScreenCover(isPresented: $talking) {
            TalkView(chat: chat)
        }
        .task { await push.tabAppeared() }
        .onDisappear { push.tabGone() }
        // nova://sessions. Checked on appear too, for a link that arrived before the login did.
        .onAppear { showListIfAsked() }
        .onChange(of: sessions.wantsList) { showListIfAsked() }
        #if DEBUG
        .task(id: path) { await reportSwipeIfAsked() }
        #endif
    }

    // MARK: Header

    // Today, the switch and Menu, floating on glass. Content scrolls under it and fades out.
    private var header: some View {
        NovaGlassGroup {
            HStack(spacing: Theme.Space.gap) {
                RoundIconButton(.today, accessibilityLabel: "Today", style: .glass) { show(.today) }
                Spacer(minLength: 0)
                GlassSwitch([Mode.talk, .chat], selection: $mode) { $0 == .talk ? "Talk" : "Chat" }
                Spacer(minLength: 0)
                RoundIconButton(.menu, accessibilityLabel: "Menu", style: .glass) { show(.menu) }
            }
        }
    }

    // The side coming in waits a beat so the other can leave first; Reduce Motion is a plain
    // crossfade with no wait. Every change is state driven, so a second tap mid fade retargets.
    private func fade(reveals: Bool, delayed: Animation) -> Animation {
        if reduceMotion { return Theme.Motion.crossfade }
        return reveals ? delayed : Theme.Motion.contentHide
    }

    // Menu, Today, a pushed screen or Talk Mode is over the home screen. Chat's mic and keyboard
    // are put away then, the draft stays, and Talk's bar stops its loop.
    private var covered: Bool { !path.isEmpty || talking }

    private func show(_ route: ShellRoute) {
        // A keyboard left open in Chat would sit over the screen being pushed
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
        path.append(route)
    }

    // MARK: Destinations

    @ViewBuilder
    private func destination(_ route: ShellRoute) -> some View {
        switch route {
        case .menu:      MenuView()
        case .today:     TodayView()
        case .calendar:  CalendarView()
        case .system:    SystemView()
        case .approvals: ApprovalsView()
        case .memory:    MemoriesView()
        case .lists:     ListsView()
        case .reminders: RemindersView()
        case .sessions:  SessionsListView()
        case .settings:  SettingsView()
        case .history:   HistoryView()
        case .day(let key): DayLogView(key: key)
        }
    }

    // nova://sessions opens Menu, then Sessions, in place of selecting a tab
    private func showListIfAsked() {
        guard sessions.wantsList else { return }
        path = [.menu, .sessions]
        sessions.wantsList = false
    }

    // MARK: Debug

    #if DEBUG
    private static func debugStart(_ screen: String, fallback: Mode) -> (Mode, [ShellRoute]) {
        switch screen {
        case "talk":      return (.talk, [])
        case "chat":      return (.chat, [])
        case "menu":      return (fallback, [.menu])
        case "today":     return (fallback, [.today])
        case "calendar":  return (fallback, [.today, .calendar])
        case "approvals": return (fallback, [.menu, .approvals])
        case "memory":    return (fallback, [.menu, .memory])
        case "lists":     return (fallback, [.menu, .lists])
        case "reminders": return (fallback, [.menu, .reminders])
        case "sessions":  return (fallback, [.menu, .sessions])
        case "settings":  return (fallback, [.menu, .settings])
        case "history":   return (fallback, [.menu, .history])
        default:          return (fallback, [])
        }
    }

    // -novaReportSwipe: a second after each screen settles, say whether the edge swipe would begin
    private func reportSwipeIfAsked() async {
        guard DebugLaunch.reportsSwipe else { return }
        try? await Task.sleep(for: .seconds(1))
        NSLog("[NovaSwipe] path=\(path.count) \(NavigationSwipeBack.report())")
    }
    #endif
}
