import SwiftUI
import UIKit

// A fixed point size ignores the system text size setting. Every font here keeps the size the
// design picked as the default, then grows or shrinks it the way the closest system text style
// would. Inter is the face for everything; Space Grotesk Medium is for titles only.

enum NovaFace {
    case inter
    case display   // Space Grotesk Medium

    // The bundled file nearest the asked weight. Inter ships Regular, Medium and SemiBold only.
    func fontName(weight: Font.Weight) -> String {
        switch self {
        case .display:
            return Theme.FontName.display
        case .inter:
            if weight == .medium { return Theme.FontName.medium }
            if weight == .semibold || weight == .bold || weight == .heavy || weight == .black {
                return Theme.FontName.semibold
            }
            return Theme.FontName.regular
        }
    }
}

// Each text style has its own growth curve (captions grow less than body text),
// so a 12pt label should scale like a caption, not like a paragraph
func novaTextStyle(near size: CGFloat) -> Font.TextStyle {
    switch size {
    case ...11: return .caption2
    case ...12: return .caption
    case ...14: return .footnote
    case ...15: return .subheadline
    case ...16: return .callout
    case ...19: return .body
    case ...21: return .title3
    case ...27: return .title2
    case ...33: return .title
    default:    return .largeTitle
    }
}

// The older call form. The default design now draws in Inter; monospaced and rounded still use
// the system faces until the screens that ask for them are restyled.
private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let baseSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: novaTextStyle(near: size))
        self.baseSize = size
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        if design == .default {
            content.font(.custom(NovaFace.inter.fontName(weight: weight), size: baseSize,
                                 relativeTo: novaTextStyle(near: baseSize)))
        } else {
            content.font(.system(size: size, weight: weight, design: design))
        }
    }
}

// A bundled face with the spec's line height and tracking, both of which grow with the text
private struct NovaTextStyle: ViewModifier {
    @ScaledMetric private var scaledSize: CGFloat
    private let size: CGFloat
    private let name: String
    private let lineHeight: CGFloat?
    private let tracking: CGFloat

    init(face: NovaFace, size: CGFloat, weight: Font.Weight, lineHeight: CGFloat?, tracking: CGFloat) {
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: novaTextStyle(near: size))
        self.size = size
        self.name = face.fontName(weight: weight)
        self.lineHeight = lineHeight
        self.tracking = tracking
    }

    func body(content: Content) -> some View {
        content
            .font(.custom(name, size: size, relativeTo: novaTextStyle(near: size)))
            .tracking(tracking * scaledSize)
            .lineSpacing(extraLineSpacing)
    }

    // SwiftUI adds lineSpacing on top of the font's own line height, so only the difference
    // between that and the asked multiple is added
    private var extraLineSpacing: CGFloat {
        guard let lineHeight else { return 0 }
        let natural = UIFont(name: name, size: scaledSize)?.lineHeight ?? scaledSize * 1.2
        return max(0, scaledSize * lineHeight - natural)
    }
}

extension View {
    func novaFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }

    // Inter at any size and weight, with an optional line height multiple and tracking in em
    func novaText(_ size: CGFloat, weight: Font.Weight = .regular,
                  lineHeight: CGFloat? = nil, tracking: CGFloat = 0) -> some View {
        modifier(NovaTextStyle(face: .inter, size: size, weight: weight,
                               lineHeight: lineHeight, tracking: tracking))
    }

    // Space Grotesk Medium for the wordmark, the Talk line and screen titles
    func novaDisplay(_ size: CGFloat = Theme.TypeSize.screenTitle,
                     lineHeight: CGFloat? = Theme.LineHeight.title) -> some View {
        modifier(NovaTextStyle(face: .display, size: size, weight: .medium,
                               lineHeight: lineHeight, tracking: Theme.Tracking.title))
    }

    // Reading text: Inter 16 at 1.55
    func novaBody() -> some View {
        novaText(Theme.TypeSize.body, lineHeight: Theme.LineHeight.body)
    }

    // Muted captions under a row title
    func novaCaption() -> some View {
        novaText(Theme.TypeSize.caption)
    }

    // The small label above a group or inside a card: 12 semibold, tracked. Callers uppercase it.
    func novaLabel() -> some View {
        novaText(Theme.TypeSize.label, weight: .semibold, tracking: Theme.Tracking.label)
    }
}
