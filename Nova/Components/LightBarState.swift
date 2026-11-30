import Foundation

// What the light bar is showing. Foundation only, so Tests/LightBarStateChecks.swift can
// compile it with TalkPhase.swift alone.
enum LightBarState: CaseIterable, Equatable {
    // Talk states
    case ready, listening, thinking, speaking
    // The bar before Face ID: dim, a faint glow
    case asleep
    // The small lit mark beside Nova's newest message in Chat
    case marker

    // Talk's phase as the bar shows it: one bar state per phase
    static func forTalk(_ phase: TalkPhase) -> LightBarState {
        switch phase {
        case .ready:     return .ready
        case .listening: return .listening
        case .thinking:  return .thinking
        case .speaking:  return .speaking
        }
    }

    // Follows a live audio level (the mic while listening, Nova's voice while speaking)
    var followsLevel: Bool {
        self == .listening || self == .speaking
    }

    // Moves on its own clock when Reduce Motion is off
    var loops: Bool {
        switch self {
        case .ready, .listening, .thinking, .speaking: return true
        case .asleep, .marker:                         return false
        }
    }

    // The faint voice bars under the bar
    var showsReflection: Bool {
        followsLevel
    }
}
