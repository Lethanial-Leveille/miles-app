import SwiftUI

// Today's Add a task sheet, the same as main's Tasks tab plus sheet: a title, a repeat (none,
// daily or chosen days), and for a one time task today or backlog and an optional due date. A
// system sheet, so it keeps the iOS 26 look; only the text is in the app's type.
struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreated: () async -> Void

    // Swapped by the debug UI test fake so the sheet never reaches the network there
    static var create: (String, TaskRepeat, String, String?) async throws -> Void = { title, choice, place, due in
        _ = try await APIService.createTask(title: title, repeat: choice, where: place, dueDate: due)
    }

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
                            .novaText(Theme.TypeSize.body)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1...4)
                            .onChange(of: title) {
                                if title.unicodeScalars.count > 200 {
                                    title = String(String.UnicodeScalarView(title.unicodeScalars.prefix(200)))
                                }
                            }
                    } footer: {
                        Text("\(title.unicodeScalars.count) of 200")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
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
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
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
                                .foregroundStyle(Theme.textPrimary)
                            if hasDue {
                                DatePicker("Due", selection: $due, displayedComponents: .date)
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }

                    if let error {
                        Section {
                            NoticeLine(text: error)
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
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await submit() } }
                        .foregroundStyle(canSubmit ? Theme.accent : Theme.textMuted)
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
            try await Self.create(trimmed, choice, place, dueString)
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
