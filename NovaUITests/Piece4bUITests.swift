import XCTest

// Memory, the nightly review and Settings, driven on the debug build's fixtures (-novaFixtures):
// no account, no server, made up names only.
//
//   - the nightly review's progress bar follows a task unticked and ticked on Today
//   - zero tasks hides the bar and says so
//   - Memory's topic chips filter the known memories
//   - a Settings toggle (Talk captions) still works from its new group
//
// Fixture tasks for today are ids 1 to 4; -novaTasksDone "1,2,4" starts 1, 2 and 4 finished.
final class Piece4bUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(screen: String, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures", "-novaFixturesNoApprovals", "-novaFakeTalk",
                               "-novaStartScreen", screen] + extra
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitFor(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 10,
                         _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail(message, file: file, line: line)
    }

    private func waitForBar(_ words: String, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element("night.progress.bar").exists && element("night.progress.bar").label == words,
                "the bar never read \"\(words)\": \(element("night.progress.bar").exists ? element("night.progress.bar").label : "missing")",
                file: file, line: line)
    }

    private func tapButton(beginningWith words: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no button beginning \(words)", file: file, line: line)
        button.tap()
    }

    private func back() {
        let button = app.buttons["Back"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no back button")
        button.tap()
    }

    // From Home: Menu, Sessions, the nightly review
    private func openReviewFromHome() {
        app.buttons["Menu"].firstMatch.tap()
        tapButton(beginningWith: "Sessions")
        let row = element("session.row.3")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no nightly review row")
        row.tap()
    }

    // MARK: Nightly review

    func testNightBarFollowsATaskUntickedAndTicked() {
        launch(screen: "today", extra: ["-novaTasksDone", "1,2,4"])
        // Today: three of four done. Untick Reading (task 2).
        let reading = app.buttons["Reopen Reading"]
        XCTAssertTrue(reading.waitForExistence(timeout: 15), app.debugDescription)
        reading.tap()
        XCTAssertTrue(app.buttons["Complete Reading"].waitForExistence(timeout: 10), "Reading never reopened")
        back()

        openReviewFromHome()
        waitForBar("2 of 4 tasks done")
        XCTAssertEqual(element("night.progress.line").label, "2 of 4 done")

        // Back to Today (Review, Sessions, Menu, Home) and tick Reading again
        back(); back(); back()
        app.buttons["Today"].firstMatch.tap()
        let complete = app.buttons["Complete Reading"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10), "no Reading on Today")
        complete.tap()
        XCTAssertTrue(app.buttons["Reopen Reading"].waitForExistence(timeout: 10), "Reading never finished")
        back()

        openReviewFromHome()
        waitForBar("3 of 4 tasks done")
    }

    func testNightWithNoTasksHidesTheBarAndSaysSo() {
        launch(screen: "night", extra: ["-novaFixturesEmpty"])
        let line = element("night.progress.line")
        XCTAssertTrue(line.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertEqual(line.label, "No tasks today")
        XCTAssertFalse(element("night.progress.bar").exists, "the bar is drawn with nothing to count")
    }

    // MARK: Memory

    func testTopicChipFiltersTheKnownMemories() {
        launch(screen: "memory")
        // Fixture memories: tutoring (1, 2, 4, 7), health (3), school (5), and 6 with no category
        XCTAssertTrue(element("memory.chip.health").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(element("memory.row.1").exists && element("memory.row.3").exists, "All is not every memory")

        element("memory.chip.health").tap()
        waitFor(!element("memory.row.1").exists, "Health still lists a tutoring memory")
        XCTAssertTrue(element("memory.row.3").exists, "Health lost its own memory")
        XCTAssertFalse(element("memory.row.6").exists, "a memory with no category sits under a chip")

        element("memory.chip.all").tap()
        waitFor(element("memory.row.1").exists && element("memory.row.6").exists, "All did not bring them back")
    }

    // MARK: Settings

    func testTalkCaptionsToggleWorksFromItsNewGroup() {
        launch(screen: "settings")
        let toggle = app.switches["Talk captions"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), app.debugDescription)
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        let before = toggle.value as? String
        // The switch is at the row's trailing edge
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitFor((toggle.value as? String) != before, "the switch did not change from \(before ?? "nil")")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitFor((toggle.value as? String) == before, "the switch did not change back")
        // Talk opens first is there too
        XCTAssertTrue(app.switches["Talk opens first"].exists, "Talk opens first is missing")
    }
}
