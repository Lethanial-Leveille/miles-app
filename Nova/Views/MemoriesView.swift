import SwiftUI

// Memory2: search, "Nova noticed, keep it?" with Keep and Discard, topic chips, then the known
// memories. Pending memories, possible duplicates and the editor all stay: a pending memory that
// reads like a stored one shows it beside, and a pair of stored ones can be merged, kept both or
// cut to one. The chips come from the categories that are present (none when fewer than two), and
// a memory's caption is its category only, since the Pi stores no saved date.
//
// Each section keeps the four states of contract 7.5. The last result is held in the shell's
// in memory cache, so a return visit shows it at once and refreshes quietly.
struct MemoriesView: View {
    // Everything one read of the bank returns
    struct Bank {
        var memories: [Memory]
        var total: Int
        var pending: [Memory]
        var pairs: [MemoryPair]
    }

    static let cacheKey = "memory"
    private static let pageSize = 50

    @EnvironmentObject private var cache: ScreenCache
    @State private var isLoadingMore = false
    @State private var actionError: String?
    @State private var isAdding = false
    // The pending memory whose editor is open
    @State private var editingPending: Memory?
    // The two memories whose merge editor is open
    @State private var merging: MergeRequest?
    @State private var topic: String?
    @State private var query = ""
    // A known memory asked to be deleted from its row's long press, until he confirms
    @State private var deleting: Memory?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Rows added or removed spring in; with Reduce Motion on they crossfade
    private var listAnimation: Animation { reduceMotion ? Theme.Motion.crossfade : Theme.Motion.standard }
    #if DEBUG
    @State private var debugOpened = false
    #endif

    private var fetched: Fetched<Bank> { cache.fetched(Self.cacheKey, as: Bank.self) }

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
                    content
                }
                .padding(.horizontal, Theme.Space.margin)
                .animation(listAnimation, value: fetched.value?.pending.map(\.id))
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar {
                ScreenHeader(title: "Memory", padded: false) {
                    RoundIconButton("plus", accessibilityLabel: "Add memory", style: .glass) {
                        isAdding = true
                    }
                    .disabled(fetched.value == nil)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        #if DEBUG
        // -novaStartScreen memorydetail opens the first memory, for the screenshots
        .navigationDestination(isPresented: $debugOpened) {
            if let first = fetched.value?.memories.first {
                MemoryDetailView(memory: first) { await load() }
            }
        }
        .onChange(of: fetched.value?.memories.count) { _, count in
            if DebugLaunch.startScreen == "memorydetail", count != nil, !debugOpened { debugOpened = true }
        }
        #endif
        .confirmationDialog("Delete this memory?", isPresented: Binding(get: { deleting != nil },
                                                                         set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            // No destructive role: the system draws that in red, which this app never shows
            Button("Delete") {
                if let memory = deleting { delete(memory) }
                deleting = nil
            }
            Button("Keep it", role: .cancel) { deleting = nil }
        } message: {
            Text("Nova forgets it. Its earlier wording goes with it.")
        }
        .sheet(isPresented: $isAdding) {
            MemoryEditor(title: "New memory") { text in
                try await APIService.addMemory(content: text)
                await load()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $editingPending) { memory in
            MemoryEditor(title: "Edit memory", initial: memory.content,
                         note: "Saving your wording also approves it.") { text in
                _ = try await APIService.editMemory(id: memory.id, content: text)
                await load()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $merging) { request in
            MemoryEditor(title: request.title, initial: request.initial,
                         combine: { try await APIService.draftMerge(aID: request.keepID, bID: request.dropID) }) { text in
                _ = try await APIService.mergeMemories(keepID: request.keepID, dropID: request.dropID, content: text)
                await load()
            }
            .presentationDetents([.medium, .large])
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let bank = fetched.value {
            if fetched.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
            NovaSearchField(prompt: "Search what Nova knows", text: $query, identifier: "memory.search")
                .padding(.top, Theme.Space.gap / 2)
            if bank.memories.isEmpty && bank.pending.isEmpty {
                EmptyLine(text: "No memories yet. Tell Nova something to remember, or add one with the plus button.")
            }
            if !bank.pending.isEmpty { pendingSection(bank.pending) }
            if !bank.pairs.isEmpty { duplicatesSection(bank.pairs) }
            knownSection(bank)
        } else if let failure = fetched.failure {
            SectionFailure(message: "Could not load your memories. \(failure)") {
                Task { await retry() }
            }
        } else {
            PlaceholderGroup()
        }
    }

    // MARK: Pending

    private func pendingSection(_ pending: [Memory]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Nova noticed, keep it?", tint: Theme.accent)
                .padding(.top, Theme.Space.gap / 2)
            VStack(spacing: 0) {
                ForEach(Array(pending.enumerated()), id: \.element.id) { index, memory in
                    if index > 0 {
                        Rectangle().fill(Theme.hairline).frame(height: Theme.Size.hairline)
                            .padding(.horizontal, Theme.Rows.separatorInset)
                    }
                    pendingRow(memory)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .background(Theme.approvalBackground,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.approvalBorder, lineWidth: Theme.Size.hairline)
            }
        }
    }

    private func pendingRow(_ memory: Memory) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
            Text(memory.content)
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let caption = MemoryTopics.caption(for: memory) {
                Text(MemoryTopics.display(caption))
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
            if let stored = memory.similarTo {
                MemoryQuote(label: "Already stored", content: stored.content)
                PillButton("Replace it", kind: .secondary) {
                    merging = MergeRequest(keepID: stored.id, dropID: memory.id,
                                           title: "Replace memory", initial: memory.content)
                }
                .accessibilityIdentifier("memory.replace.\(memory.id)")
                PillButtonPair {
                    PillButton("Keep both") { keepBoth(memory, stored: stored) }
                        .accessibilityIdentifier("memory.keepBoth.\(memory.id)")
                } second: {
                    PillButton("Discard", kind: .secondary) { reject(memory) }
                        .accessibilityIdentifier("memory.discard.\(memory.id)")
                }
            } else {
                PillButtonPair {
                    PillButton("Keep") { approve(memory) }
                        .accessibilityIdentifier("memory.keep.\(memory.id)")
                } second: {
                    PillButton("Discard", kind: .secondary) { reject(memory) }
                        .accessibilityIdentifier("memory.discard.\(memory.id)")
                }
            }
            // Nova's guess is often almost right; fixing the wording is quicker than rejecting
            // it and adding a new one. This was a swipe on the old list.
            Button { editingPending = memory } label: {
                Text("Change the wording")
                    .novaText(Theme.TypeSize.control)
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("memory.edit.\(memory.id)")
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.gap)
    }

    // MARK: Duplicates

    private func duplicatesSection(_ pairs: [MemoryPair]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            SectionLabel("Possible duplicates")
                .padding(.top, Theme.Space.gap / 2)
            ForEach(pairs) { pair in
                DuplicatePairCard(
                    pair: pair,
                    onMerge: {
                        // Opens empty so the editor drafts straight away
                        merging = MergeRequest(keepID: pair.a.id, dropID: pair.b.id,
                                               title: "Merge memories", initial: "")
                    },
                    onKeepBoth: { keepBoth(pair) },
                    onKeepOne: { kept in keepOne(kept, of: pair) }
                )
                .transition(.opacity)
            }
        }
    }

    // MARK: Known memories

    @ViewBuilder
    private func knownSection(_ bank: Bank) -> some View {
        let chips = MemoryTopics.chips(for: bank.memories)
        let selected = MemoryTopics.effective(topic, chips: chips)
        let shown = MemoryTopics.apply(bank.memories, topic: selected, query: query)

        if !chips.isEmpty {
            TopicChips(topics: chips, selection: $topic)
                .padding(.top, Theme.Space.gap / 2)
        }

        if shown.isEmpty {
            if !bank.memories.isEmpty {
                // More may still match on pages not loaded yet, so say what was searched
                let moreToLoad = bank.memories.count < bank.total
                EmptyLine(text: moreToLoad
                          ? "None of the \(bank.memories.count) loaded memories match."
                          : emptyFilterWords(selected: selected))
                if moreToLoad {
                    CardGroup {
                        Button { Task { await loadMore() } } label: {
                            MenuRowLabel(title: isLoadingMore ? "Loading" : "Show more", showsChevron: false)
                        }
                        .buttonStyle(MenuRowStyle())
                        .disabled(isLoadingMore)
                    }
                }
            }
        } else {
            CardGroup {
                ForEach(shown) { memory in
                    NavigationLink {
                        MemoryDetailView(memory: memory) { await load() }
                    } label: {
                        MenuRowLabel(title: memory.content,
                                     detail: MemoryTopics.caption(for: memory).map(MemoryTopics.display))
                    }
                    .buttonStyle(MenuRowStyle())
                    .contextMenu {
                        Button { deleting = memory } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .onAppear {
                        if selected == nil, query.isEmpty, memory.id == bank.memories.last?.id {
                            Task { await loadMore() }
                        }
                    }
                    .accessibilityIdentifier("memory.row.\(memory.id)")
                    .transition(.opacity)
                }
                if bank.memories.count < bank.total {
                    Button { Task { await loadMore() } } label: {
                        MenuRowLabel(title: isLoadingMore ? "Loading" : "Show more", showsChevron: false)
                    }
                    .buttonStyle(MenuRowStyle())
                    .disabled(isLoadingMore)
                }
            }
            .animation(listAnimation, value: shown.map(\.id))
            if selected != nil || !query.isEmpty, shown.count < bank.memories.count {
                Text("\(shown.count) of \(bank.memories.count) loaded memories match")
                    .novaCaption()
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }

    private func emptyFilterWords(selected: String?) -> String {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty, let selected {
            return "No \(MemoryTopics.display(selected).lowercased()) memory matches \"\(words)\"."
        }
        if !words.isEmpty { return "No memory matches \"\(words)\"." }
        if let selected { return "No memory is filed under \(MemoryTopics.display(selected))." }
        return "No memories to show."
    }

    // MARK: Data loading

    private func readBank() async throws -> Bank {
        async let page = APIService.fetchMemories(limit: Self.pageSize, offset: 0)
        async let queued = APIService.fetchPendingMemories()
        // Only suggestions, so a failure here hides the section instead of the whole bank
        async let similar = try? APIService.fetchSimilarMemories()
        let (firstPage, pendingRows) = try await (page, queued)
        return Bank(memories: firstPage.memories, total: firstPage.total,
                    pending: pendingRows, pairs: await similar ?? [])
    }

    private func load() async {
        await cache.load(Self.cacheKey, as: Bank.self) { try await readBank() }
    }

    private func retry() async {
        await cache.retry(Self.cacheKey, as: Bank.self) { try await readBank() }
    }

    private func loadMore() async {
        guard !isLoadingMore, let bank = fetched.value, bank.memories.count < bank.total else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await APIService.fetchMemories(limit: Self.pageSize, offset: bank.memories.count)
            cache.update(Self.cacheKey, as: Bank.self) { bank in
                // An approval between pages shifts every later offset by one, so skip ids already shown
                let shown = Set(bank.memories.map(\.id))
                bank.memories.append(contentsOf: page.memories.filter { !shown.contains($0.id) })
                // An empty page means the count moved under us; trust what is loaded so paging stops
                bank.total = page.memories.isEmpty ? bank.memories.count : page.total
            }
        } catch {
            actionError = "Could not load more. \(error.localizedDescription)"
        }
    }

    // MARK: Actions

    private func removePending(_ memory: Memory) {
        cache.update(Self.cacheKey, as: Bank.self) { $0.pending.removeAll { $0.id == memory.id } }
    }

    private func approve(_ memory: Memory) {
        actionError = nil
        removePending(memory)
        Task {
            do {
                try await APIService.approveMemory(id: memory.id)
            } catch {
                actionError = "Could not keep it. \(error.localizedDescription)"
            }
            // Reload either way: success moves the row into the known list, failure puts it back
            await load()
        }
    }

    private func reject(_ memory: Memory) {
        actionError = nil
        removePending(memory)
        Task {
            do {
                try await APIService.deleteMemory(id: memory.id)
            } catch {
                actionError = "Could not discard it. \(error.localizedDescription)"
                await load()
            }
        }
    }

    // Dismiss before approving, so the fact he just judged never shows up as a possible
    // duplicate of the one it was judged against
    private func keepBoth(_ memory: Memory, stored: MemoryRef) {
        actionError = nil
        removePending(memory)
        Task {
            do {
                try await APIService.dismissSimilar(aID: stored.id, bID: memory.id)
                try await APIService.approveMemory(id: memory.id)
            } catch {
                actionError = "Could not keep both. \(error.localizedDescription)"
            }
            await load()
        }
    }

    private func keepBoth(_ pair: MemoryPair) {
        actionError = nil
        cache.update(Self.cacheKey, as: Bank.self) { $0.pairs.removeAll { $0.id == pair.id } }
        Task {
            do {
                try await APIService.dismissSimilar(aID: pair.a.id, bID: pair.b.id)
            } catch {
                actionError = "Could not keep both. \(error.localizedDescription)"
            }
            await load()
        }
    }

    private func keepOne(_ kept: MemoryRef, of pair: MemoryPair) {
        actionError = nil
        let other = kept.id == pair.a.id ? pair.b : pair.a
        cache.update(Self.cacheKey, as: Bank.self) { $0.pairs.removeAll { $0.id == pair.id } }
        Task {
            do {
                try await APIService.deleteMemory(id: other.id)
            } catch {
                actionError = "Could not delete it. \(error.localizedDescription)"
            }
            // Reload either way: one memory can sit in several pairs, and those went with it
            await load()
        }
    }

    private func delete(_ memory: Memory) {
        actionError = nil
        cache.update(Self.cacheKey, as: Bank.self) { bank in
            bank.memories.removeAll { $0.id == memory.id }
            bank.total = max(bank.total - 1, bank.memories.count)
        }
        Task {
            do {
                try await APIService.deleteMemory(id: memory.id)
            } catch {
                // The list already dropped the row, so reload rather than show something false
                actionError = "Could not delete it. \(error.localizedDescription)"
            }
            await load()
        }
    }
}

// MARK: Pieces

// Two stored memories that may say the same thing. Both texts are shown whole, since reading
// them is the entire decision.
private struct DuplicatePairCard: View {
    let pair: MemoryPair
    let onMerge: () -> Void
    let onKeepBoth: () -> Void
    let onKeepOne: (MemoryRef) -> Void

    // Keep one deletes the other, so it takes a second tap on the one to keep
    @State private var choosing = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Space.buttonGap) {
                side(pair.a, label: "Older")
                side(pair.b, label: "Newer")

                if choosing {
                    NoticeLine(text: "Tap the one to keep. The other is deleted.")
                    PillButton("Cancel", kind: .secondary) { choosing = false }
                        .accessibilityIdentifier("memory.pair.cancel")
                } else {
                    // Keep both is the most common answer, so it sits beside Merge at the same size
                    PillButtonPair {
                        PillButton("Merge", action: onMerge)
                            .accessibilityIdentifier("memory.pair.merge")
                    } second: {
                        PillButton("Keep both", kind: .secondary, action: onKeepBoth)
                            .accessibilityIdentifier("memory.pair.keepBoth")
                    }
                    PillButton("Keep one", kind: .secondary) { choosing = true }
                        .accessibilityIdentifier("memory.pair.keepOne")
                }
            }
        }
    }

    @ViewBuilder
    private func side(_ memory: MemoryRef, label: String) -> some View {
        if choosing {
            Button { onKeepOne(memory) } label: {
                MemoryQuote(label: "Keep the \(label.lowercased())", content: memory.content, highlighted: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("memory.pair.keep.\(memory.id)")
        } else {
            MemoryQuote(label: label, content: memory.content)
        }
    }
}

// A memory quoted inside a card, with a small label over it
private struct MemoryQuote: View {
    let label: String
    let content: String
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .textCase(.uppercase)
                .novaLabel()
                .foregroundStyle(highlighted ? Theme.accent : Theme.textMuted)
            Text(content)
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.buttonGap + 2)
        .frame(minHeight: Theme.Size.minTouch)
        .background(Theme.surfaceRaised,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous)
                .strokeBorder(highlighted ? Theme.accent : Color.clear, lineWidth: Theme.Size.hairline)
        }
        .contentShape(Rectangle())
    }
}

// Which two memories a merge editor joins. keep is superseded by the new text; drop is deleted.
private struct MergeRequest: Identifiable {
    let keepID: Int
    let dropID: Int
    let title: String
    // Empty means the editor starts from a draft of both
    let initial: String

    var id: String { "\(keepID)-\(dropID)" }
}
