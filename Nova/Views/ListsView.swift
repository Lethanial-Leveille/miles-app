import SwiftUI

// Every list Nova keeps, from "add eggs to my grocery list". Adding stays voice only,
// so this screen reads and checks off; it never creates a list. The last result is kept in the
// shell's in memory cache, and the section has the four states of contract 7.5.
struct ListsView: View {
    @EnvironmentObject private var cache: ScreenCache
    static let cacheKey = "lists"

    @State private var debugOpened = false

    private var fetched: Fetched<[ShoppingList]> { cache.fetched(Self.cacheKey, as: [ShoppingList].self) }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    SectionBody(fetched: fetched, failureMessage: "Could not load your lists.",
                                retry: { Task { await retry() } }) { lists in
                        if lists.isEmpty {
                            EmptyLine(text: "No lists yet. Ask Nova to add something to a list, like eggs to your grocery list.")
                        } else {
                            CardGroup {
                                ForEach(lists) { list in
                                    NavigationLink {
                                        ListDetailView(list: list)
                                    } label: {
                                        MenuRowLabel(title: list.name,
                                                     detail: list.unchecked == 0 ? "All done" : "\(list.unchecked) left")
                                    }
                                    .buttonStyle(MenuRowStyle())
                                    .accessibilityIdentifier("list.row.\(list.id)")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Lists", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        // onAppear rather than task, so counts are fresh after checking items off inside a list
        .onAppear { Task { await load() } }
        #if DEBUG
        // -novaStartScreen listdetail opens the first list, for the screenshots
        .navigationDestination(isPresented: $debugOpened) {
            if let first = fetched.value?.first { ListDetailView(list: first) }
        }
        .onChange(of: fetched.value?.count) { _, count in
            if DebugLaunch.startScreen == "listdetail", count != nil, !debugOpened { debugOpened = true }
        }
        #endif
    }

    private func load() async {
        await cache.load(Self.cacheKey, as: [ShoppingList].self) { try await APIService.fetchLists() }
    }

    private func retry() async {
        await cache.retry(Self.cacheKey, as: [ShoppingList].self) { try await APIService.fetchLists() }
    }
}

// One list: what is left to get, and below it what was already bought. A tap moves an
// item between the two, and both routes are safe to repeat, so a retry is never an error.
struct ListDetailView: View {
    let list: ShoppingList

    @EnvironmentObject private var cache: ScreenCache
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var actionError: String?
    @State private var showBought = false

    private var key: String { "lists.items.\(list.id)" }
    private var fetched: Fetched<[ListItem]> { cache.fetched(key, as: [ListItem].self) }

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
                    SectionBody(fetched: fetched, failureMessage: "Could not load this list.",
                                retry: { Task { await retry() } }) { items in
                        content(items)
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await load() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: list.name, padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ items: [ListItem]) -> some View {
        let toGet = items.filter { !$0.checked }
        // The Pi sends these most recently checked first
        let bought = items.filter(\.checked)

        SectionLabel("To get")
        if toGet.isEmpty {
            EmptyLine(text: items.isEmpty ? "Nothing on this list yet. Ask Nova to add something."
                                           : "Nothing left to get.")
        } else {
            CardGroup {
                ForEach(toGet) { item in row(item) }
            }
        }

        if !bought.isEmpty {
            SectionLabel("Bought")
                .padding(.top, Theme.Space.gap)
            CardGroup {
                Button {
                    withAnimation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick) { showBought.toggle() }
                } label: {
                    HStack {
                        Text(showBought ? "Hide bought" : "Show bought (\(bought.count))")
                            .novaText(Theme.TypeSize.body)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 0)
                        Image(systemName: showBought ? "chevron.up" : "chevron.down")
                            .fontWeight(Theme.Icon.weight)
                            .foregroundStyle(Theme.ring)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Theme.Space.cardPadding)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTouch + 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MenuRowStyle())
                .accessibilityIdentifier("list.bought.toggle")
                if showBought {
                    ForEach(bought) { item in row(item) }
                }
            }
        }
    }

    private func row(_ item: ListItem) -> some View {
        Button {
            toggle(item)
        } label: {
            HStack(spacing: Theme.Rows.taskGap) {
                TickCircle(isDone: item.checked)
                Text(item.text)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(item.checked ? Theme.textMuted : Theme.textPrimary)
                    .strikethrough(item.checked, color: Theme.textMuted)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: Theme.Space.gap)
                if item.checked, let when = item.checkedDate {
                    Text(Self.when(when))
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.horizontal, Theme.Space.cardPadding)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: Theme.Rows.task, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle())
        .accessibilityLabel(item.checked ? "Put \(item.text) back on the list" : "Check off \(item.text)")
        .accessibilityIdentifier("list.item.\(item.id)")
    }

    private static func when(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func load() async {
        await cache.load(key, as: [ListItem].self) {
            try await APIService.fetchListItems(listID: list.id, includeChecked: true)
        }
    }

    private func retry() async {
        await cache.retry(key, as: [ListItem].self) {
            try await APIService.fetchListItems(listID: list.id, includeChecked: true)
        }
    }

    // Moves the row at once and tells the Pi after. Both calls are idempotent, so a slow
    // network or a double tap cannot leave a wrong error on screen; a failure reloads
    // what the Pi really has.
    private func toggle(_ item: ListItem) {
        guard let current = fetched.value, let index = current.firstIndex(where: { $0.id == item.id }) else { return }
        actionError = nil
        let checking = !item.checked
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick) {
            cache.update(key, as: [ListItem].self) { items in
                var moved = items.remove(at: index)
                moved.checked = checking
                moved.checkedAt = checking ? Self.nowString() : nil
                // Mirror the Pi's order with one insert at the boundary: a newly checked item
                // tops the history, and an unchecked one goes to the end of what is left to get
                let boundary = items.firstIndex(where: \.checked) ?? items.endIndex
                items.insert(moved, at: boundary)
            }
        }
        Task {
            do {
                if checking {
                    try await APIService.checkListItem(id: item.id)
                } else {
                    try await APIService.uncheckListItem(id: item.id)
                }
            } catch {
                actionError = "Could not update \(item.text). \(error.localizedDescription)"
                await load()
            }
        }
    }

    private static func nowString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.string(from: .now)
    }
}
