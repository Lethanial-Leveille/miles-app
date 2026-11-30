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
    var level: () -> Float = { .zero }
    // Stops the loop while nobody can see the bar, such as under a pushed screen
    var isPaused: Bool = false
    // During the unlock: the bar goes from asleep to lit, holds, then settles into `state`, all
    // on the unlock's own clock (UnlockTimeline), drawn on this view's own frames
    var unlock: UnlockLight? = nil

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduced(systemReduceMotion) }

    // Raw loudness jumps every buffer; a bar that followed it exactly would flicker
    @State private var smoother = LevelSmoother()
    @State private var history = LevelHistory()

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

    private typealias Bar = Theme.Bar

    private var barBody: some View {
        // The unlock runs its frames even with Reduce Motion (its steps are fades) and for a
        // state that does not loop; it ends by itself, so nothing keeps going
        let still = unlock == nil && (reduceMotion || !state.loops)
        return TimelineView(.animation(minimumInterval: nil, paused: still || isPaused)) { context in
            let look = look(at: context.date)
            ZStack(alignment: .top) {
                // The light the bar throws behind itself
                Ellipse()
                    .fill(EllipticalGradient(colors: [Theme.accent.opacity(Bar.haloCenterOpacity), .clear],
                                             center: .center, startRadiusFraction: .zero,
                                             endRadiusFraction: Bar.haloReach))
                    .frame(width: Bar.glowWidth, height: Bar.glowHeight)
                    .scaleEffect(look.haloScale)
                    .opacity(look.haloOpacity)

                bar(look)
                    .frame(width: Bar.width, height: Bar.height)
                    .scaleEffect(x: look.scaleX, y: look.scaleY)
                    .opacity(look.opacity)
                    .padding(.top, Self.barTop)

                reflection(look)
                    .padding(.top, Self.barTop + Bar.height + Bar.reflectionGap)
                    .opacity(look.reflectionOpacity)
            }
            .frame(width: Bar.glowWidth, height: Self.frameHeight, alignment: .top)
        }
    }

    // The bar, the travelling light while thinking clipped to its shape, then its glow
    private func bar(_ look: Look) -> some View {
        Capsule()
            .fill(look.fill)
            .overlay {
                if let sweep = look.sweep {
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        // The mockup's gradient repeats, so the band leaving on the right is
                        // followed by the next one entering on the left
                        ForEach(Self.sweepTiles, id: \.self) { tile in
                            let center = sweep - Bar.sweepRepeat * CGFloat(tile)
                            // Clear at both ends, so the band melts into the dim bar with no edge
                            LinearGradient(colors: [.clear, Theme.accentHighlight, .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: width * Bar.sweepWidth)
                                .offset(x: (center - Bar.sweepWidth / 2) * width)
                        }
                    }
                    .clipShape(Capsule())
                }
            }
            .shadow(color: Theme.accent.opacity(look.glowOpacity), radius: look.glowRadius)
            .shadow(color: Theme.accent.opacity(look.glowOpacity * Bar.coreGlowOpacity),
                    radius: look.glowRadius * Bar.coreGlowRadius)
    }

    private func reflection(_ look: Look) -> some View {
        HStack(alignment: .top, spacing: Bar.reflectionSpacing) {
            ForEach(Bar.reflectionHeights.indices, id: \.self) { i in
                Capsule()
                    .fill(Theme.accent)
                    // One height for every tick: the waveform's shape comes from the level alone
                    .frame(width: Bar.reflectionWidth, height: Self.reflectionMax)
                    .scaleEffect(x: 1, y: look.reflectionScale(i), anchor: .top)
            }
        }
        .frame(height: Self.reflectionMax, alignment: .top)
    }

    // MARK: The marker

    private var markerBody: some View {
        Capsule()
            .fill(Theme.accent)
            .frame(width: Bar.markerWidth, height: Bar.markerHeight)
            .shadow(color: Theme.accent.opacity(Bar.markerGlowOpacity), radius: Bar.markerGlowRadius)
            .shadow(color: Theme.accent.opacity(Bar.markerCoreOpacity), radius: Bar.markerCoreRadius)
    }

    // MARK: Look per state

    private static let reflectionMax = Bar.reflectionHeights.max() ?? Bar.glowHeight
    // The bar sits centred in its halo
    static let barTop = (Bar.glowHeight - Bar.height) / 2
    static let frameHeight = barTop + Bar.height + Bar.reflectionGap + reflectionMax
    // The bands drawn for the travelling light: the one crossing now and the one coming next
    private static let sweepTiles = [0, 1]

    // One frame of the bar
    private struct Look {
        var fill: Color = Theme.accent
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var opacity: Double = 1
        var glowRadius: CGFloat = .zero
        var glowOpacity: Double = .zero
        var haloOpacity: Double = .zero
        var haloScale: CGFloat = 1
        var reflectionOpacity: Double = .zero
        // Where the travelling light is, 0 at the leading end to 1 at the trailing end
        var sweep: CGFloat? = nil
        var reflection: [CGFloat] = []

        func reflectionScale(_ i: Int) -> CGFloat {
            i < reflection.count ? reflection[i] : Bar.reflectionRest
        }

        // Part of the way from this look to another, every value in step
        func mixed(with other: Look, by amount: CGFloat) -> Look {
            let t = min(max(amount, 0), 1)
            if t <= 0 { return self }
            if t >= 1 { return other }
            func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * Double(t) }
            var look = Look()
            look.fill = fill.mix(with: other.fill, by: Double(t))
            look.scaleX = mix(scaleX, other.scaleX)
            look.scaleY = mix(scaleY, other.scaleY)
            look.opacity = mix(opacity, other.opacity)
            look.glowRadius = mix(glowRadius, other.glowRadius)
            look.glowOpacity = mix(glowOpacity, other.glowOpacity)
            look.haloOpacity = mix(haloOpacity, other.haloOpacity)
            look.haloScale = mix(haloScale, other.haloScale)
            look.reflectionOpacity = mix(reflectionOpacity, other.reflectionOpacity)
            look.reflection = t < 0.5 ? reflection : other.reflection
            look.sweep = t < 0.5 ? sweep : other.sweep
            return look
        }
    }

    // The state's look, or during the unlock: asleep, lighting to lit, then settling into it
    private func look(at date: Date) -> Look {
        let base = stateLook(at: date)
        guard let unlock else { return base }
        let t = date.timeIntervalSince(unlock.start)
        let asleep = Self.fixedLook(Bar.asleep, fill: Theme.accentDim)
        let lit = Self.fixedLook(Bar.lit, fill: Theme.accentBright)
        let lighting = asleep.mixed(with: lit, by: unlock.timeline.lightProgress(at: t))
        return lighting.mixed(with: base, by: unlock.timeline.settle(at: t))
    }

    // A look that holds still: asleep, or lit by the unlock
    private static func fixedLook(_ spec: Bar.Look, fill: Color) -> Look {
        var look = Look()
        look.fill = fill
        look.scaleX = spec.scaleX.lowerBound
        look.scaleY = spec.scaleY.lowerBound
        look.opacity = spec.opacity.lowerBound
        look.glowRadius = spec.glowRadius
        look.glowOpacity = spec.glowOpacity
        look.haloOpacity = spec.halo.lowerBound
        look.haloScale = spec.haloScale.lowerBound
        return look
    }

    private func stateLook(at date: Date) -> Look {
        // Taken modulo the period, because the clock counts seconds since 2001 and a number that
        // large loses the precision a smooth loop needs
        let time = date.timeIntervalSinceReferenceDate
        func cycle(_ period: Double) -> Double { time.truncatingRemainder(dividingBy: period) / period }
        // 0 to 1 and back, easing at both ends
        func breath(_ period: Double) -> CGFloat { CGFloat((1 - cos(2 * .pi * cycle(period))) / 2) }

        let still = reduceMotion
        let loud: CGFloat = state.followsLevel && !still
            ? smoother.next(CGFloat(min(max(level(), .zero), 1))) : .zero

        // Fill in one state's values. `t` is where the bar is between rest and peak; with Reduce
        // Motion the size holds at 1 and only colour and light change, so a state change is a fade.
        func apply(_ spec: Bar.Look, fill: Color, t: CGFloat) -> Look {
            var look = Look()
            look.fill = fill
            // Inward: the width and the halo start full and draw in as the level rises
            let shape = spec.inward ? 1 - t : t
            look.scaleX = still ? 1 : lerp(spec.scaleX, shape)
            look.scaleY = still ? 1 : lerp(spec.scaleY, t)
            look.opacity = lerp(spec.opacity, Double(t))
            look.glowRadius = spec.glowRadius
            look.glowOpacity = spec.glowOpacity
            look.haloOpacity = still ? spec.halo.upperBound : lerp(spec.halo, Double(t))
            look.haloScale = still ? 1 : lerp(spec.haloScale, shape)
            return look
        }

        switch state {
        case .ready:
            return apply(Bar.ready, fill: Theme.accent,
                         t: still ? Bar.breathStill : breath(Theme.Motion.readyPeriod))

        case .listening:
            var look = apply(Bar.listening, fill: Theme.accentBright, t: loud)
            look.reflectionOpacity = Bar.reflectionOpacity
            look.reflection = waveform(loudness: loud, at: time, still: still)
            return look

        case .thinking:
            var look = apply(Bar.thinking, fill: Theme.accentDim, t: .zero)
            // Across the bar, then the next one, as the mockup's repeating gradient does
            look.sweep = still ? Bar.sweepStill : CGFloat(cycle(Theme.Motion.thinkingPeriod)) * Bar.sweepRepeat
            return look

        case .speaking:
            var look = apply(Bar.speaking, fill: Theme.accentBright, t: loud)
            look.reflectionOpacity = Bar.reflectionOpacity
            look.reflection = waveform(loudness: loud, at: time, still: still)
            return look

        case .asleep:
            return apply(Bar.asleep, fill: Theme.accentDim, t: .zero)

        case .marker:
            return Look()
        }
    }

    // The ticks under the bar are a real waveform: the level as it was over the last moments,
    // one tick per sample, newest on the right. Silence leaves them resting low.
    private func waveform(loudness: CGFloat, at time: TimeInterval, still: Bool) -> [CGFloat] {
        let count = Bar.reflectionHeights.count
        if still { return Array(repeating: Bar.reflectionStill, count: count) }
        history.record(loudness, at: time, keeping: count)
        return history.samples(count).map { lerp(Bar.reflectionRest...1, $0) }
    }
}

// The unlock under way: when it started and the timeline it runs
struct UnlockLight: Equatable {
    let start: Date
    let timeline: UnlockTimeline
}

private func lerp<T: BinaryFloatingPoint>(_ range: ClosedRange<T>, _ t: T) -> T {
    range.lowerBound + (range.upperBound - range.lowerBound) * t
}

// Rises fast and falls slowly, the way a level meter reads naturally
private final class LevelSmoother {
    private var value: CGFloat = .zero

    func next(_ target: CGFloat) -> CGFloat {
        let rate = target > value ? Theme.Bar.levelRise : Theme.Bar.levelFall
        value += (target - value) * rate
        return value
    }
}

// The level as it was, sampled every Theme.Bar.waveformInterval, for the waveform
private final class LevelHistory {
    private var values: [CGFloat] = []
    private var last: TimeInterval = 0

    func record(_ level: CGFloat, at time: TimeInterval, keeping count: Int) {
        guard time - last >= Theme.Bar.waveformInterval || values.isEmpty else { return }
        last = time
        values.append(level)
        if values.count > count { values.removeFirst(values.count - count) }
    }

    // Oldest first, padded with silence on the left until there is enough history
    func samples(_ count: Int) -> [CGFloat] {
        Array(repeating: 0, count: max(0, count - values.count)) + values
    }
}

