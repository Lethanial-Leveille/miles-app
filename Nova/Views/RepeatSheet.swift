import SwiftUI

// A recurring row's detail, opened from its repeat badge on Today: change its days or stop it.
// A track's task can change its days (the track's schedule) but not stop; the track is stopped
// by voice or chat. The same sheet as main's Tasks tab; a system sheet, so it keeps the iOS 26
// look. Stop repeating is a plain button, not a red one (no red anywhere): the undo toast is
// its safety net.
struct RepeatSheet: View {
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
                            .novaText(Theme.TypeSize.body)
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 4) {
                            Image(systemName: "repeat").fontWeight(Theme.Icon.weight)
                            Text(task.repeatLabel ?? "Daily")
                        }
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                    }
                    .listRowBackground(Theme.surface)

                    Section {
                        WeekdayPicker(selection: $weekdays)
                    } header: {
                        Text("Days")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }
                    .listRowBackground(Theme.surface)

                    if !task.isTrack {
                        Section {
                            Button("Stop repeating") {
                                Task { await send(.stopRepeat) }
                            }
                            .foregroundStyle(Theme.textPrimary)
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
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    let ok = changed && !weekdays.isEmpty && !isSending
                    Button("Save") { Task { await send(.weekdays(Array(weekdays))) } }
                        .foregroundStyle(ok ? Theme.accent : Theme.textMuted)
                        .disabled(!ok)
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium])
    }

    // The sheet closes either way: Today shows the undo toast or the reason it failed
    private func send(_ patch: TaskPatch) async {
        isSending = true
        _ = await onSave(patch)
        isSending = false
        dismiss()
    }
}

// Seven toggles, Monday first. The values are ISO weekdays, 7 is Sunday. Each is a circle, cyan
// with dark text when chosen and the selected surface when not, in a 44 point high tap area
// that takes its seventh of the row.
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    private static let circle: CGFloat = 36

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TaskRepeat.pickerOrder, id: \.day) { item in
                let on = selection.contains(item.day)
                Button {
                    if on { selection.remove(item.day) } else { selection.insert(item.day) }
                } label: {
                    Text(item.letter)
                        .novaText(Theme.TypeSize.control, weight: .semibold)
                        .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(Theme.TypeSize.smallLabelMinScale)
                        .frame(width: Self.circle, height: Self.circle)
                        .background(Circle().fill(on ? Theme.accent : Theme.selected))
                        // The tap reaches the whole share of the row, 44 points high
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        // Seven circles have to fit across the sheet, so they stop growing their text here
        .dynamicTypeSize(...Theme.Rows.weekMaxTextSize)
    }
}
