import Foundation
import Combine

// What Talk listens and speaks with. TalkSession only sees these two protocols, so a debug build
// can swap in a fake mic and a fake voice (Nova/Debug/FakeTalk.swift) and the UI tests can drive
// every Talk rule with no microphone, no account and no server.

enum TalkMicOpened { case open, denied, failed }

protocol TalkMic: AnyObject {
    // 0 to 1, read once per frame by the bar while listening
    var level: Float { get }
    var isOpen: Bool { get }
    // Opens the mic. onWords gets the words so far each time they change; onEnd is called once
    // when the recording ends on its own (the end of speech wait or the recognizer finishing),
    // never after close().
    func open(endOfSpeech: TimeInterval, names: [String],
              onWords: @escaping (String) -> Void, onEnd: @escaping () -> Void) async -> TalkMicOpened
    func close()
}

protocol TalkVoice: AnyObject {
    // 0 to 1, read once per frame by the bar while speaking
    var level: Float { get }
    var isPlaying: Bool { get }
    // Fetches and plays the reply. Returns when she finishes or stop() cuts her off; throws only
    // when she never started.
    func speak(_ text: String) async throws
    func stop()
}

// MARK: The real ones

// The on device recognizer, through SpeechService
final class PhoneMic: TalkMic {
    private let speech = SpeechService()
    private var words: AnyCancellable?
    private var closing = false

    var level: Float { speech.inputLevel }
    var isOpen: Bool { speech.isRecording }

    func open(endOfSpeech: TimeInterval, names: [String],
              onWords: @escaping (String) -> Void, onEnd: @escaping () -> Void) async -> TalkMicOpened {
        closing = false
        words = speech.$transcript.dropFirst().sink { onWords($0) }
        let opened = await speech.open(silence: endOfSpeech, names: names) { [weak self] in
            guard let self, !self.closing else { return }
            self.words = nil
            onEnd()
        }
        switch opened {
        case .open:   return .open
        case .denied: words = nil; return .denied
        case .failed: words = nil; return .failed
        }
    }

    func close() {
        closing = true
        words = nil
        if speech.isRecording { speech.stopRecording() }
    }
}

// Nova's voice from the Pi's /speak, played as it streams
final class PiVoice: TalkVoice {
    private let player = VoicePlayer()
    private(set) var isPlaying = false

    var level: Float { player.level }

    func speak(_ text: String) async throws {
        isPlaying = true
        defer { isPlaying = false }
        let audio = try await APIService.speak(text: text)
        try Task.checkCancellation()
        try await player.play(audio)
    }

    func stop() {
        isPlaying = false
        player.stop()
    }
}
