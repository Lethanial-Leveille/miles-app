import Foundation

// Where Talk is. TalkSession.Phase is this type. Foundation only, so the checks can compile it
// alone.
//
// Ready: the bar breathes and nothing listens until he taps (T1).
// Listening: the mic is open and his words appear as they arrive.
// Thinking: a turn is on the Pi, or his words are held until an earlier turn finishes there.
// Speaking: Nova's voice is playing and the mic is closed the whole time (T7).
enum TalkPhase: String, CaseIterable {
    case ready, listening, thinking, speaking
}
