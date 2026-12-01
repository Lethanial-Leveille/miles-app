import XCTest

// Takes the backend screens' screenshots on -novaFixtures: Today's new rows (week count, From
// Sunday, placement note, the steps row and the YouVersion link), the Paused section, a Resume's
// undo toast, the steps row's sentence, a resume refused in words, and Approvals with a Hevy edit,
// a coach raise, a coach note and the swap, plus the pinned card in Talk. It only runs when the
// test runner is given a folder (TEST_RUNNER_NOVA_SHOTS_DIR, and TEST_RUNNER_NOVA_SHOTS_SUFFIX for
// the text size); otherwise it is skipped, so the suite does not depend on it.
final class BackendScreenshotUITests: XCTestCase {
    private var app: XCUIApplication!

    private var folder: String? { ProcessInfo.processInfo.environment["NOVA_SHOTS_DIR"] }
    private var suffix: String { ProcessInfo.processInfo.environment["NOVA_SHOTS_SUFFIX"] ?? "" }

    private func launch(_ args: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures"] + args
        app.launch()
        Thread.sleep(forTimeInterval: 2.5)
    }

    private func save(_ name: String) throws {
        guard let folder else { return }
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try data.write(to: URL(fileURLWithPath: "\(folder)/\(name)\(suffix).png"))
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // Puts the element just under the header, with slow drags
    private func bringUp(_ element: XCUIElement) {
        let top = app.frame.minY + app.frame.height * 0.28
        var tries = 0
        while tries < 16 {
            if !element.exists {
                drag(by: -app.frame.height * 0.35)
            } else if element.frame.minY > top + 80 {
                drag(by: max(top - element.frame.minY, -app.frame.height * 0.5))
            } else if element.frame.minY < top {
                drag(by: top - element.frame.minY + 20)
            } else {
                break
            }
            tries += 1
            Thread.sleep(forTimeInterval: 0.8)
        }
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func drag(by dy: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    func testTakeBackendScreenshots() throws {
        guard folder != nil else { throw XCTSkip("Screenshots run only with TEST_RUNNER_NOVA_SHOTS_DIR") }
        continueAfterFailure = true

        // Today's new rows
        launch(["-novaFixturesBackend", "-novaFixturesNoApprovals", "-novaStartScreen", "today"])
        bringUp(app.buttons["Workout"])
        try save("today-weekly-rows")
        bringUp(element("today.metric.33"))
        try save("today-steps-and-links")

        // The steps row's sentence
        element("today.metric.33").tap()
        Thread.sleep(forTimeInterval: 1)
        try save("today-steps-sentence")
        element("today.message").tap()

        // The Paused section, then a Resume with its undo toast, then a refusal in words
        bringUp(element("today.paused.40"))
        try save("today-paused")
        app.buttons["Resume Run B"].tap()
        Thread.sleep(forTimeInterval: 1.5)
        try save("today-resumed-undo")
        if app.buttons["Resume Stretch C"].exists {
            app.buttons["Resume Stretch C"].tap()
            Thread.sleep(forTimeInterval: 1.5)
            try save("today-resume-refused")
        }

        // A group pause: once, as Workouts, with its items and one Resume (review S2)
        launch(["-novaFixturesBackend", "-novaFixturesGroupPause", "-novaFixturesNoApprovals",
                "-novaStartScreen", "today"])
        bringUp(element("today.paused.pause.54"))
        try save("today-paused-group")

        // Approvals: an edit he asked for, a coach raise, a coach note and the swap
        launch(["-novaFixturesHevy", "15,16,17,18", "-novaStartScreen", "approvals"])
        try save("approvals-hevy-edit")
        bringUp(element("approval.card.16"))
        try save("approvals-coach-raise")
        bringUp(element("approval.card.17"))
        try save("approvals-coach-note-and-swap")

        // The result sentence after an approve
        launch(["-novaFixturesHevy", "16", "-novaStartScreen", "approvals"])
        app.buttons["Approve"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.0)
        try save("approvals-hevy-applied")

        // Pinned in Talk: the summary, and Approvals to see the change before approving it
        launch(["-novaFixturesHevy", "15", "-novaStartScreen", "talk"])
        try save("talk-pinned-hevy")
    }
}
