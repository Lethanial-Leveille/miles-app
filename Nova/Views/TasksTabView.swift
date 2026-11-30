import SwiftUI

// Today, the next two days and the backlog. The Pi's day starts at 4am, so just after
// midnight "Today" is still yesterday's date; the server's labels are shown as sent.
struct TasksTabView: View {
    @StateObject private var state: TasksTabState
    @State private var showingNew = false
    @State private var repeatTask: NovaTask?

    // A state can be passed in for the debug UI test fake; the app passes none
    init(state: TasksTabState? = nil) {
        _state = StateObject(wrappedValue: state ?? TasksTabState())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    if let message = state.message {
                        Text(message)
                            .novaFont(12, design: .monospaced)
                            .foregroundColor(Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .onTapGesture { state.dismissMessage() }
                    }
                    content
                }
            }
            .overlay(alignment: .bottom) { undoToast }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await state.load() }
        .sheet(isPresented: $showingNew) {
            NewTaskSheet { await state.load() }
        }
        .sheet(item: $repeatTask) { task in
            RepeatSheet(task: task) { patch in await state.editRepeat(task, patch) }
        }
    }

    // Five seconds after a delete, a complete or a repeat edit
    @ViewBuilder
    private var undoToast: some View {
        if let offer = state.toast.offer {
            HStack(spacing: 12) {
                Text(offer.text)
                    .novaFont(12, design: .monospaced)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button {
                    Task { await state.undo() }
                } label: {
                    if state.toast.isUndoing {
                        ProgressView().tint(Theme.accent)
                    } else {
                        Text("Undo")
                            .novaFont(12, weight: .bold, design: .monospaced)
                            .foregroundColor(Theme.accent)
                    }
                }
                .disabled(state.toast.isUndoing)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.easeOut(duration: 0.2), value: offer)
        }
    }

    private var header: some View {
        HStack {
            Text("TASKS")
                .novaFont(13, weight: .bold, design: .monospaced)
                .foregroundColor(Theme.textPrimary)
                .tracking(4)
            Spacer()
            Button {
                showingNew = true
            } label: {
                Image(systemName: "plus")
                    .novaFont(16, weight: .medium)
                    .foregroundColor(Theme.accent)
                    .frame(width: 44, height: 32)
            }
            .accessibilityLabel("New task")
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Theme.textSecondary.opacity(0.18))
        }
    }

    @ViewBuilder
    private var content: some View {
        if let overview = state.overview {
            List {
                ForEach(overview.days) { day in
                    Section {
                        if day.tasks.isEmpty {
                            emptyRow
                        }
                        ForEach(day.tasks) { task in
                            row(task, action: overview.action(for: task), swipeToBacklog: !task.daily && !task.isDone)
                        }
                    } header: {
                        sectionHeader(day.label)
                    }
                }
                Section {
                    if overview.backlog.isEmpty {
                        emptyRow
                    }
                    ForEach(overview.backlog) { task in
                        row(task, action: overview.action(for: task), swipeToBacklog: false)
                    }
                } header: {
                    sectionHeader("Backlog")
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .refreshable { await state.load() }
        } else if state.isLoading {
            Spacer()
            ProgressView().tint(Theme.accent)
            Spacer()
        } else {
            Spacer()
            Text(state.loadError ?? "Could not load tasks.")
                .novaFont(13, design: .monospaced)
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(24)
            Button("Try again") { Task { await state.load() } }
                .novaFont(12, weight: .medium, design: .monospaced)
                .foregroundColor(Theme.accent)
            Spacer()
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .novaFont(10, weight: .medium, design: .monospaced)
            .foregroundColor(Theme.textSecondary)
            .tracking(2)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }

    private var emptyRow: some View {
        Text("Nothing")
            .novaFont(12, design: .monospaced)
            .foregroundColor(Theme.textSecondary)
            .listRowBackground(Theme.background)
            .listRowSeparator(.hidden)
    }

    private func row(_ task: NovaTask, action: TaskRowAction, swipeToBacklog: Bool) -> some View {
        TaskRowView(task: task, isBusy: state.busy.contains(task.id),
                    onToggle: { toggle(task, action) },
                    onRename: { await state.rename(task, to: $0) },
                    onRepeat: { repeatTask = task })
        .listRowBackground(Theme.background)
        .listRowSeparatorTint(Theme.textSecondary.opacity(0.14))
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                toggle(task, action)
            } label: {
                if task.isDone {
                    Label("Reopen", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Complete", systemImage: "checkmark")
                }
            }
            .tint(task.isDone ? Theme.textSecondary : Theme.done)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // A track's task is the track's to remove, by voice or chat
            if !task.isTrack {
                Button(role: .destructive) {
                    Task { await state.delete(task) }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .tint(Theme.alert)
            }
            if swipeToBacklog {
                Button {
                    Task { await state.moveToBacklog(id: task.id) }
                } label: {
                    Label("Backlog", systemImage: "tray.and.arrow.down")
                }
                .tint(Theme.textSecondary)
            }
        }
    }

    private func toggle(_ task: NovaTask, _ action: TaskRowAction) {
        Task {
            await state.toggle(action, title: task.displayTitle) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }
}

private struct TaskRowView: View {
    let task: NovaTask
    let isBusy: Bool
    let onToggle: () -> Void
    let onRename: (String) async -> Bool
    let onRepeat: () -> Void

    @State private var editing = false
    @State private var draft = ""
    @State private var showTrackNote = false
    @FocusState private var focused: Bool

    private var circleColor: Color {
        if task.isDone { return Theme.done }
        return task.overdue ? Theme.alert : Theme.accent
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .novaFont(22)
                    .foregroundColor(circleColor)
                    .frame(width: 44, height: 44)
                    .opacity(isBusy ? 0.4 : 1)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityLabel(task.isDone ? "Reopen \(task.displayTitle)" : "Complete \(task.displayTitle)")

            VStack(alignment: .leading, spacing: 5) {
                if editing {
                    editor
                } else {
                    Text(task.displayTitle)
                        .novaFont(14)
                        .foregroundColor(task.isDone ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(task.isDone)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        // The title line, the full width of the row. The badge line below has
                        // its own 44pt buttons, so the two never overlap.
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { startEditing() }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(task.isTrack ? "Comes from a track" : "Edit the title")
                }
                if showTrackNote {
                    Text("This title comes from its track. Change the track by voice or chat.")
                        .novaFont(10, design: .monospaced)
                        .foregroundColor(Theme.textSecondary)
                        .onTapGesture { showTrackNote = false }
                }
                badges
                if let link = task.link {
                    TaskLinkButton(link: link)
                }
            }
            .padding(.top, 11)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }

    // Return saves, the cross puts the old title back
    private var editor: some View {
        HStack(spacing: 6) {
            TextField("Title", text: $draft)
                .novaFont(14)
                .foregroundColor(Theme.textPrimary)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { save() }
                .onChange(of: draft) {
                    if draft.unicodeScalars.count > 200 {
                        draft = String(String.UnicodeScalarView(draft.unicodeScalars.prefix(200)))
                    }
                }
            Button {
                cancel()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .novaFont(14)
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 32, height: 28)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Cancel editing")
        }
    }

    private func startEditing() {
        guard !isBusy else { return }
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

    @ViewBuilder
    private var badges: some View {
        if task.dueDate != nil || task.mustDo || task.hasBlock || task.daily || task.isTrack {
            HStack(spacing: 4) {
                if let due = task.dueDate {
                    badge("Due \(TaskDate.display(due))",
                          color: task.overdue ? Theme.alert : Theme.textSecondary)
                } else if task.overdue {
                    badge("Overdue", color: Theme.alert)
                }
                if task.mustDo {
                    badge("Must do", color: Theme.speaking)
                }
                if task.hasBlock {
                    badge("Block", color: Theme.textSecondary, icon: "calendar")
                }
                if task.daily {
                    // Opens the detail sheet that changes the days or stops the repeat
                    Button(action: onRepeat) {
                        // 44pt tall with room around it: a thumb near the badge line must
                        // reach this button, not the title above it
                        badge(task.repeatLabel ?? "Daily", color: Theme.accent, icon: "repeat")
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Repeats \(task.repeatLabel ?? "daily"). Change")
                }
                if let track = task.track {
                    badge(track.name, color: Theme.textSecondary, icon: "point.topleft.down.to.point.bottomright.curvepath")
                }
            }
        }
    }

    private func badge(_ text: String, color: Color, icon: String? = nil) -> some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon).novaFont(9)
            }
            Text(text).novaFont(10, weight: .medium, design: .monospaced)
        }
        .foregroundColor(color)
    }
}

// The plus button's sheet: a title, today or backlog, an optional due date, or a repeat
private struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreated: () async -> Void

    @State private var title = ""
    @State private var place = "today"
    // "none", "daily" or "weekdays"
    @State private var repeatMode = "none"
    @State private var weekdays: Set<Int> = []
    @State private var hasDue = false
    @State private var due = Date()
    @State private var isSending = false
    @State private var error: String?

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var choice: TaskRepeat {
        switch repeatMode {
        case "daily": return .daily
        case "weekdays": return .weekdays(weekdays)
        default: return .none
        }
    }
    private var canSubmit: Bool {
        !trimmed.isEmpty && trimmed.unicodeScalars.count <= 200 && !isSending
            && choice.createBody(title: trimmed, place: place, dueDate: nil) != nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                Form {
                    Section {
                        TextField("Title", text: $title, axis: .vertical)
                            .novaFont(15)
                            .foregroundColor(Theme.textPrimary)
                            .lineLimit(1...4)
                            .onChange(of: title) {
                                if title.unicodeScalars.count > 200 {
                                    title = String(String.UnicodeScalarView(title.unicodeScalars.prefix(200)))
                                }
                            }
                    } footer: {
                        Text("\(title.unicodeScalars.count) of 200")
                            .novaFont(10, design: .monospaced)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .listRowBackground(Theme.surface)

                    Section {
                        Picker("Repeat", selection: $repeatMode) {
                            Text("None").tag("none")
                            Text("Daily").tag("daily")
                            Text("Days").tag("weekdays")
                        }
                        .pickerStyle(.segmented)
                        if repeatMode == "weekdays" {
                            WeekdayPicker(selection: $weekdays)
                        }
                    } header: {
                        Text("Repeat")
                            .novaFont(10, design: .monospaced)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .listRowBackground(Theme.surface)

                    // A repeating task has no day or due date
                    if repeatMode == "none" {
                        Section {
                            Picker("Where", selection: $place) {
                                Text("Today").tag("today")
                                Text("Backlog").tag("backlog")
                            }
                            .pickerStyle(.segmented)
                        }
                        .listRowBackground(Theme.surface)

                        Section {
                            Toggle("Due date", isOn: $hasDue)
                                .tint(Theme.accent)
                                .foregroundColor(Theme.textPrimary)
                            if hasDue {
                                DatePicker("Due", selection: $due, displayedComponents: .date)
                                    .foregroundColor(Theme.textPrimary)
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }

                    if let error {
                        Section {
                            Text(error)
                                .novaFont(12, design: .monospaced)
                                .foregroundColor(Theme.alert)
                        }
                        .listRowBackground(Theme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("New task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(Theme.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await submit() } }
                        .foregroundColor(canSubmit ? Theme.accent : Theme.textSecondary)
                        .disabled(!canSubmit)
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }

    private func submit() async {
        isSending = true
        error = nil
        do {
            let dueString = hasDue && repeatMode == "none" ? TaskDate.string(fromPicker: due) : nil
            _ = try await APIService.createTask(title: trimmed, repeat: choice, where: place, dueDate: dueString)
            await onCreated()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            // The Pi may have saved it before the answer was lost, so read it again
            await onCreated()
        }
        isSending = false
    }
}

// Seven toggles, Monday first. The values are ISO weekdays, 7 is Sunday.
private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(TaskRepeat.pickerOrder, id: \.day) { item in
                let on = selection.contains(item.day)
                Button {
                    if on { selection.remove(item.day) } else { selection.insert(item.day) }
                } label: {
                    Text(item.letter)
                        .novaFont(13, weight: .bold, design: .monospaced)
                        .foregroundColor(on ? Theme.background : Theme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(on ? Theme.accent : Theme.textSecondary.opacity(0.2)))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

// A recurring row's detail: change its days or stop it. A track's task can change its
// days (the track's schedule) but not stop; the track is stopped by voice or chat.
private struct RepeatSheet: View {
    @Environment(\.dismiss) private var dismiss
    let task: NovaTask
    let onSave: (TaskPatch) async -> Bool

    @State private var weekdays: Set<Int>
    @State private var isSending = false

    init(task: NovaTask, onSave: @escaping (TaskPatch) async -> Bool) {
        self.task = task
        self.onSave = onSave
        // Null weekdays means every day
        _weekdays = State(initialValue: Set(task.weekdays ?? Array(1...7)))
    }

    private var changed: Bool { weekdays != Set(task.weekdays ?? Array(1...7)) }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                Form {
                    Section {
                        Text(task.displayTitle)
                            .novaFont(15)
                            .foregroundColor(Theme.textPrimary)
                        HStack(spacing: 4) {
                            Image(systemName: "repeat").novaFont(10)
                            Text(task.repeatLabel ?? "Daily")
                                .novaFont(11, design: .monospaced)
                        }
                        .foregroundColor(Theme.textSecondary)
                    }
                    .listRowBackground(Theme.surface)

                    Section {
                        WeekdayPicker(selection: $weekdays)
                    } header: {
                        Text("Days")
                            .novaFont(10, design: .monospaced)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .listRowBackground(Theme.surface)

                    if !task.isTrack {
                        Section {
                            Button("Stop repeating", role: .destructive) {
                                Task { await send(.stopRepeat) }
                            }
                            .disabled(isSending)
                        }
                        .listRowBackground(Theme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Repeat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(Theme.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    let ok = changed && !weekdays.isEmpty && !isSending
                    Button("Save") { Task { await send(.weekdays(Array(weekdays))) } }
                        .foregroundColor(ok ? Theme.accent : Theme.textSecondary)
                        .disabled(!ok)
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium])
    }

    // The sheet closes either way: the tab shows the undo toast or the reason it failed
    private func send(_ patch: TaskPatch) async {
        isSending = true
        _ = await onSave(patch)
        isSending = false
        dismiss()
    }
}

#Preview {
    TasksTabView()
}
