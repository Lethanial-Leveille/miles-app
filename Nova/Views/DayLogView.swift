import SwiftUI

// One day of the conversation log, opened from a Menu row. The messages come from the Menu's
// own in memory history, so they show at once. They read oldest first, like a day.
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
                LazyVStack(spacing: 0) {
                    if let section {
                        ForEach(Array(section.messages.reversed())) { message in
                            HistoryRow(message: message, isExpanded: expanded.contains(message.id))
                                .padding(.horizontal, Theme.Space.margin)
                                .contentShape(Rectangle())
                                .onTapGesture { toggle(message) }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityHint(expanded.contains(message.id) ? "Collapses the message" : "Shows the full message")
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(height: Theme.Size.hairline)
                                .padding(.horizontal, Theme.Space.margin)
                        }
                    } else {
                        Text("Nothing logged on this day.")
                            .novaCaption()
                            .foregroundStyle(Theme.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Theme.Space.margin)
                    }
                }
            }
            .novaScrollEdgeFade()
            .novaHeaderBar { ScreenHeader(title: section?.menuTitle ?? "Log", padded: false) }
        }
    }

    private func toggle(_ message: Message) {
        withAnimation(Theme.Motion.quick) {
            if expanded.contains(message.id) {
                expanded.remove(message.id)
            } else {
                expanded.insert(message.id)
            }
        }
    }
}
