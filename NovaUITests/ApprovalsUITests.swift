import XCTest

// The approve and skip engine, driven through the screens: the pinned card in Talk and in Chat, a
// 4xx that rolls back, a timeout that reads back, a Send all with one skipped, and a request locked
// across two screens. Runs on the debug build's fixtures (-novaFixtures): no account, no server,
// made up names only. Fixture ids: 10 an Evallo change, 11 a session follow up, 12 to 14 reminder
// drafts for Alex, Jordan and Sam. The newest waiting request (14) is the one pinned.
//
//   -novaApprovalOutcome reject|timeout|timeoutLost   how the next approve ends (Fixtures.swift)
//   -novaApprovalExpired 12                           that id answers expired
final class ApprovalsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(screen: String, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures", "-novaFakeTalk", "-novaTalkProbe",
                               "-novaStartScreen", screen] + extra
        app.launch()
        XCTAssertTrue(probe.waitForExistence(timeout: 15), app.debugDescription)
    }

    private var probe: XCUIElement { app.staticTexts["talk.probe"] }

    private func probeValue(_ key: String) -> String {
        for pair in probe.label.components(separatedBy: " last=")[0].split(separator: " ") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2, kv[0] == key { return kv[1] }
        }
        return ""
    }

    // Talk and Chat each keep a pinned card in the tree, with the same state, so the first will do
    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // Waits for an element whose label contains the words
    @discardableResult
    private func waitForLabel(_ id: String, containing words: String, timeout: TimeInterval = 8,
                              file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if element(id).exists, element(id).label.contains(words) { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("\(id) never read \"\(words)\": \(element(id).exists ? element(id).label : "missing")",
                file: file, line: line)
        return false
    }

    private func waitFor(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 8,
                         _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail(message, file: file, line: line)
    }

    // Both Talk and Chat keep a pinned card in the accessibility tree; the one he can touch is
    // the one that is hittable
    private func shown(_ label: String) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label == %@", label))
            .allElementsBoundByIndex.first { $0.isHittable }
    }

    // Taps the button once it has held still for 0.6 s: a tap synthesized while the card was still
    // fading in, or the screen still being pushed, was lost now and then (the status never came)
    private func tapShown(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(10)
        var last: CGRect?
        var stillSince = Date()
        while Date() < end {
            if let button = shown(label) {
                let frame = button.frame
                if frame != last { last = frame; stillSince = Date() }
                if Date().timeIntervalSince(stillSince) >= 0.6 { button.tap(); return }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("no \(label) button to tap", file: file, line: line)
    }

    // MARK: The pinned card

    func testApproveFromThePinnedCardInTalk() {
        launch(screen: "talk")
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10), "no pinned card")
        tapShown("Approve")
        // The tap was the card's, never Talk's: Talk is still Ready, nothing listened
        waitForLabel("approval.status.14", containing: "Approved")
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
        XCTAssertEqual(probeValue("mic"), "closed", probe.label)
        XCTAssertEqual(probeValue("calls"), "1", probe.label)
        // After its moment the card gives way to the next request, in place
        XCTAssertTrue(element("approval.card.13").waitForExistence(timeout: 6), "next card never showed")
        XCTAssertFalse(element("approval.card.14").exists)
    }

    func testApproveFromThePinnedCardInChat() {
        launch(screen: "chat")
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10), "no pinned card")
        tapShown("Approve")
        waitForLabel("approval.status.14", containing: "Approved")
        XCTAssertEqual(probeValue("calls"), "1", probe.label)
        XCTAssertTrue(element("approval.card.13").waitForExistence(timeout: 6), "next card never showed")
    }

    // A tap or a 0.5 s hold anywhere on the card, its words or a button, is never Talk's tap or
    // long press: Talk stays Ready, the mic closed
    func testTapsAndHoldsOnThePinnedCardNeverReachTalk() {
        launch(screen: "talk")
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10))
        let words = element("approval.card.14").staticTexts["Reminder text to Sam"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 3))
        words.tap()
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
        words.press(forDuration: 1.0)
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
        XCTAssertEqual(probeValue("mic"), "closed", probe.label)
        // A hold on a button is not Talk's either
        shown("Skip")?.press(forDuration: 1.0)
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
        XCTAssertEqual(probeValue("mic"), "closed", probe.label)
    }

    // A tap on Skip decides too, and goes through the same engine
    func testSkipFromThePinnedCard() {
        launch(screen: "talk")
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10))
        tapShown("Skip")
        waitForLabel("approval.status.14", containing: "Skipped")
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
    }

    // MARK: A refusal and an unknown outcome

    func testARejectionRollsBackWithTheWordsFromThePi() {
        launch(screen: "talk", extra: ["-novaApprovalOutcome", "reject"])
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.14", containing: "The Mac already handled this request.")
        // Back to waiting, not settled. The pinned card keeps to its band: the Pi's words and a way
        // into Approvals, where the buttons are there again.
        waitFor(shown("Open Approvals") != nil, "the pinned card did not show its way into Approvals")
        tapShown("Open Approvals")
        // It is waiting again, so it is back among the three drafts to review
        XCTAssertTrue(app.staticTexts["3 reminders"].waitForExistence(timeout: 6), "the request did not roll back")
        XCTAssertEqual(probeValue("calls"), "1", probe.label)
    }

    func testATimeoutShowsCheckingThenSettlesToWhatThePiHas() {
        launch(screen: "talk", extra: ["-novaApprovalOutcome", "timeout"])
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.14", containing: "Checking", timeout: 5)
        // The buttons never share the card with the status
        XCTAssertNil(shown("Approve"))
        waitForLabel("approval.status.14", containing: "Sent from your Mac", timeout: 8)
        // The call went once: the read back is a read, not a resend
        XCTAssertEqual(probeValue("calls"), "1", probe.label)
    }

    // MARK: Locked across screens

    func testAnUnresolvedRequestIsLockedOnEveryScreen() {
        launch(screen: "talk", extra: ["-novaApprovalOutcome", "timeoutLost"])
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.14", containing: "Not sure this went through. Pull to check.", timeout: 12)
        XCTAssertEqual(probeValue("calls"), "1", probe.label)

        // Chat shows the same card, locked, with nothing to tap that sends
        app.buttons["Chat"].tap()
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertTrue(element("approval.status.14").exists)
        XCTAssertNil(shown("Approve"), "Chat offered a second send")

        // Approvals shows it locked too
        app.buttons["Menu"].tap()
        app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Approvals'")).firstMatch.tap()
        XCTAssertTrue(element("approval.card.14").waitForExistence(timeout: 6))
        waitForLabel("approval.status.14", containing: "Not sure", timeout: 6)
        let cards = app.descendants(matching: .any).matching(identifier: "approval.card.14")
        let offered = cards.allElementsBoundByIndex.contains { card in
            card.buttons.allElementsBoundByIndex.contains { $0.label == "Approve" && $0.isHittable }
        }
        XCTAssertFalse(offered, "Approvals offered a second send")
        XCTAssertEqual(probeValue("calls"), "1", probe.label)
    }

    // MARK: Reminder review

    func testSendAllWithOneSkippedSendsTheRestAndShowsTheSummary() {
        launch(screen: "review")
        XCTAssertTrue(app.buttons["Send all 3"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["Skip Jordan"].tap()
        // The label carries the count of what is left
        XCTAssertTrue(app.buttons["Send all 2"].waitForExistence(timeout: 5), "count did not follow the skip")
        app.buttons["Send all 2"].tap()
        waitForLabel("review.summary", containing: "2 sent", timeout: 10)
        // Skip Jordan, then approve Alex and Sam, in list order
        XCTAssertEqual(probeValue("calls"), "3", probe.label)
        XCTAssertFalse(app.buttons["Send all 2"].exists, "the button did not become the summary")
        XCTAssertTrue(element("review.draft.12").exists)
        XCTAssertTrue(element("review.draft.14").exists)
    }

    // A skip tapped while the Send all runs: that draft is never approved, and is not a failure
    func testASkipTappedWhileSendAllRunsIsNeverApproved() {
        launch(screen: "review", extra: ["-novaApprovalDelay", "1.5"])
        XCTAssertTrue(app.buttons["Send all 3"].waitForExistence(timeout: 10))
        app.buttons["Send all 3"].tap()
        // The first approve is in flight; skip the last draft
        XCTAssertTrue(app.buttons["Skip Sam"].waitForExistence(timeout: 3))
        app.buttons["Skip Sam"].tap()
        waitForLabel("review.summary", containing: "2 sent", timeout: 20)
        XCTAssertEqual(element("review.summary").label, "2 sent", "a skip is not a failure")
        // Approve Alex, skip Sam, approve Jordan: Sam was never approved
        XCTAssertEqual(probeValue("calls"), "3", probe.label)
    }

    // One expired draft does not stop the rest, and the summary says so
    func testAnExpiredDraftDoesNotStopTheRest() {
        launch(screen: "review", extra: ["-novaApprovalExpired", "12"])
        XCTAssertTrue(app.buttons["Send all 3"].waitForExistence(timeout: 10))
        app.buttons["Send all 3"].tap()
        waitForLabel("review.summary", containing: "2 sent, 1 expired", timeout: 10)
        XCTAssertEqual(probeValue("calls"), "3", probe.label)
    }

    // MARK: The follow up card

    // The confirm replaces the row of buttons and Go back restores it; the two never show together
    func testCanceledConfirmReplacesTheRowAndGoBackRestoresIt() {
        launch(screen: "approvals")
        XCTAssertTrue(element("approval.card.11").waitForExistence(timeout: 10), app.debugDescription)
        let row = ["Completed", "Canceled", "Skip for now"]
        for name in row { XCTAssertTrue(app.buttons[name].exists, name) }
        XCTAssertFalse(app.buttons["Yes, cancel it"].exists)

        app.buttons["Canceled"].tap()
        // Sampled through and after the swap: never both at once
        for _ in 0..<20 {
            let confirmShown = app.buttons["Yes, cancel it"].exists || app.buttons["Go back"].exists
            let rowShown = row.contains { app.buttons[$0].exists }
            XCTAssertFalse(confirmShown && rowShown, "the row and the confirm showed together")
            Thread.sleep(forTimeInterval: 0.05)
        }
        XCTAssertTrue(app.buttons["Yes, cancel it"].waitForExistence(timeout: 3), app.debugDescription)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'emails the family'")).firstMatch.exists)
        XCTAssertFalse(app.buttons["Completed"].exists)

        app.buttons["Go back"].tap()
        XCTAssertTrue(app.buttons["Completed"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Yes, cancel it"].exists)
        XCTAssertEqual(probeValue("calls"), "0", probe.label)
    }
}
