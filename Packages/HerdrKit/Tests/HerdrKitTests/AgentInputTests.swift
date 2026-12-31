import Testing
@testable import HerdrKit

@MainActor @Suite struct AgentInputTests {
    private let prompt = "command A\n\nProceed?\n❯ 1. Yes\n  2. No"

    private func screen(_ text: String, state: String = "blocked", generation: Int = 1, message: String = "") -> PromptScreen {
        let record = TerminalRecord(raw: ["state": "live", "status": ["state": .string(state), "msg": .string(message)]])
        return PromptScreen(text: text, record: record, generation: generation)!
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

    @Test func readFailureAndTimeout() async {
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
        #expect(input.answered == shown)
        #expect(input.uncertain)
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
        #expect(screen(prompt + "\n\nNext command").question == nil)
        #expect(screen(prompt + "\n› Another prompt").question == nil)
        #expect(screen(prompt + "\n› 3. Always").question == nil)
        #expect(screen(prompt + "\n  4. Missing option").question == nil)
        let answer = screen("Describe your changes", message: "answer: describe")
        try answer.checkMessage(shown: answer)
        let menu = screen(prompt, message: "answer: describe")
        #expect(throws: InputFailure.choice) { try menu.checkMessage(shown: menu) }
        let long = String(repeating: "Detail\n", count: 20) + prompt
        #expect(screen(long).question?.screen == long)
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
