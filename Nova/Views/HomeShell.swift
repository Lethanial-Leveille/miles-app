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
// It owns the ChatService, the TalkSession that talks into it, and the in memory stores Menu and
// Today read. It also owns the one light bar (BarLayer), drawn over both sides: Talk and Chat only
// publish where it goes, and switching moves it between them (continuity rule a). Talk is told
// to leave (rule T8) whenever it stops being the visible, active screen.
//
// The stores They live as long as this view does, and it is gone on logout or a 401, so every cache
// is dropped then.
struct HomeShell: View {
    enum Mode: Hashable { case talk, chat }

    // Whether the app opens on Talk or on Chat. Settings gets its toggle in piece 4; the key is
    // the same one it will bind.
    static let talkOpensFirstKey = "talkOpensFirst"

    @ObservedObject private var push = PushRouter.shared
    @ObservedObject private var sessions = SessionRouter.shared

    @StateObject private var chat: ChatService
    @StateObject private var talk: TalkSession
    @StateObject private var tasks = TasksTabState()
    @StateObject private var schedule = ScheduleStore()
    @StateObject private var menu = MenuStore()

    @State private var mode: Mode
    @State private var path: [ShellRoute]
    // Where the bar is on its trip: 0 in Talk, 1 beside Nova's newest message in Chat
    @State private var barProgress: CGFloat
    // A switch made while the last one was still moving reverses from where things are, with
    // no wait
    @State private var interrupted = false
    @State private var lastSwitch = Date.distantPast

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    // The coordinate space the bar layer and the debug text frames share
    static let space = "home"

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
        _barProgress = State(initialValue: mode == .chat ? 1 : 0)
        // Made once: StateObject keeps the first of each, and Talk must talk into that chat
        let chat = ChatService()
        _chat = StateObject(wrappedValue: chat)
        _talk = StateObject(wrappedValue: TalkSession(chat: chat))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background.ignoresSafeArea()

                TalkHome(session: talk, chat: chat)
                    .opacity(mode == .talk ? 1 : 0)
                    .animation(fade(reveals: mode == .talk, delayed: Theme.Motion.talkReveal,
                                    hide: Theme.Motion.talkHide), value: mode)
                    .allowsHitTesting(mode == .talk)
                    .accessibilityHidden(mode != .talk)

                ChatView(service: chat, isVisible: mode == .chat && !covered)
                    .opacity(mode == .chat ? 1 : 0)
                    .animation(fade(reveals: mode == .chat, delayed: Theme.Motion.chatReveal,
                                    hide: Theme.Motion.chatHide), value: mode)
                    .allowsHitTesting(mode == .chat)
                    .accessibilityHidden(mode != .chat)
            }
            .coordinateSpace(name: Self.space)
            .overlayPreferenceValue(BarSlotKey.self) { slots in
                GeometryReader { proxy in
                    barLayer(slots: slots, proxy: proxy)
                }
            }
            #if DEBUG
            .onPreferenceChange(MessageTextFramesKey.self) { frames in
                BarTravelRecorder.shared.chatFrames = frames.chat
                BarTravelRecorder.shared.talkFrames = frames.talk
            }
            #endif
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
        #if DEBUG
        // Outside the stack, so the UI tests can read it with a screen pushed over Home
        .overlay(alignment: .bottomLeading) { FakeTalkProbe(session: talk) }
        #endif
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
        // Talk listens only while it is the visible, active screen (T8)
        .onChange(of: talkIsLive) { _, live in
            if !live { talk.leave() }
        }
        // Nobody touches the screen in a spoken conversation, so it must not lock mid answer
        .onChange(of: talk.phase) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = phase != .ready
        }
        .task { await push.tabAppeared() }
        .onDisappear {
            push.tabGone()
            // Logout or a 401 takes Home away mid turn: the mic and the voice go with it
            talk.leave()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        // nova://sessions. Checked on appear too, for a link that arrived before the login did.
        .onAppear { showListIfAsked() }
        .onChange(of: sessions.wantsList) { showListIfAsked() }
        #if DEBUG
        .task(id: path) { await reportSwipeIfAsked() }
        .task { await driveSwitchIfAsked() }
        .task { await driveTalkIfAsked() }
        #endif
    }

    // MARK: Header

    // Today, the switch and Menu, floating on glass. Content scrolls under it and fades out.
    private var header: some View {
        NovaGlassGroup {
            HStack(spacing: Theme.Space.gap) {
                RoundIconButton(.today, accessibilityLabel: "Today", style: .glass) { show(.today) }
                Spacer(minLength: 0)
                GlassSwitch([Mode.talk, .chat], selection: switchBinding) { $0 == .talk ? "Talk" : "Chat" }
                Spacer(minLength: 0)
                RoundIconButton(.menu, accessibilityLabel: "Menu", style: .glass) { show(.menu) }
            }
        }
    }

    // The side coming in waits a beat so the other can leave first, and each side leaves on the
    // mirror of its arrival, so Chat to Talk is Talk to Chat played backwards. Reduce Motion is a
    // plain crossfade with no wait. A switch mid flight reverses at once from where things are.
    private func fade(reveals: Bool, delayed: Animation, hide: Animation) -> Animation {
        if reduceMotion { return Theme.Motion.crossfade }
        if interrupted { return hide }
        return reveals ? delayed : hide
    }

    // The switch sets the mode through here, so the bar's trip and the fades start in the same
    // update
    private var switchBinding: Binding<Mode> {
        Binding(get: { mode }, set: { switchTo($0) })
    }

    private func switchTo(_ new: Mode) {
        guard new != mode else { return }
        let now = Date()
        interrupted = now.timeIntervalSince(lastSwitch) < Theme.Motion.switchSettles
        lastSwitch = now
        mode = new
        let toChat = new == .chat
        #if DEBUG
        BarTravelRecorder.shared.begin(toChat: toChat)
        #endif
        let animation: Animation
        if reduceMotion {
            animation = Theme.Motion.crossfade
        } else if interrupted || toChat {
            animation = Theme.Motion.bar
        } else {
            animation = Theme.Motion.barReturn
        }
        withAnimation(animation) { barProgress = toChat ? 1 : 0 }
    }

    // Menu, Today, a pushed screen or a sheet from a push is over the home screen. Chat's mic
    // and keyboard are put away then, the draft stays, and the bar stops its loop.
    private var covered: Bool { !path.isEmpty || push.presented != nil }

    // Talk may hold the mic only while it shows, nothing covers it and the app is in front.
    // Inactive is not leaving: the mic permission alert, Control Center and the notification
    // pull down all make the scene inactive for a moment, and the first tap must survive the
    // permission alert it raises. Locking and backgrounding both reach .background.
    private var talkIsLive: Bool { mode == .talk && !covered && scenePhase != .background }

    // MARK: The bar

    private func barLayer(slots: [BarSlot: Anchor<CGRect>], proxy: GeometryProxy) -> some View {
        let talkFrame = slots[.talk].map { proxy[$0] }
        var markerFrame = slots[.marker].map { proxy[$0] }
        // The newest message's row can be unloaded far up a long thread; the bar then rests at
        // the bottom edge of the thread, in the mark column
        if markerFrame == nil, let thread = slots[.thread].map({ proxy[$0] }) {
            markerFrame = CGRect(x: thread.minX + Theme.Chat.sideInset,
                                 y: thread.maxY - Theme.Glass.edgeFade - Theme.Bar.markerHeight,
                                 width: Theme.Bar.markerWidth, height: Theme.Bar.markerHeight)
        }
        // A marker scrolled out of the visible thread rests at the thread's edge instead
        if let marker = markerFrame, let thread = slots[.thread].map({ proxy[$0] }) {
            let inset = Theme.Glass.edgeFade
            let top = thread.minY + inset
            let bottom = thread.maxY - inset - marker.height
            if bottom > top {
                markerFrame = CGRect(x: marker.minX, y: min(max(marker.minY, top), bottom),
                                     width: marker.width, height: marker.height)
            }
        }
        var layer = BarLayer(progress: barProgress, talkFrame: talkFrame, markerFrame: markerFrame,
                             talkState: LightBarState.forTalk(talk.phase), isPaused: covered,
                             level: { [talk] in talk.level })
        #if DEBUG
        layer.recorder = BarTravelRecorder.shared
        #endif
        return layer
    }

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

    // -novaDriveSwitch: switches on a timer for the screen recordings, both ways, then once
    // interrupted mid flight, so every video shows the same moves
    private func driveSwitchIfAsked() async {
        guard ProcessInfo.processInfo.arguments.contains("-novaDriveSwitch") else { return }
        let steps: [(Double, Mode)] = [(2, .chat), (2, .talk), (2, .chat), (0.3, .talk), (2, .chat), (0.25, .talk)]
        for (wait, target) in steps {
            try? await Task.sleep(for: .seconds(wait))
            switchTo(target)
        }
    }

    // -novaDriveTalk: taps Talk through a whole turn on a timer for the recordings: listen at
    // 1.5 s, send at 4 s (Thinking, then Speaking when the fixture answers)
    private func driveTalkIfAsked() async {
        guard ProcessInfo.processInfo.arguments.contains("-novaDriveTalk") else { return }
        try? await Task.sleep(for: .seconds(1.5))
        talk.tap()
        try? await Task.sleep(for: .seconds(2.5))
        talk.tap()
    }

    // -novaReportSwipe: a second after each screen settles, say whether the edge swipe would begin
    private func reportSwipeIfAsked() async {
        guard DebugLaunch.reportsSwipe else { return }
        try? await Task.sleep(for: .seconds(1))
        NSLog("[NovaSwipe] path=\(path.count) \(NavigationSwipeBack.report())")
    }
    #endif
}
