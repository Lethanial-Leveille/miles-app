import SwiftUI

// The parts of a section's four states (first load, loaded, empty, failed) that every section
// shares. A failure is said in words with the warning symbol in primary text, never in a colour
// of its own.

// One quiet line: the warning symbol and a sentence, such as "Could not refresh"
struct NoticeLine: View {
    let text: String
    // A line that must not grow: the pinned approval card holds the Pi's words to this many lines
    var lineLimit: Int? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: Theme.warningSymbol)
                .fontWeight(Theme.Icon.weight)
                .accessibilityHidden(true)
            Text(text)
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
        }
        .novaCaption()
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// A section that could not be read at all: what went wrong, and Try again
struct SectionFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.gap) {
            NoticeLine(text: message)
            PillButton("Try again", kind: .secondary, fillsWidth: false, action: retry)
        }
        .padding(Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

// The shape of the content to come, for the first load of a launch only. Plain shapes in the
// surface colours: no spinner, nothing moving.
struct PlaceholderBar: View {
    var width: CGFloat? = nil
    var color: Color = Theme.selected

    var body: some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: Theme.Rows.placeholderLine)
            .opacity(Theme.Rows.placeholderOpacity)
            .accessibilityHidden(true)
    }
}

// A line of body text that has not arrived: used inside a card group while History loads
struct PlaceholderMenuRow: View {
    @ScaledMetric(relativeTo: .body) private var minHeight = Theme.Rows.menu

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlaceholderBar(width: 160)
            PlaceholderBar(width: 90)
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
        .accessibilityHidden(true)
    }
}
