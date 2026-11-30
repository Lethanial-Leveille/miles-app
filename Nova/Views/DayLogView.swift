import SwiftUI

// One day of the conversation log, opened from a Menu row. The messages come from the Menu's
// own in memory history, so they show at once. They read oldest first, like a day. If the day is
// not in what is loaded (the log refreshed to a shorter page), it says so in words.
struct DayLogView: View {
    let key: Double

    @EnvironmentObject private var menu: MenuStore
    @State private var expanded: Set<UUID> = []

    private var section: DaySection? {
        DaySection.group(menu.history.value ?? []).first { $0.key == key }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.gap) {
                    if menu.history.refreshFailed {
                        NoticeLine(text: "Could not refresh")
                    }
                    if let section {
                        LogCard(messages: Array(section.messages.reversed()), expanded: $expanded)
                    } else if let failure = menu.history.failure {
                        SectionFailure(message: "Could not load the log. \(failure)") {
                            Task { await menu.retryHistory() }
                        }
                    } else if menu.history.isFirstLoad {
                        PlaceholderGroup()
                    } else {
                        EmptyLine(text: "Nothing logged on this day.")
                    }
                }
                .padding(.horizontal, Theme.Space.margin)
            }
            .refreshable { await menu.loadHistory() }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: section?.menuTitle ?? "Log", padded: false) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
