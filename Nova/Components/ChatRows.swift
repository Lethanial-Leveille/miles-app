import SwiftUI

// The rows of the Chat thread (Chat2). Nova's messages are plain text with a small lit mark in
// the column on their left; his are raised bubbles on the right. The mark beside Nova's newest
// message is not drawn here: that row leaves the slot empty and publishes it (BarSlot.marker),
// and the one light bar rests there.
//
// Message text keeps to the right of the mark column (Theme.Chat.textLeading), which is what lets
// the bar travel down that column without ever crossing a line of text.

struct ChatMessageRow: View {
    let message: ChatMessage
    // Nova's newest message, where the light bar rests
    var holdsBar = false

    var body: some View {
        if message.role == .user {
            userBubble
        } else {
            novaLine
        }
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text(message.text)
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Theme.Chat.bubblePaddingH)
                .padding(.vertical, Theme.Chat.bubblePaddingV)
                .background(Theme.surfaceRaised, in: Self.bubbleShape)
                .reportsMessageText()
                .copyable(message.text)
            if message.fromRoom { roomLine }
        }
        .frame(maxWidth: Theme.Chat.bubbleMaxWidth, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var novaLine: some View {
        HStack(alignment: .top, spacing: Theme.Chat.markerGap) {
            markColumn
            VStack(alignment: .leading, spacing: 8) {
                if message.text.isEmpty {
                    // Nova chose not to answer, which is worth saying instead of leaving a gap
                    Text("Nova stayed quiet")
                        .novaCaption()
                        .foregroundStyle(Theme.textMuted)
                        .reportsMessageText()
                } else {
                    MarkdownText(source: message.text)
                        .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.body)
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.accent)
                        .reportsMessageText()
                        .copyable(message.text)
                }
                if let link = message.link {
                    TaskLinkButton(link: link)
                }
                if message.fromRoom { roomLine }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // The mark, level with the first line of text
    private var markColumn: some View {
        ZStack {
            if holdsBar {
                Color.clear.barSlot(.marker)
            } else if !message.text.isEmpty {
                LightBar(state: .marker)
            }
        }
        .frame(width: Theme.Bar.markerWidth, height: Theme.Bar.markerHeight)
        .padding(.top, Theme.Chat.markerTop)
    }

    private var roomLine: some View {
        Label("Said in the room", systemImage: "hifispeaker")
            .labelStyle(.titleAndIcon)
            .novaCaption()
            .foregroundStyle(Theme.textMuted)
    }

    static let bubbleShape = UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.bubble,
                                                    bottomLeadingRadius: Theme.Radius.bubble,
                                                    bottomTrailingRadius: Theme.Radius.bubbleTail,
                                                    topTrailingRadius: Theme.Radius.bubble)
}

// "Today, 6:13 PM" above a group of messages
struct ChatTimestamp: View {
    let date: Date

    var body: some View {
        Text(Self.text(for: date))
            .novaText(Theme.TypeSize.label)
            .foregroundStyle(Theme.textMuted)
            // The text's own frame, not the full row it is centred in
            .reportsMessageText()
            .frame(maxWidth: .infinity)
    }

    static func text(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return "Today, \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday, \(time)" }
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        let day = date.formatted(sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year())
        return "\(day), \(time)"
    }

    // A new group starts after this long a pause
    static func startsGroup(_ message: ChatMessage, after previous: ChatMessage?) -> Bool {
        guard let previous else { return true }
        return message.timestamp.timeIntervalSince(previous.timestamp) > Theme.Chat.groupGap
    }
}

// Nova working on a reply: where her answer will arrive, with what she is doing in muted words.
// While she works, the bar rests here.
struct ChatWorkingRow: View {
    let startedAt: Date
    var stage: String?

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Chat.markerGap) {
            Color.clear
                .frame(width: Theme.Bar.markerWidth, height: Theme.Bar.markerHeight)
                .barSlot(.marker)
                .padding(.top, Theme.Chat.markerTop)
            TimelineView(.periodic(from: startedAt, by: 1)) { context in
                Text(label(elapsed: context.date.timeIntervalSince(startedAt)))
                    .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.body)
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
                    .reportsMessageText()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // A quick reply never flashes a clock; only a turn slow enough to feel stuck shows one
    private func label(elapsed: TimeInterval) -> String {
        let doing = stage ?? "Thinking"
        return elapsed >= Theme.Chat.clockDelay ? "\(doing), \(Int(elapsed)) s" : doing
    }
}

// Chat with nothing in it yet: the bar rests where the first reply will appear
struct ChatEmptyRow: View {
    var body: some View {
        HStack(alignment: .top, spacing: Theme.Chat.markerGap) {
            Color.clear
                .frame(width: Theme.Bar.markerWidth, height: Theme.Bar.markerHeight)
                .barSlot(.marker)
                .padding(.top, Theme.Chat.markerTop)
            Text("Ask Nova anything, or switch to Talk.")
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.body)
                .foregroundStyle(Theme.textMuted)
                .reportsMessageText()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: Helpers

private extension View {
    func copyable(_ text: String) -> some View {
        contextMenu {
            Button {
                UIPasteboard.general.string = text
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
        }
    }
}

// The frames of text the bar must not cross, in HomeShell's coordinates, for the debug check on
// every frame of its trip. Nothing in a Release build.
#if DEBUG
struct TextFrames: Equatable {
    var chat: [CGRect] = []
    var talk: [CGRect] = []
}

struct MessageTextFramesKey: PreferenceKey {
    static let defaultValue = TextFrames()
    static func reduce(value: inout TextFrames, nextValue: () -> TextFrames) {
        let next = nextValue()
        value.chat += next.chat
        value.talk += next.talk
    }
}
#endif

extension View {
    // A line of Chat's text (talk: false) or Talk's words (talk: true)
    @ViewBuilder
    func reportsMessageText(talk: Bool = false) -> some View {
        #if DEBUG
        background {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .named(HomeShell.space))
                Color.clear.preference(key: MessageTextFramesKey.self,
                                       value: talk ? TextFrames(talk: [frame]) : TextFrames(chat: [frame]))
            }
        }
        #else
        self
        #endif
    }
}
