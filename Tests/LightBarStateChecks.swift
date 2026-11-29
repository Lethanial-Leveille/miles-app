import Foundation

// Standalone checks for the light bar's state mapping. Compiled with
// Nova/Services/TalkPhase.swift and Nova/Components/LightBarState.swift (Foundation only).
@main
struct LightBarStateChecks {
    static func main() {
        // Every Talk phase, as the bar shows it
        precondition(LightBarState.forTalk(.starting) == .thinking)
        precondition(LightBarState.forTalk(.thinking) == .thinking)
        precondition(LightBarState.forTalk(.listening) == .listening)
        precondition(LightBarState.forTalk(.speaking) == .speaking)
        precondition(LightBarState.forTalk(.waiting) == .ready)
        precondition(LightBarState.forTalk(.stopped) == .ready)

        // Talk never puts the bar to sleep or turns it into the chat marker
        let fromTalk: [TalkPhase] = [.starting, .listening, .thinking, .speaking, .waiting, .stopped]
        let shown = Set(fromTalk.map(LightBarState.forTalk))
        precondition(shown == [.ready, .listening, .thinking, .speaking])

        // Only listening and speaking follow an audio level, and only they show the reflection
        for state in LightBarState.allCases {
            precondition(state.followsLevel == (state == .listening || state == .speaking))
            precondition(state.showsReflection == state.followsLevel)
        }

        // The four Talk states loop; asleep and the marker hold still
        precondition(LightBarState.allCases.filter(\.loops) == [.ready, .listening, .thinking, .speaking])

        print("LightBarStateChecks passed")
    }
}
