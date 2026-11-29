import SwiftUI

// The light bar: one lit line that is Nova, the same bar as on the desk enclosure. It breathes
// when ready, follows his voice while listening, carries a travelling light while she thinks,
// and pulses with her voice while she speaks. Asleep before Face ID; a small marker in Chat.
//
// The audio level is read through a closure once per frame inside this view's own
// TimelineView, so nothing else on screen redraws when the level changes.
struct LightBar: View {
    let state: LightBarState
    // 0 to 1. Read every frame while listening or speaking, ignored otherwise.
    var level: () -> Float = { 0 }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Raw loudness jumps every buffer; a bar that followed it exactly would flicker
    @State private var smoother = LevelSmoother()

    var body: some View {
        Group {
            if state == .marker {
                markerBody
            } else {
                barBody
            }
        }
        .animation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.barStateChange, value: state)
        .accessibilityHidden(true)
    }

    // MARK: The bar

    private var barBody: some View {
        TimelineView(.animation(minimumInterval: nil, paused: reduceMotion || !state.loops)) { context in
            let look = look(at: context.date)
            ZStack(alignment: .top) {
                // The light the bar throws behind itself
                Ellipse()
                    .fill(EllipticalGradient(colors: [Theme.accent.opacity(0.55), Theme.accent.opacity(0)],
                                             center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                    .frame(width: Theme.Bar.glowWidth, height: Theme.Bar.glowHeight)
                    .scaleEffect(look.haloScale)
                    .opacity(look.haloOpacity)

                bar(look)
                    .frame(width: Theme.Bar.width, height: Theme.Bar.height)
                    .scaleEffect(x: look.scaleX, y: look.scaleY)
                    .opacity(look.opacity)
                    .padding(.top, (Theme.Bar.glowHeight - Theme.Bar.height) / 2)

                reflection(look)
                    .padding(.top, (Theme.Bar.glowHeight + Theme.Bar.height) / 2 + Theme.Bar.reflectionGap)
                    .opacity(look.reflectionOpacity)
            }
            .frame(width: Theme.Bar.glowWidth, height: Self.frameHeight, alignment: .top)
        }
    }

    // Glow, then the bar itself, then the sweep while thinking, all clipped to the bar's shape
    private func bar(_ look: Look) -> some View {
        Capsule()
            .fill(look.fill)
            .overlay {
                if let sweep = look.sweep {
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        // The CSS gradient repeats every two bar widths, so the band leaving on
                        // the right is followed by the next one entering on the left
                        ForEach(0..<2, id: \.self) { tile in
                            let center = sweep - 2 * CGFloat(tile)
                            // Clear at both ends, so the band melts into the dim bar with no edge
                            LinearGradient(colors: [Theme.accentHighlight.opacity(0), Theme.accentHighlight,
                                                    Theme.accentHighlight.opacity(0)],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: width * Self.sweepWidth)
                                .offset(x: center * width - width * Self.sweepWidth / 2)
                        }
                    }
                    .clipShape(Capsule())
                }
            }
            .shadow(color: Theme.accent.opacity(look.glowOpacity), radius: look.glowRadius)
            // A second, tighter glow so the core reads as lit, like the CSS box shadow
            .shadow(color: Theme.accent.opacity(look.glowOpacity * 0.6), radius: look.glowRadius / 3)
    }

    private func reflection(_ look: Look) -> some View {
        HStack(alignment: .top, spacing: Theme.Bar.reflectionSpacing) {
            ForEach(Theme.Bar.reflectionHeights.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: Theme.Bar.reflectionWidth / 2)
                    .fill(Theme.accent)
                    .frame(width: Theme.Bar.reflectionWidth, height: Theme.Bar.reflectionHeights[i])
                    .scaleEffect(x: 1, y: look.reflectionScale(i), anchor: .top)
            }
        }
        .frame(height: Self.reflectionMax, alignment: .top)
    }

    // MARK: The marker

    private var markerBody: some View {
        Capsule()
            .fill(Theme.accent)
            .frame(width: Theme.Bar.markerWidth, height: Theme.Bar.markerHeight)
            .shadow(color: Theme.accent.opacity(0.7), radius: 5)
            .shadow(color: Theme.accent.opacity(0.4), radius: 2)
    }

    // MARK: Look per state

    private static let reflectionMax = Theme.Bar.reflectionHeights.max() ?? 30
    static let frameHeight = (Theme.Bar.glowHeight + Theme.Bar.height) / 2
        + Theme.Bar.reflectionGap + reflectionMax
    // The bright band is 30 percent of a gradient twice the bar's width (35 to 65 percent)
    private static let sweepWidth: CGFloat = 0.6
    // Each reflection bar has its own pace, from the mockup
    private static let reflectionPeriods: [Double] = [0.9, 0.7, 1.1, 0.8, 1.0, 0.75, 0.95, 0.85, 0.7, 1.05, 0.9]

    private struct Look {
        var fill: Color = Theme.accent
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var opacity: Double = 1
        var glowRadius: CGFloat = 5
        var glowOpacity: Double = 0.4
        var haloOpacity: Double = 0
        var haloScale: CGFloat = 1
        var reflectionOpacity: Double = 0
        // Where the travelling light is, 0 at the leading end to 1 at the trailing end
        var sweep: CGFloat? = nil
        var reflection: [CGFloat] = []

        func reflectionScale(_ i: Int) -> CGFloat {
            i < reflection.count ? reflection[i] : 0.25
        }
    }

    private func look(at date: Date) -> Look {
        // Taken modulo the period, because the clock counts seconds since 2001 and a number that
        // large loses the precision a smooth loop needs
        let time = date.timeIntervalSinceReferenceDate
        func cycle(_ period: Double) -> Double { time.truncatingRemainder(dividingBy: period) / period }
        // 0 to 1 and back, easing at both ends
        func breath(_ period: Double) -> CGFloat { CGFloat((1 - cos(2 * .pi * cycle(period))) / 2) }

        let still = reduceMotion
        let loud: CGFloat = state.followsLevel && !still ? smoother.next(CGFloat(min(max(level(), 0), 1))) : 0
        var look = Look()

        switch state {
        case .ready:
            let k = still ? 0.5 : breath(Theme.Motion.readyPeriod)
            look.fill = Theme.accent
            look.scaleX = still ? 1 : 0.90 + 0.06 * k
            look.opacity = 0.55 + 0.25 * Double(k)
            look.glowRadius = 5
            look.glowOpacity = 0.4
            look.haloOpacity = 0.25

        case .listening:
            look.fill = Theme.accentBright
            look.scaleX = still ? 1 : 0.82 + 0.26 * loud
            look.glowRadius = 12
            look.glowOpacity = 0.9
            look.haloOpacity = still ? 0.8 : 0.45 + 0.45 * Double(loud)
            look.haloScale = still ? 1 : 0.9 + 0.22 * loud
            look.reflectionOpacity = Theme.Bar.reflectionOpacity
            look.reflection = reflection(loudness: loud, time: time, still: still)

        case .thinking:
            look.fill = Theme.accentDim
            look.glowRadius = 7
            look.glowOpacity = 0.5
            look.haloOpacity = 0.35
            // Across and off the bar in the first half of the loop, as the CSS background does
            look.sweep = still ? 0.5 : CGFloat(cycle(Theme.Motion.thinkingPeriod)) * 2

        case .speaking:
            look.fill = Theme.accentBright
            look.scaleX = still ? 1 : 0.92 + 0.14 * loud
            look.scaleY = still ? 1 : 1 + 0.5 * loud
            look.glowRadius = 14
            look.glowOpacity = 1
            look.haloOpacity = still ? 1 : 0.6 + 0.4 * Double(loud)
            look.haloScale = still ? 1 : 0.95 + 0.15 * loud
            look.reflectionOpacity = Theme.Bar.reflectionOpacity
            look.reflection = reflection(loudness: loud, time: time, still: still)

        case .asleep:
            look.fill = Theme.accentDim
            look.glowRadius = 3
            look.glowOpacity = 0.25

        case .marker:
            break
        }
        return look
    }

    // Each reflection bar rests at a quarter of its height and rises with the level, each on
    // its own pace so they never move as one block
    private func reflection(loudness: CGFloat, time: TimeInterval, still: Bool) -> [CGFloat] {
        Self.reflectionPeriods.map { period in
            if still { return 0.6 }
            let phase = time.truncatingRemainder(dividingBy: period) / period
            let wobble = CGFloat(0.6 + 0.4 * sin(2 * .pi * phase))
            return 0.25 + 0.75 * loudness * wobble
        }
    }
}

// Rises fast and falls slowly, the way a level meter reads naturally
private final class LevelSmoother {
    private var value: CGFloat = 0

    func next(_ target: CGFloat) -> CGFloat {
        let rate: CGFloat = target > value ? 0.45 : 0.12
        value += (target - value) * rate
        return value
    }
}
