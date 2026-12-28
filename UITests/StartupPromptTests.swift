import XCTest

final class StartupPromptTests: XCTestCase {
    func testCodexFolderAccess() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["HERDR_DEMO"] = "1"
        app.launchEnvironment["HERDR_DEBUG_STARTUP_PROMPT"] = "1"
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Flaky e2e' AND label CONTAINS 'Needs you'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Trust this folder?'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        let trust = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Trust and continue'")).firstMatch
        let back = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Back to Agent Command Center'")).firstMatch
        XCTAssertTrue(trust.exists)
        back.tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertFalse(trust.exists)
        XCTAssertFalse(back.exists)
    }
}
