import CoreGraphics

// The unlock, as values at a moment, from the instant Face ID (or the password) succeeds. Pure
// (CoreGraphics only, with BarTravel's curve), so Tests/UnlockTimelineChecks.swift can check the
// staging without a screen. Theme.Motion holds the numbers and builds both timelines; the
// enclosure, the bar and the debug recorder all read the same one, so what is drawn and what is
// checked cannot drift apart.
//
// The staging (plan 7.7, spec Unlock2): the bar lights over `light`; after `enclosureDelay` the
// enclosure fades over `enclosureFade` and grows to `growScale` over `enclosureGrow` while the bar
// stays put; the header, the greeting and the status line fade in over `homeFade` from `homeDelay`,
// which is never before the enclosure has faded out completely (mockup correction, Nov 29), and the
// bar settles from lit into Talk's Ready over that same fade. With Reduce Motion the same order
// runs as plain crossfades: no growth, nothing moves, nothing loops.
struct UnlockTimeline: Equatable {
    var light: Double
    var enclosureDelay: Double
    var enclosureFade: Double
    var enclosureGrow: Double
    var growScale: CGFloat
    var homeDelay: Double
    var homeFade: Double

    // The CSS `ease` the mockup's transitions use (Theme.Motion.unlockHome runs the same curve)
    static let ease: (x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat) = (0.25, 0.1, 0.25, 1)

    // The moment the enclosure is fully gone
    var enclosureGone: Double { enclosureDelay + enclosureFade }
    // The moment everything has arrived: the bar is Talk's, routes may be delivered
    var end: Double { max(homeDelay + homeFade, enclosureDelay + enclosureGrow, light) }

    // 0 asleep to 1 lit
    func lightProgress(at t: Double) -> CGFloat { Self.eased(t, start: 0, duration: light) }

    func enclosureOpacity(at t: Double) -> CGFloat {
        1 - Self.eased(t, start: enclosureDelay, duration: enclosureFade)
    }

    func enclosureScale(at t: Double) -> CGFloat {
        1 + (growScale - 1) * Self.eased(t, start: enclosureDelay, duration: enclosureGrow)
    }

    // The header, the greeting and the status line
    func homeOpacity(at t: Double) -> CGFloat { Self.eased(t, start: homeDelay, duration: homeFade) }

    // 0 still lit, 1 the bar is Talk's own (Ready)
    func settle(at t: Double) -> CGFloat { Self.eased(t, start: homeDelay, duration: homeFade) }

    // The fraction of a step done at t, on the mockup's ease curve. A step of no length is done
    // the moment it starts.
    static func eased(_ t: Double, start: Double, duration: Double) -> CGFloat {
        guard t > start else { return 0 }
        guard duration > 0, t < start + duration else { return 1 }
        return BarTravel.curve(ease.x1, ease.y1, ease.x2, ease.y2, at: CGFloat((t - start) / duration))
    }
}
