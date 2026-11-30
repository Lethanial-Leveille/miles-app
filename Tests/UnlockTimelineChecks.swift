import CoreGraphics

// Standalone checks for the unlock's staging (plan 7.7, spec Unlock2, mockup correction Nov 29).
// Compiled with Nova/Components/BarTravel.swift and Nova/Components/UnlockTimeline.swift. The
// numbers are Theme.Motion's (copied here, since Theme needs SwiftUI): the bar lights over 600 ms,
// the enclosure fades over 900 ms and grows to 1.25 over 1200 ms after a 500 ms delay, the header
// and greeting fade in over 700 ms once the enclosure is gone. Reduce Motion: 300 ms crossfades.

private let standard = UnlockTimeline(light: 0.6, enclosureDelay: 0.5, enclosureFade: 0.9,
                                      enclosureGrow: 1.2, growScale: 1.25,
                                      homeDelay: 0.5 + 0.9, homeFade: 0.7)
private let reduced = UnlockTimeline(light: 0.3, enclosureDelay: 0.3, enclosureFade: 0.3,
                                     enclosureGrow: 0, growScale: 1,
                                     homeDelay: 0.6, homeFade: 0.3)

private func close(_ a: CGFloat, _ b: CGFloat, _ slack: CGFloat = 0.0001) -> Bool { abs(a - b) <= slack }

// Every few milliseconds of a timeline, past its end
private func moments(_ line: UnlockTimeline) -> [Double] {
    stride(from: 0.0, through: line.end + 0.5, by: 0.002).map { $0 }
}

@main
struct UnlockTimelineChecks {
    static func main() {
        for (name, line) in [("standard", standard), ("reduced", reduced)] {
            // At the instant of success it looks exactly like the lock screen: bar asleep,
            // enclosure whole and its own size, nothing of Home showing
            precondition(close(line.lightProgress(at: 0), 0), name)
            precondition(close(line.enclosureOpacity(at: 0), 1), name)
            precondition(close(line.enclosureScale(at: 0), 1), name)
            precondition(close(line.homeOpacity(at: 0), 0), name)
            precondition(close(line.settle(at: 0), 0), name)

            // At the end: lit then settled into Talk's bar, enclosure gone, Home fully shown
            precondition(close(line.lightProgress(at: line.end), 1), name)
            precondition(close(line.enclosureOpacity(at: line.end), 0), name)
            precondition(close(line.homeOpacity(at: line.end), 1), name)
            precondition(close(line.settle(at: line.end), 1), name)

            var last = (light: CGFloat(0), enclosure: CGFloat(1), scale: CGFloat(1), home: CGFloat(0))
            for t in moments(line) {
                let light = line.lightProgress(at: t), enclosure = line.enclosureOpacity(at: t)
                let scale = line.enclosureScale(at: t), home = line.homeOpacity(at: t)
                // The greeting and the header never show while any of the enclosure does
                precondition(!(home > 0 && enclosure > 0), "\(name): both on screen at \(t)")
                // Every value runs one way only: nothing flickers back
                precondition(light >= last.light - 0.0001, "\(name): light went back at \(t)")
                precondition(enclosure <= last.enclosure + 0.0001, "\(name): enclosure came back at \(t)")
                precondition(scale >= last.scale - 0.0001, "\(name): enclosure shrank at \(t)")
                precondition(home >= last.home - 0.0001, "\(name): home faded back at \(t)")
                // The bar settles into Ready only while Home arrives, never while still dark
                precondition(line.settle(at: t) == 0 || light >= 1, "\(name): settled before lit at \(t)")
                precondition((0...1).contains(light) && (0...1).contains(enclosure) && (0...1).contains(home), name)
                last = (light, enclosure, scale, home)
            }
            // Home starts the moment the enclosure is gone, not later than needed
            precondition(close(CGFloat(line.homeDelay), CGFloat(line.enclosureGone)), name)
        }

        // The bound timings (7.7): 600 ms light, the enclosure from 500 ms, fading by 1400 ms and
        // grown by 1700 ms, Home arriving from 1400 ms (the spec's "about 1300", moved to the end
        // of the fade so the two never overlap)
        // CSS ease front loads: well over half lit halfway through, not yet fully
        precondition(standard.lightProgress(at: 0.3) > 0.5 && standard.lightProgress(at: 0.3) < 1)
        precondition(close(standard.lightProgress(at: 0.6), 1))
        precondition(close(standard.enclosureOpacity(at: 0.5), 1))
        precondition(standard.enclosureOpacity(at: 0.6) < 1)
        precondition(close(standard.enclosureOpacity(at: 1.4), 0))
        precondition(close(standard.enclosureScale(at: 1.7), 1.25))
        precondition(standard.enclosureScale(at: 1.0) > 1 && standard.enclosureScale(at: 1.0) < 1.25)
        precondition(close(standard.homeOpacity(at: 1.4), 0))
        precondition(standard.homeOpacity(at: 1.5) > 0)
        precondition(close(standard.end, 2.1))
        // The bar lights before the enclosure starts to go
        precondition(standard.lightProgress(at: standard.enclosureDelay) > 0.5)

        // Reduce Motion: nothing grows, the whole thing is short, and still in the same order
        for t in moments(reduced) { precondition(close(reduced.enclosureScale(at: t), 1)) }
        precondition(reduced.end < standard.end)
        precondition(close(reduced.lightProgress(at: reduced.enclosureDelay), 1))

        // A step of no length is done the moment it starts
        precondition(UnlockTimeline.eased(0.5, start: 0.5, duration: 0) == 0)
        precondition(UnlockTimeline.eased(0.5001, start: 0.5, duration: 0) == 1)

        print("UnlockTimelineChecks passed")
    }
}
