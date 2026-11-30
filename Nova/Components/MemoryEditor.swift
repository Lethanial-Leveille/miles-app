import SwiftUI

// The sheet for writing a memory, new or edited. save throws so the server's reason, like
// "That memory is already stored", lands under the text instead of closing the sheet.
// Given combine, it merges two memories: it can ask the Pi for one sentence holding both,
// and opening it empty asks straight away. Cancel stores nothing, since a draft never does.
struct MemoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    // Said under the field when saving does more than save, like approving a pending memory
    var note: String? = nil
    var combine: (() async throws -> MergeDraft)? = nil
    let save: (String) async throws -> Void

    @State private var text: String
    @State private var isSaving = false
    @State private var isDrafting = false
    @State private var draftNote: String?
    @State private var errorMessage: String?
    @FocusState private var focused: Bool
    private let original: String

    init(title: String, initial: String = "", note: String? = nil,
         combine: (() async throws -> MergeDraft)? = nil,
         save: @escaping (String) async throws -> Void) {
        self.title = title
        self.note = note
        self.combine = combine
        self.save = save
        self.original = initial
        _text = State(initialValue: initial)
    }

    private var isMerge: Bool { combine != nil }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    // A merge may keep the prefilled wording as it is: replacing the stored memory with the
    // pending one word for word is the whole point of Replace it
    private var canSave: Bool {
        !isSaving && !isDrafting && !trimmed.isEmpty && (isMerge || trimmed != original)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    Text(title)
                        .novaDisplay()
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Theme.Space.cardPadding)

                    TextEditor(text: $text)
                        .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.accent)
                        .scrollContentBackground(.hidden)
                        .padding(Theme.Space.buttonGap)
                        .frame(minHeight: 140, maxHeight: 260)
                        .background(Theme.surface,
                                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                                .strokeBorder(focused ? Theme.accent : Theme.border,
                                              lineWidth: Theme.Size.hairline)
                        }
                        .focused($focused)
                        .disabled(isDrafting)
                        .opacity(isDrafting ? 0.5 : 1)
                        .accessibilityIdentifier("memory.editor.text")

                    if isDrafting {
                        Text("Writing one version of both")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }

                    if isMerge {
                        PillButton("Combine both", kind: .secondary) { Task { await draft() } }
                            .disabled(isDrafting || isSaving)
                    }

                    Text(isMerge
                         ? "Replaces both with this one. The older wording stays in its history."
                         : "Stored exactly as written. Nova treats it as something you told her.")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)

                    if let draftNote {
                        Text(draftNote)
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                    }
                    if let note {
                        Text(note)
                            .novaCaption()
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if let errorMessage {
                        NoticeLine(text: errorMessage)
                    }

                    PillButtonPair {
                        PillButton(isSaving ? "Saving" : "Save") { Task { await commit() } }
                            .disabled(!canSave)
                            .accessibilityIdentifier("memory.editor.save")
                    } second: {
                        PillButton("Cancel", kind: .secondary) { dismiss() }
                            .accessibilityIdentifier("memory.editor.cancel")
                    }
                    .padding(.top, Theme.Space.gap)
                }
                .padding(.horizontal, Theme.Space.margin)
                .padding(.bottom, Theme.Space.margin)
            }
        }
        .task {
            // With nothing to start from, the draft is the starting point
            if isMerge && original.isEmpty {
                await draft()
            }
            focused = true
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func draft() async {
        guard let combine else { return }
        isDrafting = true
        errorMessage = nil
        draftNote = nil
        do {
            let draft = try await combine()
            text = draft.content
            if !draft.drafted {
                draftNote = "Could not write a combined version, so this starts from the longer memory."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isDrafting = false
    }

    private func commit() async {
        isSaving = true
        errorMessage = nil
        do {
            try await save(trimmed)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
        isSaving = false
    }
}
