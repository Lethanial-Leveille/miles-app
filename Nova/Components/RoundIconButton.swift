import SwiftUI

// The 44 point round button in headers: Today, Menu, Back, and Send in the message bar. Glyphs
// are light outline, as in the mockups. The symbol keeps its size at every text size because the
// circle does; a long press shows it large for anyone who needs that.
struct RoundIconButton: View {
    enum Style {
        // On the surface colour, inside content
        case matte
        // Floating over content: Today, Menu, Back
        case glass
        // The primary action, such as Send: a solid cyan fill with a dark glyph
        case prominent
    }

    let glyph: NovaGlyph
    let accessibilityLabel: String
    var style: Style = .matte
    let action: () -> Void

    init(_ glyph: NovaGlyph, accessibilityLabel: String, style: Style = .matte,
         action: @escaping () -> Void) {
        self.glyph = glyph
        self.accessibilityLabel = accessibilityLabel
        self.style = style
        self.action = action
    }

    // Any other SF Symbol, drawn at the same light weight
    init(_ systemName: String, accessibilityLabel: String, style: Style = .matte,
         action: @escaping () -> Void) {
        self.init(.symbol(systemName), accessibilityLabel: accessibilityLabel, style: style,
                  action: action)
    }

    var body: some View {
        Button(action: action) {
            glyph.image
                .frame(width: Theme.Size.iconSymbol, height: Theme.Size.iconSymbol)
                .foregroundStyle(style == .prominent ? Theme.onAccent : Theme.textSecondary)
                .frame(width: Theme.Size.iconButton, height: Theme.Size.iconButton)
                .modifier(RoundBackground(style: style))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityShowsLargeContentViewer {
            Label { Text(accessibilityLabel) } icon: { glyph.image }
        }
    }
}

// The glyphs the round buttons carry. Menu and Today are drawn from the mockup's SVG: no SF
// Symbol has the staggered menu lines (line.3.horizontal is even, the decrease form is centred,
// text.alignleft has four lines), and calendar has a filled grid of dates.
enum NovaGlyph: Equatable {
    case today, menu, back, send
    case symbol(String)

    @ViewBuilder var image: some View {
        switch self {
        // Square, so the large content viewer and any unframed use get a sensible size
        case .menu:
            MenuGlyph().stroke(style: Self.stroke)
                .aspectRatio(1, contentMode: .fit)
                .frame(idealWidth: Theme.Size.iconSymbol, idealHeight: Theme.Size.iconSymbol)
        case .today:
            CalendarGlyph().stroke(style: Self.stroke)
                .aspectRatio(1, contentMode: .fit)
                .frame(idealWidth: Theme.Size.iconSymbol, idealHeight: Theme.Size.iconSymbol)
        default:
            Image(systemName: systemName)
                .resizable()
                .scaledToFit()
                .fontWeight(Theme.Icon.weight)
        }
    }

    private var systemName: String {
        switch self {
        case .back: Theme.Icon.back
        case .send: Theme.Icon.send
        case .menu, .today: ""
        case .symbol(let name): name
        }
    }

    // The mockup's 1.5 stroke in its 24 point box, drawn at the symbol size
    private static var stroke: StrokeStyle {
        StrokeStyle(lineWidth: Theme.Icon.stroke * Theme.Size.iconSymbol / Theme.Icon.box,
                    lineCap: .round, lineJoin: .round)
    }
}

// Three left aligned rounded lines, 14, 14 and 9 long, in a 24 point box scaled to fit
struct MenuGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Theme.Icon.box
        let origin = CGPoint(x: rect.midX - unit * Theme.Icon.box / 2,
                             y: rect.midY - unit * Theme.Icon.box / 2)
        let lengths = [Theme.Icon.menuLong, Theme.Icon.menuLong, Theme.Icon.menuShort]
        var path = Path()
        for (row, length) in zip(Theme.Icon.menuRows, lengths) {
            let y = origin.y + row * unit
            let x = origin.x + Theme.Icon.menuLeft * unit
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + length * unit, y: y))
        }
        return path
    }
}

// The outline calendar: a rounded body, a rule under the top, and two rings
struct CalendarGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / Theme.Icon.box
        let origin = CGPoint(x: rect.midX - unit * Theme.Icon.box / 2,
                             y: rect.midY - unit * Theme.Icon.box / 2)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * unit, y: origin.y + y * unit)
        }
        let body = Theme.Icon.calendarBody
        var path = Path()
        path.addRoundedRect(in: CGRect(origin: point(body.minX, body.minY),
                                       size: CGSize(width: body.width * unit, height: body.height * unit)),
                            cornerSize: CGSize(width: Theme.Icon.calendarRadius * unit,
                                               height: Theme.Icon.calendarRadius * unit),
                            style: .continuous)
        path.move(to: point(body.minX, Theme.Icon.calendarRule))
        path.addLine(to: point(body.maxX, Theme.Icon.calendarRule))
        for x in Theme.Icon.calendarRings {
            path.move(to: point(x, Theme.Icon.calendarRingTop))
            path.addLine(to: point(x, Theme.Icon.calendarRingBottom))
        }
        return path
    }
}

private struct RoundBackground: ViewModifier {
    let style: RoundIconButton.Style

    func body(content: Content) -> some View {
        switch style {
        case .matte:
            content.background(Theme.surface, in: Circle())
        case .glass:
            content.novaGlass(in: Circle(), matte: Theme.surface, interactive: true)
        case .prominent:
            content.background(Theme.accent, in: Circle())
        }
    }
}
