import XCTest

// Takes Today's screenshots on -novaFixtures: the screen, a title being edited, the undo toast,
// a track's note, the repeat sheet and the add sheet's days. It only runs when the test runner
// is given a folder (xcodebuild with TEST_RUNNER_NOVA_SHOTS_DIR, and TEST_RUNNER_NOVA_SHOTS_SUFFIX
// for the text size); otherwise it is skipped, so the suite does not depend on it.
final class TodayScreenshotUITests: XCTestCase {
    private var app: XCUIApplication!

    private var folder: String? { ProcessInfo.processInfo.environment["NOVA_SHOTS_DIR"] }
    private var suffix: String { ProcessInfo.processInfo.environment["NOVA_SHOTS_SUFFIX"] ?? "" }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures", "-novaFixturesNoApprovals", "-novaStartScreen", "today"]
        app.launch()
        // At the largest text sizes the task rows start off screen, so wait for the bottom button
        XCTAssertTrue(app.buttons["Add a task"].waitForExistence(timeout: 15), app.debugDescription)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func save(_ name: String) throws {
        guard let folder else { return }
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try data.write(to: URL(fileURLWithPath: "\(folder)/\(name)\(suffix).png"))
    }

    // Scrolls until the element is clear of the bottom bar
    private func reveal(_ element: XCUIElement) {
        var tries = 0
        while !(element.exists && element.frame.maxY < app.frame.maxY - 200) && tries < 6 {
            app.swipeUp(velocity: .slow)
            tries += 1
            Thread.sleep(forTimeInterval: 1.0)
        }
    }

    func testTakeTodayScreenshots() throws {
        guard folder != nil else { throw XCTSkip("Screenshots run only with TEST_RUNNER_NOVA_SHOTS_DIR") }
        continueAfterFailure = true

        launch()
        try save("today")
        reveal(app.buttons["Water the cactus"])
        try save("today-tasks")

        // A track's title says why it cannot be edited
        app.buttons["Reading"].tap()
        Thread.sleep(forTimeInterval: 1)
        try save("today-track-note")
        app.buttons["Reading"].tap()

        // The undo toast after a finish
        app.buttons["Complete Water the cactus"].tap()
        XCTAssertTrue(app.otherElements["today.undo"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        try save("today-undo")
        app.buttons["Undo"].tap()
        Thread.sleep(forTimeInterval: 1.5)

        // A title being edited
        reveal(app.buttons["Water the cactus"])
        app.buttons["Water the cactus"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        try save("today-editing")
        app.buttons["Cancel editing"].tap()
        Thread.sleep(forTimeInterval: 1)

        // The repeat sheet from the badge
        let badge = app.buttons["Repeats Mon, Wed, Fri. Change"]
        reveal(badge)
        badge.tap()
        XCTAssertTrue(app.navigationBars["Repeat"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        try save("today-repeat-sheet")
        app.buttons["Cancel"].tap()
        Thread.sleep(forTimeInterval: 1)

        // The add sheet with a repeat on chosen days
        app.buttons["Add a task"].tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForExistence(timeout: 5))
        app.buttons["Days"].tap()
        Thread.sleep(forTimeInterval: 1)
        try save("today-add-repeat")
        app.buttons["Cancel"].tap()
    }
}
