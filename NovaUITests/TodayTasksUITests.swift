import XCTest

// Today's task editing, on the debug build's local fake (-NovaUITestTasks): rename, delete,
// repeat, the undo toast, links and the add sheet's repeat. No network, no login, fake data only.
// The fake's rows are listed in TasksTapToEditUITests; its change ids start at 501.
final class TodayTasksUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-NovaUITestTasks"]
        app.launch()
        XCTAssertTrue(app.buttons["Call the bank"].waitForExistence(timeout: 10), app.debugDescription)
    }

    private var log: String {
        let element = app.staticTexts["fake.log"]
        return element.exists ? element.label : ""
    }

    private func waitForLog(_ expected: String, timeout: TimeInterval = 5,
                            file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while log != expected && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertEqual(log, expected, file: file, line: line)
    }

    private var editors: XCUIElementQuery { app.textFields.matching(identifier: "Title") }
    private var toast: XCUIElement { app.otherElements["today.undo"] }

    // The list is lazy: scroll until the row's title exists and sits between Today's glass header
    // (with the week strip) and the bottom bar, so a tap reaches the row and not the header
    @discardableResult
    private func title(_ name: String) -> XCUIElement {
        let element = app.buttons[name]
        let top = app.frame.minY + app.frame.height * 0.3
        let bottom = app.frame.maxY - 160
        var tries = 0
        while tries < 8 {
            if !element.exists {
                app.swipeUp()
            } else if element.frame.minY < top {
                drag(by: top - element.frame.minY + 60)
            } else if element.frame.maxY > bottom {
                drag(by: bottom - element.frame.maxY - 60)
            } else {
                break
            }
            tries += 1
            Thread.sleep(forTimeInterval: 1.0)
        }
        return element
    }

    // A slow drag of the list by dy points (positive moves the content down), with no fling
    private func drag(by dy: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private func replaceEditorText(with text: String) {
        let editor = editors.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5), "no editor")
        editor.press(forDuration: 1.0)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        editor.typeText(text)
    }

    private func swipeToDelete(_ name: String) {
        title(name).swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "no Delete after swiping \(name)")
        delete.tap()
    }

    // MARK: Rename

    func testRenameByTappingTheTitleSavesTheNewTitle() throws {
        title("Call the bank").tap()
        replaceEditorText(with: "Call the bank at nine")
        app.keyboards.buttons["Done"].tap()

        XCTAssertTrue(app.buttons["Call the bank at nine"].waitForExistence(timeout: 5), "the new title never showed")
        XCTAssertEqual(editors.count, 0)
        XCTAssertEqual(log, "PATCH 4 title=Call the bank at nine")
    }

    func testCancelEditingPutsTheOldTitleBackAndSendsNothing() throws {
        title("Call the bank").tap()
        replaceEditorText(with: "Something else")
        app.buttons["Cancel editing"].tap()

        XCTAssertTrue(app.buttons["Call the bank"].waitForExistence(timeout: 5), "the old title did not come back")
        XCTAssertEqual(editors.count, 0)
        XCTAssertEqual(log, "")
    }

    // MARK: Delete and the undo toast

    func testDeleteBySwipeOffersUndoAndUndoPutsItBack() throws {
        swipeToDelete("Call the bank")
        waitForLog("DELETE 4")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no undo toast")
        XCTAssertTrue(app.staticTexts["Deleted Call the bank"].exists)
        XCTAssertTrue(app.buttons["Call the bank"].waitForNonExistence(timeout: 5), "the row stayed")

        app.buttons["Undo"].tap()
        waitForLog("DELETE 4\nundo 501")
        XCTAssertTrue(app.buttons["Call the bank"].waitForExistence(timeout: 5), "undo did not bring the row back")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 5), "the toast stayed after the undo")
        // The Pi's sentence about the undo, said as news (the line is a button: a tap dismisses it)
        XCTAssertTrue(app.buttons["Put back Call the bank."].waitForExistence(timeout: 5), "no sentence after the undo")
    }

    func testUndoToastLeavesAfterFiveSeconds() throws {
        swipeToDelete("Call the bank")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no undo toast")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(toast.exists, "the toast left before five seconds")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 6), "the toast stayed past five seconds")
        XCTAssertEqual(log, "DELETE 4")
    }

    func testATrackRowCannotBeDeleted() throws {
        title("Proverbs 29").swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(app.buttons["Delete"].exists, "a track's task offered Delete")
        XCTAssertEqual(log, "")
    }

    func testCompleteOffersUndo() throws {
        app.buttons["Complete Call the bank"].tap()
        waitForLog("complete 4")
        XCTAssertTrue(app.staticTexts["Completed Call the bank"].waitForExistence(timeout: 5), "no undo toast")
        XCTAssertTrue(app.buttons["Reopen Call the bank"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        waitForLog("complete 4\nundo 501")
        XCTAssertTrue(app.buttons["Complete Call the bank"].waitForExistence(timeout: 5), "undo did not reopen it")
    }

    // MARK: Failures and VoiceOver

    private var announced: String {
        let element = app.staticTexts["fake.announce"]
        return element.exists ? element.label : ""
    }

    private func waitForAnnouncement(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(5)
        while !announced.contains(text) && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertTrue(announced.contains(text), "not announced: \(text); heard: \(announced)", file: file, line: line)
    }

    // The fake refuses Journal's finish (the last row) as a 409 day_changed. Its notice must be on
    // screen while the list is still scrolled down to Journal, not up in the Tasks section.
    func testAFailureFarDownTheListShowsOnScreen() throws {
        title("Journal")
        app.buttons["Complete Journal"].tap()
        waitForLog("complete 22")

        let notice = app.buttons["today.message"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5), "no notice after the refused finish")
        XCTAssertEqual(notice.label, "The day changed at 4 a.m. Nothing was changed.")
        XCTAssertTrue(notice.isHittable, "the notice is not on screen")
        XCTAssertTrue(app.frame.contains(notice.frame), "the notice is outside the screen: \(notice.frame)")
        XCTAssertLessThan(notice.frame.maxY, app.buttons["Add a task"].frame.minY + 1, "the notice is not above Add a task")
        // The list did not move: the row that caused it is still where it was
        XCTAssertTrue(app.buttons["Journal"].isHittable, "the list scrolled away from Journal")
        waitForAnnouncement("The day changed at 4 a.m. Nothing was changed.")

        notice.tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5), "a tap did not dismiss the notice")
        XCTAssertEqual(log, "complete 22", "the refused write was tried again")
    }

    func testTheUndoToastIsAnnouncedWithUndo() throws {
        swipeToDelete("Call the bank")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no undo toast")
        waitForAnnouncement("Deleted Call the bank. Undo available for five seconds.")
    }

    // MARK: Repeat

    private func openJournalRepeat() {
        title("Journal")
        let badges = app.buttons.matching(NSPredicate(format: "label == 'Repeats Daily. Change'"))
        badges.element(boundBy: badges.count - 1).tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 5), "no repeat sheet")
        XCTAssertTrue(app.buttons["Stop repeating"].exists, "Journal's sheet has no Stop repeating")
    }

    func testRepeatSheetChangesTheDaysAndOffersUndo() throws {
        openJournalRepeat()
        app.buttons["Monday"].tap()
        app.navigationBars["Repeat"].buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForNonExistence(timeout: 5))
        waitForLog("PATCH 22 weekdays=2,3,4,5,6,7")
        XCTAssertTrue(app.staticTexts["Changed the days of Journal"].waitForExistence(timeout: 5), "no undo toast")
        XCTAssertTrue(app.buttons["Repeats Tue, Wed, Thu, Fri, Sat, Sun. Change"].waitForExistence(timeout: 5),
                      "the badge did not show the new days")
    }

    func testStopRepeatingOffersUndo() throws {
        openJournalRepeat()
        app.buttons["Stop repeating"].tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForNonExistence(timeout: 5))
        waitForLog("PATCH 22 repeat=false")
        XCTAssertTrue(app.staticTexts["Stopped Journal"].waitForExistence(timeout: 5), "no undo toast")
        app.buttons["Undo"].tap()
        waitForLog("PATCH 22 repeat=false\nundo 501")
        XCTAssertTrue(title("Journal").waitForExistence(timeout: 5), "undo did not bring Journal back")
    }

    func testATrackRowsRepeatSheetCannotStopIt() throws {
        // Right after launch the list is still settling: a tap 0.2 s after the first row appeared
        // once reached the badge (the tap was synthesized) and opened nothing
        Thread.sleep(forTimeInterval: 1)
        app.buttons.matching(NSPredicate(format: "label == 'Repeats Daily. Change'")).element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 5), "no repeat sheet")
        XCTAssertFalse(app.buttons["Stop repeating"].exists, "a track's sheet offered Stop repeating")
        app.buttons["Cancel"].tap()
        XCTAssertEqual(log, "")
    }

    // MARK: Links

    func testEachLinkOpensItsOwnAddress() throws {
        title("Open in Podcasts").tap()
        waitForLog("open https://podcasts.apple.com/fake/show-b")
        title("Watch Series D").tap()
        waitForLog("open https://podcasts.apple.com/fake/show-b\nopen https://www.youtube.com/watch?v=fake")
        XCTAssertEqual(editors.count, 0)
    }

    // MARK: Add a task

    func testAddATaskThatRepeatsDaily() throws {
        app.buttons["Add a task"].tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForExistence(timeout: 5), "no add sheet")
        let field = app.textViews["Title"].exists ? app.textViews["Title"] : app.textFields["Title"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no title field")
        field.tap()
        field.typeText("Water the plants")
        app.buttons["Daily"].tap()
        // A repeating task has no day or due date
        XCTAssertFalse(app.switches["Due date"].exists, "a repeating task offered a due date")
        app.navigationBars["New task"].buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForNonExistence(timeout: 5), "the sheet stayed")
        waitForLog("POST title=Water the plants repeat=daily")
        XCTAssertTrue(title("Water the plants").waitForExistence(timeout: 5), "the new task never showed")
    }
}
