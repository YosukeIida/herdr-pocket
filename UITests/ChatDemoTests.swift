import UniformTypeIdentifiers
import XCTest

/// Chat against demo data (HERDR_DEMO=1): no box needed. Demo sends append
/// the prompt to the transcript, flip the agent to working, then answer.
final class ChatDemoTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchChat(_ address: String = "t18", draft: String? = nil, _ extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .photos)
        if let draft { app.launchEnvironment["HERDR_DEBUG_DRAFT"] = draft }
        for (k, v) in extra { app.launchEnvironment[k] = v }
        app.launchEnvironment["HERDR_DEMO"] = "1"
        app.launchEnvironment["HERDR_DEBUG_OPEN"] = address
        app.launch()
        return app
    }

    private func composer(_ app: XCUIApplication) -> XCUIElement {
        // A vertical-axis TextField shows up as a text field or a text view depending on the OS.
        app.descendants(matching: .any).matching(identifier: "composer").firstMatch
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// The composer's text, from a snapshot (re-resolving the field by label stalls once its value changes).
    private func composerValue(_ app: XCUIApplication) -> String? {
        guard let root = try? app.snapshot() else { return nil }
        func find(_ e: XCUIElementSnapshot) -> XCUIElementSnapshot? {
            if e.identifier == "composer" { return e }
            for c in e.children { if let f = find(c) { return f } }
            return nil
        }
        return find(root)?.value as? String
    }

    /// Chat text actually on screen (between the nav bar and the composer), from one snapshot.
    private func visibleChatTexts(_ app: XCUIApplication) -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        var all: [XCUIElementSnapshot] = []
        func walk(_ e: XCUIElementSnapshot) { all.append(e); e.children.forEach(walk) }
        walk(root)
        let top = all.first { $0.elementType == .navigationBar }?.frame.maxY ?? 0
        let bottom = all.first { $0.identifier == "composer" }?.frame.minY ?? root.frame.maxY
        let band = CGRect(x: root.frame.minX, y: top, width: root.frame.width, height: max(0, bottom - top))
        // Only the chat's own scroll view (the biggest), so a toast can't pass for chat text.
        guard let chat = all.filter({ $0.elementType == .scrollView }).max(by: { $0.frame.height * $0.frame.width < $1.frame.height * $1.frame.width })
        else { return [] }
        var texts: [XCUIElementSnapshot] = []
        func collect(_ e: XCUIElementSnapshot) { if e.elementType == .staticText { texts.append(e) }; e.children.forEach(collect) }
        collect(chat)
        return texts.filter { !$0.label.isEmpty && band.intersects($0.frame) }.map(\.label)
    }

    /// The bug: after tapping ↑ the chat went blank until scrolled. Sample the
    /// screen right after sending and through the reply; it must never be empty
    /// and the new prompt and reply must be on screen.
    func testSendKeepsChatVisible() throws {
        let prompt = "Please run the whole test suite again"
        let app = launchChat()
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no composer")
        field.tap()
        field.typeText(prompt)
        try sendAndWatch(app, prompt)
    }

    /// Same with no keyboard up (Send tapped with the field unfocused).
    func testSendWithoutKeyboardKeepsChatVisible() throws {
        let prompt = "Ship it when the tests are green"
        let app = launchChat(draft: prompt)
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        try sendAndWatch(app, prompt)
    }

    private func sendAndWatch(_ app: XCUIApplication, _ prompt: String) throws {
        sleep(1)
        XCTAssertFalse(chatLooksBlank(app.screenshot()), "chat blank before sending")
        // Chat opens at the latest turn, not the top of the history.
        let opened = visibleChatTexts(app)
        XCTAssertTrue(opened.contains("Yes, put it in the URL"), "chat didn't open at the bottom: \(opened)")
        shot(app, "before-send")
        app.buttons["Send"].tap()
        // Screenshots are cheap, so sample densely through prompt → working → reply (~6 s).
        let end = Date().addingTimeInterval(6)
        var i = 0
        while Date() < end {
            let s = XCUIScreen.main.screenshot()
            if chatLooksBlank(s) {
                let a = XCTAttachment(screenshot: s); a.name = "blank-\(i)"; a.lifetime = .keepAlways; add(a)
                XCTFail("chat went blank after send (sample \(i))")
                return
            }
            i += 1
            usleep(150_000)
        }
        XCTAssertGreaterThan(i, 10, "too few samples to trust")
        let reply = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'All 42 tests pass'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 10), "reply not shown")
        shot(app, "after-reply")
        let texts = visibleChatTexts(app)
        XCTAssertTrue(texts.contains(prompt), "sent prompt not on screen: \(texts)")
        XCTAssertTrue(texts.contains { $0.contains("All 42 tests pass") }, "reply not on screen (not scrolled to bottom): \(texts)")
    }

    private func screen(_ name: String) {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    private func tap(_ app: XCUIApplication, _ id: String) {
        let e = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(e.waitForExistence(timeout: 10), "no \(id)")
        e.tap()
        sleep(1)
    }

    private func dismiss(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.6)).tap()
        sleep(1)
    }

    private func assertChoices(_ app: XCUIApplication, enabled: Bool) {
        func check(_ ids: [String]) {
            for id in ids {
                let row = app.buttons[id]
                XCTAssertTrue(row.waitForExistence(timeout: 5), "no \(id) in the model sheet")
                XCTAssertEqual(row.isEnabled, enabled, "\(id) enabled: \(row.isEnabled)")
            }
        }
        check(["model-claude-opus-5-6", "model-claude-fable-5-2", "model-claude-sonnet-5-6", "model-claude-haiku-5-5"])
        tap(app, "link-Effort")
        check(["effort-low", "effort-medium", "effort-high", "effort-xhigh", "effort-max"])
        XCTAssertTrue(app.buttons["effort-medium"].isSelected, "the current effort is not checked")
        screen("Model-Effort")
        app.navigationBars["Effort"].buttons.firstMatch.tap(); sleep(1)
        tap(app, "link-More models")
        check(["model-claude-opus-5-5", "model-claude-sonnet-5-5"])
        app.navigationBars["More models"].buttons.firstMatch.tap(); sleep(1)
    }

    /// Cells that wrap make their row taller; they don't run into the row below or the next column.
    func testLongTableCellsDoNotOverlap() throws {
        let cells = ["Item", "Now", "Advice", "S1"] + ["A", "B", "C", "D", "E"].map { $0 + String(repeating: " holds for every shape and type", count: 6) }
        let rows = stride(from: 0, to: 9, by: 3).map { "| " + cells[$0..<$0 + 3].joined(separator: " | ") + " |" }
        let app = launchChat("t18", draft: nil, ["HERDR_DEBUG_REPLY": ([rows[0], "|---|---|---|"] + rows[1...]).joined(separator: "\n")])
        func cell(_ text: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch }
        XCTAssertTrue(cell(cells[8]).waitForExistence(timeout: 20), "no table")
        sleep(1)
        screen("Chat-LongTable")
        let frames = cells.map { cell($0).frame }
        for (i, a) in frames.enumerated() {
            XCTAssertGreaterThan(a.height, 0, cells[i])
            for (j, b) in frames.enumerated() where j > i { XCTAssertFalse(a.intersects(b), "\(cells[i].prefix(2)) \(a) over \(cells[j].prefix(2)) \(b)") }
        }
    }

    func testMockChatAndModel() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        let failedFold = app.buttons.matching(NSPredicate(format: "identifier == 'fold' AND label CONTAINS 'failed'")).firstMatch
        XCTAssertTrue(failedFold.exists, "no fold row with a failure")
        for _ in 0..<20 where failedFold.frame.minY < app.frame.height * 0.3 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.55)))
        }
        sleep(1)
        screen("Chat")
        failedFold.tap(); sleep(1)
        screen("Chat-FoldOpen")
        failedFold.tap(); sleep(1)
        tap(app, "contextRing")
        XCTAssertTrue(app.staticTexts["260,410 of 500,000 tokens"].waitForExistence(timeout: 5), "no token counts")
        screen("Chat-Context")
        dismiss(app)
        composer(app).tap()
        tap(app, "modelChip")
        screen("Chat-ModelMenu")
        assertChoices(app, enabled: true)
        app.buttons["model-claude-sonnet-5-6"].tap(); sleep(1)
        XCTAssertTrue(app.staticTexts["/model sonnet"].waitForExistence(timeout: 5), "no /model command in the chat")
        screen("Chat-Switched")
    }

    func testMockMenusAndTerminal() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        tap(app, "agentMore")
        screen("Chat-More")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Copy folder path'")).firstMatch.tap(); sleep(1)
        screen("Chat-Copied")
        sleep(5)
        tap(app, "agentMore")
        app.buttons["Files"].tap(); sleep(2)
        screen("Files")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        tap(app, "agentMore")
        app.buttons["Changes"].tap(); sleep(2)
        screen("Changes")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        app.buttons["Show terminal"].tap(); sleep(3)
        screen("Terminal")
        tap(app, "agentMore")
        screen("Terminal-Menu")
        dismiss(app)
        app.buttons["Show chat"].tap(); sleep(2)
        app.buttons["Add photos and files"].tap()
        answerPhotos("Allow Full Access")
        sleep(2)
        screen("Chat-Attach")
    }

    func testMockTyping() throws {
        let app = launchChat()
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no composer")
        field.tap()
        field.typeText("Yes, put it in the URL")
        screen("Chat-Typing")
        app.buttons["Send"].tap()
        screen("Chat-SendingText")
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5), "not working")
        sleep(1)
        screen("Chat-Working")
    }

    func testMockImagesSent() throws {
        let app = launchChat(draft: "The chart overlaps here, see the photos", ["HERDR_DEBUG_ATTACH": "A,B"])
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "attachment").element(boundBy: 1).waitForExistence(timeout: 20), "no attachments")
        sleep(1)
        screen("Chat-Attached")
        app.buttons["Send"].tap()
        usleep(1_200_000)
        screen("Chat-Sending")
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "not working after the upload")
        sleep(2)
        screen("Chat-WorkingImages")
    }

    func testMockUploadFailed() throws {
        let app = launchChat(draft: "The chart overlaps here, see the photos", ["HERDR_DEBUG_ATTACH": "A,B", "HERDR_DEBUG_UPLOAD_FAIL": "1"])
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(1)
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Not sent"].waitForExistence(timeout: 10), "no upload failure toast")
        XCTAssertEqual(composerValue(app), "The chart overlaps here, see the photos", "draft not kept after the failed upload")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "attachment").count, 2, "images not kept after the failed upload")
        screen("Chat-UploadFailed")
    }

    func testMockWorking() throws {
        let app = launchChat("t14")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        composer(app).tap()
        tap(app, "modelChip")
        screen("Chat-ModelMenuBusy")
        assertChoices(app, enabled: true)
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        tap(app, "contextRing")
        if !app.staticTexts["281,200 of 500,000 tokens"].waitForExistence(timeout: 3) { tap(app, "contextRing") }
        XCTAssertTrue(app.staticTexts["281,200 of 500,000 tokens"].waitForExistence(timeout: 5), "no token counts while working")
        screen("Chat-ContextBusy")
        dismiss(app)
        tap(app, "agentMore")
        screen("Chat-MoreBusy")
        dismiss(app)
    }

    func testChangedQuestionAndQuickReplies() {
        let app = launchChat("t15", draft: "Check this", ["HERDR_DEBUG_CHANGE_QUESTION": "1"])
        let first = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'npm run lint'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Read full question"].exists)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'No, and tell Claude'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Question changed. Not sent."].waitForExistence(timeout: 5))
        XCTAssertFalse(first.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'npm run test -- --runInBand'")).firstMatch.exists)
        XCTAssertEqual(composerValue(app), "Check this")
        XCTAssertTrue(app.buttons["Read full question"].waitForExistence(timeout: 3))
        screen("ChangedQuestion")
        app.buttons["Read full question"].tap()
        XCTAssertTrue(app.navigationBars["Full question"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Bash command' AND label CONTAINS 'npm run test'")).firstMatch.exists)
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Show terminal"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let no = app.buttons["quick-3"]
        XCTAssertTrue(no.waitForExistence(timeout: 10))
        XCTAssertTrue(no.label.contains("No, and tell Claude"))
        XCTAssertEqual(app.buttons["quick-1"].label, "1. Yes")
        screen("QuickReplies")
        app.buttons["quick-1"].tap()
        XCTAssertTrue(no.waitForNonExistence(timeout: 5))
    }

    func testBlockedTextFieldKeepsDraft() {
        let app = launchChat("t15", draft: "medium", ["HERDR_DEBUG_QUESTION": """
        Ask · Size

        Which size?
          1. Small
          2. Large
        ❯ 3. Type something else

        ↑/↓ to navigate · enter to submit · ctrl+g to edit in nano · esc to cancel
        """])
        XCTAssertTrue(app.staticTexts["Which size?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Open Terminal to answer this question."].exists)
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Not sent"].waitForExistence(timeout: 5))
        XCTAssertEqual(composerValue(app), "medium")
    }

    func testClippedPlanShowsVisibleSteps() {
        let app = launchChat("t15", draft: nil, ["HERDR_DEBUG_QUESTION": """
        Ready to code?
        Here is Claude's plan:
        ╌╌╌╌╌╌╌╌
        1. Check alpha.txt
        2. Update beta.txt
        ↓
        ────────
        Would you like to proceed?
        ❯ 1. Yes, manually approve edits
          2. Tell Claude what to change
        """])
        XCTAssertTrue(app.buttons["Read visible lines"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1. Check alpha.txt'")).firstMatch.isHittable)
        app.buttons["Read visible lines"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Update beta.txt' AND label CONTAINS 'Would you like to proceed?'")).firstMatch.waitForExistence(timeout: 5))
    }

    func testOffscreenQuestionAndQuickReplies() {
        let app = launchChat("t15", draft: nil, ["HERDR_DEBUG_QUESTION": """
        touch row-150.tmp
        ╌╌╌╌╌╌╌╌

        Do you want to proceed?
        ❯ 1. Yes
          2. No
        ↑ 45 more lines
        tab to amend · esc to cancel
        """])
        let notice = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Part of this prompt is off screen'"))
        XCTAssertTrue(notice.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Read visible lines"].exists)
        app.buttons["Show terminal"].tap()
        XCTAssertTrue(app.buttons["quick-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(notice.allElementsBoundByIndex.contains(where: \.isHittable))
    }

    func testAccessibleQuestionOptions() {
        let app = XCUIApplication()
        app.launchEnvironment["HERDR_DEMO"] = "1"
        app.launchEnvironment["HERDR_DEBUG_OPEN"] = "t15"
        app.launchEnvironment["HERDR_DEBUG_QUESTION"] = """
        Bash command
        Create alpha.txt and list the directory

        ╌╌╌╌╌╌╌╌
         touch alpha.txt && rtk ls -la
        ╌╌╌╌╌╌╌╌

        Do you want to proceed?
        ❯ 1. Yes
          2. Yes, and always allow access to /tmp/project from this project
          3. Yes, and switch to auto mode · auto mode handles these prompts for you
          4. No
        """
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let option = app.buttons.matching(NSPredicate(format: "label CONTAINS 'switch to auto mode'")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["touch alpha.txt && rtk ls -la"].isHittable)
        shot(app, "Largest")
        XCTAssertGreaterThan(option.frame.height, 200)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.77))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        XCTAssertTrue(option.isHittable)
        shot(app, "Scrolled")
    }

    func testMockBlocked() throws {
        let app = launchChat("t15")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(3)
        screen("Chat-Blocked")
    }

    private func picture(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 600, height: 400)).image { color.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 600, height: 400)) }
    }

    private var png: [String: Any] { [UTType.png.identifier: picture(.systemTeal).pngData()!] }
    private var heic: [String: Any] { [UTType.heic.identifier: picture(.systemOrange).heicData()!] }
    private func text(_ s: String) -> [String: Any] { [UTType.utf8PlainText.identifier: s] }

    private func launchWithClipboard(_ items: [[String: Any]], _ address: String = "t18") -> XCUIApplication {
        UIPasteboard.general.setItems(items)
        let app = launchChat(address)
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        composer(app).tap()
        sleep(1)
        return app
    }

    private func pasteItem(_ app: XCUIApplication) -> XCUIElement {
        composer(app).press(forDuration: 1.2)
        return app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Paste' AND (elementType == %d OR elementType == %d)",
                                                                    XCUIElement.ElementType.menuItem.rawValue, XCUIElement.ElementType.button.rawValue)).firstMatch
    }

    private func pasteFromMenu(_ app: XCUIApplication) {
        let paste = pasteItem(app)
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "no Paste in the menu")
        paste.tap()
        sleep(1)
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists, "asked for permission to paste")
    }

    private func assertComposer(_ app: XCUIApplication, images: Int, text: String) {
        let attachments = app.descendants(matching: .any).matching(identifier: "attachment")
        if images > 0 { XCTAssertTrue(attachments.element(boundBy: images - 1).waitForExistence(timeout: 5), "images not attached") }
        XCTAssertEqual(attachments.count, images)
        XCTAssertEqual(composerValue(app) ?? "", text)
    }

    func testPastePNGAndHEIC() throws {
        let app = launchWithClipboard([png, heic])
        pasteFromMenu(app)
        assertComposer(app, images: 2, text: "")
        screen("Paste-Images")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "pasted images not sent")
    }

    func testPasteHEICAlone() throws {
        let app = launchWithClipboard([heic])
        pasteFromMenu(app)
        assertComposer(app, images: 1, text: "")
    }

    func testPasteWithCommandV() throws {
        let app = launchWithClipboard([png])
        // The simulator drops the first hardware key while it puts the on-screen keyboard away.
        app.typeKey(.leftArrow, modifierFlags: [])
        sleep(1)
        app.typeKey("v", modifierFlags: .command)
        assertComposer(app, images: 1, text: "")
    }

    func testPasteText() throws {
        let app = launchWithClipboard([text("https://example.com/a")])
        pasteFromMenu(app)
        assertComposer(app, images: 0, text: "https://example.com/a")
    }

    func testPasteImageDropsItsURL() throws {
        let app = launchWithClipboard([png.merging(text("https://example.com/a.png")) { $1 }])
        pasteFromMenu(app)
        assertComposer(app, images: 1, text: "")
    }

    func testPasteImageKeepsItsWords() throws {
        let app = launchWithClipboard([png.merging(text("see https://example.com")) { $1 }])
        pasteFromMenu(app)
        assertComposer(app, images: 1, text: "see https://example.com")
        screen("Paste-ImageAndWords")
    }

    func testPasteAndSendWhileWorking() throws {
        let app = launchWithClipboard([png.merging(text("words")) { $1 }], "t14")
        pasteFromMenu(app)
        assertComposer(app, images: 1, text: "words")
        XCTAssertTrue(app.buttons["Add photos and files"].isEnabled, "no attaching while working")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "not sent while working")
        assertComposer(app, images: 0, text: "")
    }

    func testSwitchModelWhileWorking() throws {
        let app = launchChat("t14")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        composer(app).tap()
        tap(app, "modelChip")
        app.buttons["model-claude-sonnet-5-6"].tap()
        XCTAssertTrue(app.staticTexts["/model sonnet"].waitForExistence(timeout: 10), "no /model command in the chat")
    }

    func testComposerOpensOnFocusAndClosesAfter() throws {
        let app = launchChat()
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20), "no composer")
        sleep(2)
        let chip = app.descendants(matching: .any).matching(identifier: "modelChip").firstMatch
        XCTAssertFalse(chip.exists, "model shown before the box is focused")
        XCTAssertEqual(app.buttons["Add photos and files"].frame.midY, app.buttons["Send"].frame.midY, accuracy: 1)
        XCTAssertEqual(field.frame.midY, app.buttons["Send"].frame.midY, accuracy: 2)
        screen("Composer-Compact")
        field.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "no model after focusing the box")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "focus lost while the box opened")
        sleep(1)
        screen("Composer-Focused")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(chip.waitForNonExistence(timeout: 5), "box still open without the keyboard")
    }

    private func answerPhotos(_ choice: String) {
        let button = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.buttons[choice].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "photo access not asked")
        button.tap()
    }

    func testAddWithoutPhotoAccess() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        app.buttons["Add photos and files"].tap()
        answerPhotos("Don\u{2019}t Allow")
        XCTAssertTrue(app.buttons["All photos"].waitForExistence(timeout: 5) && app.buttons["Files"].exists, "no pickers")
        XCTAssertFalse(app.buttons["Recent photo 1"].waitForExistence(timeout: 2), "photos shown without access")
        screen("Add-NoAccess")
        app.buttons["All photos"].tap()
        XCTAssertTrue(app.images.matching(NSPredicate(format: "label CONTAINS 'Photo'")).firstMatch.waitForExistence(timeout: 15), "picker needs access")
    }

    func testAddRecentPhotos() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        app.buttons["Add photos and files"].tap()
        answerPhotos("Allow Full Access")
        let first = app.buttons["Recent photo 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), "no recent photos")
        XCTAssertTrue(app.buttons["All photos"].exists && app.buttons["Files"].exists, "no pickers")
        sleep(1)
        screen("Add")
        first.tap()
        app.buttons["Recent photo 2"].tap()
        XCTAssertTrue(first.isSelected, "photo not checked")
        XCTAssertTrue(app.buttons["Add 2 photos"].waitForExistence(timeout: 5), "no Add button")
        screen("Add-Picked")
        app.buttons["Recent photo 2"].tap()
        app.buttons["Add 1 photo"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "attachment").firstMatch.waitForExistence(timeout: 20), "photo not added")
        assertComposer(app, images: 1, text: "")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "photo not sent")
    }

    func testAddFromTheSystemPickers() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        app.buttons["Add photos and files"].tap()
        answerPhotos("Allow Full Access")
        app.buttons["Files"].tap()
        sleep(3)
        screen("Add-Files")
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["All photos"].tap()
        sleep(3)
        screen("Add-Photos")
        app.images.matching(NSPredicate(format: "label CONTAINS 'Photo'")).firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label IN {'Add', 'Done'}")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "attachment").firstMatch.waitForExistence(timeout: 20), "photo not added")
        XCTAssertTrue(app.navigationBars["Add to message"].waitForNonExistence(timeout: 5), "sheet still open")
    }

    func testFilesUpTo20MB() throws {
        var app = launchChat("t18", draft: "Read this", ["HERDR_DEBUG_FILE": "20000000"])
        XCTAssertTrue(app.staticTexts["Report 2026.pdf"].waitForExistence(timeout: 20), "file not added")
        sleep(1)
        screen("Chat-File")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "file not sent")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '-Report-2026.pdf'")).firstMatch.waitForExistence(timeout: 5), "no file name in the message")
        app.terminate()
        app = launchChat("t18", draft: "Read this", ["HERDR_DEBUG_FILE": "20000001"])
        XCTAssertTrue(app.staticTexts["Report 2026.pdf not added"].waitForExistence(timeout: 20), "no toast for a file that is too large")
        screen("Chat-FileTooLarge")
        assertComposer(app, images: 0, text: "Read this")
    }

    func testUltracodeSwitch() throws {
        let app = launchChat()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        composer(app).tap()
        tap(app, "modelChip")
        let ultracode = app.switches["ultracode"].firstMatch
        XCTAssertTrue(ultracode.waitForExistence(timeout: 5), "no Ultracode switch")
        func flip(to value: String) {
            ultracode.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            wait(for: [expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: ultracode)], timeout: 10)
        }
        if ultracode.value as? String == "1" { flip(to: "0") }
        flip(to: "1")
        screen("Model-Ultracode")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        XCTAssertTrue(app.staticTexts["/effort ultracode on"].waitForExistence(timeout: 5), "command not sent")
        app.terminate()
        app.launch()
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        composer(app).tap()
        tap(app, "modelChip")
        XCTAssertEqual(ultracode.value as? String, "1", "forgotten after a relaunch")
        flip(to: "0")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        XCTAssertTrue(app.staticTexts["/effort ultracode off"].waitForExistence(timeout: 5), "command not sent")
    }

    func testChangesPill() throws {
        var app = launchChat()
        let pill = app.descendants(matching: .any).matching(identifier: "changesPill").firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 20), "no Changes pill")
        XCTAssertEqual(pill.label, "Changes, 102 lines added, 13 removed")
        sleep(1)
        XCTAssertLessThan(pill.frame.maxY, composer(app).frame.minY, "pill under the message box")
        screen("Chat-Changes")
        pill.tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Changes'")).firstMatch.waitForExistence(timeout: 5), "Changes not opened")
        app.terminate()
        app = launchChat("t14")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "changesPill").firstMatch.exists, "pill shown while working")
        app.terminate()
        app = launchChat("t18", draft: nil, ["HERDR_DEBUG_FRESH": "1"])
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "changesPill").firstMatch.exists, "pill shown without changes")
    }

    func testFreshSessionOffersModels() throws {
        let app = launchChat("t18", draft: nil, ["HERDR_DEBUG_FRESH": "1"])
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        composer(app).tap()
        let chip = app.descendants(matching: .any).matching(identifier: "modelChip").firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 5), "no model chip before the first message")
        wait(for: [expectation(for: NSPredicate(format: "label == 'Model Opus 5.6, effort Medium'"), evaluatedWith: chip)], timeout: 10)
        screen("Fresh-Focused")
        tap(app, "modelChip")
        assertChoices(app, enabled: true)
        screen("Fresh-ModelMenu")
        app.buttons["model-claude-fable-5-2"].tap()
        XCTAssertTrue(app.staticTexts["Model set to Fable 5.2"].waitForExistence(timeout: 10), "Fable not sent")
    }

    func testSendWithCodexConfirmationOpen() {
        checkOpenCodexConfirmation("Send")
    }

    func testPermissionsWithCodexConfirmationOpen() {
        checkOpenCodexConfirmation("Change permissions")
    }

    private func checkOpenCodexConfirmation(_ button: String) {
        let draft = "Check the failing test"
        let app = launchChat("t16", draft: draft, ["HERDR_DEBUG_CODEX_CONFIRM": "1"])
        XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 20))
        app.buttons[button].tap()
        XCTAssertTrue(app.navigationBars["Enable full access?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["pick1"].label.contains("Yes, continue anyway"))
        XCTAssertTrue(app.buttons["pick2"].label.contains("Cancel"))
        app.buttons["pick2"].tap()
        XCTAssertTrue(app.buttons["pick3"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["pick3"].isSelected)
        XCTAssertTrue(app.buttons["pick2"].isSelected)
        app.buttons["Close"].firstMatch.tap()
        let send = app.buttons["Send"]
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: send)], timeout: 10)
        XCTAssertEqual(composerValue(app), draft)
        XCTAssertFalse(app.staticTexts[draft].exists)
        send.tap()
        XCTAssertTrue(app.staticTexts[draft].waitForExistence(timeout: 10))
    }

    func testCodexListsComeUpInASheet() throws {
        let app = launchChat("t16")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        composer(app).tap()
        tap(app, "modelChip")
        XCTAssertTrue(app.staticTexts["Select Model and Effort"].waitForExistence(timeout: 10), "no model list")
        sleep(1)
        XCTAssertTrue(app.buttons["pick2"].isSelected)
        XCTAssertFalse(app.buttons["pick2"].label.contains("(current)"))
        screen("Codex-Models")
        app.buttons["pick1"].tap()
        XCTAssertTrue(app.staticTexts["Select Reasoning Level"].waitForExistence(timeout: 10), "no reasoning levels")
        XCTAssertTrue(app.buttons["pick2"].isSelected)
        screen("Codex-Reasoning")
        app.buttons["pick2"].tap()
        XCTAssertTrue(app.staticTexts["Set in Codex"].waitForExistence(timeout: 10), "not confirmed")
        let permissions = app.buttons["Change permissions"]
        let full = app.buttons["pick3"]
        let warning = app.staticTexts.matching(NSPredicate(format: "label == %@",
            "Codex can edit any file on your computer and run commands with network access, without your approval. This significantly increases the risk of data loss, leaks, or unexpected behavior. It applies to this session only.")).firstMatch
        func openPermissions() {
            wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: permissions)], timeout: 10)
            permissions.tap()
            XCTAssertTrue(app.buttons["pick4"].waitForExistence(timeout: 10), "no permissions list")
            XCTAssertTrue(full.label.contains("Full Access"))
        }
        func showWarning() {
            XCTAssertTrue(app.buttons["pick2"].isSelected)
            XCTAssertFalse(full.isSelected)
            full.tap()
            XCTAssertTrue(warning.waitForExistence(timeout: 10))
            XCTAssertTrue(app.navigationBars["Enable full access?"].exists)
            XCTAssertTrue(app.buttons["pick1"].label.contains("Yes, continue anyway"))
            XCTAssertTrue(app.buttons["pick2"].label.contains("Cancel"))
        }
        openPermissions()
        screen("Codex-Permissions")
        showWarning()
        screen("Codex-FullAccess")
        app.buttons["pick2"].tap()
        XCTAssertTrue(full.waitForExistence(timeout: 10))
        showWarning()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        openPermissions()
        showWarning()
        app.buttons["pick1"].tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 10))
        openPermissions()
        XCTAssertTrue(full.isSelected)
        XCTAssertFalse(app.buttons["pick2"].isSelected)
        screen("Codex-FullAccess-Selected")
    }

    func testComposerGrowsToSixLines() throws {
        let app = launchWithClipboard([text("X")])
        let field = composer(app)
        let one = field.frame.height
        field.typeText("1\n2\n3")
        XCTAssertEqual(field.frame.height, one * 3, accuracy: 3)
        field.typeText("\n4\n5\n6\n7\n8")
        XCTAssertEqual(field.frame.height, one * 6, accuracy: 6)
        screen("Composer-SixLines")
    }

    func testCaretStaysWhereItWasPut() throws {
        let app = launchWithClipboard([text("X")])
        app.typeText("abc")
        composer(app).coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.5)).tap()
        sleep(4)
        app.typeText("Z")
        assertComposer(app, images: 0, text: "Zabc")
        XCTAssertEqual(composer(app).label, "Message nvim")
        screen("Composer-OneLine")
    }

    private func assertAboveComposer(_ element: XCUIElement, in app: XCUIApplication) {
        let box = app.otherElements["composer-box"]
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(element.frame.minY, app.navigationBars.firstMatch.frame.maxY)
        XCTAssertLessThanOrEqual(element.frame.maxY, box.frame.minY)
    }

    func testPickSlashCommand() {
        let app = launchChat()
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("/")
        let list = app.scrollViews["command-list"]
        assertAboveComposer(list, in: app)
        screen("Commands-All")
        list.swipeUp()
        let last = app.buttons["command-review"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        XCTAssertTrue(last.isHittable)
        app.typeText("ar")
        let prefix = app.buttons["command-architecture-deliberation"]
        let substring = app.buttons["command-clear"]
        XCTAssertTrue(prefix.waitForExistence(timeout: 5))
        XCTAssertTrue(substring.waitForExistence(timeout: 5))
        assertAboveComposer(list, in: app)
        XCTAssertLessThan(prefix.frame.minY, substring.frame.minY)
        screen("Commands-Filtered")
        prefix.tap()
        XCTAssertTrue(prefix.waitForNonExistence(timeout: 5))
        XCTAssertFalse(substring.exists)
        XCTAssertEqual(composerValue(app), "/architecture-deliberation ")
        XCTAssertFalse(visibleChatTexts(app).contains { $0.contains("/architecture-deliberation") })
        screen("Commands-Picked")
        app.typeText("x")
        XCTAssertEqual(composerValue(app), "/architecture-deliberation x")
    }

    func testAntigravityChatSendsAndPicksCommandAndSkill() {
        let app = launchChat("t26", ["HERDR_DEBUG_AGY": "1"])
        composer(app).tap()
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "modelChip").firstMatch.label, "Model gemini-4-neon, effort Xhigh")
        checkChat(app, "Antigravity", [("compact", "/compact"), ("style-guide", "/style-guide")])
    }

    func testOpencodeChatSendsAndPicksCommandAndSkill() {
        let app = launchChat("t25", ["HERDR_DEBUG_OPENCODE": "1"])
        checkChat(app, "OpenCode", [("check", "/check "), ("new", "/new"), ("style-guide", "$style-guide")])
    }

    private func checkChat(_ app: XCUIApplication, _ agent: String, _ picks: [(String, String)]) {
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        screen("\(agent)-Chat")
        field.tap()
        field.typeText("Run the checks")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Run the checks"].waitForExistence(timeout: 5))
        for (name, text) in picks {
            field.tap()
            field.typeText("/")
            let item = app.buttons["command-\(name)"]
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Change permissions"].exists)
            XCTAssertFalse(app.buttons["Switch permission mode"].exists)
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Model '")).firstMatch.exists)
            if name == picks.first?.0 { screen("\(agent)-Commands") }
            item.tap()
            XCTAssertTrue(item.waitForNonExistence(timeout: 5))
            XCTAssertEqual(composerValue(app), text)
            screen("\(agent)-\(name)")
            app.buttons["Send"].tap()
            XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
        }
    }

    func testOmpChatSendsAndPicksSkill() {
        let app = launchChat("t24", ["HERDR_DEBUG_OMP": "1"])
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        screen("Omp-Chat")
        field.tap()
        field.typeText("Run the checks")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Run the checks"].waitForExistence(timeout: 5))
        field.tap()
        field.typeText("/")
        let skill = app.buttons["command-skill:style-guide"]
        XCTAssertTrue(skill.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["command-new"].exists)
        screen("Omp-Commands")
        XCTAssertFalse(app.buttons["Change permissions"].exists)
        XCTAssertFalse(app.buttons["Switch permission mode"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Model '")).firstMatch.exists)
        skill.tap()
        XCTAssertTrue(skill.waitForNonExistence(timeout: 5))
        XCTAssertEqual(composerValue(app), "/skill:style-guide ")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["/skill:style-guide"].waitForExistence(timeout: 5))
    }

    func testOmpInNewAgentSheet() {
        let app = launchChat("new", ["HERDR_DEBUG_OMP": "1"])
        let more = app.buttons["More agents"]
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        more.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        screen("Omp-NewAgent")
    }

    func testPickCodexSkill() {
        let app = launchChat("t16")
        let field = composer(app)
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("/st")
        let skill = app.buttons["command-style-guide"]
        XCTAssertTrue(skill.waitForExistence(timeout: 5))
        XCTAssertTrue(skill.label.contains("$style-guide"))
        screen("Commands-Codex")
        skill.tap()
        XCTAssertTrue(skill.waitForNonExistence(timeout: 5))
        XCTAssertEqual(composerValue(app), "$style-guide ")
        screen("Commands-CodexPicked")
    }

    func testCommandStatusRows() {
        for (state, message) in [("reading", "Reading commands…"), ("failed", "Couldn’t read commands. You can still type a command.")] {
            let app = launchChat("t18", ["HERDR_DEBUG_COMMANDS": state])
            let field = composer(app)
            XCTAssertTrue(field.waitForExistence(timeout: 20))
            field.tap()
            field.typeText("/")
            assertAboveComposer(app.staticTexts[message], in: app)
            screen("Commands-\(state)")
            app.terminate()
        }
    }

    func testUnknownModeWithoutFooter() {
        let app = launchChat("t18", draft: "Hello", ["HERDR_DEBUG_MODE_READS": "0"])
        let button = app.buttons["Switch permission mode"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        XCTAssertEqual(button.value as? String, "Unknown")
        XCTAssertTrue(button.isHittable)
        screen("Mode-Unknown")
    }

    func testModeSurvivesMissingFooters() {
        let app = launchChat("t18", draft: "Hello", ["HERDR_DEBUG_MODE_READS": "1"])
        let button = app.buttons["Switch permission mode"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        wait(for: [expectation(for: NSPredicate(format: "value == 'Accept edits'"), evaluatedWith: button)], timeout: 10)
        sleep(7)
        XCTAssertEqual(button.value as? String, "Accept edits")
        screen("Mode-LastKnown")
    }

    private func openModes(_ app: XCUIApplication, showing title: String) {
        let button = app.buttons["Switch permission mode"]
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        if !button.exists { composer(app).tap() }
        XCTAssertTrue(button.waitForExistence(timeout: 20), "no mode button")
        wait(for: [expectation(for: NSPredicate(format: "value == %@ AND isEnabled == true", title), evaluatedWith: button)], timeout: 10)
        button.tap()
        XCTAssertTrue(app.buttons["mode-\(title)"].waitForExistence(timeout: 5), "no \(title) row")
        XCTAssertTrue(app.buttons["mode-\(title)"].isSelected, "\(title) not checked")
    }

    func testModeChangeStopsAtPlanApproval() {
        let app = launchChat("t18", draft: nil, ["HERDR_DEBUG_QUESTION": """
        Would you like to proceed?
        ❯ 1. Yes, and use auto mode
          2. Yes, manually approve edits
          3. Tell Claude what to change
             shift+tab to approve with this feedback
        """])
        openModes(app, showing: "Accept edits")
        app.buttons["mode-Manual"].tap()
        XCTAssertTrue(app.staticTexts["Mode not switched"].waitForExistence(timeout: 10))
    }

    func testPickMode() throws {
        let app = launchChat()
        openModes(app, showing: "Accept edits")
        for title in ["Manual", "Plan", "Auto"] {
            XCTAssertTrue(app.buttons["mode-\(title)"].exists, "no \(title) row")
            XCTAssertFalse(app.buttons["mode-\(title)"].isSelected, "\(title) checked")
        }
        XCTAssertFalse(app.buttons["mode-Bypass permissions"].exists, "bypass offered")
        sleep(1)
        screen("Mode-Sheet")
        app.buttons["mode-Manual"].tap()
        XCTAssertTrue(app.staticTexts["Mode: Manual"].waitForExistence(timeout: 10), "Manual not reached")
        screen("Mode-Manual")
        openModes(app, showing: "Manual")
    }

    func testUnavailableModeNamesTheCurrentOne() throws {
        let app = launchChat("t18", ["HERDR_DEBUG_NO_AUTO": "1"])
        openModes(app, showing: "Accept edits")
        app.buttons["mode-Auto"].tap()
        XCTAssertTrue(app.staticTexts["Auto is not available in this session"].waitForExistence(timeout: 10), "no unavailable toast")
        XCTAssertTrue(app.staticTexts["The mode is now Accept edits."].exists, "current mode not named")
        screen("Mode-Unavailable")
    }

    func testWorkingAgentRefusesSwitchesThatMayPassAutoOrBypass() throws {
        let app = launchChat("t14")
        openModes(app, showing: "Accept edits")
        XCTAssertFalse(app.buttons["mode-Manual"].isEnabled, "Manual goes through Auto")
        XCTAssertFalse(app.buttons["mode-Auto"].isEnabled, "Auto may go through Bypass")
        XCTAssertTrue(app.buttons["mode-Plan"].isEnabled, "Plan is the next mode")
        XCTAssertTrue(app.staticTexts["Available when the agent stops working."].exists
            || app.buttons["mode-Manual"].label.contains("Available when the agent stops working."), "no reason given")
        sleep(1)
        screen("Mode-SheetBusy")
        app.buttons["mode-Plan"].tap()
        XCTAssertTrue(app.staticTexts["Mode: Plan"].waitForExistence(timeout: 10), "Plan not reached while working")
    }

    func testSessionThatOffersBypassIsNotTakenThroughIt() throws {
        let app = launchChat("t18", ["HERDR_DEBUG_BYPASS": "1"])
        openModes(app, showing: "Accept edits")
        XCTAssertFalse(app.buttons["mode-Auto"].isEnabled, "Auto goes through Bypass")
        XCTAssertFalse(app.buttons["mode-Manual"].isEnabled, "Manual goes through Bypass")
        XCTAssertTrue(app.buttons["mode-Auto"].label.contains("Passes through Bypass permissions."), "no reason given")
        app.buttons["mode-Plan"].tap()
        XCTAssertTrue(app.staticTexts["Mode: Plan"].waitForExistence(timeout: 10), "Plan not reached")
    }

    /// True when the chat area (below the nav bar, above the composer/keyboard)
    /// is one flat color: rows not drawn.
    private func chatLooksBlank(_ shot: XCUIScreenshot) -> Bool {
        guard let cg = shot.image.cgImage else { return false }
        let w = cg.width, h = cg.height
        // 16%..50% of the height is chat in both layouts (keyboard up or down).
        let y0 = h * 16 / 100, y1 = h * 50 / 100
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = { ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)); return ctx.data }() else { return false }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var lo = 255, hi = 0
        for y in stride(from: y0, to: y1, by: 3) {
            for x in stride(from: 0, to: w, by: 3) {
                // CGContext rows run bottom-up.
                let o = ((h - 1 - y) * w + x) * 4
                let l = (Int(px[o]) + Int(px[o + 1]) + Int(px[o + 2])) / 3
                lo = min(lo, l); hi = max(hi, l)
            }
        }
        return hi - lo < 24   // text anywhere gives a big spread
    }
}
