import Foundation
import Testing
@testable import HerdrKit

@Suite struct ChatFoldTests {
    @Test func preservesFractionalSeconds() throws {
        let line = try JSONValue.parse(Data(#"{"k":"user","ts":"2026-12-01T00:00:00.125Z"}"#.utf8))
        let entry = try #require(ChatEntry(line: line))
        #expect(ChatFold.turns([entry]).first?.startedAt == Date(timeIntervalSince1970: 1_796_083_200.125))
    }

    @Test func foldsPromptsToolsAndResults() {
        let t = ChatFold.turns([
            .user("hi", nil), .text("looking"),
            .tool(id: "a", name: "Read", summary: "f", detail: "", at: nil),
            .tool(id: "b", name: "Bash", summary: "ls", detail: "", at: nil),
            .result(id: "b", isError: true, output: "nope"),
            .text("done"), .duration(ms: 1200),
            .user("again", nil),
        ])
        #expect(t.count == 2)
        #expect(t[0].prompt == .user("hi"))
        #expect(t[0].steps.count == 3)
        guard case .tools(_, let calls) = t[0].steps[1] else { Issue.record("no tools step"); return }
        #expect(calls.map(\.id) == ["a", "b"])
        #expect(calls[1].isError && calls[1].output == "nope" && calls[0].output == nil)
        #expect(t[0].durationMs == 1200 && t[0].lastText == "done")
        #expect(t[1].durationMs == nil && t[1].lastText == nil)
    }

    @Test func compactBoundaryIsOneMarker() {
        let t = ChatFold.turns([.user("a", nil), .compact, .compact, .text("x")])
        #expect(t.count == 2 && t[1].compacted)
    }

    @Test func metaLineParsesAndMergesFieldWise() throws {
        let line = try JSONValue.parse(Data(#"{"k":"meta","model":"claude-opus-5-5","effort":"medium","used":104922,"window":null}"#.utf8))
        guard case .meta(let m)? = ChatEntry(line: line) else { Issue.record("not a meta entry"); return }
        #expect(m == SessionMeta(model: "claude-opus-5-5", effort: "medium", used: 104922, window: nil))
        #expect(m.modelName == "Opus 5.5" && m.contextWindow == 500_000 && m.percent == 21)
        let codexUsage = try JSONValue.parse(Data(#"{"k":"meta","used":144769,"window":258400}"#.utf8))
        guard case .meta(let u)? = ChatEntry(line: codexUsage) else { Issue.record("not a meta entry"); return }
        let codex = SessionMeta(model: "gpt-6.2-astra", effort: "medium").merged(u)
        #expect(codex == SessionMeta(model: "gpt-6.2-astra", effort: "medium", used: 144769, window: 258400))
        #expect(codex.modelName == "gpt-6.2-astra" && codex.percent == 56)
        #expect(ChatEntry(line: try JSONValue.parse(Data(#"{"k":"later-kind"}"#.utf8))) == nil)
    }

    @Test func claudeWindowIsAssumedFromTheModelAndWhatWasUsed() {
        #expect(SessionMeta(model: "claude-sonnet-5-5[1m]", used: 150_000).contextWindow == 1_000_000)
        #expect(SessionMeta(model: "claude-sonnet-5-5[1m]").modelName == "Sonnet 5.5")
        #expect(SessionMeta(model: "claude-opus-5-5", used: 91_360).contextWindow == 500_000)
        #expect(SessionMeta(model: "claude-haiku-5-5", used: 91_360).percent == 23)
        #expect(SessionMeta(model: "claude-opus-5-5", used: 923_513).percent == 92)
        #expect(SessionMeta(model: "claude-fable-5-2", used: 1_222_040).percent == 100)
        #expect(SessionMeta(model: "claude-haiku-4-5-20251001").modelName == "Haiku 4.5")
        #expect(SessionMeta(used: 10).percent == nil)
    }

    @Test func foldSummaryCountsKindsInFixedOrderThenFailures() {
        func tool(_ id: String, _ name: String, _ sum: String, err: Bool = false) -> ToolCall {
            ToolCall(id: id, name: name, summary: sum, detail: "", output: "", isError: err)
        }
        let s = ChatFold.summary([
            .tools(1, [tool("a", "grep", "useTimeRange"), tool("b", "bash", "npm test", err: true), tool("c", "edit", "a.ts")]),
            .text(2, "thinking aloud"),
            .tools(3, [tool("d", "Edit", "a.ts"), tool("e", "write", "b.ts"), tool("f", "TodoWrite", ""), tool("g", "read", "a.ts"),
                       tool("h", "shell", "ls"), tool("i", "Bash", "npm test")]),
        ])
        #expect(s.text == "Edited 2 files, ran 3 commands, read 1 file, searched 1 time, used 1 tool")
        #expect(s.failedText == "(1 failed)")
        let quiet = ChatFold.summary([.text(1, "no tools")])
        #expect(quiet.text == "Worked" && quiet.failedText == nil)
    }

    @Test func longFoldersDropWholeFoldersFromTheMiddle() {
        #expect(Names.shortenedPaths("~/workspace/github.com/acme/webapp/dashboard") == [
            "~/workspace/github.com/acme/webapp/dashboard",
            "~/workspace/github.com/…/webapp/dashboard",
            "~/workspace/…/webapp/dashboard",
            "~/workspace/…/dashboard",
        ])
        #expect(Names.shortenedPaths("~/projects/webapp") == ["~/projects/webapp"])
        #expect(Names.shortenedPaths("/srv/a/b").last == "/srv/…/b")
    }

    @Test func earlierEntriesInFrontKeepShownIds() {
        let shown: [ChatEntry] = [.user("b", nil), .text("y"), .tool(id: "t", name: "Read", summary: "f", detail: "", at: nil)]
        let before = ChatFold.turns(shown)
        let after = ChatFold.turns([.user("a", nil), .text("x")] + shown, firstSeq: -2)
        #expect(after.count == 2 && after[1] == before[0])
        let ids = after.flatMap { [$0.id] + $0.steps.map(\.id) }
        #expect(Set(ids).count == ids.count)
    }
}

@Suite struct AgentPickerTests {
    @Test func startupAt60Columns() throws {
        let url = try #require(Bundle.module.url(forResource: "startup", withExtension: "txt", subdirectory: "Fixtures"))
        let dialog = try #require(AgentDialog.parse(String(contentsOf: url, encoding: .utf8)))
        #expect(dialog.question == "Trust this folder? Codex can read, edit, and run files here, subject to your permission settings. Folder settings can run code automatically, even without a model request. Continue only if you trust these files. Your trust decision will be saved.")
        #expect(dialog.options.map(\.label) == ["Trust and continue", "Back to Agent Command Center"])
    }

    private let effort = """
      Select Reasoning Level for GPT-6.3 Astra

    › 1. Low (current)     Fast responses with lighter reasoning
      2. Medium (default)  Balances speed and reasoning depth for everyday tasks

      enter session · esc back

    """

    @Test func statusBelowStartupAndPicker() throws {
        let url = try #require(Bundle.module.url(forResource: "startup", withExtension: "txt", subdirectory: "Fixtures"))
        let startup = try String(contentsOf: url, encoding: .utf8)
        let footer = "\n  GPT-6.3 · 18s remaining\n"
        #expect(AgentDialog.parse(startup + footer)?.options.map(\.label) == ["Trust and continue", "Back to Agent Command Center"])
        #expect(AgentDialog.picker(effort + footer) == AgentDialog.picker(effort))
    }

    @Test func codexPickerIsReadFromItsScreen() {
        let p = AgentDialog.picker(effort)
        #expect(p?.question == "Select Reasoning Level for GPT-6.3 Astra")
        #expect(p?.options.map(\.key) == ["1", "2"])
        #expect(p?.confirmsModelSwitch == false)
    }

    @Test(arguments: [
        (0, "  When Codex runs with full access, it can edit any file on your\n  computer and run commands with network, without your approval.\n  Exercise caution when enabling full access. This significantly\n  increases the risk of data loss, leaks, or unexpected behavior."),
        (32, "  Ask Codex to do anything        When Codex runs with full access"),
        (32, "  GPT-6.3 · ~/\u{958B}\u{767A}                Exercise caution when enabling full access."),
        (0, "  When Codex runs with full access, it can\n  edit any file on your computer and   ⢀\n  run commands with network, without your\n  approval. Exercise caution when     /\n  enabling full access.")
    ])
    func fullAccessConfirmation(column: Int, warning: String) throws {
        let pad = String(repeating: " ", count: column)
        let screen = """
        \(pad)  Enable full access?
        \(warning)

        \(pad)› 1. Yes, continue anyway  Apply full access for this session
        \(pad)  2. Cancel                Go back without enabling full access

        \(pad)  enter select · esc back
        """
        let dialog = try #require(AgentDialog.picker(screen))
        #expect(dialog.question == "Enable full access?")
        #expect(dialog.confirmsFullAccess)
        #expect(dialog.options.map(\.key) == ["1", "2"])
        #expect(dialog.options.map(\.label) == ["Yes, continue anyway  Apply full access for this session", "Cancel                Go back without enabling full access"])
        #expect(AgentDialog.parse(screen) == nil)
        #expect(AgentDialog.picker(screen.replacingOccurrences(of: "Enable full access?", with: "")) == nil)
        #expect(AgentDialog.picker("Proceed?\n› 1. Yes, continue anyway\n  2. Cancel\nEnable full access?\nesc back") == nil)
    }

    @Test func claudeStatusBelowOptions() {
        let menu = "Enable auto mode?\n\n❯ 1. Yes\n  2. No\n"
        #expect(AgentDialog.parse(menu + "\n  ⏵⏵ accept edits on (shift+tab to cycle)\n")?.options.map(\.label) == ["Yes", "No"])
    }

    @Test func aQuestionIsNotAPicker() {
        #expect(AgentDialog.parse("Proceed?\n› 1. Yes, continue anyway\n  2. Cancel")?.question == "Proceed?")
        #expect(AgentDialog.picker(effort.replacingOccurrences(of: "esc back", with: "esc to cancel")) == nil)
        #expect(AgentDialog.picker(effort + "› Ask Codex to do anything\n") == nil)
    }

    @Test func claudeModelSwitchConfirmationIsRecognized() {
        let screen = """
          Switch model?
          Your next response will be slower and use more tokens

          This conversation is cached for the current model. Switching to Opus 5.6 means the full history gets re-read.

          ❯ 1. Yes, switch to Opus 5.6
            2. No, go back

          enter to confirm · esc to cancel
        """
        #expect(AgentDialog.parse(screen)?.confirmsModelSwitch == true)
        #expect(AgentDialog.parse(screen + "\n⠋ 23s remaining") == AgentDialog.parse(screen))
        #expect(AgentDialog.parse("Run it?\n❯ 1. Yes\n  2. No")?.confirmsModelSwitch == false)
    }
}

@Suite struct AgyDialogTests {
    private static let rule = String(repeating: "─", count: 120)

    private func screen(_ title: String, _ body: String, footer: String = "↑/↓ navigate") -> String {
        "> Check the project\n\n● Explored 1 file (ctrl+o to expand)\n\n\(title)\n\(Self.rule)\n\n\(body)\n\n  \(footer)\nesc to cancel      accept-edits · Gemini Neon · low · ⚑ 1 needs you"
    }

    private let file = """
    Read: /Users/dev/webapp/skills/style-
    guide/phrasing.md
    Reason: outside workspace

    Allow access to this file?
    > 1. Yes, allow access
      2. Yes, and always allow non-workspace access
      3. No, deny access
    """

    private func command(_ lines: String) -> String {
        "Requesting permission for:\n\(lines)\n\nRun this command?\n> 1. Yes, run command\n  2. No, cancel"
    }

    @Test func fileAccessIsAnswerable() throws {
        let dialog = try #require(AgentDialog.parse(screen("File access", file)))
        #expect(dialog.question == "Allow access to this file?")
        #expect(dialog.context == "Read: /Users/dev/webapp/skills/style-\nguide/phrasing.md\nReason: outside workspace")
        #expect(dialog.choices.map(\.key) == ["1", "2", "3"])
        #expect(dialog.selected == "1" && !dialog.incomplete)
    }

    @Test func aRuleInsideTheCommandDoesNotHideWhatIsAboveIt() throws {
        let dialog = try #require(AgentDialog.parse(screen("Command", command("   rm -r build\n   ---\n   \(Self.rule)\n   make"), footer: "↑/↓ navigate · tab amend")))
        #expect(dialog.context.contains("rm -r build\n   ---\n"))
        #expect(!dialog.incomplete)
    }

    @Test func hiddenLinesAndACutTitleAreReported() {
        #expect(AgentDialog.parse(screen("Command", command("   cat > a <<'EOF'\n   ⋯ (69 lines hidden)")))?.missing == .end)
        let whole = screen("Command", command("   make"))
        let cut = whole.components(separatedBy: "\n").drop { !$0.hasPrefix("Requesting") }.joined(separator: "\n")
        #expect(AgentDialog.parse(cut)?.missing == .beginning)
    }

    @Test func questionsOfferTheirAnswersButNotFreeTextOrToggles() throws {
        let one = try #require(AgentDialog.parse(screen("Question", "Question 1/1: Pick a colour:\n\n> 1. red\n  2. green\n  3. Write-in...", footer: "↑/↓ navigate · enter select · esc skip")))
        #expect(one.question == "Question 1/1: Pick a colour:" && !one.incomplete)
        #expect(one.choices.map(\.label) == ["red", "green"])
        let many = AgentDialog.parse(screen("Question", "Question 2/2: Pick toppings:\n\n> 1. [ ] ham\n  2. [ ] corn", footer: "↑/↓ navigate · space toggle"))
        #expect(many?.choices.isEmpty == true)
    }

    @Test func aQuotedListIsNotAQuestion() {
        #expect(AgentDialog.parse("> 1. Build\n  2. Test\n\n● Done\n\(Self.rule)\n>\n\(Self.rule)\n? for shortcuts") == nil)
    }
}

@Suite struct ModelOptionTests {
    private let options = ["claude-opus-5-6", "claude-opus-5-5", "claude-haiku-5-5", "claude-haiku-4-5-20251001"].map { ModelOption(id: $0) }

    @Test func theNewestOfAFamilyIsSentByItsAlias() {
        #expect(options.map { $0.command(in: options) } == ["/model opus", "/model claude-opus-5-5", "/model haiku", "/model claude-haiku-4-5-20251001"])
        #expect(ModelOption.unversioned.map { $0.command(in: ModelOption.unversioned) } == ["/model opus", "/model fable", "/model sonnet", "/model haiku"])
    }

    @Test func aProviderPrefixIsNotPartOfTheName() {
        #expect(SessionMeta(model: "anthropic/claude-opus-5-5").modelName == "Opus 5.5")
        #expect(SessionMeta(model: "gemini-4-neon").modelName == "gemini-4-neon")
    }

    @Test func theRunningModelIsMarked() {
        #expect(options.map { $0.isCurrent(SessionMeta(model: "claude-opus-5-5[1m]")) } == [false, true, false, false])
        #expect(ModelOption(id: "claude-opus").isCurrent(SessionMeta(model: "claude-opus-5-6")))
        #expect(!ModelOption(id: "claude-opus-5").isCurrent(SessionMeta(model: "claude-opus-5-6")))
    }
}

@Suite struct ScreenMetaTests {
    private let banner = """
     ▐▛███▛█   Claude Code v2.1.358
    ▝▜██████▀  Opus 5.6 with medium effort · Claude Team
     ▝▝   ▝▝   ~/webapp
    """

    @Test func readsTheModelBeforeTheFirstReply() {
        #expect(SessionMeta(onScreen: banner) == SessionMeta(model: "Opus 5.6", effort: "medium"))
        #expect(SessionMeta(onScreen: banner)?.modelName == "Opus 5.6")
        #expect(SessionMeta(onScreen: "▝▜██████▀  Haiku 5.5 · Claude Team") == SessionMeta(model: "Haiku 5.5"))
    }

    @Test func aSwitchBelowTheBannerWins() {
        #expect(SessionMeta(onScreen: banner + "\n  ⎿  Set model to Fable 5.2 and saved as your default for new sessions")?.model == "Fable 5.2")
    }

    @Test func aScreenWithoutEitherHasNoModel() {
        #expect(SessionMeta(onScreen: "❯ use Opus 5.6 with medium effort") == nil)
    }
}

@Suite struct PermissionModeTests {
    private let manual = "❯ \n  ⏸ manual mode on\n"
    private let edits = "❯ \n  ⏵⏵ accept edits on (shift+tab to cycle)\n"
    private let plan = "❯ \n  ⏸ plan mode on (shift+tab to cycle)"
    private let auto = "❯ \n  ⏵⏵ auto mode on (shift+tab to cycle) · esc to interrupt"
    private let bypass = "❯ \n  ⏵⏵ bypass permissions on (shift+tab to cycle)"
    private let question = "Enable auto mode?\n\n❯ 1. Yes\n  2. No\n"

    @Test func readsTheFooter() {
        #expect([manual, edits, plan, bypass, auto].map(PermissionMode.init(onScreen:)) == PermissionMode.allCases)
        #expect(PermissionMode(onScreen: "> \n  ? for shortcuts") == .manual)
    }

    @Test func anUnclearScreenHasNoMode() {
        #expect(PermissionMode(onScreen: "> \n  esc to interrupt") == nil)
        #expect(PermissionMode(onScreen: "") == nil)
        #expect(PermissionMode(onScreen: "❯ \n  ⏵⏵ brand new mode on (shift+tab to cycle)\n  ? for shortcuts") == nil)
        #expect(PermissionMode(onScreen: auto + "\n" + question) == nil)
    }

    @Test func pressesUntilTheModeIsReached() {
        #expect(PermissionMode.step(to: .plan, screens: [plan]) == .reached)
        #expect(PermissionMode.step(to: .plan, screens: [auto]) == .press)
        #expect(PermissionMode.step(to: .plan, screens: [auto, manual]) == .press)
        #expect(PermissionMode.step(to: .plan, screens: [auto, manual, edits]) == .press)
        #expect(PermissionMode.step(to: .plan, screens: [auto, manual, edits, plan]) == .reached)
        #expect(PermissionMode.step(to: .manual, screens: [plan, bypass]) == .press)
    }

    @Test func stopsWhenTheModeIsNotInTheCycle() {
        #expect(PermissionMode.step(to: .auto, screens: [manual, edits, plan, manual]) == .unavailable)
        #expect(PermissionMode.step(to: .auto, screens: [bypass, manual, edits, plan, manual]) == .unavailable)
    }

    @Test func stopsWhenTheScreenCannotBeTrusted() {
        #expect(PermissionMode.step(to: .plan, screens: [manual, manual]) == .unchanged)
        #expect(PermissionMode.step(to: .plan, screens: [manual, ""]) == .unreadable)
        #expect(PermissionMode.step(to: .plan, screens: []) == .unreadable)
        #expect(PermissionMode.step(to: .auto, screens: [plan, question]) == .asking)
    }

    private func refused(working: Bool, offersBypass: Bool, _ why: PermissionMode.Refusal) -> [[PermissionMode]] {
        PermissionMode.allCases.map { from in
            PermissionMode.allCases.filter { from.refusal(to: $0, working: working, offersBypass: offersBypass) == why }
        }
    }

    @Test func aWorkingAgentIsNotTakenThroughAutoOrBypass() {
        #expect(refused(working: true, offersBypass: false, .working) == [
            [.auto],
            [.manual, .auto],
            [.manual, .acceptEdits, .auto],
            [.manual, .acceptEdits, .plan],
            [],
        ])
        #expect(refused(working: false, offersBypass: false, .working) == [[], [], [], [], []])
    }

    @Test func aSessionThatOffersBypassIsNeverTakenThroughIt() {
        for working in [true, false] {
            #expect(refused(working: working, offersBypass: true, .passesBypass) == [
                [.auto],
                [.manual, .auto],
                [.manual, .acceptEdits, .auto],
                [],
                [],
            ])
        }
        #expect(PermissionMode.bypass.refusal(to: .manual, working: true, offersBypass: true) == .working)
        #expect(PermissionMode.bypass.refusal(to: .manual, working: false, offersBypass: true) == nil)
    }

    @Test func readsFromTheCommandLineWhetherBypassIsOffered() {
        #expect(PermissionMode.offersBypass(argv: ["claude", "--dangerously-skip-permissions"]))
        #expect(PermissionMode.offersBypass(argv: ["claude", "--allow-dangerously-skip-permissions"]))
        #expect(PermissionMode.offersBypass(argv: ["claude", "--permission-mode", "bypassPermissions"]))
        #expect(PermissionMode.offersBypass(argv: ["claude", "--permission-mode=bypassPermissions"]))
        #expect(!PermissionMode.offersBypass(argv: ["claude", "--permission-mode", "plan"]))
        #expect(!PermissionMode.offersBypass(argv: ["claude", "explain --dangerously-skip-permissions"]))
        #expect(!PermissionMode.offersBypass(argv: []))
    }
}
