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

// A section with nothing in it, in its own words (never a blank gap)
struct EmptyLine: View {
    let text: String

    var body: some View {
        Text(text)
            .novaCaption()
            .foregroundStyle(Theme.textMuted)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Theme.Space.gap)
    }
}

// The first load of a launch: the shape of a card group of rows, no spinner, nothing moving
struct PlaceholderGroup: View {
    var rows = Theme.Rows.placeholderRows

    var body: some View {
        CardGroup {
            ForEach(0..<rows, id: \.self) { _ in PlaceholderMenuRow() }
        }
    }
}

// What a section shows for each of its four states (contract 7.5). The loaded content comes
// from the caller; a failed refresh over data already shown keeps the data and adds one quiet
// line above it.
struct SectionBody<Value, Loaded: View>: View {
    let fetched: Fetched<Value>
    // "Could not load your lists."; the Pi's reason follows it
    let failureMessage: String
    let retry: () -> Void
    var placeholderRows = Theme.Rows.placeholderRows
    @ViewBuilder var loaded: (Value) -> Loaded

    var body: some View {
        if let value = fetched.value {
            if fetched.refreshFailed {
                NoticeLine(text: "Could not refresh")
                    .transition(.opacity)
            }
            loaded(value)
        } else if let failure = fetched.failure {
            SectionFailure(message: "\(failureMessage) \(failure)", retry: retry)
        } else {
            PlaceholderGroup(rows: placeholderRows)
        }
    }
}
