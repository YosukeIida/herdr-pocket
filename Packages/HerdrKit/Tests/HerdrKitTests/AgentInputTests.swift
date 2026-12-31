import Foundation
import Testing
@testable import HerdrKit

@MainActor @Suite struct AgentInputTests {
    private let prompt = "command A\n\nProceed?\n❯ 1. Yes\n  2. No"

    private func screen(_ text: String, state: String = "blocked", generation: Int = 1, message: String = "") -> PromptScreen {
        let record = TerminalRecord(raw: ["state": "live", "status": ["state": .string(state), "msg": .string(message)]])
        return PromptScreen(text: text, record: record, generation: generation)!
    }

    private func capture(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func forceOnlyForVerifiedField() throws {
        let field = screen(try capture("cc-ask-other-selected"))
        #expect(try field.messageParameters("medium", terminal: "t1", shown: field)["force"] == true)
        #expect(throws: InputFailure.changed) { try field.messageParameters("medium", terminal: "t1", shown: nil) }
        let edited = screen(try capture("cc-ask-typed"))
        #expect(throws: InputFailure.changed) { try edited.messageParameters("medium", terminal: "t1", shown: field) }
        let plain = screen("Describe your changes", message: "answer: describe")
        #expect(try plain.messageParameters("hello", terminal: "t1", shown: plain)["force"].isNull)
        for state in ["idle", "working"] {
            #expect(try screen("❯", state: state).messageParameters("hello", terminal: "t1", shown: nil)["force"].isNull)
        }
    }

    @Test func partialAnswerIsNotAKey() throws {
        let field = screen(try capture("cc-ask-typed"))
        #expect(!field.allows("3", inPicker: false))
        #expect(field.question?.takingText == true)
    }

    @Test func visibleCommandsStayInTheMatch() throws {
        for name in ["cc-long", "cx-long"] {
            let text = try capture(name)
            let shown = screen(text)
            #expect(shown.allows("1", inPicker: false))
            #expect(shown.question?.beginningOffscreen == (name == "cc-long"))
            #expect(shown != screen(text.replacingOccurrences(of: "row-41", with: "different")))
            #expect(shown != screen(text, message: "new command"))
        }
    }

    @Test func approvalSubjectOnCard() throws {
        let file = "Create file\nbeta.txt\n╌╌╌\n1 one\n2 two\n╌╌╌\nCreate beta.txt?\n❯ 1. Yes\n  2. No"
        #expect(screen(file).question?.context.contains("beta.txt") == true)
        for (name, subject) in [("cc-bash", "touch alpha.txt && rtk ls -la"), ("cc-fetch", "https://example.com")] {
            let dialog = try #require(screen(try capture(name)).question)
            #expect(dialog.context.split(separator: "\n", omittingEmptySubsequences: false).first?.contains(subject) == true)
        }
    }

    @Test func answerIgnoresActivityOutsideTheDialog() async throws {
        let input = AgentInput()
        let shown = screen("⠋ 4s\n────────\n" + prompt + "\n\nesc to cancel · 40s")
        let current = screen("Added a message\n⠸ 5s\n────────\n" + prompt + "\n\nesc to cancel · 39s")
        var keys = [String]()
        try await input.answer("2", shown: shown, inPicker: false) { current } send: { keys.append($0) }
        #expect(keys == ["2"])
    }

    @Test func messageAfterNumberedUserInput() throws {
        let history = "❯ 1. Fix this\n⏺ Done\n\n❯ \n  ⏵⏵ accept edits on (shift+tab to cycle)"
        try screen(history, state: "idle").checkMessage(shown: nil)
        try screen("❯ 1. Fix this\n⏺ Done", state: "working").checkMessage(shown: nil)
    }

    @Test func approvalIncludesTheWholeSubjectAndTheInput() throws {
        let options = "\nProceed?\n❯ 1. Yes\n  2. No"
        let body = "────────\nBash command\n╌╌╌╌╌╌╌╌\nfirst line\n\nlast line\n╌╌╌╌╌╌╌╌"
        for divider in ["", "\n────────"] {
            let original = try #require(screen(body + divider + options).question)
            let changed = screen(body.replacingOccurrences(of: "first line", with: "other command") + divider + options)
            #expect(original != changed.question)
            #expect(original.context.contains("first line"))
            #expect(!original.beginningOffscreen)
            let noHeading = body.components(separatedBy: "Bash command\n").last! + divider + options
            #expect(screen(noHeading).question?.beginningOffscreen == true)
            #expect(screen("last line\n╌╌╌╌╌╌╌╌" + divider + options).question?.choices.count == 2)
        }
        let field = "What next?\n  1. Stop\n❯ 2. Type something.\n     "
        #expect(screen(field + "one") != screen(field + "two"))
        let initial = screen("old\n────────\nDescribe changes\n\n⠋ 5s", message: "answer: describe")
        let now = screen("new\n────────\nDescribe changes\n\n⠸ 6s", message: "answer: describe")
        try now.checkMessage(shown: initial)
    }

    @Test func checkboxOptionsAreReadableButNotDigitReplies() throws {
        let menu = screen("Which checks?\n❯ 1. [ ] Build\n  2. [✔] Test\n\nspace to toggle · esc to cancel")
        let dialog = try #require(menu.question)
        #expect(dialog.options.map(\.label) == ["[ ] Build", "[✔] Test"])
        #expect(dialog.choices.isEmpty)
        #expect(!menu.allows("1", inPicker: false))
    }

    @Test func restartedProcessAndNewTurnInvalidateAnAnswer() throws {
        var record = TerminalRecord(raw: ["state": "live", "status": ["state": "blocked"], "pid": 12, "turn": 1])
        let shown = try #require(PromptScreen(text: prompt, record: record, generation: 1))
        record.raw["pid"] = 13
        #expect(shown != PromptScreen(text: prompt, record: record, generation: 1))
        record.raw["pid"] = 12
        record.raw["turn"] = 2
        #expect(shown != PromptScreen(text: prompt, record: record, generation: 1))
    }

    @Test func staleAnswersNeverSend() async {
        let shown = screen(prompt)
        let changes = [
            screen(prompt.replacingOccurrences(of: "Proceed?", with: "Delete?")),
            screen(prompt.replacingOccurrences(of: "command A", with: "command B")),
            screen(prompt.replacingOccurrences(of: "Yes", with: "Always")),
            screen("command A\n\nProceed?\n  1. Yes\n❯ 2. No"),
            screen(prompt, generation: 2), screen(prompt, state: "error"),
            screen(prompt, message: "another request"), screen("❯ ")
        ]
        for current in changes {
            let input = AgentInput()
            input.observe(shown)
            await #expect(throws: InputFailure.changed) {
                try await input.answer("1", shown: shown, inPicker: false) { current } send: { _ in Issue.record("Sent stale answer") }
            }
            #expect(input.screen == current)
            #expect(input.changed)
        }
    }

    @Test(arguments: [true, false]) func readFailureAndTimeout(sameQuestion: Bool) async throws {
        let input = AgentInput()
        let shown = screen(prompt)
        input.draft = "keep"
        await #expect(throws: InputFailure.unreadable) {
            try await input.answer("1", shown: shown, inPicker: false) { nil } send: { _ in Issue.record("Sent without a read") }
        }
        await #expect(throws: InputFailure.uncertain) {
            try await input.answer("1", shown: shown, inPicker: false) { shown } send: { _ in
                throw HerdrError(kind: "timeout", message: "Late")
            }
        }
        var keys = [String]()
        if sameQuestion {
            try await input.answer("1", shown: shown, inPicker: false) { shown } send: { keys.append($0) }
            #expect(keys == ["1"])
        } else {
            await #expect(throws: InputFailure.changed) {
                try await input.answer("1", shown: shown, inPicker: false) { screen("different " + prompt) } send: { keys.append($0) }
            }
            #expect(keys.isEmpty)
        }
        #expect(input.draft == "keep")
        #expect(!input.sending)
    }

    @Test func doubleTapAndSwitchingViews() async throws {
        let input = AgentInput()
        let shown = screen(prompt)
        var keys = [String]()
        for _ in 0..<2 {
            try await input.answer("2", shown: shown, inPicker: false) {
                #expect(!input.begin())
                return shown
            } send: { keys.append($0) }
        }
        #expect(keys == ["2"])
        input.draft = "first"
        #expect(input.begin())
        #expect(!input.begin())
        input.draft = "second"
        input.finish(sent: "first")
        #expect(input.draft == "second")
        #expect(input.begin())
        input.finish(sent: "second")
        #expect(input.draft.isEmpty)
    }

    @Test func messagesAndQuickReplies() throws {
        let error = screen("❯ ", state: "error")
        try error.checkMessage(shown: nil)
        #expect(screen(prompt, state: "error").question == nil)
        #expect(screen("Something went wrong").question == nil)
        #expect(throws: InputFailure.choice) { try screen(prompt, state: "idle").checkMessage(shown: nil) }
        #expect(throws: InputFailure.choice) { try screen("Allow? [y/n]").checkMessage(shown: nil) }
        #expect(throws: InputFailure.choice) { try screen("Allow? [Y/n]", state: "idle").checkMessage(shown: nil) }
        let field = screen("What next?\n  1. Stop\n❯ 2. Type something.")
        #expect(field.question?.choices.isEmpty == true)
        try field.checkMessage(shown: field)
        #expect(throws: InputFailure.changed) { try field.checkMessage(shown: screen(prompt)) }
        let picker = screen(prompt + "\nenter select · esc back", state: "idle")
        #expect(throws: InputFailure.picker) { try picker.checkMessage(shown: nil) }
        #expect(picker.allows("1", inPicker: true))
        #expect(!picker.allows("7", inPicker: true))
    }

    @Test func incompleteAndStaleListsOfferNoKeys() throws {
        #expect(screen(prompt).question?.context == "command A")
        #expect(screen(prompt + "\n\n⏺ Next command").question == nil)
        #expect(screen(prompt + "\n› Another prompt").question == nil)
        #expect(screen(prompt + "\n› 3. Always").question == nil)
        #expect(screen(prompt + "\n  4. Missing option").question == nil)
        let answer = screen("Describe your changes", message: "answer: describe")
        try answer.checkMessage(shown: answer)
        let menu = screen(prompt, message: "answer: describe")
        #expect(throws: InputFailure.choice) { try menu.checkMessage(shown: menu) }
        let long = String(repeating: "Detail\n", count: 20) + prompt
        #expect(screen(long).question?.content == long)
    }

    @Test func rawInputOnlyForShells() {
        let live = TerminalRecord(raw: ["state": "live"])
        #expect(AgentInput.route(record: live, agent: false, live: true) == .shell)
        #expect(AgentInput.route(record: live, agent: true, live: true) == .agent)
        #expect(AgentInput.route(record: nil, agent: false, live: true) == .unavailable)
        let startup = TerminalRecord(raw: ["state": "live", "records": ["startup/trust": ["state": "blocked"]]])
        #expect(AgentInput.route(record: startup, agent: false, live: true) == .agent)
    }
}
