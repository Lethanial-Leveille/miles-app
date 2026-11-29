import SwiftUI

// Liquid Glass for controls that float over content: the Today and Menu buttons, the Talk and
// Chat switch, the message bar and round back buttons, and nothing else. Real iOS 26 system glass
// only. Content (background, cards, bubbles, rows) stays matte, the pinned approval card is the
// solid approval card, and the light bar never gets glass. With Reduce Transparency on, the matte
// colour is used. The app targets iOS 26, so there is no older fallback.

enum NovaGlass {
    // Matte instead of glass: Reduce Transparency, or the debug switch below
    static func isMatte(reduceTransparency: Bool) -> Bool {
        reduceTransparency || forcesMatte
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
    // What Reduce Transparency shows instead
    let matte: Color
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if NovaGlass.isMatte(reduceTransparency: reduceTransparency) {
            content.background(matte, in: shape)
        } else {
            // Never tinted: cyan fill is only for primary actions, which are solid
            content.glassEffect(.regular.interactive(interactive), in: shape)
        }
    }
}

extension View {
    func novaGlass<S: Shape>(in shape: S, matte: Color = Theme.surface,
                             interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, matte: matte, interactive: interactive))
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
        GlassEffectContainer(spacing: spacing) { content() }
    }
}

// The Talk and Chat switch: two segments on a glass track, the chosen one a solid neutral
// capsule (the selected surface colour, primary text) that slides across. Never cyan. Each
// segment is a full 44 point target, and the labels stop growing at Theme.Glass.switchMaxTextSize
// so both keep clear padding at the largest text sizes.
struct GlassSwitch<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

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

    private var index: Int { options.firstIndex(of: selection) ?? 0 }

    var body: some View {
        NovaGlassGroup(spacing: gap) {
            ZStack(alignment: .leading) {
                // The chosen segment: the selected grey from the mockup, the same on glass and
                // in the matte fallback
                Capsule()
                    .fill(Theme.selected)
                    .frame(width: segmentWidth, height: pillHeight)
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
                                .allowsTightening(true)
                                .foregroundStyle(option == selection ? Theme.textPrimary : Theme.textMuted)
                                .dynamicTypeSize(...Theme.Glass.switchMaxTextSize)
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
