import SwiftUI

// Where every pushed screen can be reached from. One NavigationStack holds Menu, Today and every
// screen under them, so the edge swipe follows the finger on all of them.
enum ShellRoute: Hashable {
    case menu, today, calendar, system, approvals, memory, lists, reminders, sessions, settings, history
    // The reminder drafts waiting on him, checked together (Batch2). Reached from Approvals.
    case reminderReview
    // One day of the conversation log, by DaySection.key
    case day(Double)
    // One session (the nightly review is one), pushed from Sessions
    case session(Int)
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
    // The last result of Memory, Lists, Reminders, Sessions and Diagnostics, in memory only
    @StateObject private var screens = ScreenCache()
    // The one engine every approve, skip and answer goes through, from every screen
    @StateObject private var approvals = ApprovalEngine()

    @State private var mode: Mode
    @State private var path: [ShellRoute]
    // Where the bar is on its trip: 0 in Talk, 1 beside Nova's newest message in Chat
    @State private var barProgress: CGFloat
    // A switch made while the last one was still moving reverses from where things are, with
    // no wait
    @State private var interrupted = false
    @State private var lastSwitch = Date.distantPast
    // The trip under way, so a switch mid flight knows where the bar is and how far it has left
    @State private var trip = BarTrip()
    @State private var chatFade = SideFade(from: 0, to: 0)
    @State private var talkFade = SideFade(from: 1, to: 1)

    // The unlock (piece 5). Home came up from the lock screen: the bar lights in Talk's slot, the
    // enclosure fades and grows around it, and only then do the header, the greeting and the
    // status line arrive. Push routes and nova:// links wait for the end of it.
    @State private var unlock: UnlockLight?
    // The header and both screens are showing (false only before the unlock reaches them)
    @State private var homeShown: Bool
    // The unlock has ended, or there was none; routes may be delivered
    @State private var unlockDone: Bool
    // Chat opens first, but the unlock always lands in Talk's slot: the bar then travels over
    @State private var opensOnChat: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduced(systemReduceMotion) }
    @Environment(\.scenePhase) private var scenePhase

    // The coordinate space the bar layer and the debug text frames share
    static let space = "home"

    // unlocking: Home is taking over from the lock screen and plays the unlock. A launch that is
    // already signed in shows Home at once.
    // Called the moment the unlock's clock starts, for the lock screen's controls to fade then
    private let onUnlockStart: () -> Void

    init(unlocking: Bool = false, onUnlockStart: @escaping () -> Void = {}) {
        self.onUnlockStart = onUnlockStart
        var mode: Mode = AppStorage(wrappedValue: true, Self.talkOpensFirstKey).wrappedValue ? .talk : .chat
        var path: [ShellRoute] = []
        #if DEBUG
        if let screen = DebugLaunch.startScreen {
            (mode, path) = Self.debugStart(screen, fallback: mode)
        }
        #endif
        // The bar wakes where it slept, in Talk's slot; nothing is pushed over it
        _opensOnChat = State(initialValue: unlocking && mode == .chat)
        if unlocking {
            mode = .talk
            path = []
        }
        // Set here, not when the view appears, so the very first frame already draws the
        // enclosure and the sleeping bar exactly as the lock screen left them. Its clock is not
        // running yet: Home's first layout can take a moment, and the unlock starts once Home is
        // really on screen (runUnlockThenTakeRoutes), so none of it is played unseen.
        let reduced = MotionPreference.reduced(UIAccessibility.isReduceMotionEnabled)
        _unlock = State(initialValue: unlocking
                        ? UnlockLight(start: .distantFuture, timeline: Theme.Motion.unlockTimeline(reduced: reduced))
                        : nil)
        #if DEBUG
        if unlocking { UnlockRecorder.shared.stage = "starting" }
        #endif
        _homeShown = State(initialValue: !unlocking)
        _unlockDone = State(initialValue: !unlocking)
        _mode = State(initialValue: mode)
        _path = State(initialValue: path)
        _barProgress = State(initialValue: mode == .chat ? 1 : 0)
        let shown: CGFloat = mode == .chat ? 1 : 0
        _chatFade = State(initialValue: SideFade(from: shown, to: shown))
        _talkFade = State(initialValue: SideFade(from: 1 - shown, to: 1 - shown))
        // Made once: StateObject keeps the first of each, and Talk must talk into that chat
        let chat = ChatService()
        _chat = StateObject(wrappedValue: chat)
        _talk = StateObject(wrappedValue: TalkSession(chat: chat))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background.ignoresSafeArea()

                // Nothing of Home can be seen, read or touched until the enclosure has gone
                TalkHome(session: talk, chat: chat)
                    .opacity(mode == .talk ? 1 : 0)
                    .animation(talkFade.animation(reduceMotion: reduceMotion), value: mode)
                    .opacity(homeShown ? 1 : 0)
                    .allowsHitTesting(mode == .talk && homeShown)
                    .accessibilityHidden(mode != .talk || !homeShown)

                ChatView(service: chat, isVisible: mode == .chat && !covered && scenePhase != .background)
                    .opacity(mode == .chat ? 1 : 0)
                    .animation(chatFade.animation(reduceMotion: reduceMotion), value: mode)
                    .opacity(homeShown ? 1 : 0)
                    .allowsHitTesting(mode == .chat && homeShown)
                    .accessibilityHidden(mode != .chat || !homeShown)
            }
            .coordinateSpace(name: Self.space)
            .overlayPreferenceValue(BarSlotKey.self) { slots in
                GeometryReader { proxy in
                    ZStack(alignment: .topLeading) {
                        // Under the bar, centred on it, while the unlock runs
                        if let unlock, let talk = slots[.talk].map({ proxy[$0] }) {
                            let bar = LightBar.barRect(in: talk)
                            UnlockEnclosure(center: CGPoint(x: bar.midX, y: bar.midY), unlock: unlock)
                        }
                        barLayer(slots: slots, proxy: proxy)
                    }
                }
            }
            #if DEBUG
            .onPreferenceChange(MessageTextFramesKey.self) { frames in
                BarTravelRecorder.shared.chatFrames = frames.chat
                BarTravelRecorder.shared.talkFrames = frames.talk
            }
            #endif
            .novaHeaderBar {
                header
                    .opacity(homeShown ? 1 : 0)
                    .allowsHitTesting(homeShown)
                    .accessibilityHidden(!homeShown)
            }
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
        .environmentObject(screens)
        .environmentObject(approvals)
        .environment(\.approvalNav, ApprovalNav(openApprovals: { show(.approvals) },
                                                openReview: { show(.reminderReview) }))
        .tint(Theme.accent)
        // The only haptic for a decision: success on an Approve that went through, and on a Send
        // all where every draft went
        .sensoryFeedback(.success, trigger: approvals.successTick)
        #if DEBUG
        // Outside the stack, so the UI tests can read it with a screen pushed over Home
        .overlay(alignment: .bottomLeading) { FakeTalkProbe(session: talk) }
        #endif
        // A tap on a MILES push, or nova://session/<id>, lands here: the request, the problem in
        // full, or the session. One sheet, held by PushRouter until this view is on screen.
        .sheet(item: push.presentedBinding) { shown in
            Group {
                switch shown {
                case .approvals:
                    // The sheet closes before the review screen is pushed under it
                    ApprovalsView()
                        .environment(\.approvalNav, ApprovalNav(openApprovals: {},
                                                                openReview: { push.dismiss(); show(.reminderReview) }))
                case .error(let title, let detail, let approvalID):
                    let note = PushNote(title: title, detail: detail, approvalID: approvalID)
                    ErrorDetailView(note: note)
                case .session(let id):
                    SessionView(sessionID: id)
                }
            }
            // This modifier sits outside the environment objects set above, so the sheet is
            // handed the same stores itself; without them Approvals crashed on reading its engine
            .environmentObject(chat)
            .environmentObject(tasks)
            .environmentObject(schedule)
            .environmentObject(menu)
            .environmentObject(screens)
            .environmentObject(approvals)
            .tint(Theme.accent)
            #if DEBUG
            // A sheet hides Home from the UI tests, so the probe rides along
            .overlay(alignment: .bottomLeading) { FakeTalkProbe(session: talk) }
            #endif
        }
        // Talk listens only while it is the visible, active screen (T8)
        .onChange(of: talkIsLive) { _, live in
            if !live { talk.leave() }
        }
        // Nobody touches the screen in a spoken conversation, so it must not lock mid answer
        .onChange(of: talk.phase) { _, phase in
            UIApplication.shared.isIdleTimerDisabled = phase != .ready
        }
        // A held push route or nova:// link is delivered only once Home is fully up: at once on a
        // launch already signed in, after the unlock's last fade otherwise (contract 7.4)
        .task { await runUnlockThenTakeRoutes() }
        #if DEBUG
        .onChange(of: push.presented) { _, shown in
            guard shown != nil else { return }
            UnlockRecorder.shared.routesShown += 1
            if !unlockDone { UnlockRecorder.shared.routesEarly += 1 }
        }
        #endif
        // What is waiting on him is read when the shell comes up, when the app comes back, and
        // when a turn finishes (Nova may have just asked for an approval)
        .task { await approvals.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await approvals.refresh() } }
        }
        .onChange(of: chat.isResponding) { _, responding in
            if !responding { Task { await approvals.refresh() } }
        }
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
        .task { await approvals.decideIfAsked() }
        #endif
    }

    // MARK: Header

    // Today, the switch and Menu, floating on glass. Content scrolls under it and fades out.
    private var header: some View {
        Self.headerRow(selection: switchBinding, today: { show(.today) }, menu: { show(.menu) })
    }

    // The header's row. The lock screen lays out an invisible copy of it, so its Talk area, and
    // so its sleeping bar, sits exactly where Home's will.
    static func headerRow(selection: Binding<Mode>, today: @escaping () -> Void,
                          menu: @escaping () -> Void) -> some View {
        NovaGlassGroup {
            HStack(spacing: Theme.Space.gap) {
                RoundIconButton(.today, accessibilityLabel: "Today", style: .glass, action: today)
                Spacer(minLength: 0)
                GlassSwitch([Mode.talk, .chat], selection: selection) { $0 == .talk ? "Talk" : "Chat" }
                Spacer(minLength: 0)
                RoundIconButton(.menu, accessibilityLabel: "Menu", style: .glass, action: menu)
            }
        }
    }

    // Each side's fade for the switch under way. The side coming in waits a beat so the other
    // can leave first, and each side leaves on the mirror of its arrival, so Chat to Talk is Talk
    // to Chat played backwards. A switch mid flight reverses at once from where things are: the
    // side leaving goes quickly, and the side coming back shows at once only if it is still
    // visible, otherwise it waits as usual, so the bar is never over readable text.
    private func fades(toChat: Bool, at now: Date) -> (chat: SideFade, talk: SideFade) {
        typealias M = Theme.Motion
        let chatNow = chatFade.value(at: now), talkNow = talkFade.value(at: now)
        let readable = Theme.Motion.readableOpacity
        if toChat {
            return (SideFade(from: chatNow, to: 1, start: now,
                             delay: interrupted && chatNow >= readable ? 0 : M.chatRevealDelay,
                             duration: M.chatFadeDuration),
                    SideFade(from: talkNow, to: 0, start: now, delay: 0,
                             duration: interrupted ? M.interruptedHide : M.talkFadeDuration))
        }
        return (SideFade(from: chatNow, to: 0, start: now, delay: 0,
                         duration: interrupted ? M.interruptedHide : M.chatFadeDuration),
                SideFade(from: talkNow, to: 1, start: now,
                         delay: interrupted && talkNow >= readable ? 0 : M.talkRevealDelay,
                         duration: M.talkFadeDuration))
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
        let toChat = new == .chat
        (chatFade, talkFade) = fades(toChat: toChat, at: now)
        mode = new
        #if DEBUG
        BarTravelRecorder.shared.begin(chat: chatFade, talk: talkFade, interrupted: interrupted)
        #endif
        let target: CGFloat = toChat ? 1 : 0
        let animation: Animation
        if reduceMotion {
            animation = Theme.Motion.reducedBar
            trip = BarTrip()
        } else if interrupted {
            // From where the bar is now, for only the distance left (7.7): toward Chat on the
            // travel curve, toward Talk on the return curve after the same short wait, so the
            // bar stays in the mark column while Chat's text fades
            let from = trip.progress(at: now)
            let duration = max(Theme.Motion.barTravelDuration * Double(abs(target - from)), 0.01)
            if toChat {
                animation = Theme.Motion.barRemaining(duration)
                trip = BarTrip(from: from, to: target, start: now, delay: 0, duration: duration, mirrored: false)
            } else {
                animation = Theme.Motion.barReturnRemaining(duration)
                trip = BarTrip(from: from, to: target, start: now, delay: Theme.Motion.barReturnDelay,
                               duration: duration, mirrored: true)
            }
        } else if toChat {
            animation = Theme.Motion.bar
            trip = BarTrip(from: 0, to: 1, start: now, delay: 0,
                           duration: Theme.Motion.barTravelDuration, mirrored: false)
        } else {
            animation = Theme.Motion.barReturn
            trip = BarTrip(from: 1, to: 0, start: now, delay: Theme.Motion.barReturnDelay,
                           duration: Theme.Motion.barTravelDuration, mirrored: true)
        }
        withAnimation(animation) { barProgress = target }
    }

    // Where the bar is on a trip at a moment, from the trip's own curve, for a switch mid flight
    private struct BarTrip {
        var from: CGFloat = 0
        var to: CGFloat = 0
        var start = Date.distantPast
        var delay: Double = 0
        var duration: Double = Theme.Motion.barTravelDuration
        // The return trip plays the forward curve backwards in time
        var mirrored = false

        func progress(at date: Date) -> CGFloat {
            let t = CGFloat((date.timeIntervalSince(start) - delay) / duration)
            guard t > 0 else { return from }
            guard t < 1 else { return to }
            let eased = mirrored ? BarTravel.curve(0.7, 0, 0.7, 0.2, at: t) : BarTravel.curve(0.3, 0.8, 0.3, 1, at: t)
            return from + (to - from) * eased
        }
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
        // A marker scrolled out of the visible thread, either way, rests at its bottom edge (7.6)
        if let marker = markerFrame, let thread = slots[.thread].map({ proxy[$0] }) {
            let inset = Theme.Glass.edgeFade
            let top = thread.minY + inset
            let bottom = thread.maxY - inset - marker.height
            if bottom > top, marker.minY < top || marker.minY > bottom {
                markerFrame = CGRect(x: marker.minX, y: bottom, width: marker.width, height: marker.height)
            }
        }
        var layer = BarLayer(progress: barProgress, talkFrame: talkFrame, markerFrame: markerFrame,
                             talkState: LightBarState.forTalk(talk.phase), isPaused: covered,
                             level: { [talk] in talk.level }, unlock: unlock)
        #if DEBUG
        layer.recorder = BarTravelRecorder.shared
        #endif
        return layer
    }

    // MARK: Unlock

    // The unlock, then the routes. Everything runs on one clock from the moment Home came up
    // (the moment Face ID or the password succeeded): the bar and the enclosure draw their own
    // frames from it; Home's fade starts on it, at the end of the enclosure's fade, and SwiftUI
    // runs that fade on the timeline's own curve. Nothing here touches the mic: Talk is in Ready
    // and listens only on his tap (decision 6.4, T1).
    private func runUnlockThenTakeRoutes() async {
        if !unlockDone, let waiting = unlock {
            // Home's first layout holds the main thread for a moment; the clock starts once the
            // screen is drawing frames again, so no step of the unlock is played unseen
            await DisplayFrames.wait(Self.framesBeforeUnlock)
            guard !Task.isCancelled else { return }
            let timeline = waiting.timeline, start = Date()
            unlock = UnlockLight(start: start, timeline: timeline)
            onUnlockStart()
            #if DEBUG
            UnlockRecorder.shared.stage = "running"
            #endif
            do { try await Self.sleep(until: start.addingTimeInterval(timeline.homeDelay)) } catch { return }
            #if DEBUG
            UnlockRecorder.shared.homeShownAt = Date()
            #endif
            withAnimation(Theme.Motion.unlockHome(timeline)) { homeShown = true }
            // The screen VoiceOver was reading (the lock screen) is gone; start it on Home
            UIAccessibility.post(notification: .screenChanged, argument: nil)
            // Chat opens first: the bar now travels from Talk's slot to Chat's mark
            if opensOnChat { switchTo(.chat) }
            do { try await Self.sleep(until: start.addingTimeInterval(timeline.end)) } catch { return }
            unlock = nil
            unlockDone = true
            #if DEBUG
            UnlockRecorder.shared.stage = "done"
            #endif
            showListIfAsked()
        }
        await push.tabAppeared()
    }

    // A wake never comes early, so Home can only start late against the clock, never before the
    // enclosure has gone
    private static func sleep(until date: Date) async throws {
        try await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
    }

    // Screen refreshes to wait, after Home's first layout, before the unlock's clock starts
    private static let framesBeforeUnlock = 2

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
        case .reminderReview: ReminderReviewView()
        case .memory:   MemoriesView()
        case .lists:     ListsView()
        case .reminders: RemindersView()
        case .sessions:  SessionsListView()
        case .settings:  SettingsView()
        case .history:   HistoryView()
        case .day(let key): DayLogView(key: key)
        case .session(let id): SessionView(sessionID: id)
        }
    }

    // nova://sessions opens Menu, then Sessions, in place of selecting a tab. Held while the
    // unlock runs; its end asks again.
    private func showListIfAsked() {
        guard unlockDone, sessions.wantsList else { return }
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
        case "review":    return (fallback, [.menu, .approvals, .reminderReview])
        case "memory":    return (fallback, [.menu, .memory])
        case "lists":     return (fallback, [.menu, .lists])
        case "reminders": return (fallback, [.menu, .reminders])
        case "sessions":  return (fallback, [.menu, .sessions])
        case "settings":  return (fallback, [.menu, .settings])
        case "history":   return (fallback, [.menu, .history])
        case "system":    return (fallback, [.menu, .settings, .system])
        case "night":     return (fallback, [.menu, .sessions, .session(3)])
        // memorydetail and listdetail open the first row of Memory and Lists (their own debug hook)
        case "memorydetail": return (fallback, [.menu, .memory])
        case "listdetail":   return (fallback, [.menu, .lists])
        case "day":       return (fallback, [.menu, .day(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970)])
        default:          return (fallback, [])
        }
    }

    // -novaDriveSwitch: switches on a timer for the screen recordings, both ways, then once
    // interrupted mid flight, so every video shows the same moves
    // Only on the fixtures, so a recording never reaches the real server
    private func driveSwitchIfAsked() async {
        guard ProcessInfo.processInfo.arguments.contains("-novaDriveSwitch"), NovaFixtures.isActive else { return }
        let steps: [(Double, Mode)] = [(2, .chat), (2, .talk), (2, .chat), (0.3, .talk), (2, .chat), (0.25, .talk)]
        for (wait, target) in steps {
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            switchTo(target)
        }
    }

    // -novaDriveTalk: taps Talk through a whole turn on a timer for the recordings: listen at
    // 1.5 s, send at 4 s (Thinking, then Speaking when the fixture answers)
    // Only with the fake mic on the fixtures, so it never opens the real mic or sends a real turn
    private func driveTalkIfAsked() async {
        guard ProcessInfo.processInfo.arguments.contains("-novaDriveTalk"),
              NovaFixtures.isActive, FakeTalk.isOn else { return }
        for wait in [1.5, 2.5] {
            do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            guard talkIsLive else { return }
            talk.tap()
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
