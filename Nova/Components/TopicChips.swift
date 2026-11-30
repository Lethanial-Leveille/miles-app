import SwiftUI

// Memory2's topic filter: a row of pills, All first. The chosen one is the neutral selected
// surface with primary text; the others are a hairline outline. Each is at least 44 points high.
// The row scrolls sideways when the chips do not fit, so no label ever breaks inside a word.
struct TopicChips: View {
    // The distinct categories, from MemoryTopics.chips. Hidden by the caller when empty.
    let topics: [String]
    // nil is All
    @Binding var selection: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.buttonGap - 2) {
                chip("All", isSelected: selection == nil, id: "all") { selection = nil }
                ForEach(topics, id: \.self) { topic in
                    chip(MemoryTopics.display(topic),
                         isSelected: selection.map(MemoryTopics.key) == MemoryTopics.key(topic),
                         id: MemoryTopics.key(topic)) { selection = topic }
                }
            }
            // Room for the outline at both ends of the scroll
            .padding(.horizontal, Theme.Size.hairline)
        }
        .scrollClipDisabled()
        .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick, value: selection)
    }

    private func chip(_ title: String, isSelected: Bool, id: String,
                      action: @escaping () -> Void) -> some View {
        ChipPill(title: title, isSelected: isSelected, identifier: "memory.chip.\(id)", action: action)
    }
}

// One chip: the neutral selected surface with primary text when chosen, a hairline outline when
// not. At least 44 points high, one line, never broken inside a word.
struct ChipPill: View {
    let title: String
    let isSelected: Bool
    var identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .novaText(Theme.TypeSize.control)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, Theme.Pill.horizontalPadding - 4)
                .frame(minWidth: Theme.Size.minTouch, minHeight: Theme.Size.minTouch)
                .background {
                    if isSelected {
                        Capsule().fill(Theme.selected)
                    } else {
                        Capsule().strokeBorder(Theme.border, lineWidth: Theme.Size.hairline)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

// A row of chips that choose one of a few fixed options (the session filter)
struct ChoiceChips<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var identifierPrefix = "choice"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.buttonGap - 2) {
                ForEach(options) { option in
                    ChipPill(title: title(option), isSelected: option == selection,
                             identifier: "\(identifierPrefix).\(option.id)") { selection = option }
                }
            }
            .padding(.horizontal, Theme.Size.hairline)
        }
        .scrollClipDisabled()
        .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.quick, value: selection)
    }
}

// Memory2's search field: a 48 point pill on the surface colour with a muted magnifier
struct NovaSearchField: View {
    let prompt: String
    @Binding var text: String
    var identifier = "search.field"

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 48

    var body: some View {
        HStack(spacing: Theme.Space.buttonGap) {
            Image(systemName: "magnifyingglass")
                .fontWeight(Theme.Icon.weight)
                .foregroundStyle(Theme.textMuted)
                .accessibilityHidden(true)
            TextField("", text: $text,
                      prompt: Text(prompt).foregroundStyle(Theme.textMuted))
                .novaText(Theme.TypeSize.body)
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.accent)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle")
                        .fontWeight(Theme.Icon.weight)
                        .foregroundStyle(Theme.textMuted)
                        .frame(width: Theme.Size.minTouch, height: Theme.Size.minTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, Theme.Space.cardPadding)
        .padding(.trailing, text.isEmpty ? Theme.Space.cardPadding : 0)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(Theme.surface, in: Capsule())
    }
}

// The tick circle of a task row, for a list item: a cyan fill with a dark check when done,
// a 1.5 point ring when open. The same drawing as Today's rows.
struct TickCircle: View {
    let isDone: Bool

    var body: some View {
        ZStack {
            if isDone {
                Circle().fill(Theme.accent)
                TickShape()
                    .stroke(style: StrokeStyle(lineWidth: Theme.Icon.stroke * Theme.Rows.taskCheck / Theme.Icon.box * 1.5,
                                               lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: Theme.Rows.taskCheck, height: Theme.Rows.taskCheck)
            } else {
                Circle().strokeBorder(Theme.ring, lineWidth: Theme.Rows.taskRing)
            }
        }
        .frame(width: Theme.Rows.taskCircle, height: Theme.Rows.taskCircle)
        .accessibilityHidden(true)
    }
}

// The mockup's check (M5 12l4 4 10-10) in its 24 point box
private struct TickShape: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Theme.Icon.box
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 12) * unit, y: rect.midY + (y - 12) * unit)
        }
        var path = Path()
        path.move(to: point(5, 12))
        path.addLine(to: point(9, 16))
        path.addLine(to: point(19, 6))
        return path
    }
}
