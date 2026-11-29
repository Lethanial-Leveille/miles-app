import SwiftUI

// A group of rows on one surface card, as in the Menu mockup: radius 20, hairline separators
// that start 16 points in. Pass the rows as the content; the separators go between them.
struct CardGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content()) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 {
                        Rectangle()
                            .fill(Theme.hairline)
                            .frame(height: Theme.Size.hairline)
                            .padding(.horizontal, Theme.Rows.separatorInset)
                    }
                    row
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.surface,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

// What one row of a card group looks like: a 16 point title, a 13 point muted line under it
// and a chevron. At least 60 points high, taller when the text needs it. The title and its line
// wrap at whole words.
struct MenuRowLabel: View {
    let title: String
    var detail: String?
    // The line says something could not be read: the warning symbol, in primary text
    var detailFailed: Bool = false
    var showsChevron: Bool = true

    @ScaledMetric(relativeTo: .body) private var minHeight = Theme.Rows.menu

    var body: some View {
        HStack(spacing: Theme.Space.gap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .novaText(Theme.TypeSize.body)
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.leading)
                if let detail {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if detailFailed {
                            Image(systemName: Theme.warningSymbol)
                                .fontWeight(Theme.Icon.weight)
                                .accessibilityHidden(true)
                        }
                        Text(detail)
                            .multilineTextAlignment(.leading)
                    }
                    .novaCaption()
                    .foregroundStyle(detailFailed ? Theme.textPrimary : Theme.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsChevron {
                Chevron()
                    .stroke(style: StrokeStyle(lineWidth: Theme.Rows.chevronStroke,
                                               lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.ring)
                    .frame(width: Theme.Rows.chevron, height: Theme.Rows.chevron)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Theme.Space.cardPadding)
        .padding(.vertical, Theme.Space.buttonGap)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// The mockup's chevron (M9 5l7 7-7 7) in its 24 point box
private struct Chevron: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Theme.Icon.box
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 12) * unit, y: rect.midY + (y - 12) * unit)
        }
        var path = Path()
        path.move(to: point(9, 5))
        path.addLine(to: point(16, 12))
        path.addLine(to: point(9, 19))
        return path
    }
}

// A row that dims while pressed and does nothing else, so it works inside a card group
struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? Theme.Pill.pressedOpacity : 1)
            .animation(Theme.Motion.press, value: configuration.isPressed)
    }
}
