import UniformTypeIdentifiers
import XCTest

/// Chat against demo data (HERDR_DEMO=1): no box needed. Demo sends append
/// the prompt to the transcript, flip the agent to working, then answer.
final class ChatDemoTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launchChat(_ address: String = "t18", draft: String? = nil, _ extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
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
        for choice in ["Opus", "Sonnet", "Haiku", "Low", "Medium", "High", "Xhigh", "Max"] {
            let row = app.buttons[choice]
            XCTAssertTrue(row.exists, "no \(choice) in the model menu")
            XCTAssertEqual(row.isEnabled, enabled, "\(choice) enabled: \(row.isEnabled)")
        }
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

    func testMockScreens() throws {
        var app = launchChat()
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
        tap(app, "modelChip")
        screen("Chat-ModelMenu")
        assertChoices(app, enabled: true)
        app.buttons["Sonnet"].tap(); sleep(1)
        XCTAssertTrue(app.staticTexts["/model sonnet"].waitForExistence(timeout: 5), "no /model command in the chat")
        screen("Chat-Switched")
        sleep(5)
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
        app.buttons["Attach images"].tap(); sleep(8)
        screen("Chat-Attach")
        app.terminate()

        app = launchChat()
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
        app.terminate()

        let photos = ["HERDR_DEBUG_ATTACH": "A,B"]
        app = launchChat(draft: "The chart overlaps here, see the photos", photos)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "attachment").element(boundBy: 1).waitForExistence(timeout: 20), "no attachments")
        sleep(1)
        screen("Chat-Attached")
        app.buttons["Send"].tap()
        usleep(1_200_000)
        screen("Chat-Sending")
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "not working after the upload")
        sleep(2)
        screen("Chat-WorkingImages")
        app.terminate()

        app = launchChat(draft: "The chart overlaps here, see the photos", photos.merging(["HERDR_DEBUG_UPLOAD_FAIL": "1"]) { $1 })
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(1)
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Not sent"].waitForExistence(timeout: 10), "no upload failure toast")
        XCTAssertEqual(composerValue(app), "The chart overlaps here, see the photos", "draft not kept after the failed upload")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "attachment").count, 2, "images not kept after the failed upload")
        screen("Chat-UploadFailed")
        app.terminate()

        app = launchChat("t14")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        tap(app, "modelChip")
        screen("Chat-ModelMenuBusy")
        assertChoices(app, enabled: true)
        dismiss(app)
        tap(app, "contextRing")
        if !app.staticTexts["281,200 of 500,000 tokens"].waitForExistence(timeout: 3) { tap(app, "contextRing") }
        XCTAssertTrue(app.staticTexts["281,200 of 500,000 tokens"].waitForExistence(timeout: 5), "no token counts while working")
        screen("Chat-ContextBusy")
        dismiss(app)
        tap(app, "agentMore")
        screen("Chat-MoreBusy")
        dismiss(app)
        app.terminate()

        app = launchChat("t15")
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
        XCTAssertTrue(app.buttons["Attach images"].isEnabled, "no attaching while working")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 10), "not sent while working")
        assertComposer(app, images: 0, text: "")
    }

    func testSwitchModelWhileWorking() throws {
        let app = launchChat("t14")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        tap(app, "modelChip")
        app.buttons["Sonnet"].tap()
        XCTAssertTrue(app.staticTexts["/model sonnet"].waitForExistence(timeout: 10), "no /model command in the chat")
    }

    func testCodexListsComeUpInASheet() throws {
        let app = launchChat("t16")
        XCTAssertTrue(composer(app).waitForExistence(timeout: 20), "no composer")
        sleep(2)
        tap(app, "modelChip")
        XCTAssertTrue(app.staticTexts["Select Model and Effort"].waitForExistence(timeout: 10), "no model list")
        sleep(1)
        screen("Codex-Models")
        app.buttons["pick1"].tap()
        XCTAssertTrue(app.staticTexts["Select Reasoning Level"].waitForExistence(timeout: 10), "no reasoning levels")
        app.buttons["pick2"].tap()
        XCTAssertTrue(app.staticTexts["Set in Codex"].waitForExistence(timeout: 10), "not confirmed")
        app.buttons["Change permissions"].tap()
        XCTAssertTrue(app.buttons["pick4"].waitForExistence(timeout: 10), "no permissions list")
        XCTAssertFalse(app.buttons["pick3"].exists, "Full Access offered")
        screen("Codex-Permissions")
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

    private func openModes(_ app: XCUIApplication, showing title: String) {
        let button = app.buttons["Switch permission mode"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "no mode button")
        wait(for: [expectation(for: NSPredicate(format: "value == %@ AND isEnabled == true", title), evaluatedWith: button)], timeout: 10)
        button.tap()
        XCTAssertTrue(app.buttons["mode-\(title)"].waitForExistence(timeout: 5), "no \(title) row")
        XCTAssertTrue(app.buttons["mode-\(title)"].isSelected, "\(title) not checked")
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
