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
    // Clears itself after Theme.Talk.noteDuration; the others stay until he does something
    var isTransient = false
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
    // Listening, and the mic is really open: until then Talk says it is starting, so no first
    // words are spoken into a mic that is not yet hearing
    @Published private(set) var micReady = false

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
    // The voice turn waiting on the phone for a typed turn to finish, until it goes to the Pi.
    // A long press takes it back then; once sent it finishes on the Pi like any other.
    private var queued: Task<Void, Never>?
    private var queuedLeftPhone = true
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

    // How far into her reply the voice is, for the captions, read once per refresh
    var voiceElapsed: Double { voice.elapsed }
    var voiceTotal: Double? { voice.total }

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
        // Starting to listen again clears a warning he has now seen, never a timed note (the
        // finished earlier request keeps its full time) and never the Settings note
        if state.phase == .listening, event == .tap || event == .voiceEnded,
           let shown = note, !shown.isTransient, !shown.opensSettings {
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
        case .draft(let words): chat.offerDraft(words)
        case .dropQueued:       dropQueued()
        }
    }

    private func openMic() {
        micRun += 1
        micWanted = true
        micReady = false
        let run = micRun
        if note?.opensSettings == true { clearNote() }
        Task {
            let opened = await mic.open(endOfSpeech: Theme.Talk.endOfSpeech, names: names,
                                        onWords: { [weak self] words in
                                            guard let self, run == self.micRun else { return }
                                            self.handle(.heard(words))
                                        },
                                        onEnd: { [weak self] failed in
                                            guard let self, run == self.micRun else { return }
                                            self.idle?.cancel()
                                            self.micReady = false
                                            // A recognizer failure is never taken as a finished
                                            // sentence; one before any words (no speech heard)
                                            // is a plain end
                                            let words = !self.state.heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                            self.handle(failed && words ? .micFailed : .speechEnded)
                                        })
            // Superseded while it was opening. If a newer open owns the mic it is left alone;
            // if Talk has closed the mic since, this recording is closed.
            guard run == micRun else {
                if opened == .open, !micWanted { mic.close() }
                return
            }
            switch opened {
            case .open:
                micReady = true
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
        micReady = false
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
        queuedLeftPhone = !chat.isResponding
        // Its own task: a turn that reached the Pi finishes whatever Talk does meanwhile
        queued = Task { [weak self] in
            // The Pi takes one turn at a time; a typed turn still running goes first. Until it
            // goes, a long press can take it back.
            while chat.isResponding {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
            }
            if Task.isCancelled { return }
            self?.queuedLeftPhone = true
            self?.timing?.mark(.chatSent)
            let answer = await chat.send(text: words, channel: .voice)
            self?.timing?.mark(.done)
            let made = chat.lastTurnMadeRequest
            let result: TalkRules.TurnResult
            switch answer {
            // The stream dropped: the Pi may have done it, so it is not called a failure
            case nil where chat.errorMessage == ChatService.droppedStreamMessage: result = .unknown
            case nil:                          result = .failed
            case let text? where text.isEmpty: result = .quiet(madeRequest: made)
            case let text?:                    result = .reply(text, madeRequest: made)
            }
            // A reply she will speak logs when her voice starts; any other ending logs now,
            // before a held turn starts its own timing
            var spoken = false
            if case .reply = result, self?.state.awaiting == true, self?.state.turnOnPi == true { spoken = true }
            if !spoken { self?.logTurn() }
            self?.handle(.turnFinished(result))
        }
    }

    // A long press: a voice turn still waiting behind a typed one never leaves the phone
    private func dropQueued() {
        guard let queued, !queuedLeftPhone else { return }
        queued.cancel()
        self.queued = nil
        queuedLeftPhone = true
        logTurn()
        handle(.turnDropped)
    }

    private func speak(_ text: String) {
        reply = text
        voiceRun += 1
        let run = voiceRun
        timing?.mark(.speakSent)
        speaking = Task { [weak self, voice] in
            do {
                try await voice.speak(text,
                                      onFirstAudio: { [weak self] in self?.timing?.mark(.firstAudio) },
                                      onStart: { [weak self] in
                                          self?.timing?.mark(.playbackStart)
                                          // The turn's line is complete once her voice starts
                                          self?.logTurn()
                                      })
                guard let self, run == self.voiceRun else { return }
                self.handle(.voiceEnded)
            } catch {
                self?.logTurn()
                guard let self, run == self.voiceRun else { return }
                self.handle(.voiceFailed)
            }
        }
    }

    private func stopVoice() {
        logTurn()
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
        case .earlierUnknown:
            post(TalkNote(text: "Lost the connection during an earlier request. It may have gone through; check Chat before asking again.",
                          isWarning: true, opensSettings: false), transient: false)
        case .unknown:
            post(TalkNote(text: "Lost the connection before Nova finished. It may have gone through; check Chat before asking again.",
                          isWarning: true, opensSettings: false), transient: false)
        case .micStopped:
            post(TalkNote(text: "The mic stopped. What you said is in Chat, not sent.",
                          isWarning: true, opensSettings: false), transient: false)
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
        var new = new
        new.isTransient = transient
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
