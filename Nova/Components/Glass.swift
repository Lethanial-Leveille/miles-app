import SwiftUI

// Liquid Glass for controls that float over content: the Today and Menu buttons, the Talk and
// Chat switch, the input bar, round back buttons and the pinned approval card. Real iOS 26
// system glass only. Content (background, cards, bubbles, rows) stays matte, and the light bar
// never gets glass. With Reduce Transparency on, or before iOS 26, the matte colour is used.

enum NovaGlass {
    // System glass exists from iOS 26; before that every glass control is matte
    static var hasGlass: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    // Matte instead of glass: Reduce Transparency, an older iOS, or the debug switch below
    static func isMatte(reduceTransparency: Bool) -> Bool {
        reduceTransparency || !hasGlass || forcesMatte
    }

    // DEBUG only: -novaMatteGlass draws the Reduce Transparency fallback, for screenshots on a
    // simulator that cannot switch that setting
    static var forcesMatte: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-novaMatteGlass")
        #else
        return false
        #endif
    }
}

private struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    // Cyan only on the selected switch segment and the primary action
    let tint: Color?
    // What Reduce Transparency shows instead
    let matte: Color
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if NovaGlass.isMatte(reduceTransparency: reduceTransparency) {
            content.background(matte, in: shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            content.background(matte, in: shape)
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        return glass.interactive(interactive)
    }
}

extension View {
    func novaGlass<S: Shape>(in shape: S, tint: Color? = nil, matte: Color = Theme.surface,
                             interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, matte: matte, interactive: interactive))
    }
}

// Groups floating controls so their glass blends and morphs as one, as the system expects
struct NovaGlassGroup<Content: View>: View {
    var spacing: CGFloat = Theme.Space.gap
    @ViewBuilder var content: () -> Content

    init(spacing: CGFloat = Theme.Space.gap, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

// The Talk and Chat switch: two segments on glass, the chosen one on cyan tinted glass that
// slides across. Each segment is a full 44 point target.
struct GlassSwitch<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let segmentWidth = Theme.Glass.segmentWidth
    private let pillHeight = Theme.Glass.segmentPill
    private let inset = Theme.Glass.switchInset
    private let gap = Theme.Glass.segmentGap
    // Counts his taps, so the haptic answers a tap and never a change made in code
    @State private var taps = 0

    init(_ options: [Option], selection: Binding<Option>, title: @escaping (Option) -> String) {
        self.options = options
        self._selection = selection
        self.title = title
    }

    private var matte: Bool { NovaGlass.isMatte(reduceTransparency: reduceTransparency) }
    private var index: Int { options.firstIndex(of: selection) ?? 0 }

    var body: some View {
        NovaGlassGroup(spacing: gap) {
            ZStack(alignment: .leading) {
                // The chosen segment. Matte, it is the selected grey from the mockup; on glass it
                // takes the cyan tint, and its text turns dark to stay readable.
                Capsule()
                    .fill(Color.clear)
                    .frame(width: segmentWidth, height: pillHeight)
                    .novaGlass(in: Capsule(), tint: Theme.accent, matte: Theme.selected)
                    .offset(x: CGFloat(index) * (segmentWidth + gap))
                    .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.switchPill, value: index)

                HStack(spacing: gap) {
                    ForEach(options, id: \.self) { option in
                        Button {
                            if option != selection { taps += 1 }
                            selection = option
                        } label: {
                            Text(title(option))
                                .novaText(Theme.TypeSize.control, weight: .medium)
                                .lineLimit(1)
                                .minimumScaleFactor(Theme.Glass.titleMinScale)
                                .foregroundStyle(textColor(selected: option == selection))
                                .frame(width: segmentWidth, height: Theme.Size.minTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option == selection ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, inset)
            .novaGlass(in: Capsule(), matte: Theme.surface)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }

    private func textColor(selected: Bool) -> Color {
        guard selected else { return Theme.textMuted }
        return matte ? Theme.textPrimary : Theme.onAccent
    }
}

// The floating pill that holds the chat input and its send button
struct GlassInputBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        HStack(spacing: Theme.Space.buttonGap) {
            content()
        }
        .padding(.leading, Theme.Glass.inputLeading)
        .padding(.trailing, Theme.Glass.inputTrailing)
        .padding(.vertical, Theme.Glass.inputVertical)
        .frame(minHeight: Theme.Size.buttonLarge)
        .novaGlass(in: Capsule(), matte: Theme.surface)
        .overlay {
            // The matte bar keeps the mockup's hairline; glass draws its own edge
            if NovaGlass.isMatte(reduceTransparency: reduceTransparency) {
                Capsule().strokeBorder(Theme.hairline, lineWidth: Theme.Size.hairline)
            }
        }
    }
}
