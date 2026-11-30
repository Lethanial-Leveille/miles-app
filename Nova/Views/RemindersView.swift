import SwiftUI

// Everything Nova is waiting to say: timers counting down, reminders with a time, and notes
// saved without one. The Pi already sorts them soonest first with notes last. Each one has a
// Cancel button (it was a swipe on the old list). The last result is kept in the shell's in
// memory cache, and the screen has the four states of contract 7.5.
struct RemindersView: View {
    @EnvironmentObject private var cache: ScreenCache
    static let cacheKey = "reminders"

    @State private var actionError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fetched: Fetched<[Reminder]> { cache.fetched(Self.cacheKey, as: [Reminder].self) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    if let actionError {
                        Button { self.actionError = nil } label: {
                            NoticeLine(text: actionError)
                                .frame(minHeight: Theme.Size.minTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Dismisses this message")
                    }
                    SectionBody(fetched: fetched, failureMessage: "Could not load your reminders.",
                                retry: { Task { await retry() } }) { reminders in
                        if reminders.isEmpty {
                            EmptyLine(text: "Nothing pending. Ask Nova to set a timer or remind you of something.")
                        } else {
                            group("Timers", reminders.filter(\.isTimer))
                            group("Reminders", reminders.filter { !$0.isTimer && $0.dueAt != nil })
                            group("Notes", reminders.filter { !$0.isTimer && $0.dueAt == nil })
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
                .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.standard,
                           value: fetched.value?.map(\.id))
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Reminders and timers", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    @ViewBuilder
    private func group(_ title: String, _ rows: [Reminder]) -> some View {
        if !rows.isEmpty {
            SectionLabel(title)
                .padding(.top, Theme.Space.gap / 2)
            CardGroup {
                ForEach(rows) { reminder in
                    ReminderRow(reminder: reminder) { cancel(reminder) }
                        .transition(.opacity)
                }
            }
        }
    }

    private func load() async {
        await cache.load(Self.cacheKey, as: [Reminder].self) { try await APIService.fetchReminders() }
    }

    private func retry() async {
        await cache.retry(Self.cacheKey, as: [Reminder].self) { try await APIService.fetchReminders() }
    }

    private func cancel(_ reminder: Reminder) {
        actionError = nil
        cache.update(Self.cacheKey, as: [Reminder].self) { $0.removeAll { $0.id == reminder.id } }
        Task {
            do {
                try await APIService.cancelReminder(id: reminder.id)
            } catch {
                // A 404 usually means it already fired, and the reload shows that truthfully
                actionError = "Could not cancel it. \(error.localizedDescription)"
                await load()
            }
        }
    }
}

private struct ReminderRow: View {
    let reminder: Reminder
    let onCancel: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.gap) {
            Image(systemName: reminder.isTimer ? "timer" : reminder.dueAt == nil ? "note.text" : "bell")
                .fontWeight(Theme.Icon.weight)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.content)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                if let due = reminder.dueDate, !reminder.isTimer {
                    Text(when(due))
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let due = reminder.dueDate, reminder.isTimer {
                // Only a timer is worth a ticking clock; a reminder days out just needs its time
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(countdown(to: due, now: context.date))
                        .novaText(Theme.TypeSize.body, weight: .medium)
                        .monospacedDigit()
                        .foregroundStyle(Theme.accent)
                }
            }

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.textMuted)
                    .frame(width: Theme.Size.minTouch, height: Theme.Size.minTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel \(reminder.content)")
        }
        .padding(.leading, Theme.Space.cardPadding)
        .padding(.trailing, Theme.Space.buttonGap / 2)
        .padding(.vertical, 6)
        .frame(minHeight: Theme.Rows.menu - 8)
    }

    private func countdown(to due: Date, now: Date) -> String {
        let left = Int(due.timeIntervalSince(now).rounded(.up))
        guard left > 0 else { return "Due" }
        let hours = left / 3600, minutes = left % 3600 / 60, seconds = left % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    private func when(_ due: Date) -> String {
        let calendar = Calendar.current
        let time = due.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(due) { return "Today, \(time)" }
        if calendar.isDateInTomorrow(due) { return "Tomorrow, \(time)" }
        let day = due.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return "\(day), \(time)"
    }
}
