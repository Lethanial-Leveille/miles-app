import XCTest

// Drives Today's task rows on the debug build's local fake (launch argument -NovaUITestTasks).
// Moved from main's Tasks tab with the Today parity piece; the checks are unchanged. No network,
// no login, fake data only. The fake has the shape of a real Today: a one time task, seven track
// rows (repeat badges, links on three), then "Journal"; backlog "Order paper".
final class TasksTapToEditUITests: XCTestCase {
    private var app: XCUIApplication!

    private let rows = ["Call the bank", "Proverbs 29", "Read Acts 1", "Bible overview",
                        "Read Book A chapter 4", "Listen to Show B", "Series C episode 2",
                        "Series D episode 5", "Journal"]
    private let note = "This title comes from its track. Change the track by voice or chat."

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-NovaUITestTasks"]
        app.launch()
        XCTAssertTrue(app.buttons["Proverbs 29"].waitForExistence(timeout: 10), app.debugDescription)
        // Let Today settle after launch before the first touch (see TodayTasksUITests)
        Thread.sleep(forTimeInterval: 1)
    }

    private var log: String {
        let element = app.staticTexts["fake.log"]
        return element.exists ? element.label : ""
    }

    private var editors: XCUIElementQuery { app.textFields.matching(identifier: "Title") }
    private var notes: XCUIElementQuery { app.staticTexts.matching(identifier: note) }

    // The list is lazy: scroll until the row's title exists (the list is long) and sits between
    // Today's glass header (with the week strip, about the top 200 points) and the bottom bar.
    // A row scrolled under the header would hand the tap to the header instead.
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

    private func tap(at point: CGPoint) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
    }

    private func closeSheet() {
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForNonExistence(timeout: 5))
    }

    // Proverbs' own sheet has no Stop repeating (a track is stopped by voice or chat);
    // Journal's does. That tells the two sheets apart.
    private func assertRepeatSheet(forTrack: Bool, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 5), "no repeat sheet", file: file, line: line)
        XCTAssertEqual(app.buttons["Stop repeating"].exists, !forTrack, "the wrong row's sheet opened", file: file, line: line)
        XCTAssertEqual(notes.count, 0, "a track note showed instead of the sheet", file: file, line: line)
        XCTAssertEqual(editors.count, 0, file: file, line: line)
        XCTAssertEqual(log, "", file: file, line: line)
    }

    private func badgeTextFrame(_ index: Int) -> CGRect {
        let badge = app.buttons.matching(NSPredicate(format: "label == 'Repeats Daily. Change'")).element(boundBy: index)
        let text = badge.staticTexts["Daily"]
        return text.exists ? text.frame : badge.frame
    }

    // A few points off the Daily text: above, below, left and right, all within 44pt of it
    private func offsets(of frame: CGRect) -> [(String, CGPoint)] {
        [("on", CGPoint(x: frame.midX, y: frame.midY)),
         ("above", CGPoint(x: frame.midX, y: frame.midY - 16)),
         ("below", CGPoint(x: frame.midX, y: frame.midY + 16)),
         ("left", CGPoint(x: frame.minX - 14, y: frame.midY)),
         ("right", CGPoint(x: frame.maxX + 8, y: frame.midY))]
    }

    func testTapAroundProverbsDailyBadgeOpensItsRepeatSheet() throws {
        for (place, point) in offsets(of: badgeTextFrame(0)) {
            tap(at: point)
            assertRepeatSheet(forTrack: true)
            XCTAssertTrue(app.navigationBars["Repeat"].exists, place)
            closeSheet()
            XCTAssertEqual(notes.count, 0, "note after \(place)")
        }
    }

    func testTapAroundJournalDailyBadgeOpensItsRepeatSheet() throws {
        title("Journal")
        let last = app.buttons.matching(NSPredicate(format: "label == 'Repeats Daily. Change'")).count - 1
        for (place, point) in offsets(of: badgeTextFrame(last)) {
            tap(at: point)
            assertRepeatSheet(forTrack: false)
            XCTAssertTrue(app.navigationBars["Repeat"].exists, place)
            closeSheet()
            title("Journal")
            XCTAssertEqual(editors.count, 0, "editor after \(place)")
        }
    }

    func testLinkButtonOpensItsLinkAlsoWhenTappedNearIt() throws {
        let link = title("Watch Series C")
        // The frame is read once the list has come to rest: title() brings the row up with a
        // fling, and in the failing full runs the frame was read mid glide (maxY 422.3, 397.3,
        // 475.3, against 393.0 at rest), so the tap beside the button landed elsewhere
        var f = link.frame
        var stillSince = Date()
        let end = Date().addingTimeInterval(5)
        while Date() < end, Date().timeIntervalSince(stillSince) < 0.6 {
            Thread.sleep(forTimeInterval: 0.1)
            if link.frame != f { f = link.frame; stillSince = Date() }
        }
        // A list that never came to rest is the cause, said as such (review N6)
        guard Date().timeIntervalSince(stillSince) >= 0.6 else {
            XCTFail("the link's row never held still for 0.6 s within 5 s (last frame \(f))")
            return
        }
        link.tap()
        XCTAssertEqual(log, "open https://example.invalid/series-c")
        tap(at: CGPoint(x: f.midX, y: f.maxY + 8))
        XCTAssertEqual(log, "open https://example.invalid/series-c\nopen https://example.invalid/series-c")
        XCTAssertEqual(notes.count, 0)
        XCTAssertEqual(editors.count, 0)
    }

    // The row's own band, read after the tap (XCUITest scrolls a row into view before it taps):
    // below the previous row's title and above the next row's title. Rows whose titles are
    // off screen leave that side open.
    private func band(of name: String) -> (CGFloat, CGFloat) {
        let index = rows.firstIndex(of: name)!
        var top: CGFloat = 0
        var bottom = app.frame.maxY
        if index > 0, app.buttons[rows[index - 1]].exists { top = app.buttons[rows[index - 1]].frame.minY }
        if index + 1 < rows.count, app.buttons[rows[index + 1]].exists { bottom = app.buttons[rows[index + 1]].frame.minY }
        return (top, bottom)
    }

    // After a tap on `name`: exactly one note sits in that row's band (a track row) or
    // exactly one editor does (an ordinary row), and nothing shows anywhere else.
    private func assertOnlyThisRowReacted(_ name: String, isTrack: Bool,
                                          file: StaticString = #filePath, line: UInt = #line) {
        if isTrack {
            XCTAssertTrue(app.staticTexts[note].waitForExistence(timeout: 5), "no note after tapping \(name)", file: file, line: line)
            XCTAssertEqual(notes.count, 1, "more than one note", file: file, line: line)
            let (top, bottom) = band(of: name)
            let y = app.staticTexts[note].frame.minY
            XCTAssertTrue(y > top && y < bottom, "the note for \(name) showed at y=\(y), outside its row \(top)...\(bottom)", file: file, line: line)
            XCTAssertTrue(y > app.buttons[name].frame.minY, "the note is not under \(name)", file: file, line: line)
            XCTAssertEqual(editors.count, 0, "an editor opened on a track row", file: file, line: line)
        } else {
            XCTAssertTrue(editors.firstMatch.waitForExistence(timeout: 5), "no editor after tapping \(name)", file: file, line: line)
            XCTAssertEqual(editors.count, 1, "more than one editor", file: file, line: line)
            XCTAssertEqual(editors.firstMatch.value as? String, name, "the editor opened on another row", file: file, line: line)
            let (top, bottom) = band(of: name)
            let y = editors.firstMatch.frame.minY
            XCTAssertTrue(y > top && y < bottom, "the editor for \(name) is outside its row", file: file, line: line)
            XCTAssertEqual(notes.count, 0, "a track note showed after tapping \(name)", file: file, line: line)
        }
        XCTAssertEqual(log, "", "a write was sent", file: file, line: line)
    }

    // Taps the title (or a point at x = rightOffset on its line) and checks only that row reacted
    private func tapAndCheck(_ name: String, isTrack: Bool, rightOffset: CGFloat? = nil) {
        if let rightOffset {
            tap(at: CGPoint(x: rightOffset, y: title(name).frame.midY))
        } else {
            title(name).tap()
        }
        assertOnlyThisRowReacted(name, isTrack: isTrack)
    }

    func testTapProverbsTitleShowsItsOwnNoteAndToggles() throws {
        tapAndCheck("Proverbs 29", isTrack: true)
        title("Proverbs 29").tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts[note])
        waitForExpectations(timeout: 5)
    }

    func testTapRow3TrackTitleShowsNoteOnRow3Only() throws {
        tapAndCheck("Read Acts 1", isTrack: true)
    }

    func testTapRow6TrackWithLinkShowsNoteOnRow6Only() throws {
        tapAndCheck("Listen to Show B", isTrack: true)
    }

    // Row 9. The bug report: a tap on another row's title acted on Proverbs instead.
    func testTapRow9TitleEditsOnlyJournalAndPatchesItsId() throws {
        tapAndCheck("Journal", isTrack: false)

        let editor = editors.firstMatch
        editor.press(forDuration: 1.0)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        editor.typeText("Journal for an hour")
        app.keyboards.buttons["Done"].tap()

        XCTAssertTrue(title("Journal for an hour").waitForExistence(timeout: 5), "the new title never showed")
        XCTAssertEqual(notes.count, 0)
        XCTAssertEqual(editors.count, 0)
        XCTAssertEqual(log, "PATCH 22 title=Journal for an hour")
    }

    // The empty space to the right of a title belongs to that row, too
    func testTapEmptySpaceRightOfTitleActsOnThatRowOnly() throws {
        tapAndCheck("Call the bank", isTrack: false, rightOffset: 330)
        app.buttons["Cancel editing"].tap()
        tapAndCheck("Read Acts 1", isTrack: true, rightOffset: 330)
    }

    // With a note showing on one row, a tap on another row moves nothing onto Proverbs
    func testNoteShowingThenTapAnotherRow() throws {
        tapAndCheck("Read Acts 1", isTrack: true)
        let acts = title("Read Acts 1").frame.minY - 20
        title("Call the bank").tap()
        XCTAssertTrue(editors.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(editors.firstMatch.value as? String, "Call the bank")
        XCTAssertEqual(notes.count, 1)
        let y = app.staticTexts[note].frame.minY
        XCTAssertTrue(y > acts && y < app.buttons["Bible overview"].frame.minY, "the note moved off Read Acts 1")
        XCTAssertEqual(log, "")
    }

    func testCircleCompletesOnlyItsRow() throws {
        app.buttons["Complete Call the bank"].tap()
        let deadline = Date().addingTimeInterval(5)
        while log.isEmpty && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertEqual(log, "complete 4")
        XCTAssertEqual(notes.count, 0)
    }
}
