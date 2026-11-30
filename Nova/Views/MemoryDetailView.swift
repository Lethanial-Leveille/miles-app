import SwiftUI

// One memory and every wording it has had. An edit never rewrites a row on the Pi: it saves
// a new one and links the old, so the id this screen follows changes with each edit.
//
// The wording history is the screen's one read, with the four states of contract 7.5. Deleting
// moved here from the old list's swipe, and asks first.
struct MemoryDetailView: View {
    let memory: Memory
    // Lets Memory Bank reload, since the edited memory now has a different id
    let onChange: () async -> Void

    @EnvironmentObject private var cache: ScreenCache
    @Environment(\.dismiss) private var dismiss
    @State private var currentID: Int
    @State private var isEditing = false
    @State private var confirmingDelete = false
    @State private var actionError: String?

    init(memory: Memory, onChange: @escaping () async -> Void) {
        self.memory = memory
        self.onChange = onChange
        _currentID = State(initialValue: memory.id)
    }

    private var key: String { "memory.history.\(currentID)" }
    private var fetched: Fetched<[MemoryVersion]> { cache.fetched(key, as: [MemoryVersion].self) }

    // The chain comes newest first, so its head is what the memory says now
    private var currentText: String { fetched.value?.first?.content ?? memory.content }
    private var earlier: [MemoryVersion] { Array((fetched.value ?? []).dropFirst()) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    current
                    if let actionError {
                        NoticeLine(text: actionError)
                    }
                    history
                    PillButton("Delete this memory", kind: .secondary) { confirmingDelete = true }
                        .padding(.top, Theme.Space.gap)
                        .accessibilityIdentifier("memory.delete")
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar {
                ScreenHeader(title: "Memory", padded: false) {
                    Button { isEditing = true } label: {
                        Text("Edit")
                            .novaText(Theme.TypeSize.control)
                            .foregroundStyle(Theme.accent)
                            .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(fetched.value == nil)
                    .accessibilityIdentifier("memory.detail.edit")
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: currentID) { await load() }
        .sheet(isPresented: $isEditing) {
            MemoryEditor(title: "Edit memory", initial: currentText,
                         note: "The current wording is kept below as history.") { text in
                let edit = try await APIService.editMemory(id: currentID, content: text)
                if edit.changed {
                    currentID = edit.id
                    await load()
                    await onChange()
                }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Delete this memory?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            // No destructive role: the system draws that in red, which this app never shows
            Button("Delete") { Task { await delete() } }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Nova forgets it. Its earlier wording goes with it.")
        }
    }

    // What it says now, with when it was saved when the history has said
    private var current: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(currentText)
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.body)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let saved = fetched.value?.first?.createdDate {
                    Text("Saved \(stamp(saved))")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
                if let caption = MemoryTopics.caption(for: memory) {
                    Text(MemoryTopics.display(caption))
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
    }

    @ViewBuilder
    private var history: some View {
        SectionLabel("Earlier wording")
            .padding(.top, Theme.Space.gap / 2)
        SectionBody(fetched: fetched, failureMessage: "Could not load its history.",
                    retry: { Task { await retry() } }, placeholderRows: 2) { _ in
            if earlier.isEmpty {
                EmptyLine(text: "Never changed. If you edit it, the old wording is kept here.")
            } else {
                CardGroup {
                    ForEach(earlier) { version in versionRow(version) }
                }
            }
        }
    }

    private func versionRow(_ version: MemoryVersion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(version.content)
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textMuted)
                .strikethrough(true, color: Theme.textMuted.opacity(0.5))
                .textSelection(.enabled)
                .multilineTextAlignment(.leading)

            let dates = [version.createdDate.map { "Saved \(stamp($0))" },
                         version.supersededDate.map { "Replaced \(stamp($0))" }].compactMap { $0 }
            if !dates.isEmpty {
                Text(dates.joined(separator: ", "))
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.gap)
        .accessibilityElement(children: .combine)
    }

    private func stamp(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    private func load() async {
        await cache.load(key, as: [MemoryVersion].self) {
            try await APIService.fetchMemoryHistory(id: currentID)
        }
    }

    private func retry() async {
        await cache.retry(key, as: [MemoryVersion].self) {
            try await APIService.fetchMemoryHistory(id: currentID)
        }
    }

    private func delete() async {
        actionError = nil
        do {
            try await APIService.deleteMemory(id: currentID)
            await onChange()
            dismiss()
        } catch {
            actionError = "Could not delete it. \(error.localizedDescription)"
        }
    }
}
