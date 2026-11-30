import Foundation

// Standalone checks for the Talk interaction rules. Compiled with Nova/Services/TalkPhase.swift
// and Nova/Services/TalkRules.swift (Foundation only). One block per row of the T table.

typealias R = TalkRules

private func run(_ events: [R.Event], from start: R.State = R.State()) -> (R.State, [R.Effect]) {
    var state = start
    var effects: [R.Effect] = []
    for event in events { effects = R.reduce(&state, event) }
    return (state, effects)
}

private func expect(_ condition: Bool, _ message: String, line: Int = #line) {
    precondition(condition, "line \(line): \(message)")
}

@main
struct TalkRulesChecks {
    static func main() {
        // T1: Ready never listens on its own; one tap gives Listening and opens the mic
        do {
            var state = R.State()
            for event in [R.Event.idleTimeout, .speechEnded, .voiceEnded, .heard("hello"), .micFailed] {
                let effects = R.reduce(&state, event)
                expect(state.phase == .ready && effects.isEmpty, "Ready moved on \(event)")
            }
            let effects = R.reduce(&state, .tap)
            expect(state.phase == .listening, "tap from Ready")
            expect(effects == [.openMic, .tick], "\(effects)")
        }

        // T2: a tap with words sends exactly those words; with none, back to Ready, nothing sent
        do {
            let (state, effects) = run([.tap, .heard("  What's on my list today  "), .tap])
            expect(state.phase == .thinking && state.awaiting && state.turnOnPi, "sent")
            expect(effects == [.closeMic, .tick, .send("What's on my list today")], "\(effects)")

            let (quiet, quietEffects) = run([.tap, .tap])
            expect(quiet.phase == .ready && !quiet.turnOnPi, "nothing heard")
            expect(!quietEffects.contains { if case .send = $0 { return true } else { return false } }, "sent nothing")

            // The end of speech wait sends the same way
            let (ended, endedEffects) = run([.tap, .heard("Add milk"), .speechEnded])
            expect(ended.phase == .thinking && endedEffects.last == .send("Add milk"), "end of speech")
        }

        // T3: a tap in Thinking listens again, the earlier reply is never spoken, a note says it
        // finished; words said meanwhile are held and sent when it does
        do {
            var (state, effects) = run([.tap, .heard("First"), .tap, .tap])
            expect(state.phase == .listening && !state.awaiting && state.turnOnPi, "abandoned")
            expect(effects == [.openMic, .tick], "\(effects)")

            effects = R.reduce(&state, .heard("Second"))
            effects = R.reduce(&state, .tap)
            expect(state.phase == .thinking && state.held == ["Second"], "held")
            expect(effects == [.closeMic, .tick], "nothing sent while the Pi is busy: \(effects)")

            effects = R.reduce(&state, .turnFinished(.reply("First reply", madeRequest: true)))
            expect(effects == [.note(.earlierFinished(madeRequest: true)), .send("Second")], "\(effects)")
            expect(!effects.contains(.speak("First reply")), "the earlier reply was spoken")
            expect(state.phase == .thinking && state.awaiting && state.turnOnPi && state.held.isEmpty, "now waiting")

            effects = R.reduce(&state, .turnFinished(.reply("Second reply", madeRequest: false)))
            expect(state.phase == .speaking && effects == [.speak("Second reply")], "\(effects)")

            // An abandoned turn that fails says so
            var failing = run([.tap, .heard("x"), .tap, .tap]).0
            let failed = R.reduce(&failing, .turnFinished(.failed))
            expect(failed == [.note(.earlierFailed)] && failing.phase == .listening, "\(failed)")
        }

        // T4: a tap while speaking stops the voice first, then listens
        do {
            let speaking = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            var state = speaking
            let effects = R.reduce(&state, .tap)
            expect(effects == [.stopVoice, .openMic, .tick], "\(effects)")
            expect(state.phase == .listening, "listening")
        }

        // T5: long press from every state gives Ready, mic closed, voice stopped, soft haptic
        do {
            let listening = run([.tap, .heard("half a")]).0
            let thinking = run([.tap, .heard("Hi"), .tap]).0
            let speaking = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            let starts: [(R.State, [R.Effect])] = [
                (R.State(), [.dropQueued, .softHaptic]),
                (listening, [.closeMic, .dropQueued, .softHaptic]),
                (thinking, [.dropQueued, .softHaptic]),
                (speaking, [.stopVoice, .dropQueued, .softHaptic]),
            ]
            for (start, expected) in starts {
                var state = start
                let effects = R.reduce(&state, .longPress)
                expect(state.phase == .ready && !state.awaiting && state.heard.isEmpty && state.held.isEmpty,
                       "long press from \(start.phase)")
                expect(effects == expected, "long press from \(start.phase): \(effects)")
            }
            // The turn a long press stopped waiting for is never spoken
            var state = thinking
            _ = R.reduce(&state, .longPress)
            let later = R.reduce(&state, .turnFinished(.reply("Hello", madeRequest: false)))
            expect(later == [.note(.earlierFinished(madeRequest: false))] && state.phase == .ready, "\(later)")
        }

        // T6: when her voice ends, listening starts by itself; no words before the idle timeout
        // gives Ready; words before it keep listening
        do {
            var state = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            var effects = R.reduce(&state, .voiceEnded)
            expect(state.phase == .listening && effects == [.openMic, .tick], "\(effects)")
            effects = R.reduce(&state, .idleTimeout)
            expect(state.phase == .ready && effects == [.closeMic, .tick], "\(effects)")

            var talking = run([.tap, .heard("Still talking")]).0
            effects = R.reduce(&talking, .idleTimeout)
            expect(talking.phase == .listening && effects.isEmpty, "timeout with words")
        }

        // T7: nothing opens the mic while speaking except a tap
        do {
            var state = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            for event in [R.Event.heard("room noise"), .speechEnded, .idleTimeout, .micFailed] {
                let effects = R.reduce(&state, event)
                expect(state.phase == .speaking && !effects.contains(.openMic), "mic opened on \(event)")
            }
        }

        // T8: leaving from Listening or Speaking gives Ready with the mic closed and the voice
        // stopped; words already spoken are sent, not dropped
        do {
            var listening = run([.tap]).0
            expect(R.reduce(&listening, .leave) == [.closeMic] && listening.phase == .ready, "leave listening")

            // Words he had not finished are never sent for him: they wait in Chat's box
            var spoken = run([.tap, .heard("Remind me at six")]).0
            let effects = R.reduce(&spoken, .leave)
            expect(effects == [.closeMic, .draft("Remind me at six")], "\(effects)")
            expect(spoken.phase == .ready && !spoken.turnOnPi, "nothing sent")

            var speaking = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            expect(R.reduce(&speaking, .leave) == [.stopVoice] && speaking.phase == .ready, "leave speaking")

            var thinking = run([.tap, .heard("Hi"), .tap]).0
            expect(R.reduce(&thinking, .leave).isEmpty && thinking.phase == .ready && !thinking.awaiting, "leave thinking")
            let later = R.reduce(&thinking, .turnFinished(.reply("Hello", madeRequest: false)))
            expect(later == [.note(.earlierFinished(madeRequest: false))], "never spoken after leaving")

            // Held words still go after leaving, and are not waited for
            var held = run([.tap, .heard("A"), .tap, .tap, .heard("B"), .tap, .leave]).0
            let sent = R.reduce(&held, .turnFinished(.quiet(madeRequest: false)))
            expect(sent == [.note(.earlierFinished(madeRequest: false)), .send("B")], "\(sent)")
            expect(held.phase == .ready && held.turnOnPi && !held.awaiting, "held after leaving")
        }

        // Held utterances stay separate turns, sent one at a time; only the last is spoken
        do {
            var (state, effects) = run([.tap, .heard("A"), .tap, .tap, .heard("B"), .tap, .tap, .heard("C"), .tap])
            expect(state.held == ["B", "C"] && state.phase == .thinking, "two held: \(state.held)")
            effects = R.reduce(&state, .turnFinished(.reply("ra", madeRequest: false)))
            expect(effects == [.note(.earlierFinished(madeRequest: false)), .send("B")], "\(effects)")
            expect(!state.awaiting && state.held == ["C"], "B is not waited for")
            effects = R.reduce(&state, .turnFinished(.reply("rb", madeRequest: false)))
            expect(effects == [.note(.earlierFinished(madeRequest: false)), .send("C")], "\(effects)")
            expect(state.awaiting, "C is waited for")
            effects = R.reduce(&state, .turnFinished(.reply("rc", madeRequest: false)))
            expect(effects == [.speak("rc")] && state.phase == .speaking, "\(effects)")
        }

        // An unknown outcome (the connection dropped) sends nothing after it; held words wait in
        // Chat's box
        do {
            var waited = run([.tap, .heard("Book it"), .tap]).0
            expect(R.reduce(&waited, .turnFinished(.unknown)) == [.note(.unknown)] && waited.phase == .ready, "unknown")
            var state = run([.tap, .heard("A"), .tap, .tap, .heard("B"), .tap]).0
            let effects = R.reduce(&state, .turnFinished(.unknown))
            expect(effects == [.note(.earlierUnknown), .draft("B")], "\(effects)")
            expect(state.phase == .ready && !state.turnOnPi && state.held.isEmpty, "nothing sent")
        }

        // A turn taken back before it left the phone frees the Pi slot
        do {
            var state = run([.tap, .heard("A"), .tap, .longPress]).0
            expect(state.turnOnPi, "still marked on the Pi until the session says it was dropped")
            expect(R.reduce(&state, .turnDropped).isEmpty && !state.turnOnPi, "dropped")
            let next = R.reduce(&state, .tap)
            expect(next == [.openMic, .tick], "listens again")
        }

        // Replies that are not speech: quiet and failed turns rest in Ready with a note
        do {
            var quiet = run([.tap, .heard("Hi"), .tap]).0
            expect(R.reduce(&quiet, .turnFinished(.quiet(madeRequest: false))) == [.note(.quiet)] && quiet.phase == .ready, "quiet")
            var failed = run([.tap, .heard("Hi"), .tap]).0
            expect(R.reduce(&failed, .turnFinished(.failed)) == [.note(.failed)] && failed.phase == .ready, "failed")
            var voice = run([.tap, .heard("Hi"), .tap, .turnFinished(.reply("Hello", madeRequest: false))]).0
            expect(R.reduce(&voice, .voiceFailed) == [.note(.voiceFailed)] && voice.phase == .ready, "voice failed")
            var mic = run([.tap]).0
            expect(R.reduce(&mic, .micFailed) == [.closeMic, .note(.micUnavailable)] && mic.phase == .ready, "mic failed")
            // Failing mid sentence never sends the half sentence
            var half = run([.tap, .heard("Cancel my")]).0
            expect(R.reduce(&half, .micFailed) == [.closeMic, .draft("Cancel my"), .note(.micStopped)], "mic stopped")
            expect(!half.turnOnPi, "nothing sent")
        }

        // A finished turn nobody sent is ignored
        do {
            var state = R.State()
            expect(R.reduce(&state, .turnFinished(.reply("stray", madeRequest: false))).isEmpty, "stray turn")
        }

        print("TalkRulesChecks: all passed")
    }
}
