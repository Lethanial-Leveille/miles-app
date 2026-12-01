import SwiftUI

// A Hevy card's or a coach note's words in Approvals: the summary, the coach's "why" line, the
// notices, then each routine's full before and after (docs/TASKS_CONTRACT.md, Hevy cards). The
// listing is the one monospaced text in the app, because it is a diff. Removed and added lines
// are told apart by their symbol and their weight (added semibold in primary text, removed
// regular in secondary with a strike), never by red or green; unchanged lines are muted. Every
// line is kept, and the listing scrolls inside the card past Theme.Decision.diffMaxHeight.
struct HevyCardWords: View {
    let card: CardDetail
    let id: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(card.summary)
                .novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.bubble)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.leading)
                .accessibilityIdentifier("approval.summary.\(id)")
            if let why = card.why {
                Text("Why: \(why)")
                    .novaText(Theme.TypeSize.card, lineHeight: Theme.LineHeight.card)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .accessibilityIdentifier("approval.why.\(id)")
            }
            ForEach(Array(card.notices.enumerated()), id: \.offset) { _, notice in
                Text(notice)
                    .novaCaption()
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
            }
            if !card.diff.isEmpty {
                DiffListing(lines: card.diff, id: id)
            }
        }
    }
}

// The before and after, scrollable and monospaced. Lines wrap rather than scroll sideways, so
// nothing is ever out of sight at the largest text sizes.
private struct DiffListing: View {
    let lines: [CardDetail.Line]
    let id: Int

    @ScaledMetric(relativeTo: .body) private var maxHeight = Theme.Decision.diffMaxHeight
    @ScaledMetric(relativeTo: .caption) private var size = Theme.Decision.diffSize

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    row(line)
                }
            }
            .padding(Theme.Space.gap)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        // As tall as the listing, up to the cap; then it scrolls inside the card
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.selected.opacity(0.6),
                    in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Before and after, \(counts)")
        .accessibilityIdentifier("approval.diff.\(id)")
    }

    private var counts: String {
        let removed = lines.filter { $0.mark == .removed }.count
        let added = lines.filter { $0.mark == .added }.count
        return "\(removed) removed, \(added) added"
    }

    @ViewBuilder
    private func row(_ line: CardDetail.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(CardDetail.symbol(line.mark))
                .font(.system(size: size, weight: .bold, design: .monospaced))
                .foregroundStyle(line.mark == .same || line.mark == .plain ? Theme.textMuted : Theme.textPrimary)
                .accessibilityHidden(true)
            Text(line.text.isEmpty ? " " : line.text)
                .font(.system(size: size, weight: weight(line.mark), design: .monospaced))
                .foregroundStyle(color(line.mark))
                .strikethrough(line.mark == .removed)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CardDetail.spoken(line))
    }

    private func weight(_ mark: CardDetail.Line.Mark) -> Font.Weight {
        switch mark {
        case .added: return .semibold
        case .removed, .same, .plain: return .regular
        }
    }

    private func color(_ mark: CardDetail.Line.Mark) -> Color {
        switch mark {
        case .added: return Theme.textPrimary
        case .removed: return Theme.textSecondary
        case .same, .plain: return Theme.textMuted
        }
    }
}
