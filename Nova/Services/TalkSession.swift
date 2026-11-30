import Foundation
import Combine
import AVFoundation
import UIKit

// What Talk shows under the bar when something needs saying in words
struct TalkNote: Equatable {
    let text: String
    // Said with the warning symbol, in primary text, never red
    let isWarning: Bool
    // Offers the Settings button (mic or speech recognition switched off)
    let opensSettings: Bool
}

// Talk on the home screen: listen on a tap, send, hear Nova answer, and listen again by itself.
// The rules themselves (T1 to T9) are TalkRules, a pure function; this class only carries out
// what it says with the mic, the voice and the chat, and feeds what happens back in as events.
//
// Every turn goes through the same ChatService as typing, so the conversation is in Chat
// afterwards, and a turn that reached the Pi always finishes there and lands in Chat even when
// Talk stopped waiting for it.
final class TalkSession: ObservableObject {

    typealias Phase = TalkPhase

    @Published private(set) var phase: Phase = .ready
    // His words while listening, live
    @Published private(set) var heard = ""
    // The words of the turn being answered, shown as "You said"
    @Published private(set) var said = ""
    // The reply she is speaking
    @Published private(set) var reply = ""
    @Published private(set) var note: TalkNote?

    private var state = TalkRules.State()
    private let chat: ChatService
    private let mic: TalkMic
    private let voice: TalkVoice
    private let idleTimeout: TimeInterval

    // Bumped each time the mic or the voice is stopped, so a late callback from one already
    // stopped never moves Talk on
    private var micRun = 0
    // Whether Talk wants the mic open now, so an open that finishes late knows whether a newer
    // open owns the mic (leave it) or nobody does (close it)
    private var micWanted = false
    private var voiceRun = 0
    private var idle: Task<Void, Never>?
    private var speaking: Task<Void, Never>?
    private var noteTimer: Task<Void, Never>?
    private var subscriptions = Set<AnyCancellable>()
    private var timing: TalkTiming?
    private var turns = 0

    // Family names the recognizer otherwise hears as other words
    private let names = ["Lethanial", "Maj", "Majelin", "Caiah", "Micaiah", "Lahna", "Mylahna",
                         "Bree", "Mabryel", "Celo", "Marcelo", "Malique", "Azarieyah"]

    init(chat: ChatService) {
        self.chat = chat
        var mic: TalkMic = PhoneMic()
        var voice: TalkVoice = PiVoice()
        var idleTimeout = Theme.Talk.idleTimeout
        #if DEBUG
        if FakeTalk.isOn {
            mic = FakeMic()
            voice = FakeVoice()
            idleTimeout = FakeTalk.idleTimeout ?? idleTimeout
        }
        #endif
        self.mic = mic
        self.voice = voice
        self.idleTimeout = idleTimeout

        // A call or another app taking the audio ends the turn, the same as leaving Talk
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
                self?.leave()
            }
            .store(in: &subscriptions)
        // The first delta makes Nova's bubble, which is the time to first words
        chat.$messages
            .sink { [weak self] messages in
                guard messages.last?.role == .nova, self?.timing?.has(.chatSent) == true else { return }
                self?.timing?.mark(.firstDelta)
            }
            .store(in: &subscriptions)
    }

    // Loudness for the bar: his voice while listening, hers while speaking
    var level: Float {
        switch phase {
        case .listening: return mic.level
        case .speaking:  return voice.level
        default:         return 0
        }
    }

    // For the debug probe the UI tests read
    var micIsOpen: Bool { mic.isOpen }
    var voiceIsPlaying: Bool { voice.isPlaying }

    // MARK: What he does

    func tap() { handle(.tap) }
    func longPress() { handle(.longPress) }
    // Talk is no longer the visible, active screen (T8)
    func leave() { handle(.leave) }

    // MARK: The loop

    private func handle(_ event: TalkRules.Event) {
        let effects = TalkRules.reduce(&state, event)
        if phase != state.phase { phase = state.phase }
        if heard != state.heard { heard = state.heard }
        if state.phase == .listening, event == .tap || event == .voiceEnded, note?.opensSettings == false {
            clearNote()
        }
        for effect in effects { perform(effect) }
    }

    private func perform(_ effect: TalkRules.Effect) {
        switch effect {
        case .openMic:          openMic()
        case .closeMic:         closeMic()
        case .send(let words):  send(words)
        case .speak(let text):  speak(text)
        case .stopVoice:        stopVoice()
        case .tick:             UISelectionFeedbackGenerator().selectionChanged()
        case .softHaptic:       UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .note(let note):   show(note)
        }
    }

    private func openMic() {
        micRun += 1
        micWanted = true
        let run = micRun
        if note?.opensSettings == true { clearNote() }
        Task {
            let opened = await mic.open(endOfSpeech: Theme.Talk.endOfSpeech, names: names,
                                        onWords: { [weak self] words in
                                            guard let self, run == self.micRun else { return }
                                            self.handle(.heard(words))
                                        },
                                        onEnd: { [weak self] in
                                            guard let self, run == self.micRun else { return }
                                            self.idle?.cancel()
                                            self.handle(.speechEnded)
                                        })
            // Superseded while it was opening. If a newer open owns the mic it is left alone;
            // if Talk has closed the mic since, this recording is closed.
            guard run == micRun else {
                if opened == .open, !micWanted { mic.close() }
                return
            }
            switch opened {
            case .open:
                idle?.cancel()
                idle = Task { [weak self, idleTimeout] in
                    try? await Task.sleep(for: .seconds(idleTimeout))
                    guard !Task.isCancelled, let self, run == self.micRun else { return }
                    self.handle(.idleTimeout)
                }
            case .denied:
                handle(.micFailed)
                note = TalkNote(text: "Microphone or speech recognition is off for Nova.",
                                isWarning: true, opensSettings: true)
            case .failed:
                handle(.micFailed)
            }
        }
    }

    private func closeMic() {
        micRun += 1
        micWanted = false
        idle?.cancel()
        idle = nil
        mic.close()
    }

    private func send(_ words: String) {
        said = words
        reply = ""
        turns += 1
        timing = TalkTiming()
        timing?.mark(.speechEnd)
        timing?.mark(.transcriptFinal)
        let chat = self.chat
        // Its own task: a turn that reached the Pi finishes whatever Talk does meanwhile
        Task { [weak self] in
            // The Pi takes one turn at a time; a typed turn still running goes first
            while chat.isResponding {
                try? await Task.sleep(for: .milliseconds(100))
            }
            self?.timing?.mark(.chatSent)
            let answer = await chat.send(text: words, channel: .voice)
            self?.timing?.mark(.done)
            let made = chat.lastTurnMadeRequest
            let result: TalkRules.TurnResult
            switch answer {
            case nil:                    result = .failed
            case let text? where text.isEmpty: result = .quiet(madeRequest: made)
            case let text?:              result = .reply(text, madeRequest: made)
            }
            self?.logTurn()
            self?.handle(.turnFinished(result))
        }
    }

    private func speak(_ text: String) {
        reply = text
        voiceRun += 1
        let run = voiceRun
        speaking = Task { [weak self, voice] in
            do {
                try await voice.speak(text)
                guard let self, run == self.voiceRun else { return }
                self.handle(.voiceEnded)
            } catch {
                guard let self, run == self.voiceRun else { return }
                self.handle(.voiceFailed)
            }
        }
    }

    private func stopVoice() {
        voiceRun += 1
        speaking?.cancel()
        speaking = nil
        voice.stop()
    }

    // MARK: Notes

    private func show(_ kind: TalkRules.Note) {
        switch kind {
        case .earlierFinished(let made):
            let line = made ? " It also made a request that needs your tap." : ""
            post(TalkNote(text: "Earlier request finished. The reply is in Chat." + line,
                          isWarning: false, opensSettings: false), transient: true)
        case .earlierFailed:
            post(TalkNote(text: "Earlier request did not finish. " + (chat.errorMessage ?? "The Pi reported an error."),
                          isWarning: true, opensSettings: false), transient: true)
        case .quiet:
            post(TalkNote(text: "Nova stayed quiet.", isWarning: false, opensSettings: false), transient: true)
        case .failed:
            post(TalkNote(text: chat.errorMessage ?? "The turn failed on the Pi.",
                          isWarning: true, opensSettings: false), transient: false)
        case .voiceFailed:
            post(TalkNote(text: "Could not say it out loud. The reply is in Chat.",
                          isWarning: true, opensSettings: false), transient: false)
        case .micUnavailable:
            // The denied case writes its own note with the Settings button
            post(TalkNote(text: "The microphone would not start.", isWarning: true, opensSettings: false),
                 transient: false)
        }
    }

    private func post(_ new: TalkNote, transient: Bool) {
        noteTimer?.cancel()
        note = new
        guard transient else { return }
        noteTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Theme.Talk.noteDuration))
            guard !Task.isCancelled, self?.note == new else { return }
            self?.note = nil
        }
    }

    private func clearNote() {
        noteTimer?.cancel()
        note = nil
    }

    private func logTurn() {
        if let timing { print(timing.line(turn: turns)) }
        timing = nil
    }
}
