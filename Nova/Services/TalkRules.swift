import Foundation

// The Talk interaction rules T1 to T9 (docs/work/nova-redesign-plan.md, section 4) as one pure
// function: a state and an event in, the next state and what to do out. TalkSession carries the
// effects out with the real mic, voice and chat. Foundation only, so Tests/TalkRulesChecks.swift
// can check every row of the table without a device.
//
// A turn that reached the Pi always finishes there (there is no cancel route). Talk can stop
// waiting for it (T3, T5, T8); it is then "abandoned": still on the Pi, its reply lands in Chat,
// never spoken, and Talk says briefly when it finishes. The Pi takes one turn at a time, so words
// he says while an abandoned turn is still running are held and sent the moment it finishes.
enum TalkRules {

    struct State: Equatable {
        var phase: TalkPhase = .ready
        // His words so far in this listen
        var heard = ""
        // A turn is running on the Pi, waited for or abandoned
        var turnOnPi = false
        // Talk is waiting for that turn's reply to speak it
        var awaiting = false
        // Words he said while an abandoned turn was still running, sent when it finishes
        var held = ""
    }

    enum TurnResult: Equatable {
        // Nova answered. madeRequest: the turn also made an approval request
        case reply(String, madeRequest: Bool)
        // Nova chose not to answer
        case quiet(madeRequest: Bool)
        case failed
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
    }

    enum Note: Equatable {
        case earlierFinished(madeRequest: Bool)
        case earlierFailed
        case quiet
        case failed
        case voiceFailed
        case micUnavailable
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
            state.held = ""
            return effects + [.softHaptic]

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
            state.phase = .ready
            state.heard = ""
            return [.closeMic, .note(.micUnavailable)]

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
                }
            } else {
                switch result {
                case .reply(_, let made), .quiet(let made):
                    effects.append(.note(.earlierFinished(madeRequest: made)))
                case .failed:
                    effects.append(.note(.earlierFailed))
                }
            }
            // Words held behind that turn go now. Talk waits for their reply only if it is still
            // showing Thinking for them; if he has left, they finish on the Pi and land in Chat.
            if !trimmed(state.held).isEmpty {
                let words = trimmed(state.held)
                state.held = ""
                state.turnOnPi = true
                state.awaiting = state.phase == .thinking
                effects.append(.send(words))
            }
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
                // He had spoken and not yet sent: the words are kept as if he had tapped
                effects += submit(&state, trimmed(state.heard), andWait: false)
            }
            state.phase = .ready
            state.awaiting = false
            state.heard = ""
            return effects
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
            state.held = state.held.isEmpty ? words : state.held + " " + words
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
