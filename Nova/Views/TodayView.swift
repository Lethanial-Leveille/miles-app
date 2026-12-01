import SwiftUI

// Today2: a week strip (today and the next six days, since the calendar route cannot read past
// days), the schedule for the chosen day, its tasks, the backlog, and Add a task. Everything
// reads from the shell's in memory stores, so a return visit shows the last data at once and
// refreshes quietly.
//
// It is a List rather than a ScrollView so a task row keeps the Tasks tab's swipes. The strip
// sits in the header, so it stays in view while the rest scrolls under it and fades out.
//
// Tasks do everything main's Tasks tab did, through the same TasksTabState (same requests, the
// day guard, Idempotency-Key reuse): the circle finishes or reopens, and the row shows the new
// state at once as Sending until the Pi has answered; a tap on the title, on its own full width
// line, edits it in place (a track's title shows why it cannot); the repeat badge opens the
// repeat sheet; links open; swipe right finishes or reopens, swipe left deletes or moves to the
// backlog. A delete, a finish or a repeat change offers Undo for five seconds above Add a task.
struct TodayView: View {
    @EnvironmentObject private var tasks: TasksTabState
    @EnvironmentObject private var schedule: ScheduleStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.approvalNav) private var approvalNav

    @State private var selected: Int
    @State private var showingNew = false
    @State private var repeatTask: NovaTask?
    @State private var editing: CalendarEvent?
    // The Pi's sentence about the last change to an event, like "Moved Gym to 4 PM"
    @State private var lastResult: String?
    // What a tapped task shows until the Pi has answered: its id and the state it is heading to
    @State private var heading: [Int: Bool] = [:]
    @State private var backlogOpen = false
    @Namespace private var strip

    // More than this many backlog items collapse behind one "Backlog, N" row
    private let backlogLimit = 5

    init() {
        var start = 0
        #if DEBUG
        start = DebugLaunch.startDay
        #endif
        _selected = State(initialValue: start)
    }

    private var animation: Animation { reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick }

    private var days: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<ScheduleStore.days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollViewReader { proxy in
                List {
                    scheduleRows
                    tasksRows
                    backlogRows
                    pausedRows
                    Color.clear.frame(height: 1).id("end").todayRow()
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                // Rows are as tall as their content, so a small label does not get a 44 point row
                .environment(\.defaultMinListRowHeight, 0)
                .refreshable { await reload() }
                .novaScrollEdgeFade(topMargin: Theme.Glass.todayTopMargin)
                .novaHeaderBar {
                    VStack(spacing: 0) {
                        ScreenHeader(title: "Today", padded: false) {
                            NavigationLink(value: ShellRoute.calendar) {
                                Text("Whole week")
                                    .novaText(Theme.TypeSize.control)
                                    .foregroundStyle(Theme.accent)
                                    .frame(minHeight: Theme.Size.minTouch)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        weekStrip.padding(.top, Theme.Rows.stripTop)
                    }
                }
                .novaMessageBar {
                    VStack(spacing: Theme.Space.gap) {
                        messageCard
                        undoToast
                        PillButton("Add a task", kind: .secondary) { showingNew = true }
                    }
                    .animation(animation, value: tasks.toast)
                    .animation(animation, value: tasks.message)
                }
                #if DEBUG
                .task {
                    guard DebugLaunch.scrollsToEnd else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    proxy.scrollTo("end", anchor: .bottom)
                }
                #endif
            }
        }
        .task { await reload() }
        .sheet(isPresented: $showingNew) {
            NewTaskSheet { await tasks.load() }
        }
        .sheet(item: $repeatTask) { task in
            RepeatSheet(task: task) { patch in await tasks.editRepeat(task, patch) }
        }
        // VoiceOver hears the toast and any new message, wherever its focus is
        .onChange(of: tasks.toast.offer?.token) { _, token in
            guard token != nil, let offer = tasks.toast.offer else { return }
            TodayAnnouncer.say("\(offer.text). Undo available for five seconds.")
        }
        .onChange(of: tasks.message) { _, message in
            guard let message else { return }
            TodayAnnouncer.say(message)
        }
        // A Resume that comes back through a Hevy card: Approvals opens on that card, read through
        // the shared approval engine (its own refresh), marked as the one to look at
        .onChange(of: tasks.approvalToOpen) { _, id in
            guard let id else { return }
            tasks.approvalOpened()
            ApprovalRouter.shared.select(id)
            approvalNav.openApprovals()
        }
        .sheet(item: $editing) { event in
            EventEditor(event: event) { result in
                lastResult = result
                await schedule.load()
            }
            .presentationDetents([.large])
        }
    }

    private func reload() async {
        async let calendar: Void = schedule.load()
        async let overview: Void = tasks.load()
        _ = await (calendar, overview)
    }

    // MARK: Week strip

    private var weekStrip: some View {
        HStack(spacing: Theme.Rows.weekGap) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let isSelected = index == selected
                Button {
                    withAnimation(animation) { selected = index }
                    lastResult = nil
                } label: {
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .novaText(Theme.TypeSize.label)
                            .foregroundStyle(isSelected ? Theme.onAccent : Theme.textMuted)
                        Text(day.formatted(.dateTime.day()))
                            .novaText(Theme.TypeSize.body, weight: .semibold)
                            .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: Theme.Rows.weekCell)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: Theme.Rows.weekRadius, style: .continuous)
                                .fill(Theme.accent)
                                .matchedGeometryEffect(id: "selectedDay", in: strip)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        // Seven cells have to fit across the screen, so the strip stops growing its text here
        .dynamicTypeSize(...Theme.Rows.weekMaxTextSize)
    }

    // MARK: Schedule

    @ViewBuilder
    private var scheduleRows: some View {
        SectionLabel("Schedule")
            .frame(maxWidth: .infinity, alignment: .leading)
            .todayRow()

        let week = schedule.week
        if week.isFirstLoad {
            ForEach(0..<2, id: \.self) { _ in schedulePlaceholder.todayRow() }
        } else if let failure = week.failure {
            SectionFailure(message: "Could not load the schedule. \(failure)") {
                Task { await schedule.retry() }
            }
            .todayRow()
        } else {
            if week.refreshFailed {
                NoticeLine(text: "Could not refresh").todayRow()
            }
            if let unreadable = week.value?.unreadable, !unreadable.isEmpty {
                NoticeLine(text: "Could not read \(unreadable.joined(separator: ", ")). Some events may be missing.")
                    .todayRow()
            }
            if let lastResult {
                Text(lastResult)
                    .novaCaption()
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .todayRow()
            }
            let events = eventsForSelectedDay
            if events.isEmpty {
                Text("Nothing scheduled")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .todayRow()
            } else {
                ForEach(events) { event in
                    ScheduleRow(event: event) { editing = event }
                        .todayRow()
                }
            }
        }
    }

    // All day events first, then by start. A multi day event that began before today is still
    // happening, so it is listed under today.
    private var eventsForSelectedDay: [CalendarEvent] {
        guard days.indices.contains(selected), let all = schedule.week.value?.events else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let day = days[selected]
        return all
            .filter { max($0.day ?? today, today) == day }
            .sorted { lhs, rhs in
                if lhs.allDay != rhs.allDay { return lhs.allDay }
                return (lhs.startDate ?? .distantPast) < (rhs.startDate ?? .distantPast)
            }
    }

    private var schedulePlaceholder: some View {
        HStack(spacing: Theme.Rows.timeGap) {
            PlaceholderBar(width: Theme.Rows.timeColumn)
            RoundedRectangle(cornerRadius: Theme.Rows.eventRadius, style: .continuous)
                .fill(Theme.surface)
                .frame(height: Theme.Size.buttonLarge + Theme.Space.gap)
        }
    }

    // MARK: Tasks

    private enum DayTasks {
        case loading
        case failed(String)
        case group(TaskDayGroup)
        // The overview only reaches a few days ahead
        case notLoadedYet
    }

    private var tasksForSelectedDay: DayTasks {
        guard let overview = tasks.overview else {
            if let error = tasks.loadError { return .failed(error) }
            return .loading
        }
        // The first cell is the Pi's today, which just after midnight is still yesterday's date,
        // so it is always the overview's first day. Later cells match by date, so tomorrow and
        // the day after show the next two days the Tasks tab used to list.
        if selected == 0, let first = overview.days.first { return .group(first) }
        guard days.indices.contains(selected) else { return .notLoadedYet }
        let key = TaskDate.string(fromPicker: days[selected])
        if let match = overview.days.first(where: { $0.date == key }) { return .group(match) }
        return .notLoadedYet
    }

    @ViewBuilder
    private var tasksRows: some View {
        let day = tasksForSelectedDay
        HStack(alignment: .firstTextBaseline) {
            SectionLabel("Tasks")
            Spacer(minLength: Theme.Space.gap)
            if case .group(let group) = day, !group.tasks.isEmpty {
                Text("\(group.tasks.filter { isDone($0) }.count) of \(group.tasks.count) done")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .padding(.top, Theme.Space.gap)
        .todayRow()

        // A failed refresh whose reason is already pinned in the bottom bar is not said twice
        if tasks.refreshFailed && tasks.message == nil {
            NoticeLine(text: "Could not refresh").todayRow()
        }

        switch day {
        case .loading:
            ForEach(0..<Theme.Rows.placeholderRows, id: \.self) { _ in taskPlaceholder.todayRow(tight: true) }
        case .failed(let message):
            SectionFailure(message: "Could not load tasks. \(message)") {
                Task { await tasks.retry() }
            }
            .todayRow()
        case .notLoadedYet:
            Text("Tasks show for the next few days only.")
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .todayRow()
        case .group(let group):
            if group.tasks.isEmpty {
                Text("No tasks for this day")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .todayRow()
            } else {
                ForEach(group.tasks) { task in
                    taskRow(task, swipeToBacklog: !task.daily && !isDone(task))
                }
            }
        }
    }

    private var taskPlaceholder: some View {
        HStack(spacing: 0) {
            Circle()
                .strokeBorder(Theme.ring, lineWidth: Theme.Rows.taskRing)
                .frame(width: Theme.Rows.taskCircle, height: Theme.Rows.taskCircle)
                .opacity(Theme.Rows.placeholderOpacity)
                .frame(width: Theme.Size.minTouch, alignment: .leading)
            PlaceholderBar(width: 180)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Theme.Rows.task)
        .accessibilityHidden(true)
    }

    // MARK: Backlog

    @ViewBuilder
    private var backlogRows: some View {
        if let overview = tasks.overview {
            let backlog = overview.backlog
            HStack(alignment: .firstTextBaseline) {
                SectionLabel("Backlog")
                Spacer(minLength: Theme.Space.gap)
                if !backlog.isEmpty {
                    Text("\(backlog.count)")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.top, Theme.Space.gap)
            .todayRow()

            if backlog.isEmpty {
                Text("Nothing")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .todayRow()
            } else {
                // A long backlog folds behind one row, so it never pushes the rest off screen
                if backlog.count > backlogLimit {
                    Button {
                        withAnimation(animation) { backlogOpen.toggle() }
                    } label: {
                        HStack {
                            Text("Backlog, \(backlog.count)")
                                .novaText(Theme.TypeSize.body)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 0)
                            Image(systemName: backlogOpen ? "chevron.up" : "chevron.down")
                                .fontWeight(Theme.Icon.weight)
                                .foregroundStyle(Theme.ring)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: Theme.Rows.task)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(backlogOpen ? "Hides the backlog" : "Shows the backlog")
                    .todayRow(tight: true)
                }
                if backlog.count <= backlogLimit || backlogOpen {
                    ForEach(backlog) { task in
                        taskRow(task, swipeToBacklog: false)
                    }
                }
            }
        }
    }

    // MARK: Paused

    // Every item under a running pause, at the end of Today, whichever day is chosen (like the
    // backlog). Hidden when nothing is paused, and from an older backend that sends no list.
    @ViewBuilder
    private var pausedRows: some View {
        if let paused = tasks.overview?.paused, !paused.isEmpty {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel("Paused")
                Spacer(minLength: Theme.Space.gap)
                Text("\(PausedGroup.itemCount(paused))")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(.top, Theme.Space.gap)
            .todayRow()

            // One row per pause: a group pause once, with its items named under it and one Resume
            ForEach(PausedGroup.groups(paused)) { group in
                PausedLine(group: group, isResuming: group.pauseId.map { tasks.resuming.contains($0) } ?? false) {
                    Task { await tasks.resume(group) }
                }
                .todayRow(tight: true)
            }
        }
    }

    // MARK: A task row

    private func isDone(_ task: NovaTask) -> Bool { heading[task.id] ?? task.isDone }

    private func taskRow(_ task: NovaTask, swipeToBacklog: Bool) -> some View {
        TaskLine(task: task, isDone: isDone(task),
                 isSending: heading[task.id] != nil || tasks.busy.contains(task.id),
                 onToggle: { toggle(task) },
                 onRename: { await tasks.rename(task, to: $0) },
                 onRepeat: { repeatTask = task },
                 onExplainMetric: { tasks.explainMetric() })
        .todayRow(tight: true)
        // Swipe right finishes or reopens, the same as the circle. Never on the steps row, which
        // checks itself.
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if !task.isMetric {
                Button {
                    toggle(task)
                } label: {
                    if isDone(task) {
                        Label("Reopen", systemImage: "arrow.uturn.backward")
                    } else {
                        Label("Complete", systemImage: "checkmark")
                    }
                }
                .tint(isDone(task) ? Theme.ring : Theme.accentDim)
            }
        }
        // Swipe left: Delete (the undo toast is its safety net, so it asks nothing), and Backlog
        // for an open one time task. A track's task is the track's to remove, by voice or chat.
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !task.isTrack {
                Button {
                    Task { await tasks.delete(task) }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(Theme.ring)
            }
            if swipeToBacklog {
                Button {
                    Task { await tasks.moveToBacklog(id: task.id) }
                } label: {
                    Label("Backlog", systemImage: "tray.and.arrow.down")
                }
                .tint(Theme.border)
            }
        }
    }

    // The circle (or a swipe right) finishes or reopens, as in the Tasks tab. The row shows where
    // it is heading at once, marked Sending, because only the Pi can say it is done. When the Pi
    // has answered and the day is reloaded the row shows what the Pi has; a failure puts it back
    // and the warning line above says why. A finish offers Undo.
    private func toggle(_ task: NovaTask) {
        guard !task.isMetric else { tasks.explainMetric(); return }
        guard let overview = tasks.overview, heading[task.id] == nil, !tasks.busy.contains(task.id) else { return }
        let action = overview.action(for: task)
        withAnimation(animation) { heading[task.id] = !task.isDone }
        Task {
            await tasks.toggle(action, title: task.displayTitle) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            withAnimation(animation) { heading[task.id] = nil }
        }
    }

    // MARK: Undo

    // Five seconds after a delete, a finish or a repeat change, above Add a task. Solid, like the
    // pinned approval card, so nothing reads through it. Only the newest change can be undone.
    @ViewBuilder
    private var undoToast: some View {
        if let offer = tasks.toast.offer {
            HStack(spacing: Theme.Space.gap) {
                Text(offer.text)
                    .novaCaption()
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    Task { await tasks.undo() }
                } label: {
                    Text(tasks.toast.isUndoing ? "Undoing" : "Undo")
                        .novaText(Theme.TypeSize.control, weight: .semibold)
                        .foregroundStyle(tasks.toast.isUndoing ? Theme.textMuted : Theme.accent)
                        .lineLimit(1)
                        .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(tasks.toast.isUndoing)
                .accessibilityLabel(tasks.toast.isUndoing ? "Undoing" : "Undo")
            }
            .padding(.leading, Theme.Space.cardPadding)
            .padding(.trailing, Theme.Space.gap / 2)
            .padding(.vertical, 2)
            .todayBarCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today.undo")
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    // What the last task action said: a failure (the day changed, a track moved on, the Pi's
    // reason) with the warning symbol, or the Pi's sentence after an undo. Pinned in the bottom
    // bar, so it is on screen however far down the row that caused it was. A tap dismisses it.
    @ViewBuilder
    private var messageCard: some View {
        if let message = tasks.message {
            Button { tasks.dismissMessage() } label: {
                Group {
                    if tasks.messageIsWarning {
                        NoticeLine(text: message)
                    } else {
                        // The Pi's own sentence after an undo: news, not a failure
                        Text(message)
                            .novaCaption()
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, Theme.Space.cardPadding)
                .padding(.vertical, Theme.Space.gap / 2)
                .frame(minHeight: Theme.Size.minTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .todayBarCard()
            .accessibilityHint("Dismisses this message")
            // The warning symbol is hidden from VoiceOver, so a failure says so in its value
            .accessibilityValue(tasks.messageIsWarning ? "Warning" : "")
            .accessibilityIdentifier("today.message")
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// VoiceOver announcements from Today. Debug builds also hand each one to the UI test fake.
enum TodayAnnouncer {
    #if DEBUG
    static var heard: (String) -> Void = { _ in }
    #endif

    static func say(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
        #if DEBUG
        heard(text)
        #endif
    }
}

private extension View {
    // The solid card the message and the undo toast sit on in the bottom bar, like the pinned
    // approval card, so nothing reads through them
    func todayBarCard() -> some View {
        background(Theme.surfaceRaised,
                   in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: Theme.Size.hairline)
            }
    }

    // A List row with no chrome: clear, no separator, the screen margins and 6 points above and
    // below, which makes the 12 point gap between blocks. Tight rows (tasks) have none.
    func todayRow(tight: Bool = false) -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: tight ? 0 : Theme.Space.gap / 2, leading: Theme.Space.margin,
                                      bottom: tight ? 0 : Theme.Space.gap / 2, trailing: Theme.Space.margin))
    }
}

// MARK: Schedule row

// The time column, then a surface card with a stripe down its edge: cyan for a MILES event that
// can be edited here, muted grey for every other calendar. At the largest text sizes the time
// sits above the card instead of beside it.
private struct ScheduleRow: View {
    let event: CalendarEvent
    let onEdit: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var timeWidth = Theme.Rows.timeColumn

    private var stacks: Bool { typeSize >= .accessibility1 }

    var body: some View {
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Rows.timeGap))
        layout {
            Text(timeText)
                .novaCaption()
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(Theme.Pill.titleMinScale)
                .frame(width: stacks ? nil : timeWidth, alignment: .leading)
                .padding(.top, stacks ? 0 : Theme.Rows.eventPaddingV + 2)

            if event.editable {
                Button(action: onEdit) { card }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edit this event")
            } else {
                card
            }
        }
    }

    private var card: some View {
        HStack(spacing: Theme.Rows.eventPaddingV) {
            Color.clear.frame(width: Theme.Rows.stripe)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                Text(caption)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: Theme.Rows.stripeRadius)
                .fill(event.editable ? Theme.accent : Theme.textMuted)
                .frame(width: Theme.Rows.stripe)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Rows.eventPadding)
        .padding(.vertical, Theme.Rows.eventPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Rows.eventRadius, style: .continuous))
        .contentShape(Rectangle())
    }

    private var timeText: String {
        guard !event.allDay, let start = event.startDate else { return "All day" }
        return start.formatted(date: .omitted, time: .shortened)
    }

    // "60 min, MILES" or "90 min, Tutoring, repeats"; an all day event just names its calendar
    private var caption: String {
        var parts: [String] = []
        if !event.allDay, let start = event.startDate, let end = event.endDate, end > start {
            parts.append(Self.duration(end.timeIntervalSince(start)))
        }
        parts.append(event.calendar)
        if event.repeating { parts.append("repeats") }
        return parts.joined(separator: ", ")
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        guard minutes >= 120 else { return "\(minutes) min" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }
}

// MARK: Task row

// The Tasks tab's row in the redesign's look. A 24 point circle (a cyan fill with a dark check
// when done, a 1.5 point ring when open) in its own 44 point button that finishes or reopens.
// Beside it the title, on its own full width line: a tap there edits it in place (Return saves,
// the cross puts the old title back), or on a track's task says why it cannot. Under the title
// the badges (due date, overdue, must do, a calendar block, the track) with the repeat badge a
// 44 point button that opens the repeat sheet, then the link, a 44 point button too. A row
// waiting on the Pi says Sending and never claims done before the Pi has.
private struct TaskLine: View {
    let task: NovaTask
    let isDone: Bool
    let isSending: Bool
    let onToggle: () -> Void
    let onRename: (String) async -> Bool
    let onRepeat: () -> Void
    var onExplainMetric: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var editing = false
    @State private var draft = ""
    @State private var showTrackNote = false
    @FocusState private var focused: Bool

    private var animation: Animation { reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick }

    var body: some View {
        // The circle and the title's first line share a baseline, so the circle stays level
        // with the first line at every text size
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if task.isMetric {
                // The steps row has no circle and is never ticked by hand: its area says why
                Button(action: onExplainMetric) { metricBox }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isDone ? "Done, checked from your Oura ring" : "Checks itself from your Oura ring")
                    .accessibilityHint("Says why there is no circle")
                    .accessibilityIdentifier("today.metric.\(task.id)")
            } else {
                Button(action: onToggle) { circleBox }
                    .buttonStyle(.plain)
                    .disabled(isSending)
                    .accessibilityLabel(isDone ? "Reopen \(task.displayTitle)" : "Complete \(task.displayTitle)")
                    .accessibilityValue(isSending ? "Sending" : "")
            }

            VStack(alignment: .leading, spacing: 0) {
                if editing {
                    editor
                } else {
                    titleLine
                }
                // Not a failure: the item stays on the list, so it is said plainly, no symbol
                if let note = task.placementNote, !note.isEmpty {
                    Text(note)
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 4)
                        .accessibilityIdentifier("today.placement.\(task.id)")
                }
                if showTrackNote {
                    Text("This title comes from its track. Change the track by voice or chat.")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 4)
                        .onTapGesture { showTrackNote = false }
                        .transition(.opacity)
                }
                if isSending {
                    Text("Sending")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .padding(.bottom, 4)
                } else {
                    badges
                }
                if let link = task.link {
                    TaskLinkButton(link: link)
                        // The capsule lines up with the title; its tap area reaches past it
                        .padding(.leading, -Self.badgeInset)
                }
            }
        }
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, minHeight: Theme.Rows.task, alignment: .leading)
        .animation(animation, value: isDone)
        .animation(animation, value: isSending)
        .animation(animation, value: showTrackNote)
        .accessibilityElement(children: .contain)
    }

    // MARK: The circle

    // The circle drawn at the left of a 44 point square. The hidden text gives the square the
    // title's first baseline, centred, so the two stay level.
    private var circleBox: some View {
        ZStack {
            Text("M")
                .novaText(Theme.TypeSize.body)
                .hidden()
            circle
        }
        .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch, alignment: .leading)
        .contentShape(Rectangle())
        .opacity(isSending ? 0.6 : 1)
    }

    // The steps row's 44 point area: a walking figure while it counts, a plain check once the
    // ring reached the target. No circle, so it never reads as something to tick.
    private var metricBox: some View {
        ZStack {
            Text("M")
                .novaText(Theme.TypeSize.body)
                .hidden()
            Image(systemName: isDone ? "checkmark" : "figure.walk")
                .fontWeight(Theme.Icon.weight)
                .foregroundStyle(isDone ? Theme.accent : Theme.textMuted)
                .frame(width: Theme.Rows.taskCircle, height: Theme.Rows.taskCircle)
                .accessibilityHidden(true)
        }
        .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: The title

    private var titleLine: some View {
        Text(task.displayTitle)
            .novaText(Theme.TypeSize.body)
            .foregroundStyle(isDone ? Theme.textMuted : Theme.textPrimary)
            .strikethrough(isDone)
            .multilineTextAlignment(.leading)
            .opacity(isSending ? 0.6 : 1)
            // The title's own line, the full width of the row and 44 points high. The badge line
            // below has its own 44 point buttons, so the two never overlap.
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { startEditing() }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(task.isTrack ? "Comes from a track" : "Edit the title")
    }

    // Return saves, the cross puts the old title back
    private var editor: some View {
        HStack(spacing: 0) {
            TextField("Title", text: $draft)
                .novaText(Theme.TypeSize.body)
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.accent)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { save() }
                .onChange(of: draft) {
                    if draft.unicodeScalars.count > 200 {
                        draft = String(String.UnicodeScalarView(draft.unicodeScalars.prefix(200)))
                    }
                }
                .frame(minHeight: Theme.Size.minTouch)
            Button {
                cancel()
            } label: {
                Image(systemName: "xmark.circle")
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: Theme.Size.minTouch, height: Theme.Size.minTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Cancel editing")
        }
    }

    private func startEditing() {
        guard !isSending else { return }
        if task.isTrack {
            showTrackNote.toggle()
            return
        }
        // The full title, not the short one: that is what PATCH changes
        draft = task.title
        editing = true
        focused = true
    }

    private func cancel() {
        draft = task.title
        editing = false
        focused = false
    }

    private func save() {
        let proposed = draft
        editing = false
        focused = false
        Task {
            if !(await onRename(proposed)) { draft = task.title }
        }
    }

    // MARK: Badges

    // The repeat badge's tap area reaches this far past its text on each side
    private static let badgeInset: CGFloat = 8

    @ViewBuilder
    private var badges: some View {
        if task.dueDate != nil || task.mustDo || task.hasBlock || task.daily || task.overdue || task.isTrack
            || task.weekCountLine != nil || task.carriedFromLine != nil {
            // Side by side while they fit; at the largest text sizes one under another
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { badgeItems }
                VStack(alignment: .leading, spacing: 2) { badgeItems }
            }
            .padding(.bottom, task.daily ? 0 : 4)
        }
    }

    @ViewBuilder
    private var badgeItems: some View {
        // A per week item's count, and a weekly item kept after its day. Both are absent on an
        // older backend, and then not drawn.
        if let count = task.weekCountLine {
            badge(count, color: Theme.textSecondary)
                .accessibilityIdentifier("today.weekcount.\(task.id)")
        }
        if let from = task.carriedFromLine {
            badge(from, color: Theme.textSecondary, icon: "arrow.turn.down.right")
                .accessibilityIdentifier("today.carried.\(task.id)")
        }
        if let due = task.dueDate {
            badge("Due \(TaskDate.display(due))", color: task.overdue ? Theme.textPrimary : Theme.textMuted)
        } else if task.overdue {
            badge("Overdue", color: Theme.textPrimary)
        }
        if task.mustDo { badge("Must do", color: Theme.accent) }
        if task.hasBlock { badge("Block", color: Theme.textMuted, icon: "calendar") }
        if task.daily {
            // Opens the repeat sheet that changes the days or stops the repeat. 44 points tall
            // with room around it: a thumb near the badge line must reach this button, not the
            // title above it.
            Button(action: onRepeat) {
                badge(task.repeatLabel ?? "Daily", color: Theme.accent, icon: "repeat")
                    .padding(.horizontal, Self.badgeInset)
                    .frame(minHeight: Theme.Size.minTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, -Self.badgeInset)
            .accessibilityLabel("Repeats \(task.repeatLabel ?? "daily"). Change")
        }
        if let track = task.track {
            badge(track.name, color: Theme.textMuted, icon: "point.topleft.down.to.point.bottomright.curvepath")
        }
    }

    private func badge(_ text: String, color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .fontWeight(Theme.Icon.weight)
                    .accessibilityHidden(true)
            }
            Text(text)
        }
        .novaCaption()
        .foregroundStyle(color)
        // One line, until the accessibility sizes, where a long badge wraps instead of truncating
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        .multilineTextAlignment(.leading)
    }

    private var circle: some View {
        ZStack {
            if isDone {
                Circle().fill(Theme.accent)
                Check()
                    .stroke(style: StrokeStyle(lineWidth: Theme.Icon.stroke * Theme.Rows.taskCheck / Theme.Icon.box * 1.5,
                                               lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: Theme.Rows.taskCheck, height: Theme.Rows.taskCheck)
            } else {
                Circle().strokeBorder(Theme.ring, lineWidth: Theme.Rows.taskRing)
            }
        }
        .frame(width: Theme.Rows.taskCircle, height: Theme.Rows.taskCircle)
        .accessibilityHidden(true)
    }
}

// A paused item: its title, "Paused until Fri Dec 4" (or "Paused" with no end), and Resume, a 44
// point outline pill. While the Pi answers, Resume reads Resuming and cannot be tapped again. At
// the largest text sizes the button goes under the words instead of beside them.
// A group pause (or a track's) is one row: its name ("Workouts"), the items it holds, the day, and
// one Resume for them all.
private struct PausedLine: View {
    let group: PausedGroup
    let isResuming: Bool
    let onResume: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Space.gap))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.title)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                if let items = group.itemsLine {
                    Text(items)
                        .novaCaption()
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Text(group.pausedLine)
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if group.pauseId != nil {
                PillButton(isResuming ? "Resuming" : "Resume", kind: .secondary, fillsWidth: false, action: onResume)
                    .disabled(isResuming)
                    .accessibilityLabel(isResuming ? "Resuming \(group.title)" : "Resume \(group.title)")
                    .accessibilityHint(group.isGroup ? "Resumes all \(group.items.count)" : "")
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: Theme.Rows.task, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    // One item: today.paused.<task id>; a group: today.paused.pause.<pause id>
    private var identifier: String {
        if group.isGroup, let pause = group.pauseId { return "today.paused.pause.\(pause)" }
        return "today.paused.\(group.items.first?.id ?? 0)"
    }
}

// The mockup's check (M5 12l4 4 10-10) in its 24 point box
private struct Check: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Theme.Icon.box
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 12) * unit, y: rect.midY + (y - 12) * unit)
        }
        var path = Path()
        path.move(to: point(5, 12))
        path.addLine(to: point(9, 16))
        path.addLine(to: point(19, 6))
        return path
    }
}
