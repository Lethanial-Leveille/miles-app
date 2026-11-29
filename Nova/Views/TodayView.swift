import SwiftUI

// Today2: a week strip (today and the next six days, since the calendar route cannot read past
// days), the schedule for the chosen day, its tasks, the backlog, and Add a task. Everything
// reads from the shell's in memory stores, so a return visit shows the last data at once and
// refreshes quietly.
//
// It is a List rather than a ScrollView so a task row can keep the old swipe to Backlog. The
// strip sits in the header, so it stays in view while the rest scrolls under it and fades out.
// Tasks behave as they did in the Tasks tab: one tap finishes or reopens, the row shows the new
// state at once as Sending, the Pi is called, the day is reloaded, and a failure puts the row
// back and says why.
struct TodayView: View {
    @EnvironmentObject private var tasks: TasksTabState
    @EnvironmentObject private var schedule: ScheduleStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selected: Int
    @State private var showingNew = false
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
                    PillButton("Add a task", kind: .secondary) { showingNew = true }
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

        if tasks.refreshFailed {
            NoticeLine(text: "Could not refresh").todayRow()
        }
        if let message = tasks.message {
            Button { tasks.dismissMessage() } label: {
                NoticeLine(text: message)
                    .frame(minHeight: Theme.Size.minTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Dismisses this message")
            .todayRow()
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
        HStack(spacing: Theme.Rows.taskGap) {
            Circle()
                .strokeBorder(Theme.ring, lineWidth: Theme.Rows.taskRing)
                .frame(width: Theme.Rows.taskCircle, height: Theme.Rows.taskCircle)
                .opacity(Theme.Rows.placeholderOpacity)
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

    // MARK: A task row

    private func isDone(_ task: NovaTask) -> Bool { heading[task.id] ?? task.isDone }

    private func taskRow(_ task: NovaTask, swipeToBacklog: Bool) -> some View {
        TaskLine(task: task, isDone: isDone(task),
                 isSending: heading[task.id] != nil || tasks.busy.contains(task.id)) {
            tap(task)
        }
        .todayRow(tight: true)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if swipeToBacklog {
                Button {
                    Task { await tasks.moveToBacklog(id: task.id) }
                } label: {
                    Label("Backlog", systemImage: "tray.and.arrow.down")
                }
                .tint(Theme.textMuted)
            }
        }
    }

    // One tap finishes or reopens, as in the Tasks tab. The row shows where it is heading at
    // once, marked Sending, because only the Pi can say it is done. When the Pi has answered and
    // the day is reloaded the row shows what the Pi has; a failure puts it back and the warning
    // line above says why.
    private func tap(_ task: NovaTask) {
        guard let overview = tasks.overview, heading[task.id] == nil else { return }
        let action = overview.action(for: task)
        withAnimation(animation) { heading[task.id] = !task.isDone }
        Task {
            await tasks.toggle(action) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            withAnimation(animation) { heading[task.id] = nil }
        }
    }
}

private extension View {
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

// 48 points high, with a 24 point circle: a cyan fill with a dark check when done, a 1.5 point
// ring when open. Under the title, the badges the Tasks tab showed: due date, overdue, must do,
// a calendar block, daily. A row waiting on the Pi says Sending and never claims done before
// the Pi has.
private struct TaskLine: View {
    let task: NovaTask
    let isDone: Bool
    let isSending: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Theme.Rows.taskGap) {
                circle
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.displayTitle)
                        .novaText(Theme.TypeSize.body)
                        .foregroundStyle(isDone ? Theme.textMuted : Theme.textPrimary)
                        .strikethrough(isDone)
                        .multilineTextAlignment(.leading)
                    if isSending {
                        Text("Sending")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    } else {
                        badges
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Theme.Rows.task, alignment: .leading)
            .opacity(isSending ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSending)
        .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick, value: isDone)
        .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick, value: isSending)
        .accessibilityLabel(isDone ? "Reopen \(task.displayTitle)" : "Complete \(task.displayTitle)")
        .accessibilityValue(spokenBadges)
    }

    @ViewBuilder
    private var badges: some View {
        if task.dueDate != nil || task.mustDo || task.hasBlock || task.daily || task.overdue {
            HStack(spacing: 10) {
                if let due = task.dueDate {
                    badge("Due \(TaskDate.display(due))", color: task.overdue ? Theme.textPrimary : Theme.textMuted)
                } else if task.overdue {
                    badge("Overdue", color: Theme.textPrimary)
                }
                if task.mustDo { badge("Must do", color: Theme.accent) }
                if task.hasBlock { badge("Block", color: Theme.textMuted, icon: "calendar") }
                if task.daily { badge("Daily", color: Theme.textMuted, icon: "repeat") }
            }
        }
    }

    // What the badges say, for VoiceOver, with Sending when the Pi has not answered yet
    private var spokenBadges: String {
        var parts: [String] = []
        if let due = task.dueDate {
            parts.append("Due \(TaskDate.display(due))")
        }
        if task.overdue { parts.append("Overdue") }
        if task.mustDo { parts.append("Must do") }
        if task.hasBlock { parts.append("Has a calendar block") }
        if task.daily { parts.append("Daily") }
        if isSending { parts.append("Sending") }
        return parts.joined(separator: ", ")
    }

    private func badge(_ text: String, color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).fontWeight(Theme.Icon.weight) }
            Text(text)
        }
        .novaCaption()
        .foregroundStyle(color)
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
