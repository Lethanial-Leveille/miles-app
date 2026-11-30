import CoreGraphics

// Standalone checks for the light bar's travel. Compiled with Nova/Components/BarTravel.swift
// alone. The numbers are Theme's (copied here, since Theme needs SwiftUI): travel 650 ms on
// cubic bezier .3 .8 .3 1, Chat fades in after 350 ms, the return is the reverse in time.

private let travel: CGFloat = 0.65
private let chatRevealDelay: CGFloat = 0.35
private let chatFade: CGFloat = 0.35
private let returnDelay = chatRevealDelay + chatFade - travel

@main
struct BarTravelChecks {
    static func main() {
        // A phone 390 wide: the Talk bar centred, a marker beside a message near the bottom,
        // and one near the top (the bar rises then)
        let talk = CGRect(x: 80, y: 300, width: 230, height: 10)
        let markers = [CGRect(x: 16, y: 640, width: 18, height: 4), CGRect(x: 16, y: 150, width: 18, height: 4)]
        // Message text starts after the marker and its gap
        let textLeading: CGFloat = 16 + 18 + 12

        for marker in markers {
            // The ends are exact
            precondition(BarTravel.frame(from: talk, to: marker, progress: 0) == talk)
            precondition(BarTravel.frame(from: talk, to: marker, progress: 1) == marker)
            // Out of range progress is clamped
            precondition(BarTravel.frame(from: talk, to: marker, progress: -1) == talk)
            precondition(BarTravel.frame(from: talk, to: marker, progress: 2) == marker)

            // From columnAt on, the bar is marker sized and left of all message text
            var p = BarTravel.columnAt
            while p <= 1 {
                let f = BarTravel.frame(from: talk, to: marker, progress: p)
                precondition(f.maxX <= textLeading, "p \(p): right edge \(f.maxX)")
                precondition(abs(f.width - marker.width) < 0.001, "p \(p)")
                p += 0.01
            }

            // Until columnAt it stays at Talk's height, where there are no words
            var q: CGFloat = 0
            while q <= BarTravel.columnAt {
                let f = BarTravel.frame(from: talk, to: marker, progress: q)
                precondition(abs(f.midY - talk.midY) < 0.001, "q \(q) left Talk's height")
                q += 0.01
            }

            // The width only ever shrinks, and the vertical move never overshoots
            var last = talk.width
            for step in 0...100 {
                let f = BarTravel.frame(from: talk, to: marker, progress: CGFloat(step) / 100)
                precondition(f.width <= last + 0.0001, "grew at \(step)")
                last = f.width
                precondition(f.midY >= min(talk.midY, marker.midY) - 0.001 && f.midY <= max(talk.midY, marker.midY) + 0.001)
            }
        }

        // Talk to Chat: once Chat starts to show, the curve is past columnAt
        let atReveal = BarTravel.curve(0.3, 0.8, 0.3, 1, at: chatRevealDelay / travel)
        precondition(atReveal >= BarTravel.columnAt, "progress \(atReveal) when Chat appears")

        // Chat to Talk: the reversed curve, played after returnDelay, keeps the bar in the column
        // until Chat has fully faded out (chatFade)
        let intoReturn = (chatFade - returnDelay) / travel
        let returned = BarTravel.curve(0.7, 0, 0.7, 0.2, at: intoReturn)
        precondition(1 - returned >= BarTravel.columnAt, "progress \(1 - returned) when Chat is gone")

        // The reversed curve is the forward one mirrored in time, at every sample
        for step in 0...50 {
            let s = CGFloat(step) / 50
            let forward = BarTravel.curve(0.3, 0.8, 0.3, 1, at: 1 - s)
            let back = 1 - BarTravel.curve(0.7, 0, 0.7, 0.2, at: s)
            precondition(abs(forward - back) < 0.002, "mirror at \(s): \(forward) \(back)")
        }

        print("BarTravelChecks passed")
    }
}
