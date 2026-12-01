import XCTest

// The screens for the pause, schedules and coach backend, on the debug build's fixtures
// (-novaFixtures, FixturesBackend.swift): no account, no server, the contract's made up names.
//
// Today (-novaFixturesBackend): Workout 1 of 3 this week, Long walk carried from Sunday, Practice
// scales with no time found, the steps row (33), Proverbs 30 with its YouVersion link, and the
// Paused section: Skill A (pause 51, Resume opens Hevy card 19), Run B (pause 52, Resume ends it
// and offers Undo), Stretch C (pause 53, Resume answers 409 not_paused).
// Approvals (-novaFixturesHevy): 15 an edit he asked for, 16 a coach raise with its why, 17 a coach
// note, 18 a variation swap.
final class BackendScreensUITests: XCTestCase {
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

    // toEnd: Today scrolls itself to the Paused section a moment after it opens
    private func launchToday(_ extra: [String] = [], toEnd: Bool = false) {
        launch(screen: "today", extra: ["-novaFixturesBackend"] + extra + (toEnd ? ["-novaScrollToEnd"] : []))
        // Today shows its first rows, then (toEnd) scrolls itself down; if the scroll came before
        // the rows were drawn, the test scrolls there itself
        XCTAssertTrue(app.buttons["Add a task"].waitForExistence(timeout: 12), app.debugDescription)
        if toEnd, !element("today.paused.42").waitForExistence(timeout: 6) {
            reveal(element("today.paused.42"))
        }
        Thread.sleep(forTimeInterval: 1)
    }

    private var messageValue: String { (message.value as? String) ?? "" }

    // With a push sheet up there is a second copy in the sheet; both read the same values
    private var probe: XCUIElement { app.staticTexts.matching(identifier: "talk.probe").firstMatch }

    private func probeValue(_ key: String) -> String {
        for pair in probe.label.components(separatedBy: " last=")[0].split(separator: " ") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2, kv[0] == key { return kv[1] }
        }
        return ""
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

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

    // The hittable copy of a button (Talk and Chat each keep a pinned card in the tree)
    private func shown(_ label: String) -> XCUIElement? {
        app.buttons.matching(NSPredicate(format: "label == %@", label))
            .allElementsBoundByIndex.first { $0.isHittable }
    }

    // Taps the button once it has held still for 0.6 s: a tap during the screen's push or the
    // card's fade in was synthesized and then lost (seen once on OK, once on Open Approvals)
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

    // Today's list is lazy: scroll until the element exists and sits between the glass header
    // (with the week strip) and the bottom bar, with slow drags so nothing flings past it
    @discardableResult
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        let top = app.frame.minY + app.frame.height * 0.3
        let bottom = app.frame.maxY - 160
        var tries = 0
        while tries < 14 {
            if !element.exists {
                drag(by: -app.frame.height * 0.35)
            } else if element.frame.minY < top {
                drag(by: top - element.frame.minY + 60)
            } else if element.frame.maxY > bottom {
                drag(by: bottom - element.frame.maxY - 60)
            } else {
                break
            }
            tries += 1
            Thread.sleep(forTimeInterval: 0.8)
        }
        // Then until it holds still for 0.6 s: Today's own scroll to the end (-novaScrollToEnd)
        // may still be gliding, and a tap on a moving row was lost once
        let end = Date().addingTimeInterval(5)
        var last = element.exists ? element.frame : .zero
        var stillSince = Date()
        while Date() < end, Date().timeIntervalSince(stillSince) < 0.6 {
            Thread.sleep(forTimeInterval: 0.1)
            let now = element.exists ? element.frame : .zero
            if now != last { last = now; stillSince = Date() }
        }
        return element
    }

    private func drag(by dy: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private var message: XCUIElement { element("today.message") }

    // MARK: Paused

    func testPausedSectionListsEachItemWithItsDay() {
        launchToday(toEnd: true)
        reveal(element("today.paused.42"))
        for (id, words) in [(40, "Skill A"), (41, "Run B"), (42, "Stretch C")] {
            let row = element("today.paused.\(id)")
            XCTAssertTrue(row.exists, "no paused row \(id)")
            XCTAssertTrue(app.buttons["Resume \(words)"].exists, "no Resume for \(words)")
            XCTAssertGreaterThanOrEqual(app.buttons["Resume \(words)"].frame.height, 44, "Resume under 44 points")
        }
        // Each row's words: the title, then the day it is back, or Paused with no end
        let words = { (id: Int) -> [String] in
            self.element("today.paused.\(id)").staticTexts.allElementsBoundByIndex.map(\.label)
        }
        XCTAssertTrue(words(41).contains { $0.hasPrefix("Run B") && $0.contains("Paused until ") }, "\(words(41))")
        XCTAssertTrue(words(42).contains { $0.hasPrefix("Stretch C") && $0.hasSuffix("Paused") }, "\(words(42))")
        XCTAssertFalse(words(42).contains { $0.contains("until") }, "a pause with no end has no day")
    }

    // The workouts group paused (pause 54: Run B, Lift day, Easy ride), and Run B under its own
    // pause too: the group is one row with one Resume, Run B's own row stays, and the toast names
    // the group (review S2, S3)
    func testAGroupPauseShowsOnceWithOneResume() {
        launchToday(["-novaFixturesGroupPause"], toEnd: true)
        let group = reveal(element("today.paused.pause.54"))
        XCTAssertTrue(group.exists, "no group row")
        let words = group.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        XCTAssertTrue(words.contains("Workouts"), words)
        XCTAssertTrue(words.contains("Run B, Lift day and Easy ride"), words)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Resume Workouts'")).count, 1, "one Resume")
        XCTAssertFalse(app.buttons["Resume Lift day"].exists || app.buttons["Resume Easy ride"].exists,
                       "a Resume per item")
        XCTAssertTrue(app.buttons["Resume Run B"].exists, "Run B's own pause keeps its row")
        app.buttons["Resume Workouts"].tap()
        let toast = element("today.undo")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no undo toast")
        XCTAssertTrue(toast.staticTexts["Resumed your workouts"].exists, toast.debugDescription)
        waitFor(!self.element("today.paused.pause.54").exists, "the group is still paused")
        XCTAssertTrue(element("today.paused.41").exists, "Run B's own pause is untouched")
    }

    func testPausedSectionIsHiddenWhenNothingIsPaused() {
        // The ordinary fixtures send no paused list at all, as an older backend does
        launch(screen: "today", extra: ["-novaScrollToEnd"])
        XCTAssertTrue(app.buttons["Sort the garage"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.staticTexts["PAUSED"].exists || app.staticTexts["Paused"].exists, "an empty Paused section")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Resume'")).firstMatch.exists)
    }

    func testResumeEndsThePauseAndUndoPutsItBack() {
        launchToday(toEnd: true)
        let resume = reveal(app.buttons["Resume Run B"])
        resume.tap()
        let toast = element("today.undo")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no undo toast")
        XCTAssertTrue(toast.staticTexts["Resumed Run B"].exists, toast.debugDescription)
        waitFor(!self.element("today.paused.41").exists, "Run B is still in Paused")
        XCTAssertTrue(element("today.paused.40").exists, "the other paused rows stay")
        // Back on today's list
        XCTAssertTrue(app.buttons["Run B"].waitForExistence(timeout: 5), "Run B not on today's list")
        toast.buttons["Undo"].tap()
        waitForLabel("today.message", containing: "Paused Run B again.")
        XCTAssertEqual(messageValue, "", "the Pi's undo sentence is news, not a warning")
        reveal(element("today.paused.41"))
        XCTAssertTrue(element("today.paused.41").waitForExistence(timeout: 5), "Run B is not paused again")
    }

    func testResumeThroughAnApprovalOpensItsHevyCard() {
        launchToday(toEnd: true)
        reveal(app.buttons["Resume Skill A"]).tap()
        // Approvals opens on Skill A's restore card, with its whole before and after
        XCTAssertTrue(element("approval.card.19").waitForExistence(timeout: 8), "the card never opened")
        XCTAssertTrue(app.staticTexts["Approvals"].exists, "not on Approvals")
        XCTAssertTrue(element("approval.diff.19").exists, "no before and after")
        // Back on Today it says so, as news
        app.buttons["Back"].firstMatch.tap()
        waitForLabel("today.message", containing: "Skill A comes back through a Hevy card")
        XCTAssertEqual(messageValue, "", "said as news, not a failure")
        XCTAssertTrue(element("today.paused.40").exists, "Skill A stays paused until the card is applied")
    }

    func testResumeRefusedSaysWhyInWords() {
        launchToday(toEnd: true)
        reveal(app.buttons["Resume Stretch C"]).tap()
        waitForLabel("today.message", containing: "Nothing was changed. Stretch C isn't paused.")
        XCTAssertEqual(messageValue, "Warning", "a refusal is a failure with the warning symbol")
        XCTAssertFalse(element("today.undo").exists, "nothing to undo")
    }

    func testResumeOfAnUnknownPauseSaysSo() {
        launchToday(["-novaResumeGone"], toEnd: true)
        reveal(app.buttons["Resume Run B"]).tap()
        waitForLabel("today.message", containing: "That pause is not on the Pi any more.")
        XCTAssertEqual(messageValue, "Warning")
        XCTAssertTrue(element("today.paused.41").exists, "the list keeps what the Pi says")
    }

    // MARK: Rows

    func testWeekCountCarriedDayAndPlacementNote() {
        launchToday()
        reveal(app.buttons["Workout"])
        XCTAssertTrue(app.staticTexts["1 of 3 this week"].waitForExistence(timeout: 3), "no week count")
        reveal(app.buttons["Long walk"])
        XCTAssertTrue(app.staticTexts["From Sunday"].waitForExistence(timeout: 3), "no From Sunday")
        reveal(app.buttons["Practice scales"])
        let note = element("today.placement.32")
        XCTAssertTrue(note.waitForExistence(timeout: 3), "no placement note")
        XCTAssertEqual(note.label, "Couldn't find a time today.")
        // Not a failure: nothing pinned, no warning
        XCTAssertFalse(message.exists)
    }

    func testStepsRowHasNoCircleAndSaysWhyOnTap() {
        launchToday()
        let steps = reveal(element("today.metric.33"))
        XCTAssertTrue(steps.exists, "no steps row")
        XCTAssertFalse(app.buttons["Complete Steps: 5,200 of 8,000"].exists, "the steps row has a circle")
        XCTAssertGreaterThanOrEqual(steps.frame.height, 44)
        steps.tap()
        waitForLabel("today.message", containing: "This one checks itself from your Oura ring.")
        XCTAssertEqual(messageValue, "", "it is not a failure")
        XCTAssertEqual(probeValue("calls"), "0")
        // No swipe to complete either
        message.tap()
        app.buttons["Steps: 5,200 of 8,000"].swipeRight()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.buttons["Complete"].exists, "a swipe offers Complete on the steps row")
    }

    func testYouVersionLinkOpensTheChapterInSafari() {
        launchToday()
        let link = reveal(app.buttons["Open in YouVersion"])
        XCTAssertTrue(link.exists, "no YouVersion link")
        XCTAssertGreaterThanOrEqual(link.frame.height, 44, "link under 44 points")
        link.tap()
        // The simulator has no YouVersion app, so Safari opens the chapter
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 10), "Safari did not open")
        // Safari is closed again: left running, it puts a "◀ Safari" back link in Nova's status bar
        // for every later launch, and TasksTapToEditUITests' tap beside the link button then missed
        // (found in the full runs: it failed after this test and passed alone)
        safari.terminate()
        app.activate()
    }

    // MARK: Hevy cards

    func testHevyCardShowsSummaryWhyAndTheWholeBeforeAndAfter() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "16"])
        XCTAssertTrue(element("approval.card.16").waitForExistence(timeout: 10))
        XCTAssertEqual(element("approval.summary.16").label, "Raise Lift L1 in Routine A to 140 pounds")
        XCTAssertTrue(element("approval.why.16").label.hasPrefix("Why: You hit the top"), element("approval.why.16").label)
        let diff = element("approval.diff.16")
        XCTAssertTrue(diff.exists, "no before and after")
        XCTAssertTrue(diff.label.contains("3 removed, 3 added"), diff.label)
        // Each changed line says what it is, so it never rests on color
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Removed:'")).count, 3)
        XCTAssertEqual(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Added:'")).count, 3)
        XCTAssertTrue(shown("Approve") != nil && shown("Skip") != nil, "no Approve and Skip")
    }

    func testApproveAHevyCardShowsTheResultSentence() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "15"])
        XCTAssertTrue(element("approval.card.15").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.15", containing: "Updated Routine A and Routine B. Refresh routines in the Hevy app.")
        XCTAssertEqual(probeValue("cardcalls"), "approve:15")
    }

    func testARoutineChangedSinceIsAFailureInTheCardsWords() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "15", "-novaHevyOutcome", "changed"])
        XCTAssertTrue(element("approval.card.15").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.15", containing: "Your routine changed in Hevy since this was proposed.")
        XCTAssertFalse(element("approval.status.15").label.hasPrefix("Failed"), "the Pi's words are shown as they are")
    }

    // A second edit in the same turn replaced card 15 with card 20 (the Pi answers 410 and writes
    // nothing): the old card says so in words, and the new card shows after the list is read again
    func testAReplacedCardSaysSoAndTheNewCardShows() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "15", "-novaHevyOutcome", "replaced"])
        XCTAssertTrue(element("approval.card.15").waitForExistence(timeout: 10))
        tapShown("Approve")
        waitForLabel("approval.status.15", containing: "This card was replaced by a newer one.")
        XCTAssertTrue(element("approval.card.20").waitForExistence(timeout: 8), "the newer card never showed")
        XCTAssertEqual(probeValue("cardcalls"), "approve:15", "sent once, never resent")
    }

    func testSkipAHevyCard() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "15"])
        XCTAssertTrue(element("approval.card.15").waitForExistence(timeout: 10))
        tapShown("Skip")
        waitForLabel("approval.status.15", containing: "Skipped. Nothing was changed in Hevy.")
        XCTAssertEqual(probeValue("cardcalls"), "skip:15")
    }

    func testCoachNoteHasOKOnly() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "17"])
        XCTAssertTrue(element("approval.card.17").waitForExistence(timeout: 10))
        XCTAssertTrue(element("approval.why.17").exists, "no why line")
        XCTAssertNil(shown("Approve"))
        XCTAssertNil(shown("Skip"))
        XCTAssertFalse(element("approval.diff.17").exists, "a note has no before and after")
        tapShown("OK")
        waitForLabel("approval.status.17", containing: "Noted.")
        XCTAssertEqual(probeValue("cardcalls"), "approve:17")
    }

    func testSwapCardIsAChoice() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "18"])
        XCTAssertTrue(element("approval.card.18").waitForExistence(timeout: 10))
        XCTAssertNil(shown("Approve"), "the swap has no plain Approve")
        tapShown("Lift L1 tempo")
        waitForLabel("approval.status.18", containing: "Updated Routine A.")
        XCTAssertEqual(probeValue("cardcalls"), "choose:18")
    }

    func testPinnedHevyCardOpensApprovalsBeforeAnyApprove() {
        launch(screen: "talk", extra: ["-novaFixturesHevy", "15"])
        XCTAssertTrue(element("approval.card.15").waitForExistence(timeout: 10), "no pinned card")
        // The card fades in where it is; a tap while it is still arriving can miss it
        Thread.sleep(forTimeInterval: 2)
        XCTAssertNil(shown("Approve"), "a routine change is never approved without its diff on screen")
        tapShown("Open Approvals")
        XCTAssertTrue(element("approval.diff.15").waitForExistence(timeout: 8),
                      "Approvals did not show the diff. Probe: \(probe.label)\n\(app.debugDescription)")
        XCTAssertEqual(probeValue("phase"), "ready", probe.label)
        XCTAssertEqual(probeValue("cardcalls"), "")
    }

    // A note with a why line: the pinned card cannot show it whole, so OK is in Approvals (review S5)
    func testPinnedCoachNoteWithAWhyOpensApprovalsFirst() {
        launch(screen: "chat", extra: ["-novaFixturesHevy", "17"])
        XCTAssertTrue(element("approval.card.17").waitForExistence(timeout: 10), "no pinned card")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertNil(shown("OK"), "OK finishes a note whose why is not on screen")
        tapShown("Open Approvals")
        XCTAssertTrue(element("approval.why.17").waitForExistence(timeout: 8), "Approvals did not show the why")
        tapShown("OK")
        waitForLabel("approval.status.17", containing: "Noted.")
        XCTAssertEqual(probeValue("cardcalls"), "approve:17")
    }

    // A note that is all summary is whole on the pinned card, so its OK is there
    func testPinnedShortCoachNoteOKInChat() {
        launch(screen: "chat", extra: ["-novaFixturesHevy", "21"])
        XCTAssertTrue(element("approval.card.21").waitForExistence(timeout: 10), "no pinned card")
        tapShown("OK")
        waitForLabel("approval.status.21", containing: "Noted.")
        XCTAssertEqual(probeValue("cardcalls"), "approve:21")
    }

    // The swap card's choice takes the Hevy card rules: a 410 before its expiry is a replacement,
    // said so, and the list is read again (review S4)
    func testAReplacedSwapCardSaysSoAndTheNewCardShows() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "18", "-novaHevyOutcome", "replaced"])
        XCTAssertTrue(element("approval.card.18").waitForExistence(timeout: 10))
        tapShown("Lift L1 tempo")
        waitForLabel("approval.status.18", containing: "This card was replaced by a newer one.")
        XCTAssertTrue(element("approval.card.20").waitForExistence(timeout: 8), "the newer card never showed")
        XCTAssertEqual(probeValue("cardcalls"), "choose:18", "sent once, never resent")
    }

    // At the largest text the before and after takes under half the page, so swiping beside it
    // reaches Approve and Skip (review S1)
    func testApproveIsReachableAtTheLargestText() {
        launch(screen: "approvals", extra: ["-novaFixturesHevy", "15",
                                            "-UIPreferredContentSizeCategoryName",
                                            "UICTContentSizeCategoryAccessibilityXXXL"])
        let diff = element("approval.diff.15")
        XCTAssertTrue(diff.waitForExistence(timeout: 10), "no before and after")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThanOrEqual(diff.frame.height, app.frame.height * 0.5,
                                 "the listing is taller than half the page: \(diff.frame)")
        var tries = 0
        while shown("Approve") == nil, tries < 12 {
            // Start each swipe beside the listing, never on it (nested scrolls do not chain)
            let frame = diff.exists ? diff.frame : .zero
            let candidates: [CGFloat] = [0.8, 0.3, 0.6, 0.9]
            let y = candidates.first { fraction in
                let point = app.frame.minY + app.frame.height * fraction
                return !(point >= frame.minY - 10 && point <= frame.maxY + 10)
            } ?? 0.9
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
            let travel = -min(app.frame.height * 0.25, app.frame.height * y - 60)
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: travel)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 0.6)
            tries += 1
        }
        XCTAssertNotNil(shown("Approve"), "Approve was never reached by swiping beside the listing")
        XCTAssertNotNil(shown("Skip"), "Skip was never reached")
        tapShown("Approve")
        waitForLabel("approval.status.15", containing: "Updated Routine A and Routine B.")
    }

    // MARK: Lock screen (review B1)

    // Signed in through the fixtures' lock screen, which is where -novaPushRoutes delivers its taps
    private func launchWithPushes(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures", "-novaUnlock", "-novaFakeTalk", "-novaTalkProbe",
                               "-novaUnlockFaceID", "match", "-novaUnlockDelay", "0.5"] + extra
        app.launch()
        XCTAssertTrue(probe.waitForExistence(timeout: 15), "Home never came up")
    }

    // An Approve on an old category push (MILES_APPROVAL, before backend 1808c65) about a Hevy
    // card: read first, never approved, opened in Approvals with its whole before and after
    func testLockScreenApproveOnAHevyCardOpensItInstead() {
        launchWithPushes(["-novaFixturesHevy", "15", "-novaPushRoutes", "button:15:approve@1"])
        XCTAssertTrue(element("approval.diff.15").waitForExistence(timeout: 12),
                      "the card did not open with its before and after. Probe: \(probe.label)")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(probeValue("cardcalls"), "", "a Hevy card was approved from the lock screen")
        XCTAssertNotNil(shown("Approve"), "the card should still be waiting on him")
    }

    func testLockScreenApproveOnACoachNoteOpensItInstead() {
        launchWithPushes(["-novaFixturesHevy", "17", "-novaPushRoutes", "button:17:approve@1"])
        XCTAssertTrue(element("approval.why.17").waitForExistence(timeout: 12), "the note did not open")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(probeValue("cardcalls"), "", "a coach note was finished from the lock screen")
    }

    // A tap on a MILES_REVIEW push (the new category, no buttons) opens the card
    func testAReviewPushTapOpensTheCard() {
        launchWithPushes(["-novaFixturesHevy", "16", "-novaPushRoutes", "tap:16:review@1"])
        XCTAssertTrue(element("approval.diff.16").waitForExistence(timeout: 12), "the card did not open")
        XCTAssertEqual(probeValue("cardcalls"), "")
    }

    // A request the phone cannot read is not approved blind either: Approvals opens
    func testLockScreenApproveOnAnUnreadableRequestOpensApprovals() {
        launchWithPushes(["-novaPushRoutes", "button:99:approve@1"])
        let sheet = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Waiting on you'")).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 12), "Approvals did not open")
        XCTAssertEqual(probeValue("calls"), "0", "something was sent")
    }

    // A Mac request still approves from the lock screen, after the read
    func testLockScreenApproveOnAMacRequestStillApproves() {
        launchWithPushes(["-novaPushRoutes", "button:13:approve@1"])
        waitFor(self.probeValue("calls") == "1", timeout: 12, "the Mac request was not approved: \(probe.label)")
    }

    func testReminderReviewNeverHoldsACard() {
        launch(screen: "review", extra: ["-novaFixturesHevy", "15,16,17,18"])
        XCTAssertTrue(app.staticTexts["No reminders waiting on you."].waitForExistence(timeout: 10),
                      "the review took a Hevy card")
        for id in 15...18 { XCTAssertFalse(element("review.draft.\(id)").exists) }
    }
}
