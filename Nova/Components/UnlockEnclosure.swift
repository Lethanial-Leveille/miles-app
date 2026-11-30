import SwiftUI

// The desk enclosure the light bar sits in before Face ID (Unlock2): a dark rounded block lit from
// above, with a soft pool of shadow on the desk under it. It is centred on the bar, which is drawn
// over it by whoever owns the bar (the lock screen's sleeping bar, then HomeShell's BarLayer).
//
// Still on the lock screen. During the unlock it fades and grows on the unlock's own clock while
// the bar stays put; only this view redraws for it.
struct UnlockEnclosure: View {
    // The middle of the bar, in the parent's coordinates
    let center: CGPoint
    // nil on the lock screen; the unlock under way otherwise
    var unlock: UnlockLight? = nil

    private typealias U = Theme.Unlock

    var body: some View {
        Group {
            if let unlock {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSince(unlock.start)
                    let opacity = unlock.timeline.enclosureOpacity(at: t)
                    let scale = unlock.timeline.enclosureScale(at: t)
                    #if DEBUG
                    let _ = UnlockRecorder.shared.sample(enclosure: Self.frame(center: center, scale: scale),
                                                         opacity: opacity, scale: scale, center: center)
                    #endif
                    shape(opacity: opacity, scale: scale)
                }
            } else {
                shape(opacity: 1, scale: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // The enclosure's body at a scale, in the parent's coordinates
    static func frame(center: CGPoint, scale: CGFloat) -> CGRect {
        let width = U.enclosureWidth * scale, height = U.enclosureHeight * scale
        return CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    private func shape(opacity: CGFloat, scale: CGFloat) -> some View {
        ZStack {
            // The pool of shadow on the desk: it fades with the enclosure but does not grow
            Ellipse()
                .fill(EllipticalGradient(colors: [Color.black.opacity(U.floorOpacity), .clear],
                                         center: .center, startRadiusFraction: .zero,
                                         endRadiusFraction: Theme.Bar.haloReach))
                .frame(width: U.floorWidth, height: U.floorHeight)
                .offset(y: U.enclosureHeight / 2 + U.floorGap + U.floorHeight / 2)

            RoundedRectangle(cornerRadius: U.enclosureRadius, style: .continuous)
                .fill(LinearGradient(stops: [.init(color: U.enclosureTop, location: 0),
                                             .init(color: U.enclosureMiddle, location: U.enclosureMiddleStop),
                                             .init(color: U.enclosureBottom, location: 1)],
                                     startPoint: Self.gradientStart, endPoint: Self.gradientEnd))
                // A hairline of light along the top and a darker edge along the base
                .overlay {
                    RoundedRectangle(cornerRadius: U.enclosureRadius, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Color.white.opacity(U.edgeLightOpacity), .clear,
                                                              .clear, Color.black.opacity(U.edgeShadeOpacity)],
                                                     startPoint: .top, endPoint: .bottom),
                                      lineWidth: U.edgeShadeWidth)
                }
                .frame(width: U.enclosureWidth, height: U.enclosureHeight)
                .shadow(color: Color.black.opacity(U.dropOpacity), radius: U.dropRadius, y: U.dropOffset)
                .scaleEffect(scale)
        }
        .opacity(Double(opacity))
        .position(center)
    }

    // CSS 170 degrees: down the block, leaning a little to the left at the bottom
    private static let gradientStart = UnitPoint(x: 0.59, y: 0)
    private static let gradientEnd = UnitPoint(x: 0.41, y: 1)
}

// Waits for the screen to draw a number of frames. A display link only fires once the main
// thread is free to draw, so this returns after a long first layout has reached the screen.
@MainActor
final class DisplayFrames: NSObject {
    private var link: CADisplayLink?
    private var left = 0
    private var finished: CheckedContinuation<Void, Never>?

    static func wait(_ count: Int) async {
        await DisplayFrames().run(count)
    }

    private func run(_ count: Int) async {
        await withCheckedContinuation { continuation in
            finished = continuation
            left = max(count, 1)
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    @objc private func tick() {
        left -= 1
        guard left <= 0 else { return }
        // Invalidating releases the link's hold on this object
        link?.invalidate()
        link = nil
        finished?.resume()
        finished = nil
    }
}

#if DEBUG
// Debug builds only. What the unlock UI tests read through the Talk probe: where the bar was on
// the lock screen and where Talk's bar starts (they must match: the bar does not jump), every
// frame of the unlock sampled for the greeting showing while the enclosure still does, the
// greeting crossing the enclosure or the bar, and any push route shown before the unlock ended.
final class UnlockRecorder {
    static let shared = UnlockRecorder()

    // "none" (no unlock this launch), "locked", "starting" (Home made, its first frames not yet
    // drawn), "running", "done"
    var stage = "none"
    // The bar's rectangle in screen coordinates on the lock screen, and in Talk when the unlock
    // starts
    var lockBar: CGRect?
    var talkBar: CGRect?
    // When Home (the header, greeting and status line) started to fade in
    var homeShownAt: Date?
    private(set) var samples = 0
    // Frames with the enclosure still visible after Home started to show
    private(set) var both = 0
    // Frames where shown text crossed the visible enclosure, or the bar
    private(set) var crossed = 0
    // The largest the enclosure grew (1 with Reduce Motion)
    private(set) var maxScale: CGFloat = 1
    // Push sheets shown, and how many of them came before the unlock ended
    var routesShown = 0
    var routesEarly = 0

    // Layouts of Talk's bar while the unlock runs (from the first frames Home draws to the end)
    // that put it anywhere but where the lock screen's bar slept, and the last such place, for
    // reading a failure. Home's first layout settles in passes before anything is drawn; those
    // are not counted, and talkBar must still end where the lock screen's bar was.
    private(set) var moved = 0
    private(set) var lastMove = "none"
    private var moveStart: Date?

    func talkBarLaidOut(_ rect: CGRect) {
        talkBar = rect
        guard stage == "running", let lock = lockBar else { return }
        if abs(lock.minX - rect.minX) > 0.5 || abs(lock.minY - rect.minY) > 0.5 {
            moved += 1
            if moveStart == nil { moveStart = Date() }
            lastMove = Self.point(rect) + String(format: "@%.0fms", Date().timeIntervalSince(moveStart ?? Date()) * 1000)
                + (homeShownAt == nil ? "-hidden" : "-shown")
        }
    }

    func sample(enclosure: CGRect, opacity: CGFloat, scale: CGFloat, center: CGPoint) {
        samples += 1
        maxScale = max(maxScale, scale)
        guard let shownAt = homeShownAt, Date() >= shownAt else { return }
        let text = BarTravelRecorder.shared.talkFrames
        let bar = CGRect(x: center.x - Theme.Bar.width / 2, y: center.y - Theme.Bar.height / 2,
                         width: Theme.Bar.width, height: Theme.Bar.height)
        if opacity > 0 {
            both += 1
            if text.contains(where: { $0.intersects(enclosure) }) { crossed += 1 }
        }
        if text.contains(where: { $0.intersects(bar) }) { crossed += 1 }
    }

    // For the probe: x,y of a rectangle's origin, to the tenth of a point
    static func point(_ rect: CGRect?) -> String {
        guard let rect else { return "none" }
        return String(format: "%.1f,%.1f", rect.minX, rect.minY)
    }
}
#endif
