import SwiftUI

// The app's button: a full pill. Primary is the cyan fill with dark text (Approve is always
// this, never green); secondary is a hairline outline. Large is the one big action on a screen.
struct PillButton: View {
    enum Kind { case primary, secondary }
    enum Size { case regular, large }

    let title: String
    var kind: Kind = .primary
    var size: Size = .regular
    var fillsWidth: Bool = true
    let action: () -> Void

    init(_ title: String, kind: Kind = .primary, size: Size = .regular,
         fillsWidth: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.size = size
        self.fillsWidth = fillsWidth
        self.action = action
    }

    @Environment(\.novaPillInPair) private var inPair

    var body: some View {
        Button(action: action) {
            PillTitle(title: title, inPair: inPair)
                .frame(minWidth: Theme.Size.minTouch, maxWidth: fillsWidth ? .infinity : nil)
        }
        .buttonStyle(PillButtonStyle(kind: kind, size: size))
    }
}

// A pill's title, which never breaks inside a word. In a pair it stays on one line (the pair
// stacks when it no longer fits). On its own it stays on one line while it fits, then wraps onto
// up to Theme.Pill.soloTitleLines lines at whole words, as long as its longest word fits a line;
// failing both it shrinks on one line, no further than Theme.Pill.titleMinScale.
private struct PillTitle: View {
    let title: String
    let inPair: Bool

    var body: some View {
        if inPair {
            oneLine
        } else {
            ViewThatFits(in: .horizontal) {
                Text(title).lineLimit(1)
                WholeWordWrap {
                    Text(longestWord).lineLimit(1)
                    Text(title)
                        .lineLimit(Theme.Pill.soloTitleLines)
                        .multilineTextAlignment(.center)
                }
                oneLine
            }
        }
    }

    private var oneLine: some View {
        Text(title)
            .lineLimit(1)
            .minimumScaleFactor(Theme.Pill.titleMinScale)
            .allowsTightening(true)
    }

    private var longestWord: String {
        let words: [Substring] = title.split(separator: " ")
        return words.max { $0.count < $1.count }.map(String.init) ?? title
    }
}

// Lays out its second view (the wrapping title) and reports, as its ideal width, the wider of its
// first view (the longest word alone) and the title's share of a line. ViewThatFits then picks
// it only where that word fits on a line, so the title can wrap but never inside a word. The
// first view is measured only.
private struct WholeWordWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        // Ideally as wide as the longest word, and as a share of the whole title per line
        let word = subviews[0].sizeThatFits(.unspecified).width
        let whole = subviews[1].sizeThatFits(.unspecified).width
        let ideal = max(word, (whole / CGFloat(Theme.Pill.soloTitleLines)).rounded(.up))
        let width = max(proposal.width ?? ideal, word)
        let title = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
        return CGSize(width: width, height: title.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                       cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                          proposal: .zero)
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                          proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private struct PillInPairKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    // True inside a PillButtonPair, where titles stay on one line
    var novaPillInPair: Bool {
        get { self[PillInPairKey.self] }
        set { self[PillInPairKey.self] = newValue }
    }
}

// The same look for a button with its own label
struct PillButtonStyle: ButtonStyle {
    var kind: PillButton.Kind = .primary
    var size: PillButton.Size = .regular

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, size: size)
    }

    // A view of its own so it can read the environment
    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: PillButton.Kind
        let size: PillButton.Size

        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .novaText(size == .large ? Theme.TypeSize.buttonLarge : Theme.TypeSize.button,
                          weight: kind == .primary ? .semibold : .regular)
                .foregroundStyle(kind == .primary ? Theme.onAccent : Theme.textPrimary)
                .padding(.horizontal, Theme.Pill.horizontalPadding)
                .padding(.vertical, Theme.Pill.verticalPadding)
                .frame(minHeight: size == .large ? Theme.Size.buttonLarge : Theme.Size.button)
                .background {
                    if kind == .primary {
                        Capsule().fill(Theme.accent)
                    } else {
                        Capsule().strokeBorder(Theme.border, lineWidth: Theme.Size.hairline)
                    }
                }
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? Theme.Pill.pressedOpacity : 1)
                                   : Theme.Pill.disabledOpacity)
                .scaleEffect(configuration.isPressed && !reduceMotion ? Theme.Pill.pressedScale : 1)
                .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.press,
                           value: configuration.isPressed)
        }
    }
}

// Two buttons that sit side by side, such as Approve and Skip, and stack (primary on top) once
// they no longer fit on one line at the current text size
struct PillButtonPair<First: View, Second: View>: View {
    @ViewBuilder var first: () -> First
    @ViewBuilder var second: () -> Second

    @Environment(\.dynamicTypeSize) private var typeSize

    init(@ViewBuilder first: @escaping () -> First, @ViewBuilder second: @escaping () -> Second) {
        self.first = first
        self.second = second
    }

    var body: some View {
        Group {
            if typeSize >= Theme.Pill.pairStacksAt {
                stacked
            } else {
                // Side by side while both titles fit whole at their natural width, else stacked
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.buttonGap) { first(); second() }
                    stacked
                }
            }
        }
        .environment(\.novaPillInPair, true)
    }

    private var stacked: some View {
        VStack(spacing: Theme.Space.buttonGap) { first(); second() }
    }
}
