import SwiftUI

// The week from the start of today across every calendar Nova reads ("Whole week" from Today).
// Only MILES calendar events can be changed here, the same rule Nova follows by voice, and the Pi
// enforces it. It reads the same in memory week Today does (ScheduleStore), so it opens with the
// last result at once and refreshes quietly, and has the four states of contract 7.5.
struct CalendarView: View {
    @EnvironmentObject private var schedule: ScheduleStore
    // The Pi's own sentence about the last change, like "Moved Gym to 4 PM"
    @State private var lastResult: String?
    @State private var editing: CalendarEvent?

    private let days = ScheduleStore.days

    // Every day of the window, empty ones included, so a free day reads as free
    private func sections(_ week: CalendarWeek) -> [(day: Date, events: [CalendarEvent])] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        // A multi day event that began before today is still happening, so it belongs under today
        let byDay = Dictionary(grouping: week.events) { max($0.day ?? today, today) }
        return (0..<days).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today).map { ($0, byDay[$0] ?? []) }
        }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    content
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await schedule.load() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Your week", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await schedule.load() }
        .sheet(item: $editing) { event in
            EventEditor(event: event) { result in
                lastResult = result
                await schedule.load()
            }
            .presentationDetents([.large])
        }
    }

    @ViewBuilder
    private var content: some View {
        let week = schedule.week
        if let value = week.value {
            if week.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
            if !value.unreadable.isEmpty {
                // A calendar Google refused would otherwise just look like a quiet week
                NoticeLine(text: "Could not read \(value.unreadable.joined(separator: ", ")). This week may be missing events.")
            }
            if let lastResult {
                Text(lastResult)
                    .novaCaption()
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(sections(value), id: \.day) { section in
                SectionLabel(dayTitle(section.day))
                    .padding(.top, Theme.Space.gap / 2)
                if section.events.isEmpty {
                    EmptyLine(text: "Nothing scheduled")
                } else {
                    CardGroup {
                        ForEach(section.events) { event in
                            EventRow(event: event) { editing = event }
                        }
                    }
                }
            }
        } else if let failure = week.failure {
            // A 502 carries Google's reason, which is the thing to see when a token expires
            SectionFailure(message: "Could not load your week. \(failure)") {
                Task { await schedule.retry() }
            }
        } else {
            PlaceholderGroup()
        }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        let date = day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if calendar.isDateInToday(day) { return "Today, \(date)" }
        if calendar.isDateInTomorrow(day) { return "Tomorrow, \(date)" }
        return date
    }
}

// MARK: Row

// A stripe down the edge (cyan for a MILES event that can be changed here, muted grey for every
// other calendar), the time, the title, and the calendar's name
private struct EventRow: View {
    let event: CalendarEvent
    let onEdit: () -> Void

    var body: some View {
        if event.editable {
            Button(action: onEdit) { content }
                .buttonStyle(MenuRowStyle())
                .accessibilityHint("Edit this event")
        } else {
            content
        }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: Theme.Space.gap) {
            RoundedRectangle(cornerRadius: Theme.Rows.stripeRadius)
                .fill(event.editable ? Theme.accent : Theme.textMuted)
                .frame(width: Theme.Rows.stripe)
                .accessibilityHidden(true)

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
            .frame(maxWidth: .infinity, alignment: .leading)

            if event.editable {
                Image(systemName: "pencil")
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Rows.eventPaddingV)
        .frame(maxWidth: .infinity, minHeight: Theme.Rows.menu, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // "2:00 PM to 3:00 PM, MILES, repeats"
    private var caption: String {
        var parts: [String] = []
        if event.allDay || event.startDate == nil {
            parts.append("All day")
        } else if let start = event.startDate {
            let first = start.formatted(date: .omitted, time: .shortened)
            if let end = event.endDate {
                parts.append("\(first) to \(end.formatted(date: .omitted, time: .shortened))")
            } else {
                parts.append(first)
            }
        }
        parts.append(event.calendar)
        if event.repeating { parts.append("repeats") }
        return parts.joined(separator: ", ")
    }
}

// MARK: Editor

struct EventEditor: View {
    @Environment(\.dismiss) private var dismiss
    let event: CalendarEvent
    // Receives the Pi's sentence about what happened
    let onDone: (String) async -> Void

    @State private var title: String
    @State private var start: Date
    @State private var end: Date
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false

    private let originalStart: Date
    private let originalEnd: Date

    init(event: CalendarEvent, onDone: @escaping (String) async -> Void) {
        self.event = event
        self.onDone = onDone
        let first = event.startDate ?? .now
        let last = event.endDate ?? first.addingTimeInterval(3600)
        originalStart = first
        originalEnd = last
        _title = State(initialValue: event.title)
        _start = State(initialValue: first)
        _end = State(initialValue: last)
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var titleChanged: Bool { trimmedTitle != event.title }
    private var timesChanged: Bool { start != originalStart || end != originalEnd }
    private var canSave: Bool {
        !isWorking && !trimmedTitle.isEmpty && (titleChanged || timesChanged) && (event.allDay || end > start)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    Text("Edit event")
                        .novaDisplay()
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Theme.Space.cardPadding)

                    fieldLabel("Title")
                    TextField("", text: $title)
                        .novaText(Theme.TypeSize.body)
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.accent)
                        .padding(.horizontal, Theme.Space.cardPadding)
                        .frame(minHeight: 48)
                        .background(Theme.surface, in: Capsule())

                    if event.allDay {
                        note("An all day event can only have its title changed.")
                    } else {
                        fieldLabel("Starts")
                        DatePicker("", selection: $start)
                            .labelsHidden()
                            .tint(Theme.accent)
                            // Moving the start carries the end along, the same as "move it to 4" by voice
                            .onChange(of: start) { old, new in
                                end = end.addingTimeInterval(new.timeIntervalSince(old))
                            }

                        fieldLabel("Ends")
                        DatePicker("", selection: $end, in: start.addingTimeInterval(60)...)
                            .labelsHidden()
                            .tint(Theme.accent)
                    }

                    if event.repeating {
                        note("This event repeats. The change applies to this occurrence.")
                    }
                    note("Changes happen at once and are not part of Nova's spoken undo.")

                    if let errorMessage {
                        NoticeLine(text: errorMessage)
                    }

                    PillButtonPair {
                        PillButton(isWorking ? "Saving" : "Save") { Task { await save() } }
                            .disabled(!canSave)
                    } second: {
                        PillButton("Cancel", kind: .secondary) { dismiss() }
                    }
                    .padding(.top, Theme.Space.gap)

                    PillButton("Delete event", kind: .secondary) { confirmingDelete = true }
                        .disabled(isWorking)
                }
                .padding(.horizontal, Theme.Space.margin)
                .padding(.bottom, Theme.Space.margin)
            }
        }
        .interactiveDismissDisabled(isWorking)
        .confirmationDialog("Delete \(event.title)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            // No destructive role: the system draws that in red, which this app never shows
            Button("Delete") { Task { await delete() } }
            Button("Keep", role: .cancel) {}
        } message: {
            Text("It is removed from your MILES calendar right away.")
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        SectionLabel(text)
            .padding(.top, 4)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .novaCaption()
            .foregroundStyle(Theme.textMuted)
    }

    private func save() async {
        await run {
            // Only what changed goes up, so a title fix never rewrites the times
            try await APIService.changeEvent(
                id: event.id,
                title: titleChanged ? trimmedTitle : nil,
                start: timesChanged ? start : nil,
                end: timesChanged ? end : nil
            )
        }
    }

    private func delete() async {
        await run { try await APIService.deleteEvent(id: event.id) }
    }

    private func run(_ work: () async throws -> String) async {
        isWorking = true
        errorMessage = nil
        do {
            let result = try await work()
            await onDone(result)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isWorking = false
    }
}
