import XCTest

final class ChatTitleTests: XCTestCase {
    private let long = "\u{30C1}\u{30E3}\u{30C3}\u{30C8}\u{753B}\u{9762}\u{306E}\u{30B9}\u{30E9}\u{30C3}\u{30B7}\u{30E5} commands and the list of every model"

    override func setUp() { continueAfterFailure = false }

    private func launch(_ open: String, title: String, _ extra: [String: String] = [:], args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["HERDR_DEMO": "1", "HERDR_DEBUG_OPEN": open, "HERDR_DEBUG_TITLE": title].merging(extra) { $1 }
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.buttons["agentMore"].waitForExistence(timeout: 20), "no agent page")
        return app
    }

    private func titleFrame(_ app: XCUIApplication) throws -> CGRect {
        var frames: [CGRect] = []
        func walk(_ e: XCUIElementSnapshot, inTitle: Bool) {
            let inTitle = inTitle || e.identifier == "agentPlace"
            if inTitle { frames.append(e.frame) }
            e.children.forEach { walk($0, inTitle: inTitle) }
        }
        walk(try app.navigationBars.firstMatch.snapshot(), inTitle: false)
        XCTAssertGreaterThan(frames.count, 2, "no title and subtitle in the bar")
        return frames.dropFirst().reduce(frames[0]) { $0.union($1) }
    }

    private func checkTitle(_ app: XCUIApplication, endsBefore id: String, _ step: String) throws {
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 20), "\(step): no \(id)")
        sleep(1)
        let title = try titleFrame(app), next = app.buttons[id].frame
        shot(app, step)
        XCTAssertLessThanOrEqual(title.maxX, next.minX, "\(step): the title runs under \(id)")
        XCTAssertGreaterThan(title.width, 80, "\(step): the title collapsed")
    }

    private func cancelBackSwipe(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.8)
        XCTAssertTrue(app.buttons["agentMore"].waitForExistence(timeout: 5), "the swipe left the page")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let s = app.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            let file = "title-\(Int(app.frame.width))-\(name).png"
            try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
        }
    }

    func testLateRingAndTerminal() throws {
        let app = launch("t18", title: long, ["HERDR_DEBUG_LATE_META": "4"])
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "late-ring")
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "cancelled-swipe")
        let beside = try titleFrame(app).width
        app.buttons["Show terminal"].tap()
        try checkTitle(app, endsBefore: "agentSwitch", "terminal")
        XCTAssertGreaterThan(try titleFrame(app).width, beside + 30, "the ring's space stayed empty in the terminal")
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "agentSwitch", "terminal-cancelled-swipe")
        app.buttons["Show chat"].tap()
        try checkTitle(app, endsBefore: "contextRing", "chat-again")
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "chat-again-cancelled-swipe")
    }

    func testChangingPane() throws {
        let app = launch("t14", title: long)
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "pane1")
        app.buttons["pane2"].tap()
        try checkTitle(app, endsBefore: "contextRing", "pane2")
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "pane2-cancelled-swipe")
        app.buttons["pane3"].tap(); sleep(1)
        app.buttons["pane1"].tap()
        try checkTitle(app, endsBefore: "contextRing", "pane1-again")
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "contextRing", "pane1-again-cancelled-swipe")
    }

    func testFreshSessionUsesTheRingsSpace() throws {
        let app = launch("t18", title: long, ["HERDR_DEBUG_FRESH": "1"])
        XCTAssertFalse(app.buttons["contextRing"].exists)
        let before = try titleFrame(app)
        cancelBackSwipe(app)
        try checkTitle(app, endsBefore: "agentSwitch", "fresh")
        XCTAssertEqual(try titleFrame(app).width, before.width, accuracy: 1)
    }

    func testTitleThatFitsWithoutTheRingIsWholeAgain() throws {
        let title = "Fix the slider now"
        var app = launch("t18", title: title, ["HERDR_DEBUG_FRESH": "1"])
        let whole = try titleFrame(app).width
        app.terminate()
        app = launch("t18", title: title)
        try checkTitle(app, endsBefore: "contextRing", "medium")
        XCTAssertLessThan(try titleFrame(app).width, whole - 1, "the title should not fit beside the ring")
        cancelBackSwipe(app)
        app.buttons["Show terminal"].tap()
        try checkTitle(app, endsBefore: "agentSwitch", "medium-terminal")
        XCTAssertEqual(try titleFrame(app).width, whole, accuracy: 1)
    }

    func testShortTitleStays() throws {
        let app = launch("t18", title: "Short")
        XCTAssertTrue(app.buttons["contextRing"].waitForExistence(timeout: 20))
        sleep(1)
        let before = try titleFrame(app)
        cancelBackSwipe(app); sleep(1)
        XCTAssertEqual(try titleFrame(app), before)
        shot(app, "short")
    }

    func testLooks() throws {
        for (name, appearance, size) in [("light", "light", "L"), ("dark", "dark", "L"), ("largest", "light", "AccessibilityXXXL")] {
            let app = launch("t18", title: long, args: ["-appearance", appearance, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"])
            cancelBackSwipe(app)
            try checkTitle(app, endsBefore: "contextRing", name)
            app.terminate()
        }
    }
}
