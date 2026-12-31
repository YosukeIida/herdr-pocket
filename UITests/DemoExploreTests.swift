import XCTest

/// Walks the main screens on demo data (no box needed) and saves a screenshot
/// of each to $SHOTS_DIR (pass TEST_RUNNER_SHOTS_DIR to xcodebuild).
final class DemoExploreTests: XCTestCase {
    private var app: XCUIApplication!
    private var prefix = ""

    private func launch(_ extra: [String: String] = [:], args: [String] = []) {
        app = XCUIApplication()
        app.launchEnvironment["HERDR_DEMO"] = "1"
        for (k, v) in extra { app.launchEnvironment[k] = v }
        app.launchArguments += args
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        sleep(2)
    }

    private func shot(_ name: String) {
        let s = app.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = prefix + name; a.lifetime = .keepAlways; add(a)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(prefix + name + ".png"))
        }
    }

    private func back() { app.buttons["BackButton"].firstMatch.tap(); sleep(1) }

    private func tour() {
        shot("01-home")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'OAuth'")).firstMatch.tap(); sleep(3)
        shot("02-agent-blocked")
        back()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Global time slider'")).firstMatch.tap(); sleep(3)
        shot("03-agent-chat")
        // Pushed from Home, the chat opens on the latest turn, not the top of the history.
        let latest = app.staticTexts.matching(NSPredicate(format: "label == %@", "Yes, put it in the URL")).allElementsBoundByIndex.map(\.frame)
        XCTAssertTrue(latest.contains { app.frame.contains($0) }, "chat didn't open at the latest turn: \(latest) in \(app.frame)")
        back()
        app.swipeUp(); sleep(1)
        shot("04-home-scrolled")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'webapp'")).firstMatch.tap(); sleep(2)
        shot("05-space")
        back()
        let empty = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '~'")).firstMatch
        if empty.exists { empty.tap(); sleep(2); shot("06-empty-space"); back() }
        let htop = app.buttons.matching(NSPredicate(format: "label CONTAINS 'htop'")).firstMatch
        if htop.exists { htop.tap(); sleep(3); shot("07-terminal"); back() }
        app.swipeDown(); sleep(1)
        app.buttons["New agent"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(2)
        shot("08-new-agent")
        app.swipeDown(velocity: .fast); sleep(1)
        app.buttons["Settings"].firstMatch.tap(); sleep(2)
        shot("09-settings")
        app.swipeUp(); sleep(1)
        shot("10-settings-scrolled")
    }

    func testRemoveOfflineMachine() {
        launch(["HERDR_DEBUG_OPEN": "settings", "HERDR_DEBUG_SECOND_MACHINE": "1"])
        app.staticTexts["Offline"].swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.buttons["Add machine"].isHittable)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["Offline"].exists)
        XCTAssertTrue(app.buttons["Add machine"].isHittable)
    }

    func testFailedNotificationConnection() {
        launch(["HERDR_DEBUG_FAILED_TAP": "1"])
        let warning = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Couldn’t open the agent' AND label CONTAINS %@",
            "We couldn't connect to the machine that sent this notification.")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 16))
        XCTAssertTrue(warning.waitForNonExistence(timeout: 6))
        XCTAssertFalse(app.buttons["agentMore"].exists)
        XCTAssertTrue(app.buttons["Settings"].firstMatch.isHittable)
    }

    func testNotificationWarningSurvivesClosingSettings() {
        launch(["HERDR_DEBUG_OPEN": "settings", "HERDR_DEBUG_SECOND_MACHINE": "1", "HERDR_DEBUG_ALERT": ""])
        let warning = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn’t open the agent'")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 16))
        app.buttons["Close"].tap()
        sleep(1)
        XCTAssertTrue(warning.exists)
    }

    func testNotificationWarningAboveMachineEditor() throws {
        launch(["HERDR_DEBUG_OPEN": "settings", "HERDR_DEBUG_SECOND_MACHINE": "1", "HERDR_DEBUG_ALERT": ""],
               args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.staticTexts["dev@my-box.local:22"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 3))
        let warnings = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn’t open the agent'"))
        XCTAssertTrue(warnings.firstMatch.waitForExistence(timeout: 16))
        shot("notification-warning")
        let warning = try XCTUnwrap(warnings.allElementsBoundByIndex.first(where: \.isHittable))
        XCTAssertTrue(app.frame.contains(warning.frame))
        XCTAssertGreaterThan(warning.frame.height, 300)
    }

    func testPortErrorAboveKeyboard() {
        launch(args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        app.buttons["Settings"].firstMatch.tap()
        app.buttons["Add machine"].tap()
        let port = app.textFields["22"]
        port.tap()
        port.typeText("99999")
        let error = app.staticTexts["Port: 1–65535"]
        XCTAssertTrue(error.waitForExistence(timeout: 3))
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        sleep(1)
        shot("port-error")
        XCTAssertTrue(app.frame.contains(error.frame))
        XCTAssertLessThanOrEqual(error.frame.maxY, keyboard.frame.minY)
        XCTAssertLessThanOrEqual(port.frame.maxY, keyboard.frame.minY)
        XCTAssertTrue(port.isHittable)
    }

    func testNotificationSetupStaysOpen() {
        launch()
        app.buttons["Settings"].firstMatch.tap()
        let retry = app.buttons["Retry notifier check"]
        XCTAssertTrue(retry.waitForExistence(timeout: 3))
        retry.tap()
        XCTAssertTrue(app.staticTexts["Check failed"].waitForExistence(timeout: 3))
        let setup = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set up on '")).firstMatch
        XCTAssertTrue(setup.waitForExistence(timeout: 3))
        setup.tap()
        let keyID = app.textFields["Key ID"]
        XCTAssertTrue(keyID.waitForExistence(timeout: 3))
        sleep(3)
        XCTAssertTrue(keyID.isHittable)
    }

    func testTablessTerminalOpensUnderItsSpace() {
        launch()
        app.swipeUp()
        func row(_ label: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        }
        let terminal = row("No tab")
        XCTAssertTrue(terminal.waitForExistence(timeout: 3))
        XCTAssertTrue(terminal.label.contains("t22"))
        XCTAssertLessThan(row("~/projects/webapp").frame.midY, terminal.frame.midY)
        XCTAssertLessThan(terminal.frame.midY, row("herdr-ios").frame.midY)
        let others = app.staticTexts["Other terminals"]
        XCTAssertLessThan(others.frame.midY, row("t20").frame.midY)
        shot("home-tabless")
        terminal.tap()
        XCTAssertTrue(app.buttons["Show keyboard"].waitForExistence(timeout: 5))
    }

    func testWorktreeOrderAndNavigation() {
        launch(["HERDR_DEBUG_WORKTREES": "1"])
        app.swipeUp()
        func space(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        }
        let main = space("~/projects/webapp")
        let charts = space("Charts")
        let heading = app.staticTexts["manual"]
        let guides = space("Guides")
        XCTAssertTrue(heading.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["manual"].exists)
        XCTAssertTrue(charts.label.contains("webapp"))
        XCTAssertTrue(charts.label.contains("feature/charts"))
        XCTAssertTrue(guides.label.contains("manual"))
        XCTAssertLessThanOrEqual(heading.frame.minX, main.frame.minX + 22 + 12)
        XCTAssertLessThan(main.frame.midY, charts.frame.midY)
        XCTAssertLessThan(charts.frame.midY, heading.frame.midY)
        XCTAssertLessThan(heading.frame.midY, guides.frame.midY)
        charts.tap()
        XCTAssertTrue(app.buttons["New agent in this space"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Charts"].exists)
    }

    func testNewAgentFolderFocus() {
        launch(["HERDR_DEBUG_OPEN": "new"])
        let sheet = app.scrollViews["newAgentSheet"]
        sheet.buttons["New space in a folder"].tap()
        let folder = sheet.textFields["~/projects/my-app"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.typeText("projects")
        XCTAssertEqual(folder.value as? String, "projects")
    }

    func testNewAgentProgramSelection() {
        launch(["HERDR_DEBUG_OPEN": "new"])
        let sheet = app.scrollViews["newAgentSheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 3))
        let claude = sheet.buttons["Claude Code"]
        let omp = sheet.buttons["omp"]
        XCTAssertTrue(claude.isSelected)
        XCTAssertFalse(omp.exists)
        sheet.buttons["More agents"].tap()
        XCTAssertTrue(omp.waitForExistence(timeout: 3))
        omp.tap()
        XCTAssertTrue(omp.isSelected)
        XCTAssertFalse(claude.isSelected)
    }

    func testNewAgentWorktreeOrderAndSelection() {
        launch(["HERDR_DEBUG_WORKTREES": "1", "HERDR_DEBUG_OPEN": "new"])
        let sheet = app.scrollViews["newAgentSheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 3))
        func space(_ name: String) -> XCUIElement {
            sheet.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        }
        let main = space("~/projects/webapp")
        let charts = space("Charts")
        let heading = sheet.staticTexts["manual"]
        let guides = space("Guides")
        XCTAssertTrue(heading.exists)
        XCTAssertFalse(sheet.buttons["manual"].exists)
        XCTAssertFalse(sheet.buttons.matching(NSPredicate(format: "label CONTAINS 'No tab'")).firstMatch.exists)
        XCTAssertTrue(charts.label.contains("webapp"))
        XCTAssertTrue(charts.label.contains("feature/charts"))
        XCTAssertTrue(guides.label.contains("manual"))
        XCTAssertLessThan(main.frame.midY, charts.frame.midY)
        XCTAssertLessThan(charts.frame.midY, heading.frame.midY)
        XCTAssertLessThan(heading.frame.midY, guides.frame.midY)
        main.tap()
        XCTAssertTrue(main.isSelected)
        XCTAssertFalse(charts.isSelected)
        charts.tap()
        XCTAssertTrue(charts.isSelected)
        XCTAssertFalse(main.isSelected)
    }

    func testAgentAndChildShowTerminalNumbers() {
        launch()
        for (title, number) in [("Global time slider", "t14"), ("Explore", "t21"), ("Check axes", "t27")] {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            XCTAssertTrue(row.isHittable)
            XCTAssertTrue(row.label.contains(number))
        }
    }

    func testTourLight() { prefix = "light-"; launch(args: ["-AppleInterfaceStyle", "Light"]); tour() }
    func testTourLargeText() {
        prefix = "xl-"
        launch(args: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        tour()
    }
}
