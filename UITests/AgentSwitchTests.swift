import XCTest

/// Switching an agent's page between Chat and the terminal, against demo data (HERDR_DEMO=1).
final class AgentSwitchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ open: String, _ extra: [String: String] = [:], page: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HERDR_DEMO"] = "1"
        app.launchEnvironment["HERDR_DEBUG_OPEN"] = open
        for (k, v) in extra { app.launchEnvironment[k] = v }
        app.launch()
        if page { XCTAssertTrue(app.buttons["agentMore"].waitForExistence(timeout: 20), "no agent page") }
        return app
    }

    private func composer(_ app: XCUIApplication) -> XCUIElement {
        // The tree also lists the composers of hidden chats.
        let all = app.descendants(matching: .any).matching(identifier: "composer")
        _ = all.firstMatch.waitForExistence(timeout: 10)
        return all.allElementsBoundByIndex.first(where: \.isHittable) ?? all.firstMatch
    }

    private func toTerminal(_ app: XCUIApplication) {
        app.buttons["Show terminal"].tap()
        XCTAssertTrue(app.buttons["Show chat"].waitForExistence(timeout: 3), "terminal not shown")
        sleep(1)
    }

    private func toChat(_ app: XCUIApplication) {
        app.buttons["Show chat"].tap()
        XCTAssertTrue(app.buttons["Show terminal"].waitForExistence(timeout: 3), "chat not shown")
        sleep(1)
    }

    private func shot(_ name: String) -> XCUIScreenshot {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        return s
    }

    /// Share of pixels that differ in the middle of the screen, between the bars and clear of the keyboard's space.
    private func difference(_ a: XCUIScreenshot, _ b: XCUIScreenshot, height: Double = 0.5) -> Double {
        func pixels(_ s: XCUIScreenshot) -> [UInt8] {
            let image = s.image.cgImage!
            let crop = image.cropping(to: CGRect(x: 0, y: image.height / 5, width: image.width, height: Int(Double(image.height) * height)))!
            var out = [UInt8](repeating: 0, count: 200 * 200)
            let ctx = CGContext(data: &out, width: 200, height: 200, bitsPerComponent: 8, bytesPerRow: 200,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 200, height: 200))
            return out
        }
        let (x, y) = (pixels(a), pixels(b))
        return Double(zip(x, y).filter { abs(Int($0) - Int($1)) > 24 }.count) / Double(x.count)
    }

    func testRoundTripKeepsDraftAndPlace() throws {
        let app = launch("t18")
        composer(app).tap()
        composer(app).typeText("half a reply")
        for _ in 0..<2 { app.swipeDown() }
        sleep(1)
        let before = shot("chat-before")
        toTerminal(app)
        _ = shot("terminal")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "keyboard stayed up")
        toChat(app)
        let after = shot("chat-after")
        XCTAssertEqual(composer(app).value as? String, "half a reply")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "keyboard came back by itself")
        XCTAssertFalse(app.staticTexts["Reading the conversation…"].exists)
        // The keyboard is up in the first shot only: compare what is above it.
        XCTAssertLessThan(difference(before, after, height: 0.28), 0.02, "the chat moved")
    }

    func testSwitchingWithKeyboardUpKeepsPlace() throws {
        let app = launch("t18")
        for _ in 0..<2 { app.swipeDown() }
        toTerminal(app)
        toChat(app)
        let before = shot("chat-before")
        composer(app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let typing = shot("chat-keyboard")
        XCTAssertGreaterThan(difference(before, typing), 0.02, "the keyboard should move the chat")
        toTerminal(app)
        toChat(app)
        let after = shot("chat-after")
        XCTAssertLessThan(difference(before, after), 0.02, "the chat moved")
    }

    func testTenQuickSwitches() throws {
        let app = launch("t18", ["HERDR_DEBUG_DRAFT": "keep me", "HERDR_DEBUG_ATTACH": "A"])
        for _ in 0..<10 { app.buttons["agentSwitch"].tap() }
        XCTAssertTrue(app.buttons["Show terminal"].waitForExistence(timeout: 3), "ten switches should end on Chat")
        XCTAssertEqual(composer(app).value as? String, "keep me")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "attachment").count, 1)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Yes, put it in the URL'")).count, 1)
    }

    func testTerminalKeepsZoomAndPlace() throws {
        let app = launch("t18")
        toTerminal(app)
        let middle = app.windows.firstMatch
        middle.pinch(withScale: 2.5, velocity: 2)
        sleep(1)
        let before = shot("terminal-zoomed")
        toChat(app)
        composer(app).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        toTerminal(app)
        let after = shot("terminal-back")
        XCTAssertLessThan(difference(before, after), 0.02, "the terminal moved")
    }

    func testAnswerInTwoTaps() throws {
        let app = launch("t15")
        XCTAssertTrue(app.staticTexts["Do you want to proceed?"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Read full question"].exists)
        app.buttons["Show terminal"].tap()
        app.buttons["quick-1"].tap()
        XCTAssertTrue(app.buttons["quick-1"].waitForNonExistence(timeout: 5))
        _ = shot("blocked-terminal")
    }

    /// The hidden chat's text box lies over the terminal's bar: taps there belong to the terminal.
    func testHiddenChatTakesNoTaps() throws {
        let app = launch("t18")
        toTerminal(app)
        app.buttons["Send prompt"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5), "the terminal's own box didn't open")
        app.typeText("to the terminal")
        toChat(app)
        XCTAssertEqual(composer(app).value as? String, "to the terminal")
        toTerminal(app)
        _ = shot("terminal-draft")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'to the terminal'")).firstMatch.exists, "the terminal's draft is gone")
    }

    func testTerminalTimeoutKeepsSharedDraft() {
        let app = launch("t18", ["HERDR_DEBUG_DRAFT": "timeout-send"])
        toTerminal(app)
        app.buttons["Send prompt"].tap()
        app.buttons["terminal-send"].tap()
        let warning = app.staticTexts["May have been sent"]
        XCTAssertTrue(warning.waitForExistence(timeout: 8))
        warning.tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'timeout-send'")).firstMatch.exists)
        toChat(app)
        XCTAssertEqual(composer(app).value as? String, "timeout-send")
    }

    func testShellHasNoSwitch() throws {
        let app = launch("t17")
        XCTAssertTrue(app.buttons["Show keyboard"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["agentSwitch"].exists)
    }

    func testChoiceIsPerAgentAndSurvivesRelaunch() throws {
        var app = launch("t14")
        toTerminal(app)
        app.terminate()
        app = launch("t14", ["HERDR_DEBUG_KEEP_VIEWS": "1"])
        XCTAssertTrue(app.buttons["Show chat"].waitForExistence(timeout: 5), "t14 forgot the terminal")
        app.terminate()
        app = launch("t18", ["HERDR_DEBUG_KEEP_VIEWS": "1"])
        XCTAssertTrue(app.buttons["Show terminal"].waitForExistence(timeout: 5), "t18 should open in Chat")
    }

    private func pane(_ app: XCUIApplication, _ n: Int) -> XCUIElement { app.buttons["pane\(n)"] }

    func testMovingBetweenPanes() throws {
        let app = launch("t14")
        XCTAssertEqual(pane(app, 1).label, "Global time slider for analytics dashboard, pane 1 of 3")
        XCTAssertTrue(pane(app, 1).isSelected)
        XCTAssertEqual(pane(app, 2).label, "Explore, pane 2 of 3")
        XCTAssertEqual(pane(app, 3).label, "bash, pane 3 of 3")
        XCTAssertTrue(tab(app, 1).isSelected, "no tab row")
        composer(app).tap()
        composer(app).typeText("for the lead")
        _ = shot("pane1")
        pane(app, 2).tap(); sleep(1)
        XCTAssertTrue(pane(app, 2).isSelected)
        let explore = app.textViews["Message Explore"]
        XCTAssertTrue(explore.isHittable)
        XCTAssertEqual(explore.value as? String ?? "", "")
        _ = shot("pane2")
        pane(app, 3).tap(); sleep(1)
        XCTAssertFalse(app.buttons["agentSwitch"].exists, "a shell has no chat")
        XCTAssertTrue(app.buttons["Show keyboard"].exists)
        _ = shot("pane3")
        pane(app, 1).tap(); sleep(1)
        XCTAssertEqual(composer(app).value as? String, "for the lead")
    }

    private func typeInTerminal(_ app: XCUIApplication) {
        app.buttons["Show keyboard"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
    }

    func testLeavingTheTerminalDropsItsKeyboard() throws {
        let app = launch("t14")
        toTerminal(app)
        typeInTerminal(app)
        toChat(app)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "typing still reaches the terminal behind Chat")
        toTerminal(app)
        typeInTerminal(app)
        pane(app, 2).tap(); sleep(1)
        XCTAssertFalse(app.keyboards.firstMatch.exists, "typing still reaches the pane that was left")
    }

    /// The alert moves the page without the strip: typing must not go on reaching the pane it left.
    func testAlertMovesInPlaceAndDropsTheKeyboard() throws {
        let app = launch("t14", ["HERDR_DEBUG_ALERT": "t14"])
        pane(app, 3).tap(); sleep(1)
        app.buttons["Show keyboard"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let alert = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Demo alert'")).firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "no alert")
        alert.tap(); sleep(2)
        XCTAssertTrue(pane(app, 1).isSelected, "the alert didn't move to its pane")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the hidden terminal still has the keyboard")
        app.buttons["BackButton"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["agentMore"].exists, "the alert opened a second page")
    }

    private func tab(_ app: XCUIApplication, _ n: Int) -> XCUIElement { app.buttons["tab\(n)"] }

    private func openSpace(_ app: XCUIApplication, _ name: String) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS 'tab'", name)).firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["agentMore"].waitForExistence(timeout: 5), "the space didn't open on a pane")
        sleep(1)
    }

    func testSpaceOpensThePaneLastLookedAt() throws {
        var app = launch("webapp")
        XCTAssertTrue(pane(app, 1).isSelected)
        pane(app, 2).tap(); sleep(1)
        toTerminal(app)
        _ = shot("space-explore-terminal")
        app.buttons["BackButton"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["agentMore"].exists, "Back didn't reach the list")
        openSpace(app, "webapp")
        XCTAssertTrue(pane(app, 2).isSelected, "the space forgot its pane")
        XCTAssertTrue(app.buttons["Show chat"].exists, "the pane opened in Chat, not in the terminal it was left in")
        app.terminate()
        app = launch("webapp", ["HERDR_DEBUG_KEEP_VIEWS": "1"])
        XCTAssertTrue(pane(app, 2).isSelected, "a relaunch forgot the pane")
    }

    func testMovingBetweenTabs() throws {
        let app = launch("t21")
        XCTAssertTrue(tab(app, 1).isSelected)
        composer(app).tap()
        composer(app).typeText("for explore")
        tab(app, 2).tap(); sleep(1)
        XCTAssertTrue(tab(app, 2).isSelected)
        XCTAssertFalse(pane(app, 1).exists, "a tab with one pane has no strip")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        _ = shot("tab2")
        tab(app, 1).tap(); sleep(1)
        XCTAssertTrue(pane(app, 2).isSelected, "the tab forgot its pane")
        XCTAssertEqual(composer(app).value as? String, "for explore")
        app.buttons["agentMore"].tap()
        _ = shot("more")
        app.buttons["New agent in this space"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "no new-agent sheet")
        app.buttons["Cancel"].tap(); sleep(1)
        app.buttons["BackButton"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["agentMore"].exists, "Back didn't reach the list")
    }

    /// An alert for another tab of the space moves the page instead of stacking a second one.
    func testAlertForAnotherTabMovesInPlace() throws {
        let app = launch("t14", ["HERDR_DEBUG_ALERT": "t16"])
        let alert = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Demo alert'")).firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "no alert")
        alert.tap(); sleep(2)
        XCTAssertTrue(tab(app, 2).isSelected, "the alert didn't move to its tab")
        app.buttons["BackButton"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["agentMore"].exists, "the alert opened a second page")
    }

    func testTabsAndSpacesWithoutATerminal() throws {
        var app = launch("dotfiles", ["HERDR_DEBUG_MOD_TABS": "1"])
        tab(app, 2).tap(); sleep(2)
        _ = shot("mod-tab-sheet")
        XCTAssertFalse(app.buttons["agentMore"].isHittable, "the mod tab opened nothing")
        app.terminate()
        app = launch("widgets", ["HERDR_DEBUG_MOD_TABS": "1"], page: false)
        XCTAssertTrue(app.buttons["New agent in this space"].waitForExistence(timeout: 20), "no space page")
        _ = shot("mod-space")
        app.buttons["BackButton"].firstMatch.tap(); sleep(1)
        let empty = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '~'")).firstMatch
        for _ in 0..<4 where !empty.isHittable { app.swipeUp() }
        empty.tap()
        XCTAssertTrue(app.staticTexts["No tabs"].waitForExistence(timeout: 5), "no page for a space without tabs")
    }

    func testSinglePaneHasNoStrip() throws {
        let app = launch("t18")
        XCTAssertFalse(pane(app, 1).exists)
        _ = shot("single")
    }
}
