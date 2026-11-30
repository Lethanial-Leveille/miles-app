import SwiftUI

// The whole conversation log with search ("Search all messages" in Menu). It reads from the same
// in memory history Menu shows (MenuStore), so it opens with the last result at once and
// refreshes quietly. Newest first, grouped by day. Search narrows the messages already loaded.
// Each message opens to its full text with a tap.
struct HistoryView: View {
    @EnvironmentObject private var menu: MenuStore
    @State private var searchText = ""
    @State private var expanded: Set<UUID> = []

    private func displayed(_ messages: [Message]) -> [Message] {
        let words = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return messages }
        return messages.filter { $0.content.localizedCaseInsensitiveContains(words) }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    NovaSearchField(prompt: "Search messages", text: $searchText, identifier: "history.search")
                        .padding(.top, Theme.Space.gap / 2)
                    content
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await menu.loadHistory() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: "Conversation log", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await menu.loadHistory() }
    }

    @ViewBuilder
    private var content: some View {
        let history = menu.history
        if let all = history.value {
            if history.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
            let shown = displayed(all)
            if all.isEmpty {
                EmptyLine(text: "No conversations yet. Say something to Nova and it will show here.")
            } else if shown.isEmpty {
                EmptyLine(text: "No message matches \"\(searchText.trimmingCharacters(in: .whitespacesAndNewlines))\".")
            } else {
                ForEach(DaySection.group(shown)) { section in
                    SectionLabel(section.menuTitle)
                        .padding(.top, Theme.Space.gap / 2)
                    LogCard(messages: section.messages, expanded: $expanded)
                }
                if !searchText.isEmpty, shown.count < all.count {
                    Text("\(shown.count) of \(all.count) loaded messages match")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
                if menu.hasMoreHistory {
                    PillButton(menu.isLoadingMore ? "Loading" : "Load earlier messages", kind: .secondary) {
                        Task { await menu.loadMoreHistory() }
                    }
                    .disabled(menu.isLoadingMore)
                }
            }
        } else if let failure = history.failure {
            SectionFailure(message: "Could not load the log. \(failure)") {
                Task { await menu.retryHistory() }
            }
        } else {
            PlaceholderGroup()
        }
    }
}

// MARK: Day grouping

// Consecutive messages that share a calendar day. Input is newest first, and so is the output.
struct DaySection: Identifiable {
    let id: String
    let day: Date?
    var messages: [Message]

    // The Menu's label for the day: Today, Yesterday, then the weekday and date
    var menuTitle: String {
        guard let day else { return "Undated" }
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let thisYear = calendar.isDate(day, equalTo: Date(), toGranularity: .year)
        let style = thisYear
            ? Date.FormatStyle().weekday(.wide).month(.abbreviated).day()
            : Date.FormatStyle().month(.abbreviated).day().year()
        return day.formatted(style)
    }

    // Identifies the day in a navigation route; undated rows share -1
    var key: Double { day?.timeIntervalSince1970 ?? -1 }

    var title: String {
        guard let day else { return "UNDATED" }
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "TODAY" }
        if calendar.isDateInYesterday(day) { return "YESTERDAY" }

        let thisYear = calendar.isDate(day, equalTo: Date(), toGranularity: .year)
        let style = thisYear
            ? Date.FormatStyle().weekday(.abbreviated).month(.abbreviated).day()
            : Date.FormatStyle().month(.abbreviated).day().year()
        return day.formatted(style).uppercased()
    }

    static func group(_ messages: [Message]) -> [DaySection] {
        let calendar = Calendar.current
        var sections: [DaySection] = []

        for message in messages {
            let day = message.date.map { calendar.startOfDay(for: $0) }
            if let last = sections.last, last.day == day {
                sections[sections.count - 1].messages.append(message)
            } else {
                // The index keeps ids unique even if undated rows split a day in two
                let id = "\(day?.timeIntervalSince1970 ?? -1)-\(sections.count)"
                sections.append(DaySection(id: id, day: day, messages: [message]))
            }
        }
        return sections
    }
}

// MARK: Rows

// A day's messages on one surface card, hairlines between them, a tap on one opening its full
// text. Lazy, so a long log never draws every row at once.
struct LogCard: View {
    let messages: [Message]
    @Binding var expanded: Set<UUID>

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                if index > 0 {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: Theme.Size.hairline)
                        .padding(.horizontal, Theme.Rows.separatorInset)
                }
                let isExpanded = expanded.contains(message.id)
                HistoryRow(message: message, isExpanded: isExpanded)
                    .contentShape(Rectangle())
                    .onTapGesture { toggle(message) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(isExpanded ? "Collapses the message" : "Shows the full message")
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private func toggle(_ message: Message) {
        withAnimation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick) {
            if expanded.contains(message.id) {
                expanded.remove(message.id)
            } else {
                expanded.insert(message.id)
            }
        }
    }
}

// One message in the log: who said it and when, then the text (four lines until it is opened),
// and whether it was said in the room or on the phone
struct HistoryRow: View {
    let message: Message
    let isExpanded: Bool

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private var sourceIcon: String {
        message.isFromRoom ? "hifispeaker" : "iphone"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(message.isUser ? "You" : "Nova")
                    .textCase(.uppercase)
                    .novaLabel()
                    // One cyan for her, muted for him
                    .foregroundStyle(message.isUser ? Theme.textMuted : Theme.accent)
                if let date = message.date {
                    Text(Self.timeFormatter.string(from: date))
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: sourceIcon)
                    .fontWeight(Theme.Icon.weight)
                    .foregroundStyle(Theme.textMuted)
                    .accessibilityLabel(message.isFromRoom ? "Said in the room" : "From the phone")
            }

            messageText
                .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.accent)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.gap)
        .frame(minHeight: Theme.Size.minTouch)
    }

    @ViewBuilder
    private var messageText: some View {
        if isExpanded && !message.isUser {
            MarkdownText(source: message.content)
        } else if isExpanded {
            Text(message.content)
        } else {
            Text(preview)
                .lineLimit(4)
        }
    }

    // Collapsed rows use inline styling only; full blocks would not survive a four line cutoff
    private var preview: AttributedString {
        guard !message.isUser else { return AttributedString(message.content) }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: message.content, options: options)) ?? AttributedString(message.content)
    }
}
