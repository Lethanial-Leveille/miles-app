import SwiftUI

// The one light bar for the whole session (continuity rule a). The screens only publish where it
// should be: Talk its slot, Chat the slot beside Nova's newest message and the visible thread.
// HomeShell owns a single BarLayer over both screens that reads those slots and moves the bar
// between them. It is never faded out and replaced; the small marks beside older Nova messages
// are separate static marks.

enum BarSlot: Hashable {
    // The full LightBar frame in Talk (glow and reflection included)
    case talk
    // Beside Nova's newest message, or where the first reply will appear
    case marker
    // The visible part of the chat thread, so a marker scrolled out of view rests at its edge
    case thread
}

struct BarSlotKey: PreferenceKey {
    static let defaultValue: [BarSlot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [BarSlot: Anchor<CGRect>], nextValue: () -> [BarSlot: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    // Publishes this view's bounds as one of the bar's slots
    func barSlot(_ slot: BarSlot) -> some View {
        anchorPreference(key: BarSlotKey.self, value: .bounds) { [slot: $0] }
    }
}

extension LightBar {
    // Where the lit bar sits inside a LightBar frame of this size
    static func barRect(in frame: CGRect) -> CGRect {
        CGRect(x: frame.midX - Theme.Bar.width / 2, y: frame.minY + barTop,
               width: Theme.Bar.width, height: Theme.Bar.height)
    }
}

// Draws the bar at a point of its trip. progress is animated by HomeShell (0 Talk, 1 Chat);
// SwiftUI calls body with every in between value, so the bar is placed by BarTravel on each frame
// and nothing else on screen redraws for it.
struct BarLayer: View, Animatable {
    var progress: CGFloat
    let talkFrame: CGRect?
    let markerFrame: CGRect?
    let talkState: LightBarState
    // The bar's loop stops while nobody can see it (a screen is pushed over Home)
    let isPaused: Bool
    let level: () -> Float
    #if DEBUG
    var recorder: BarTravelRecorder?
    #endif

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            if reduceMotion {
                // No travel: the full bar and the marker crossfade in their own places
                if let talkFrame { fullBar(in: talkFrame).opacity(Double(1 - progress)) }
                if let markerFrame { marker(at: markerFrame).opacity(Double(progress)) }
            } else if progress <= 0.001, let talkFrame {
                fullBar(in: talkFrame)
            } else if progress >= 0.999, let markerFrame {
                marker(at: markerFrame)
            } else if let talkFrame, let markerFrame {
                travelling(talk: talkFrame, marker: markerFrame)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fullBar(in frame: CGRect) -> some View {
        LightBar(state: talkState, level: level, isPaused: isPaused)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }

    private func marker(at frame: CGRect) -> some View {
        LightBar(state: .marker)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }

    // In between: a lit capsule on the BarTravel path, its glow easing from the bar's to the
    // marker's, and the halo behind the full bar fading out as it leaves
    private func travelling(talk: CGRect, marker: CGRect) -> some View {
        let start = LightBar.barRect(in: talk)
        let rect = BarTravel.frame(from: start, to: marker, progress: progress)
        #if DEBUG
        recorder?.sample(rect)
        #endif
        let glow = Theme.Bar.markerGlowRadius + (Theme.Bar.travelGlowRadius - Theme.Bar.markerGlowRadius) * (1 - progress)
        return Capsule()
            .fill(Theme.accent)
            .frame(width: rect.width, height: rect.height)
            .shadow(color: Theme.accent.opacity(Theme.Bar.markerGlowOpacity), radius: glow)
            .shadow(color: Theme.accent.opacity(Theme.Bar.markerCoreOpacity), radius: glow / 3)
            .offset(x: rect.minX, y: rect.minY)
    }
}

#if DEBUG
// Debug builds only. Checks the mockup correction for piece 3 on every frame of the trip: the
// bar's frame never intersects a line of text you can read, Chat's messages or Talk's words.
// Text counts as readable from Theme.Motion's own fades: its opacity on that frame, from the
// same delays, durations and ease in out curve, at or above readableOpacity. The counts show in
// the Talk probe.
final class BarTravelRecorder {
    static let shared = BarTravelRecorder()
    // Below this a line is a ghost, not something to read
    static let readableOpacity: CGFloat = 0.15

    // Text frames, in the same coordinates as the bar layer
    var chatFrames: [CGRect] = []
    var talkFrames: [CGRect] = []
    private var startedAt = Date.distantPast
    private var toChat = true
    private(set) var samples = 0
    private(set) var overlaps = 0

    func begin(toChat: Bool) {
        startedAt = Date()
        self.toChat = toChat
    }

    func sample(_ rect: CGRect) {
        let t = Date().timeIntervalSince(startedAt)
        typealias M = Theme.Motion
        let chat = toChat ? fade(t - M.chatRevealDelay, M.chatFadeDuration) : 1 - fade(t, M.chatFadeDuration)
        let talk = toChat ? 1 - fade(t, M.talkFadeDuration) : fade(t - M.talkRevealDelay, M.talkFadeDuration)
        samples += 1
        let hitsChat = chat >= Self.readableOpacity && chatFrames.contains { $0.intersects(rect) }
        let hitsTalk = talk >= Self.readableOpacity && talkFrames.contains { $0.intersects(rect) }
        if hitsChat || hitsTalk { overlaps += 1 }
    }

    // SwiftUI's ease in out, 0 to 1 over the duration
    private func fade(_ time: Double, _ duration: Double) -> CGFloat {
        BarTravel.curve(0.42, 0, 0.58, 1, at: CGFloat(time / duration))
    }
}
#endif
