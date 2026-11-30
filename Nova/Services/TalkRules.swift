import Foundation

// The Talk interaction rules T1 to T9 (docs/work/nova-redesign-plan.md, section 4) as one pure
// function: a state and an event in, the next state and what to do out. TalkSession carries the
// effects out with the real mic, voice and chat. Foundation only, so Tests/TalkRulesChecks.swift
// can check every row of the table without a device.
//
// A turn that reached the Pi always finishes there (there is no cancel route). Talk can stop
// waiting for it (T3, T5, T8); it is then "abandoned": still on the Pi, its reply lands in Chat,
// never spoken, and Talk says briefly when it finishes. The Pi takes one turn at a time, so words
// he says while an abandoned turn is still running are held, each utterance on its own, and sent
// one turn at a time as the Pi finishes each. Words never go to the Pi unless he finished them (a
// tap or the end of speech wait): leaving Talk or a mic failure puts them in Chat's message box,
// unsent, and a turn whose outcome is unknown (the connection dropped) sends nothing after it.
enum TalkRules {

    struct State: Equatable {
        var phase: TalkPhase = .ready
        // His words so far in this listen
        var heard = ""
        // A turn is running on the Pi, waited for or abandoned
        var turnOnPi = false
        // Talk is waiting for that turn's reply to speak it
        var awaiting = false
        // What he said while a turn was still on the Pi, each utterance its own turn, in order
        var held: [String] = []
    }

    enum TurnResult: Equatable {
        // Nova answered. madeRequest: the turn also made an approval request
        case reply(String, madeRequest: Bool)
        // Nova chose not to answer
        case quiet(madeRequest: Bool)
        // The Pi reported an error
        case failed
        // The connection dropped before the end: the Pi may have done it, or may still be
        case unknown
    }

    enum Event: Equatable {
        case tap
        case longPress
        // The recognizer's words so far
        case heard(String)
        // The end of speech wait passed after his last words, or the recognizer ended
        case speechEnded
        // No words at all since listening started, for Theme.Talk.idleTimeout (T6)
        case idleTimeout
        // The mic would not open
        case micFailed
        case turnFinished(TurnResult)
        // Her voice played to the end
        case voiceEnded
        // Her voice could not play; the reply is still in Chat
        case voiceFailed
        // Chat, Today, Menu or a pushed screen covered Talk, or the app left the foreground (T8)
        case leave
        // A turn waiting on the phone behind a typed one was taken back before it was sent
        case turnDropped
    }

    enum Note: Equatable {
        case earlierFinished(madeRequest: Bool)
        case earlierFailed
        case earlierUnknown
        case quiet
        case failed
        case unknown
        case voiceFailed
        case micUnavailable
        // The mic stopped mid sentence; the words are in Chat's box, not sent
        case micStopped
    }

    enum Effect: Equatable {
        case openMic
        case closeMic
        case send(String)
        case speak(String)
        case stopVoice
        // Soft tick when listening starts or stops
        case tick
        // The long press haptic (T5)
        case softHaptic
        case note(Note)
        // Words he did not finish, into Chat's message box, unsent
        case draft(String)
        // Take back a turn still waiting on the phone, if it has not gone to the Pi yet
        case dropQueued
    }

    static func reduce(_ state: inout State, _ event: Event) -> [Effect] {
        switch event {
        case .tap:
            switch state.phase {
            case .ready:
                // T1: only a tap starts listening
                return listen(&state)
            case .listening:
                // T2: a tap is "I am done talking"
                return finishListening(&state)
            case .thinking:
                // T3: stop waiting for this turn and listen again. Held words stay held.
                state.awaiting = false
                return listen(&state)
            case .speaking:
                // T4: cut the voice off and listen
                return [.stopVoice] + listen(&state)
            }

        case .longPress:
            // T5: everything stops, back to Ready. Long press is the one way to discard words.
            var effects: [Effect] = []
            if state.phase == .listening { effects.append(.closeMic) }
            if state.phase == .speaking { effects.append(.stopVoice) }
            state.phase = .ready
            state.awaiting = false
            state.heard = ""
            state.held = []
            return effects + [.dropQueued, .softHaptic]

        case .heard(let words):
            guard state.phase == .listening else { return [] }
            state.heard = words
            return []

        case .speechEnded:
            guard state.phase == .listening else { return [] }
            return finishListening(&state)

        case .idleTimeout:
            guard state.phase == .listening, trimmed(state.heard).isEmpty else { return [] }
            state.phase = .ready
            return [.closeMic, .tick]

        case .micFailed:
            guard state.phase == .listening else { return [] }
            let words = trimmed(state.heard)
            state.phase = .ready
            state.heard = ""
            // Half a sentence is never sent; it waits in Chat's box
            return words.isEmpty ? [.closeMic, .note(.micUnavailable)]
                                 : [.closeMic, .draft(words), .note(.micStopped)]

        case .turnFinished(let result):
            guard state.turnOnPi else { return [] }
            state.turnOnPi = false
            var effects: [Effect] = []
            if state.awaiting {
                state.awaiting = false
                switch result {
                case .reply(let text, _):
                    state.phase = .speaking
                    effects.append(.speak(text))
                case .quiet:
                    state.phase = .ready
                    effects.append(.note(.quiet))
                case .failed:
                    state.phase = .ready
                    effects.append(.note(.failed))
                case .unknown:
                    state.phase = .ready
                    effects.append(.note(.unknown))
                }
            } else {
                switch result {
                case .reply(_, let made), .quiet(let made):
                    effects.append(.note(.earlierFinished(madeRequest: made)))
                case .failed:
                    effects.append(.note(.earlierFailed))
                case .unknown:
                    effects.append(.note(.earlierUnknown))
                }
            }
            guard !state.held.isEmpty else { return effects }
            // After a turn whose outcome is unknown nothing is sent on top of it: what he said
            // waits in Chat's box for him to send once he has looked
            if result == .unknown {
                effects.append(.draft(state.held.joined(separator: "\n")))
                state.held = []
                if state.phase == .thinking { state.phase = .ready }
                return effects
            }
            // The next held utterance goes now, as its own turn. Talk waits to speak a reply only
            // for the last one, and only while it is still showing Thinking for it.
            let next = state.held.removeFirst()
            state.turnOnPi = true
            state.awaiting = state.phase == .thinking && state.held.isEmpty
            effects.append(.send(next))
            return effects

        case .voiceEnded:
            // T6: after she finishes, listen again by itself
            guard state.phase == .speaking else { return [] }
            return listen(&state)

        case .voiceFailed:
            guard state.phase == .speaking else { return [] }
            state.phase = .ready
            return [.note(.voiceFailed)]

        case .leave:
            // T8: Ready, mic released, voice stopped. A turn on the Pi finishes there; held words
            // are still sent when it does, so nothing he said is dropped.
            var effects: [Effect] = []
            if state.phase == .listening { effects.append(.closeMic) }
            if state.phase == .speaking { effects.append(.stopVoice) }
            if state.phase == .listening, !trimmed(state.heard).isEmpty {
                // He had not finished: the words wait in Chat's box, never sent for him
                effects.append(.draft(trimmed(state.heard)))
            }
            // Held utterances he did finish still go, one at a time, but nobody waits to speak them
            state.phase = .ready
            state.awaiting = false
            state.heard = ""
            return effects

        case .turnDropped:
            state.turnOnPi = false
            state.awaiting = false
            return []
        }
    }

    // MARK: Steps

    private static func listen(_ state: inout State) -> [Effect] {
        state.phase = .listening
        state.heard = ""
        return [.openMic, .tick]
    }

    private static func finishListening(_ state: inout State) -> [Effect] {
        let words = trimmed(state.heard)
        state.heard = ""
        guard !words.isEmpty else {
            state.phase = .ready
            return [.closeMic, .tick]
        }
        return [.closeMic, .tick] + submit(&state, words, andWait: true)
    }

    // Sends now, or holds behind a turn still on the Pi
    private static func submit(_ state: inout State, _ words: String, andWait wait: Bool) -> [Effect] {
        if wait { state.phase = .thinking }
        if state.turnOnPi {
            state.held.append(words)
            return []
        }
        state.turnOnPi = true
        state.awaiting = wait
        return [.send(words)]
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
