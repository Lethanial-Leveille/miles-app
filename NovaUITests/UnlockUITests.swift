import XCTest

// The unlock (piece 5): Face ID and the password into Home, the enclosure transition, and push
// routes held across it (contract 7.4). Runs on the debug build's fixtures with a fake Face ID
// (-novaUnlock, see FixtureUnlock in Fixtures.swift): no Keychain, no account, no server, made up
// names only. The Talk probe (-novaTalkProbe) exists only once Home is up, and reports the
// unlock's stage, where the bar slept and where Talk's bar started, and the frames it sampled.
final class UnlockUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(faceID: String = "match", delay: String = "1", extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-novaFixtures", "-novaUnlock", "-novaFakeTalk", "-novaTalkProbe",
                               "-novaUnlockFaceID", faceID, "-novaUnlockDelay", delay] + extra
        app.launch()
    }

    // MARK: The probe

    // With a push sheet up there is a second copy in the sheet; both read the same values
    private var probe: XCUIElement { app.staticTexts.matching(identifier: "talk.probe").firstMatch }

    private func value(_ key: String) -> String {
        for pair in probe.label.components(separatedBy: " last=")[0].split(separator: " ") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2, kv[0] == key { return kv[1] }
        }
        return ""
    }

    private func waitFor(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 10,
                         _ message: @autoclosure () -> String,
                         file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return }
            Thread.sleep(forTimeInterval: 0.05)
        }
        XCTFail(message(), file: file, line: line)
    }

    private func waitForHome(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(probe.waitForExistence(timeout: 15), "Home never came up", file: file, line: line)
        waitFor(value("unlock") == "done", "the unlock never ended: \(probe.label)", file: file, line: line)
    }

    private func point(_ text: String) -> CGPoint? {
        let parts = text.split(separator: ",").compactMap { Double($0) }
        return parts.count == 2 ? CGPoint(x: parts[0], y: parts[1]) : nil
    }

    // Talk's greeting, a single element with the lines under it
    private var greeting: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Good '")).firstMatch
    }

    // The bar stays put, the greeting never shows with the enclosure or crosses it, the mic stays
    // closed
    private func assertCleanUnlock(grew: String, file: StaticString = #filePath, line: UInt = #line) {
        let lock = point(value("lockBar")), talk = point(value("talkBar"))
        XCTAssertNotNil(lock, probe.label, file: file, line: line)
        XCTAssertNotNil(talk, probe.label, file: file, line: line)
        if let lock, let talk {
            XCTAssertEqual(lock.x, talk.x, accuracy: 0.5, "the bar moved: \(probe.label)", file: file, line: line)
            XCTAssertEqual(lock.y, talk.y, accuracy: 0.5, "the bar moved: \(probe.label)", file: file, line: line)
        }
        XCTAssertGreaterThan(Int(value("unlockSamples")) ?? 0, 10, probe.label, file: file, line: line)
        XCTAssertEqual(value("moved"), "0", "the bar moved during the unlock: \(probe.label)", file: file, line: line)
        XCTAssertEqual(value("both"), "0", "Home showed with the enclosure: \(probe.label)", file: file, line: line)
        XCTAssertEqual(value("crossed"), "0", "text crossed the enclosure or the bar: \(probe.label)",
                       file: file, line: line)
        XCTAssertEqual(value("grew"), grew, probe.label, file: file, line: line)
        XCTAssertEqual(value("phase"), "ready", probe.label, file: file, line: line)
        XCTAssertEqual(value("mic"), "closed", probe.label, file: file, line: line)
    }

    // MARK: Face ID

    func testFaceIDLandsInReadyWithTheMicClosed() {
        launch(delay: "3")
        XCTAssertTrue(app.buttons["unlock.faceID"].waitForExistence(timeout: 10), "no Face ID button")
        XCTAssertTrue(app.buttons["Use password"].exists)

        // Home arrives: while the unlock runs, the greeting is neither on screen nor hittable
        XCTAssertTrue(probe.waitForExistence(timeout: 15), "Home never came up")
        // XCUITest often only gets to look once the unlock is far along (it waits for the app to
        // idle), so this is a spot check; the frame by frame proof is the probe's both and crossed
        var looks = 0, hidden = 0
        while ["starting", "running"].contains(value("unlock")) {
            looks += 1
            if greeting.exists {
                // It may exist only once the enclosure has gone
                XCTAssertEqual(value("both"), "0", probe.label)
            } else {
                hidden += 1
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        print("[UnlockUITests] looked \(looks) times during the unlock, greeting hidden in \(hidden)")
        waitForHome()
        assertCleanUnlock(grew: "1.25")
        XCTAssertTrue(greeting.waitForExistence(timeout: 3), "no greeting after the unlock")
        // Gap 5.8: once the Pi has answered, the status line is in the greeting area
        waitFor(self.greeting.label.contains("Connected to your Pi"), "no status line: \(greeting.label)")
        XCTAssertFalse(app.buttons["unlock.faceID"].exists, "the lock screen stayed")

        // Decision 6.4, T1: nothing opens the mic on unlock, however long he waits
        let end = Date().addingTimeInterval(5)
        while Date() < end {
            XCTAssertEqual(value("phase"), "ready", probe.label)
            XCTAssertEqual(value("mic"), "closed", probe.label)
            Thread.sleep(forTimeInterval: 0.25)
        }
        // And a tap still listens as usual
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        waitFor(value("mic") == "open", "a tap after the unlock did not listen: \(probe.label)")
    }

    // MARK: Password

    func testAFailureIsSaidInWordsAndThePasswordFallbackUnlocks() {
        launch(faceID: "fail", delay: "0.3")
        let faceID = app.buttons["unlock.faceID"]
        XCTAssertTrue(faceID.waitForExistence(timeout: 10))
        // The quiet attempt at launch has failed; the button asks again and says why
        waitFor(faceID.isEnabled, "the Face ID button stayed busy")
        Thread.sleep(forTimeInterval: 0.5)
        faceID.tap()
        let error = app.descendants(matching: .any)["unlock.error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5), "no failure line")
        XCTAssertEqual(error.label, "Face ID failed. Please log in.")

        app.buttons["Use password"].tap()
        XCTAssertFalse(error.exists, "the old failure stayed up")
        let field = app.secureTextFields["unlock.password"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no password field")
        let unlock = app.buttons["unlock.passwordButton"]
        XCTAssertFalse(unlock.isEnabled, "Unlock is enabled with no password")

        field.tap()
        field.typeText("not it")
        unlock.tap()
        XCTAssertTrue(error.waitForExistence(timeout: 5), "no failure line for a wrong password")
        XCTAssertEqual(error.label, "Incorrect password.")
        XCTAssertFalse(probe.exists, "a wrong password reached Home")

        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10))
        field.typeText("open sesame")
        unlock.tap()
        waitForHome()
        assertCleanUnlock(grew: "1.25")
    }

    // A login from the button leaves the controls busy. If the session is lost again before they
    // have gone (a 401 mid unlock), the lock screen comes back usable, not stuck on "Unlocking".
    func testASessionLostMidUnlockBringsBackAUsableLockScreen() {
        // Lost 0.2 s after the login: before the unlock has started, while the controls still show
        launch(faceID: "fail", delay: "0.3", extra: ["-novaUnlockLoseSession", "0.2"])
        let faceID = app.buttons["unlock.faceID"]
        XCTAssertTrue(faceID.waitForExistence(timeout: 10))
        waitFor(faceID.isEnabled, "the Face ID button stayed busy")
        app.buttons["Use password"].tap()
        let field = app.secureTextFields["unlock.password"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("open sesame")
        app.buttons["unlock.passwordButton"].tap()

        // The session goes before the unlock has run. The controls in password mode cannot show
        // the Face ID button, so its return means fresh controls; the old ones stayed "Unlocking"
        XCTAssertTrue(faceID.waitForExistence(timeout: 10), "no fresh lock screen after the lost session")
        waitFor(faceID.isEnabled && faceID.label == "Unlock with Face ID",
                "the lock screen came back busy: \(faceID.label)")
        XCTAssertTrue(app.buttons["Use password"].isEnabled)
        XCTAssertFalse(app.staticTexts["Unlocking"].exists)
    }

    // MARK: Routes across the unlock (7.4)

    func testAHeldPushRouteOpensOnlyAfterTheUnlock() {
        // The tap arrives at launch, on the lock screen, before Face ID
        launch(delay: "1.5", extra: ["-novaPushRoutes", "approvals@0"])
        XCTAssertTrue(probe.waitForExistence(timeout: 15), "Home never came up")
        // Approvals' first section label (drawn in capitals)
        let sheet = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Waiting on you'")).firstMatch
        while value("unlock") != "done" {
            XCTAssertFalse(sheet.exists, "the route opened during the unlock: \(probe.label)")
            Thread.sleep(forTimeInterval: 0.05)
        }
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "the held route never opened")
        XCTAssertEqual(value("routes"), "1", probe.label)
        XCTAssertEqual(value("early"), "0", probe.label)
        XCTAssertEqual(value("mic"), "closed", probe.label)
    }

    func testAResolvedApprovalOpensSettledAndASecondRouteReplacesTheSheet() {
        // Jordan's draft is skipped at launch; the tap about it waits out the unlock, then opens
        // on its settled state. A later tap replaces that sheet.
        launch(extra: ["-novaDecide", "13:skip", "-novaPushRoutes", "approval:13@0,session:3@9"])
        waitForHome()
        let settled = app.staticTexts["Nothing to decide: this request is skipped."]
        XCTAssertTrue(settled.waitForExistence(timeout: 8), "the resolved request did not open settled")
        XCTAssertEqual(value("early"), "0", probe.label)

        let session = app.staticTexts["Nightly review"]
        XCTAssertTrue(session.waitForExistence(timeout: 12), "the second route did not open")
        waitFor(!settled.exists, "the first sheet stayed under the second")
        XCTAssertEqual(value("routes"), "2", probe.label)
        XCTAssertEqual(value("early"), "0", probe.label)
    }

    // MARK: Reduce Motion

    func testReduceMotionCrossfadesOnly() {
        launch(extra: ["-novaReduceMotion"])
        waitForHome()
        XCTAssertEqual(value("reduced"), "1", probe.label)
        // Nothing grows; the same order, as fades
        assertCleanUnlock(grew: "1.00")
        XCTAssertTrue(greeting.waitForExistence(timeout: 3))
    }
}
