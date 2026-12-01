import XCTest

// One test per Talk interaction rule (T1 to T9, docs/work/nova-redesign-plan.md section 4), plus
// the bar travel check. Runs on the debug build's fixtures with the fake mic and fake voice
// (-novaFixtures -novaFakeTalk): no microphone, no account, no server, made up words only.
// The tiny probe (-novaTalkProbe) reports Talk's phase, the mic, the voice and the chat turns the
// fixtures received.
final class TalkRulesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // The Talk rules run with nothing waiting on him, so no pinned card sits in the Talk area; the
    // card has its own tests (ApprovalsUITests), and one here that the bar never crosses its text
    private func launch(speech: String? = nil, extra: [String] = [], screen: String = "talk",
                        approvals: Bool = false) {
        app = XCUIApplication()
        var args = ["-novaFixtures", "-novaFakeTalk", "-novaTalkProbe", "-novaStartScreen", screen]
        if !approvals { args.append("-novaFixturesNoApprovals") }
        if let speech { args += ["-novaFakeSpeech", speech] }
        app.launchArguments = args + extra
        app.launch()
        XCTAssertTrue(probe.waitForExistence(timeout: 15), app.debugDescription)
        // Home's first layout can still hold the main thread when the probe appears (piece 5); a
        // tap 1.2 s after it on a slow launch (11 s) was lost and T8 never saw Listening (Nov 30)
        Thread.sleep(forTimeInterval: 1)
    }

    // MARK: The probe

    private var probe: XCUIElement { app.staticTexts["talk.probe"] }

    private func read() -> [String: String] {
        let line = probe.label
        var values: [String: String] = [:]
        // last= runs to the end and may hold spaces
        let parts = line.components(separatedBy: " last=")
        values["last"] = parts.count > 1 ? parts[1] : ""
        for pair in parts[0].split(separator: " ") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { values[kv[0]] = kv[1] }
        }
        return values
    }

    private func value(_ key: String) -> String { read()[key] ?? "" }

    @discardableResult
    private func waitFor(_ key: String, _ expected: String, timeout: TimeInterval = 8,
                         file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if value(key) == expected { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("\(key) never became \(expected): \(probe.label)", file: file, line: line)
        return false
    }

    private func assertState(_ phase: String, mic: String, voice: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        waitFor("phase", phase, timeout: 3, file: file, line: line)
        let values = read()
        XCTAssertEqual(values["mic"], mic, probe.label, file: file, line: line)
        XCTAssertEqual(values["voice"], voice, probe.label, file: file, line: line)
    }

    // MARK: Touch

    // A point in the Talk area, as a fraction of the window height (the header ends near 0.18)
    private func point(_ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
    }

    private func tapTalk(_ y: CGFloat = 0.55) { point(y).tap() }
    private func holdTalk() { point(0.55).press(forDuration: 1.0) }

    // Any element showing exactly these words (Talk's words are a button for VoiceOver)
    private func shown(_ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    // Tap, wait for the fake words, tap to send: Thinking, then Speaking once the reply is in
    private func speakAndSend(_ words: String) {
        tapTalk()
        waitFor("phase", "listening")
        XCTAssertTrue(shown(words).waitForExistence(timeout: 5), "the words never arrived")
        tapTalk()
    }

    // MARK: T1

    func testT1ReadyWaitsForATapThenListens() {
        launch(speech: "Hello there")
        assertState("ready", mic: "closed", voice: "stopped")
        // Ten seconds untouched: still Ready, mic never opened
        let end = Date().addingTimeInterval(10)
        while Date() < end {
            XCTAssertEqual(value("phase"), "ready", probe.label)
            XCTAssertEqual(value("mic"), "closed", probe.label)
            Thread.sleep(forTimeInterval: 0.5)
        }
        tapTalk()
        assertState("listening", mic: "open", voice: "stopped")
    }

    // MARK: T2

    func testT2TapSendsExactlyTheWordsHeard() {
        launch(speech: "What is on my list today", extra: ["-novaFixturesTurnDelay", "2"])
        speakAndSend("What is on my list today")
        assertState("thinking", mic: "closed", voice: "stopped")
        XCTAssertEqual(value("sent"), "1")
        XCTAssertEqual(value("last"), "What is on my list today")
    }

    func testT2TapWithNothingHeardGoesBackToReady() {
        launch()
        tapTalk()
        assertState("listening", mic: "open", voice: "stopped")
        tapTalk()
        assertState("ready", mic: "closed", voice: "stopped")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(value("sent"), "0", "a chat request was made with nothing heard")
    }

    // MARK: T3

    func testT3TapWhileThinkingListensAgainAndTheEarlierReplyLandsInChat() {
        launch(speech: "First question", extra: ["-novaFixturesTurnDelay", "3"])
        speakAndSend("First question")
        waitFor("phase", "thinking")
        tapTalk()
        assertState("listening", mic: "open", voice: "stopped")

        // The earlier turn finishes on the Pi: a note says so, and it is never spoken
        let note = app.staticTexts["talk.note"]
        let end = Date().addingTimeInterval(6)
        while !note.exists && Date() < end {
            XCTAssertEqual(value("voice"), "stopped", "the earlier reply was spoken")
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(note.exists, "no note when the earlier request finished")
        XCTAssertTrue(note.label.hasPrefix("Earlier request finished"), note.label)
        XCTAssertEqual(value("voice"), "stopped")

        // The word cancel appears nowhere
        let cancel = NSPredicate(format: "label CONTAINS[c] 'cancel'")
        XCTAssertEqual(app.descendants(matching: .any).matching(cancel).count, 0)

        // Its reply is in Chat
        app.buttons["Chat"].tap()
        let reply = NSPredicate(format: "label BEGINSWITH 'You asked: First question'")
        XCTAssertTrue(app.staticTexts.matching(reply).firstMatch.waitForExistence(timeout: 5))
    }

    // MARK: T4

    func testT4TapWhileSpeakingCutsTheVoiceAndListens() {
        launch(speech: "Tell me a story", extra: ["-novaFakeVoiceSeconds", "20"])
        speakAndSend("Tell me a story")
        waitFor("voice", "playing")
        XCTAssertEqual(value("phase"), "speaking")
        tapTalk()
        // The probe refreshes every tenth of a second, so this proves the voice stopped by the
        // next refresh after the tap lands, not within one frame; the frame claim rests on the
        // tap calling stop() directly (TalkRules: .stopVoice comes first)
        Thread.sleep(forTimeInterval: 0.12)
        let values = read()
        XCTAssertEqual(values["voice"], "stopped", probe.label)
        XCTAssertEqual(values["phase"], "listening", probe.label)
        XCTAssertEqual(values["mic"], "open", probe.label)
    }

    // MARK: T5

    func testT5LongPressFromEveryStateGivesReady() {
        // Ready
        launch(speech: "Hold on", extra: ["-novaFixturesTurnDelay", "6", "-novaFakeSpeechTurns", "5"])
        holdTalk()
        assertState("ready", mic: "closed", voice: "stopped")
        // Listening
        tapTalk()
        waitFor("phase", "listening")
        holdTalk()
        assertState("ready", mic: "closed", voice: "stopped")
        // Thinking
        speakAndSend("Hold on")
        waitFor("phase", "thinking")
        holdTalk()
        assertState("ready", mic: "closed", voice: "stopped")
        app.terminate()

        // Speaking
        launch(speech: "Hold on", extra: ["-novaFakeVoiceSeconds", "20"])
        speakAndSend("Hold on")
        waitFor("voice", "playing")
        holdTalk()
        assertState("ready", mic: "closed", voice: "stopped")
    }

    // MARK: T6

    func testT6ListensAfterSheSpeaksThenRestsAfterTheTimeout() {
        launch(speech: "Quick one", extra: ["-novaFakeVoiceSeconds", "2", "-novaTalkIdleTimeout", "2"])
        speakAndSend("Quick one")
        waitFor("voice", "playing")
        // Her voice ends: listening starts by itself
        waitFor("phase", "listening", timeout: 6)
        XCTAssertEqual(value("mic"), "open")
        // Silent mic: Ready after the (shortened) timeout
        waitFor("phase", "ready", timeout: 5)
        XCTAssertEqual(value("mic"), "closed")
    }

    // MARK: T7

    func testT7MicStaysClosedTheWholeTimeSheSpeaks() {
        launch(speech: "Talk to me", extra: ["-novaFakeVoiceSeconds", "3"])
        speakAndSend("Talk to me")
        waitFor("voice", "playing")
        var checks = 0
        // One snapshot a turn: phase and mic come from the same read of the probe, so the phase
        // ending between two reads (listening starts the moment her voice ends) is never taken for
        // the mic being open while she speaks
        while true {
            let snapshot = read()
            guard snapshot["phase"] == "speaking" else { break }
            XCTAssertEqual(snapshot["mic"], "closed", "while speaking: \(snapshot)")
            checks += 1
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertGreaterThan(checks, 10, "speaking was too short to check")
    }

    // MARK: T8

    func testT8LeavingTalkReturnsToReadyWithTheMicReleased() {
        launch(speech: "Leaving now", extra: ["-novaFakeVoiceSeconds", "20", "-novaFakeSpeechTurns", "0"])
        // From Listening, to Chat and back
        tapTalk()
        waitFor("phase", "listening")
        app.buttons["Chat"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        app.buttons["Talk"].tap()
        Thread.sleep(forTimeInterval: 1)
        assertState("ready", mic: "closed", voice: "stopped")

        // From Listening, to Menu and back
        tapTalk()
        waitFor("phase", "listening")
        app.buttons["Menu"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        app.buttons["Back"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        assertState("ready", mic: "closed", voice: "stopped")

        // From Listening, to the background and back
        tapTalk()
        waitFor("phase", "listening")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        app.activate()
        assertState("ready", mic: "closed", voice: "stopped")
        app.terminate()

        // From Speaking, to Today and back
        launch(speech: "Leaving now", extra: ["-novaFakeVoiceSeconds", "20", "-novaFakeSpeechTurns", "5"])
        speakAndSend("Leaving now")
        waitFor("voice", "playing")
        app.buttons["Today"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        app.buttons["Back"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        assertState("ready", mic: "closed", voice: "stopped")

        // From Speaking, to Chat and back
        speakAndSend("Leaving now")
        waitFor("voice", "playing")
        app.buttons["Chat"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        app.buttons["Talk"].tap()
        Thread.sleep(forTimeInterval: 1)

        // From Speaking, to the background and back
        speakAndSend("Leaving now")
        waitFor("voice", "playing")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        app.activate()
        assertState("ready", mic: "closed", voice: "stopped")
        Thread.sleep(forTimeInterval: 1.5)

        // From Listening, to Today and back
        tapTalk()
        waitFor("phase", "listening")
        app.buttons["Today"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        app.buttons["Back"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        assertState("ready", mic: "closed", voice: "stopped")
    }

    // Leaving mid sentence never sends the half sentence: it waits in Chat's message box
    func testT8LeavingMidSentenceSendsNothingAndKeepsTheWordsAsADraft() {
        launch(speech: "Cancel my session with")
        tapTalk()
        XCTAssertTrue(shown("Cancel my session with").waitForExistence(timeout: 5))
        app.buttons["Chat"].tap()
        assertState("ready", mic: "closed", voice: "stopped")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(value("sent"), "0", "the half sentence was sent")
        let field = app.textFields["chat.field"].exists ? app.textFields["chat.field"] : app.textViews["chat.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "Cancel my session with")
    }

    // T5: a long press takes back a voice turn still waiting behind a typed one
    func testT5LongPressTakesBackAVoiceTurnQueuedBehindATypedOne() {
        launch(speech: "Second thing", extra: ["-novaFixturesTurnDelay", "10"], screen: "chat")
        let field = app.textFields["chat.field"].exists ? app.textFields["chat.field"] : app.textViews["chat.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Typed first")
        app.buttons["Send"].tap()
        waitFor("sent", "1")
        app.buttons["Talk"].tap()
        Thread.sleep(forTimeInterval: 1)
        speakAndSend("Second thing")
        waitFor("phase", "thinking")
        holdTalk()
        assertState("ready", mic: "closed", voice: "stopped")
        // The typed turn finishes; the voice turn never goes
        Thread.sleep(forTimeInterval: 10)
        XCTAssertEqual(value("sent"), "1", "the taken back voice turn was sent")
        XCTAssertEqual(value("last"), "Typed first")
    }

    // MARK: T9

    func testT9TheWholeTalkAreaIsTheTarget() {
        launch()
        tapTalk(0.24)
        assertState("listening", mic: "open", voice: "stopped")
        tapTalk(0.55)
        assertState("ready", mic: "closed", voice: "stopped")
        tapTalk(0.92)
        assertState("listening", mic: "open", voice: "stopped")
    }

    // MARK: Redraws (plan rule m)

    // The bar reads the level itself every frame; the rest of Talk must not redraw for it. While
    // listening to a silent fake mic (a level that changes every frame, no words), Talk's view
    // redraws a handful of times at most, never once per frame.
    func testOnlyTheBarRedrawsForTheLevel() {
        launch(extra: ["-novaTalkIdleTimeout", "30"])
        tapTalk()
        waitFor("phase", "listening")
        Thread.sleep(forTimeInterval: 0.5)
        let before = Int(value("talkBodies")) ?? 0
        Thread.sleep(forTimeInterval: 3)
        let after = Int(value("talkBodies")) ?? 0
        XCTAssertEqual(value("phase"), "listening")
        XCTAssertLessThanOrEqual(after - before, 3, "Talk redrew \(after - before) times in 3 s of listening")
    }

    // MARK: The bar's trip

    // Mockup correction (piece 3): on every frame of both trips while Chat's text is readable,
    // the bar's frame never intersects a line of message text
    func testBarNeverCrossesReadableMessageText() {
        launch()
        crossBothWays()
    }

    // The same, with the pinned card in Talk and in Chat: its text joins the frames checked
    func testBarNeverCrossesTheApprovalCardText() {
        launch(approvals: true)
        XCTAssertTrue(app.descendants(matching: .any)["approval.card.14"].waitForExistence(timeout: 8),
                      "the pinned card never showed")
        crossBothWays()
    }

    // The card in its other states must fit the band held for it: after a refusal and after an
    // unsure outcome, and at the largest text, the bar still never crosses its text
    func testBarNeverCrossesARejectedCardText() {
        launch(extra: ["-novaApprovalOutcome", "reject", "-novaDecide", "14:approve"], approvals: true)
        waitForStatus("The Mac already handled this request.")
        crossBothWays()
    }

    func testBarNeverCrossesAnUnsureCardText() {
        launch(extra: ["-novaApprovalOutcome", "timeoutLost", "-novaDecide", "14:approve"], approvals: true)
        waitForStatus("Not sure this went through", timeout: 15)
        crossBothWays()
    }

    func testBarNeverCrossesTheCardTextAtTheLargestTextSize() {
        launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                       "-novaApprovalOutcome", "reject", "-novaDecide", "14:approve"], approvals: true)
        waitForStatus("The Mac already handled this request.")
        crossBothWays()
    }

    private func waitForStatus(_ words: String, timeout: TimeInterval = 10,
                               file: StaticString = #filePath, line: UInt = #line) {
        let status = app.descendants(matching: .any).matching(identifier: "approval.status.14").firstMatch
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if status.exists, status.label.contains(words) {
                waitForThePinnedCardToSettle(file: file, line: line)
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("the card never said \"\(words)\"", file: file, line: line)
    }

    // A decided card keeps its status for Theme.Decision.dwell (1.6 s), then the engine retires it
    // and the next waiting request is pinned in its place, which changes the card's text and
    // frame. The crossing must not start while that swap can still happen, or the frames it
    // checks are the ones in transition (the failure seen once in a full run). So this waits on
    // the card itself: its identifier, label and frame must all hold still for longer than the
    // dwell. It waits on state and only measures how long the state has been unchanged.
    private func waitForThePinnedCardToSettle(file: StaticString = #filePath, line: UInt = #line) {
        let quiet: TimeInterval = 2.2
        func snapshot() -> String {
            let card = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'approval.card.'")).firstMatch
            guard card.exists else { return "none" }
            return "\(card.identifier)|\(card.label)|\(card.frame)"
        }
        var last = snapshot()
        var since = Date()
        let giveUp = Date().addingTimeInterval(20)
        while Date().timeIntervalSince(since) < quiet {
            if Date() > giveUp {
                XCTFail("the pinned card never held still: \(last)", file: file, line: line)
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
            let now = snapshot()
            if now != last { last = now; since = Date() }
        }
    }

    private func crossBothWays() {
        for _ in 0..<3 {
            app.buttons["Chat"].tap()
            Thread.sleep(forTimeInterval: 1.2)
            app.buttons["Talk"].tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
        // Switched back mid flight, both ways
        for _ in 0..<2 {
            app.buttons["Chat"].tap()
            Thread.sleep(forTimeInterval: 0.25)
            app.buttons["Talk"].tap()
            Thread.sleep(forTimeInterval: 1.2)
            app.buttons["Chat"].tap()
            Thread.sleep(forTimeInterval: 1.2)
            app.buttons["Talk"].tap()
            Thread.sleep(forTimeInterval: 0.25)
            app.buttons["Chat"].tap()
            Thread.sleep(forTimeInterval: 1.2)
            app.buttons["Talk"].tap()
            Thread.sleep(forTimeInterval: 1.2)
        }
        let values = read()
        // In the log for every run, passing or not, to compare how late trips start
        print("[TalkRulesUITests] crossing probe: \(probe.label)")
        let samples = Int(values["samples"] ?? "") ?? 0
        XCTAssertGreaterThan(samples, 20, "too few frames sampled: \(probe.label)")
        // The quick switches really came mid flight, so the reversal path was exercised
        XCTAssertGreaterThanOrEqual(Int(values["midflight"] ?? "") ?? 0, 2, probe.label)
        XCTAssertEqual(values["overlaps"], "0", probe.label)
    }
}
