#if DEBUG
import Foundation

// Debug builds only: a fake mic and a fake voice for Talk, so the UI tests and the screen
// recordings drive every Talk rule with no microphone, no speaker and no server. On with
// -novaFakeTalk (use it with -novaFixtures, which answers the chat turn).
//
// -novaFakeSpeech "Add milk"   what the fake mic hears, a word at a time (default: nothing)
// -novaFakeSpeechTurns 1       how many listens hear it; later ones are silent (default 1)
// -novaFakeEndsSpeech          the fake mic ends the turn itself after the end of speech wait;
//                              without it, his words stay captured until a tap
// -novaFakeVoiceSeconds 3      how long the fake voice talks (default 3)
// -novaTalkIdleTimeout 2       Theme.Talk.idleTimeout for this run
// -novaFixturesTurnDelay 2     the fixture's chat turn takes this long (Fixtures.swift)
// -novaTalkProbe               shows the tiny probe the UI tests read (FakeTalkProbe)
enum FakeTalk {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-novaFakeTalk") }
    static var speech: String { UserDefaults.standard.string(forKey: "novaFakeSpeech") ?? "" }
    static var speechTurns: Int { UserDefaults.standard.string(forKey: "novaFakeSpeechTurns").flatMap(Int.init) ?? 1 }
    static var endsSpeech: Bool { ProcessInfo.processInfo.arguments.contains("-novaFakeEndsSpeech") }
    static var voiceSeconds: Double {
        UserDefaults.standard.string(forKey: "novaFakeVoiceSeconds").flatMap(Double.init) ?? 3
    }
    static var idleTimeout: Double? { UserDefaults.standard.string(forKey: "novaTalkIdleTimeout").flatMap(Double.init) }
    static var showsProbe: Bool { ProcessInfo.processInfo.arguments.contains("-novaTalkProbe") }
}

final class FakeMic: TalkMic {
    private(set) var isOpen = false
    private var opens = 0
    private var feeding: Task<Void, Never>?
    private var openedAt = Date()

    // A gentle made up voice level while open, so the bar has something to follow
    var level: Float {
        guard isOpen else { return 0 }
        let t = Date().timeIntervalSince(openedAt)
        return Float(0.45 + 0.3 * sin(t * 7) * sin(t * 2.3))
    }

    func open(endOfSpeech: TimeInterval, names: [String],
              onWords: @escaping (String) -> Void, onEnd: @escaping (Bool) -> Void) async -> TalkMicOpened {
        feeding?.cancel()
        opens += 1
        isOpen = true
        openedAt = Date()
        let words = opens <= FakeTalk.speechTurns
            ? FakeTalk.speech.split(separator: " ").map(String.init) : []
        feeding = Task { [weak self] in
            var said: [String] = []
            for word in words {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, self?.isOpen == true else { return }
                said.append(word)
                onWords(said.joined(separator: " "))
            }
            guard FakeTalk.endsSpeech, !words.isEmpty else { return }
            try? await Task.sleep(for: .seconds(endOfSpeech))
            guard !Task.isCancelled, let self, self.isOpen else { return }
            self.isOpen = false
            onEnd(false)
        }
        return .open
    }

    func close() {
        feeding?.cancel()
        feeding = nil
        isOpen = false
    }
}

final class FakeVoice: TalkVoice {
    private(set) var isPlaying = false
    private var startedAt = Date()
    private var finished: CheckedContinuation<Void, Never>?
    // Bumped by each reply, so an old reply's timer never ends the next one
    private var run = 0

    var level: Float {
        guard isPlaying else { return 0 }
        let t = Date().timeIntervalSince(startedAt)
        return Float(0.5 + 0.35 * sin(t * 9) * sin(t * 1.7))
    }
    var elapsed: Double { isPlaying ? Date().timeIntervalSince(startedAt) : 0 }
    var total: Double? { FakeTalk.voiceSeconds }

    func speak(_ text: String, onFirstAudio: @escaping () -> Void, onStart: @escaping () -> Void) async throws {
        stop()
        onFirstAudio()
        onStart()
        isPlaying = true
        startedAt = Date()
        let seconds = FakeTalk.voiceSeconds
        run += 1
        let mine = run
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                finished = continuation
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(seconds))
                    guard let self, self.run == mine else { return }
                    self.finish()
                }
            }
        } onCancel: {
            Task { @MainActor in self.stop() }
        }
    }

    func stop() {
        run += 1
        finish()
    }

    private func finish() {
        isPlaying = false
        let waiting = finished
        finished = nil
        waiting?.resume()
    }
}
#endif

#if DEBUG
import SwiftUI

// What the UI tests read, in one tiny line at the bottom left: Talk's phase, whether the mic is
// open and the voice playing, the chat turns the fixtures received, and the bar's frame checks.
// Only with -novaTalkProbe.
struct FakeTalkProbe: View {
    @ObservedObject var session: TalkSession

    var body: some View {
        if FakeTalk.showsProbe {
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                let sent = FixtureData.sentChat
                let recorder = BarTravelRecorder.shared
                let line = "phase=\(session.phase.rawValue)"
                    + " mic=\(session.micIsOpen ? "open" : "closed")"
                    + " voice=\(session.voiceIsPlaying ? "playing" : "stopped")"
                    + " sent=\(sent.count)"
                    + " calls=\(FixtureData.approvalCalls.count)"
                    + " cardcalls=\(BackendFixtures.calls.joined(separator: ",").replacingOccurrences(of: " ", with: ":"))"
                    + " samples=\(recorder.samples) overlaps=\(recorder.overlaps) midflight=\(recorder.midFlight)"
                    + " tripStart=\(recorder.longestStart.isEmpty ? "none" : recorder.longestStart)"
                    + " commit=\(recorder.longestCommit.isEmpty ? "none" : recorder.longestCommit)"
                    + " talkBodies=\(TalkHome.bodyCount) hit=\(recorder.lastOverlap.replacingOccurrences(of: " ", with: "_"))"
                    + Self.unlockPart
                    + " last=\(sent.last ?? "")"
                Text(line)
                    .font(.system(size: 4))
                    .foregroundStyle(Theme.textMuted.opacity(0.05))
                    .lineLimit(1)
                    .frame(width: 40, height: 4, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityLabel(line)
                    .accessibilityIdentifier("talk.probe")
            }
        }
    }

    // The unlock's stage, where the bar slept and where Talk's bar started, the frames sampled,
    // frames with the enclosure and Home both showing, text crossing the enclosure or the bar,
    // the enclosure's largest scale, push sheets shown and how many came before the unlock ended
    private static var unlockPart: String {
        let unlock = UnlockRecorder.shared
        return " unlock=\(unlock.stage)"
            + " lockBar=\(UnlockRecorder.point(unlock.lockBar)) talkBar=\(UnlockRecorder.point(unlock.talkBar))"
            + " unlockSamples=\(unlock.samples) moved=\(unlock.moved) move=\(unlock.lastMove) both=\(unlock.both) crossed=\(unlock.crossed)"
            + " grew=\(String(format: "%.2f", unlock.maxScale))"
            + " routes=\(unlock.routesShown) early=\(unlock.routesEarly)"
            + " reduced=\(MotionPreference.forced ? 1 : 0)"
    }
}
#endif
