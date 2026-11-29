import SwiftUI

// Today's Add a task sheet: a title, today or backlog, and an optional due date. A system
// sheet, so it keeps the default iOS look until piece 4 restyles its fields.
struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreated: () async -> Void

    @State private var title = ""
    @State private var place = "today"
    @State private var hasDue = false
    @State private var due = Date()
    @State private var isSending = false
    @State private var error: String?

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSubmit: Bool { !trimmed.isEmpty && trimmed.unicodeScalars.count <= 200 && !isSending }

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
                            .foregroundColor(Theme.textMuted)
                    }
                    .listRowBackground(Theme.surface)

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
                        .foregroundColor(canSubmit ? Theme.accent : Theme.textMuted)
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
            let dueString = hasDue ? TaskDate.string(fromPicker: due) : nil
            _ = try await APIService.createTask(title: trimmed, where: place, dueDate: dueString)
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
