import CoreGraphics

// Where the one light bar is while it travels between Talk and Chat. Pure geometry (CoreGraphics
// only), so Tests/BarTravelChecks.swift can check it without a screen.
//
// progress 0 is the Talk slot (the full bar), 1 is the marker slot beside Nova's newest message.
// The left end leads, as in the mockup: the bar shrinks toward its left end while that end glides
// to the marker column at Talk's height, where nothing is written. By `columnAt` it is marker
// sized in the column; the rest of the way is a straight drop or rise inside that column, left of
// every line of message text, while Talk's words have faded and before Chat's appear. So the bar
// never crosses text you can read. The return trip plays the same path
// backwards in time (Theme.Motion.barReturn), so it leaves the column only after Chat has faded.
enum BarTravel {
    // The fraction of the trip by which the bar is marker sized and in the marker column
    static let columnAt: CGFloat = 0.85

    static func frame(from talk: CGRect, to marker: CGRect, progress: CGFloat) -> CGRect {
        let p = min(max(progress, 0), 1)
        // Width and the left end, done by columnAt
        let across = min(p / columnAt, 1)
        let eased = ease(across)
        let width = lerp(talk.width, marker.width, eased)
        let height = lerp(talk.height, marker.height, eased)
        let minX = lerp(talk.minX, marker.minX, eased)
        // Only then up or down, inside the column: across Talk's own words the bar would pass
        // over the greeting while it is still fading
        let down = max(0, (p - columnAt) / (1 - columnAt))
        let midY = lerp(talk.midY, marker.midY, down)
        return CGRect(x: minX, y: midY - height / 2, width: width, height: height)
    }

    // Smoothstep, so the shrink starts and ends without a jolt
    private static func ease(_ t: CGFloat) -> CGFloat { t * t * (3 - 2 * t) }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    // The spec's cubic bezier timing curve, the same one SwiftUI runs: the eased progress at a
    // fraction of the duration. Used by the checks and by the debug overlap recorder.
    static func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, at time: CGFloat) -> CGFloat {
        let t = min(max(time, 0), 1)
        func bezier(_ a: CGFloat, _ b: CGFloat, _ s: CGFloat) -> CGFloat {
            3 * a * s * (1 - s) * (1 - s) + 3 * b * s * s * (1 - s) + s * s * s
        }
        var low: CGFloat = 0, high: CGFloat = 1
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if bezier(x1, x2, mid) < t { low = mid } else { high = mid }
        }
        return bezier(y1, y2, (low + high) / 2)
    }
}
