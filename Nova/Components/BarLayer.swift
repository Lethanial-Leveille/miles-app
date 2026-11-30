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
    // The unlock under way, if any: the bar lights in Talk's slot and settles into Ready there
    var unlock: UnlockLight? = nil
    #if DEBUG
    var recorder: BarTravelRecorder?
    #endif

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduced(systemReduceMotion) }

    var body: some View {
        #if DEBUG
        let _ = recorder?.drawn()
        #endif
        ZStack(alignment: .topLeading) {
            if reduceMotion {
                // No travel: the full bar and the marker crossfade in their own places
                // In two steps, the one leaving first, so the two never show at once
                if let talkFrame { fullBar(in: talkFrame).opacity(Double(max(0, 1 - 2 * progress))) }
                if let markerFrame { marker(at: markerFrame).opacity(Double(max(0, 2 * progress - 1))) }
            } else if progress <= 0.001, let talkFrame {
                fullBar(in: talkFrame)
            } else if progress >= 0.999, let markerFrame {
                marker(at: markerFrame)
            } else if let talkFrame, let markerFrame {
                // The live bar hands over to the travelling one over the first part of the trip,
                // so its breath, brightness and halo fade rather than switch off
                let handover = min(progress / Theme.Bar.travelHandover, 1)
                if handover < 1 {
                    fullBar(in: talkFrame).opacity(Double(1 - handover))
                }
                travelling(talk: talkFrame, marker: markerFrame).opacity(Double(handover))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fullBar(in frame: CGRect) -> some View {
        LightBar(state: talkState, level: level, isPaused: isPaused, unlock: unlock)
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

// One side's fade (Talk's or Chat's words) for a switch: from where it was, to its target,
// after a delay, ease in out. HomeShell runs it and the debug recorder reads the same values.
struct SideFade: Equatable {
    var from: CGFloat
    var to: CGFloat
    var start = Date.distantPast
    var delay: Double = 0
    var duration: Double = Theme.Motion.barTravelDuration

    func value(at date: Date) -> CGFloat {
        let t = (date.timeIntervalSince(start) - delay) / duration
        guard t > 0 else { return from }
        guard t < 1 else { return to }
        return from + (to - from) * BarTravel.curve(0.42, 0, 0.58, 1, at: CGFloat(t))
    }

    // With Reduce Motion the side leaving fades out first and the other then fades in, so the
    // two never show at once
    func animation(reduceMotion: Bool) -> Animation {
        guard reduceMotion else { return Theme.Motion.sideFade(duration: duration, delay: delay) }
        return Theme.Motion.reducedStep(after: to > from)
    }
}

#if DEBUG
// Debug builds only. Checks the mockup correction for piece 3 on every frame of the trip: the
// bar's frame never intersects a line of text you can read, Chat's messages or Talk's words.
// Text counts as readable from the fades HomeShell runs: each side's opacity on that frame,
// from where it was when the switch came (so a switch mid flight is modelled too), its target,
// delay, duration and the ease in out curve, at or above readableOpacity. The counts show in
// the Talk probe.
final class BarTravelRecorder {
    static let shared = BarTravelRecorder()
    // Text frames, in the same coordinates as the bar layer
    var chatFrames: [CGRect] = []
    var talkFrames: [CGRect] = []
    private var chatFade = SideFade(from: 0, to: 0)
    private var talkFade = SideFade(from: 1, to: 1)
    private(set) var samples = 0
    private(set) var overlaps = 0
    // Switches that came while the last one was still moving
    private(set) var midFlight = 0
    // Where the last crossing was, for reading a failure
    private(set) var lastOverlap = ""

    // The fades HomeShell chose for this switch
    func begin(chat: SideFade, talk: SideFade, interrupted: Bool) {
        chatFade = chat
        talkFade = talk
        begun = Date()
        switches += 1
        committedSwitch = 0
        lastInterrupted = interrupted
        if interrupted { midFlight += 1 }
    }

    // The bar layer was drawn. The first time after a switch is the frame the switch reached the
    // screen: SwiftUI starts the trip and both sides' fades together there, so the fades modelled
    // here start there too, not at the tap. When the main thread stalls after a tap, timing them
    // from the tap had them showing Chat's text long before the drawn fade did, and the check
    // counted crossings that were never on screen. Nothing else changes: the same fades, the same
    // readable threshold, every frame of the trip sampled.
    func drawn() {
        guard switches > 0, committedSwitch != switches else { return }
        committedSwitch = switches
        let late = max(0, Date().timeIntervalSince(begun))
        chatFade.start = chatFade.start.addingTimeInterval(late)
        talkFade.start = talkFade.start.addingTimeInterval(late)
        lastCommitMs = Int(late * 1000)
        if lastCommitMs > longestCommitMs {
            longestCommitMs = lastCommitMs
            longestCommit = "\(lastCommitMs)ms@s\(switches)"
        }
    }
    private var committedSwitch = 0
    private var lastCommitMs = 0
    private var longestCommitMs = 0
    // The longest a switch took to reach the screen, and which switch it was
    private(set) var longestCommit = ""
    // For reading a crossing: which switch it came in, how long after it, and whether it was
    // a switch mid flight
    private var begun = Date.distantPast
    private var switches = 0
    private var lastInterrupted = false
    private var firstOverlap = ""

    // The longest wait, over all switches, from a switch to the first frame of its trip, and the
    // switch it was: the fades here are timed from the switch, the drawn trip from that frame
    private(set) var longestStart = ""
    private var longestStartMs = 0
    private var sampledSwitch = 0

    func sample(_ rect: CGRect) {
        let now = Date()
        samples += 1
        if sampledSwitch != switches {
            sampledSwitch = switches
            let wait = Int(now.timeIntervalSince(begun) * 1000)
            if wait > longestStartMs {
                longestStartMs = wait
                longestStart = "\(wait)ms@s\(switches)"
            }
        }
        let chat = chatFade.value(at: now), talk = talkFade.value(at: now)
        let readable = Theme.Motion.readableOpacity
        let hitsChat = chat >= readable && chatFrames.contains { $0.intersects(rect) }
        let hitsTalk = talk >= readable && talkFrames.contains { $0.intersects(rect) }
        if hitsChat || hitsTalk {
            overlaps += 1
            let text = (hitsChat ? chatFrames : talkFrames).first { $0.intersects(rect) } ?? .zero
            lastOverlap = "\(hitsChat ? "chat" : "talk")@\(String(format: "%.2f", hitsChat ? chat : talk))"
                + " bar=\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width))x\(Int(rect.height))"
                + " text=\(Int(text.minX)),\(Int(text.minY)),\(Int(text.width))x\(Int(text.height))"
                + " switch=\(switches)\(lastInterrupted ? "i" : "")"
                + " after=\(Int(now.timeIntervalSince(begun) * 1000))ms"
                + " first=\(firstOverlap.isEmpty ? "this" : firstOverlap)"
            if firstOverlap.isEmpty {
                firstOverlap = "s\(switches)@\(Int(now.timeIntervalSince(begun) * 1000))ms"
                    + "_bar=\(String(format: "%.1f,%.1f,%.1fx%.1f", rect.minX, rect.minY, rect.width, rect.height))"
            }
        }
    }
}
#endif
