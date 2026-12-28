#if os(macOS)
import Foundation
import Testing
@testable import HerdrKit

@Suite struct TranscriptScriptTests {
    struct Read { var session: String; var next: Int; var entries: [ChatEntry]; var models: [ModelOption] }

    @Test func aFirstReadListsTheModelsClaudeCodeOffers() throws {
        let box = try Box.claude()
        #expect(try box.read().models == [])
        let cache = box.home.appendingPathComponent(".claude/cache/model-catalog")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data(#"{"catalog":{"config":{"models":[{"id":"claude-opus-5-6","description":"For complex work","section":"main"},{"id":"claude-opus-5-5","section":"overflow"}]}}}"#.utf8)
            .write(to: cache.appendingPathComponent("a-cc.json"))
        let models = [ModelOption(id: "claude-opus-5-6", detail: "For complex work"), ModelOption(id: "claude-opus-5-5", isMain: false)]
        #expect(try box.read().models == models)
        try box.write([#"{"type":"user","message":{"content":"hi"}}"#])
        let first = try box.read()
        #expect(first.models == models)
        #expect(try box.read(session: first.session, offset: first.next).models == [])
    }

    struct Box {
        let home: URL
        let transcript: URL
        let context: String
        let source: String
        var pid = "0"

        static func claude() throws -> Box {
            let home = try newHome()
            let sid = "0f0e0d0c-0b0a-4908-8706-050403020100"
            let folder = home.appendingPathComponent(".claude/projects/-work-app")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return Box(home: home, transcript: folder.appendingPathComponent(sid + ".jsonl"),
                       context: #"["claude","--resume","\#(sid)"]"#, source: TranscriptScript.source)
        }

        static func codex() throws -> Box {
            let home = try newHome()
            let rollout = home.appendingPathComponent("rollout-thread-1.jsonl")
            try FileManager.default.createDirectory(at: home.appendingPathComponent(".codex"), withIntermediateDirectories: true)
            try run("/usr/bin/sqlite3", [home.appendingPathComponent(".codex/state_5.sqlite").path, """
                create table threads(rollout_path text, updated_at_ms integer, name text, cwd text, thread_source text, archived integer);
                insert into threads values('\(rollout.path)', 1, 'Fix the chart', '/work/app', 'user', 0);
                """], home: home)
            return Box(home: home, transcript: rollout, context: #"{"title":"Fix the chart | app","cwd":"/work/app"}"#,
                       source: CodexTranscriptScript.source)
        }

        static func newHome() throws -> URL {
            let home = FileManager.default.temporaryDirectory.appendingPathComponent("herdr-script-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            return home
        }

        func write(_ records: [String]) throws {
            try Data((records.joined(separator: "\n") + "\n").utf8).write(to: transcript)
        }

        func read(session: String = "", offset: Int = -1) throws -> Read {
            var lines = try Box.run("/usr/bin/python3", ["-c", source, pid, context, session, String(offset)], home: home)
                .split(separator: UInt8(ascii: "\n"))
            let head = try JSONValue.parse(Data(lines.removeFirst()))
            return Read(session: head["session"].string ?? "", next: head["next"].int ?? -1,
                        entries: lines.compactMap { (try? JSONValue.parse(Data($0))).flatMap(ChatEntry.init(line:)) },
                        models: (head["models"].array ?? []).compactMap(ModelOption.init))
        }

        func inOneReadAndInTwo(_ records: [String], splitAt split: Int) throws -> (one: [Read], two: [Read]) {
            try write(records)
            let one = try read()
            try write(Array(records[..<split]))
            let first = try read()
            try write(records)
            return ([one], [first, try read(session: first.session, offset: first.next)])
        }

        @discardableResult
        static func run(_ tool: String, _ args: [String], home: URL, status: Int32 = 0) throws -> Data {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.environment = ProcessInfo.processInfo.environment.merging(["HOME": home.path]) { $1 }
            p.environment?["PATH"] = home.path + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "")
            let out = Pipe()
            p.standardOutput = out
            try p.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            try #require(p.terminationStatus == status, "\(tool) failed")
            return data
        }
    }

    static func meta(_ reads: [Read]) -> SessionMeta {
        reads.flatMap(\.entries).reduce(SessionMeta()) { m, e in
            if case .meta(let newer) = e { m.merged(newer) } else { m }
        }
    }

    static func claudeReply(_ model: String, used: Int) -> String {
        #"{"type":"assistant","isSidechain":false,"message":{"model":"\#(model)","content":[{"type":"text","text":"ok"}],"usage":{"input_tokens":10,"cache_creation_input_tokens":0,"cache_read_input_tokens":\#(used - 10)}}}"#
    }

    @Test func claudeKeepsTheInferredWindowAfterCompactUntilTheModelChanges() throws {
        let box = try Box.claude()
        defer { try? FileManager.default.removeItem(at: box.home) }
        let compacted = [
            Self.claudeReply("claude-opus-5-5", used: 600_000),
            #"{"type":"system","subtype":"compact_boundary"}"#,
            Self.claudeReply("claude-opus-5-5", used: 100_000),
        ]
        let reads = try box.inOneReadAndInTwo(compacted, splitAt: 2)
        for meta in [Self.meta(reads.one), Self.meta(reads.two)] {
            #expect(meta.used == 100_000 && meta.contextWindow == 1_000_000 && meta.percent == 10)
        }
        let switched = try box.inOneReadAndInTwo(compacted + [Self.claudeReply("claude-sonnet-5-5", used: 100_000)], splitAt: 3)
        for meta in [Self.meta(switched.one), Self.meta(switched.two)] {
            #expect(meta.contextWindow == 400_000 && meta.percent == 25)
        }
        #expect(Self.meta(reads.two).merged(SessionMeta(model: "Sonnet")).contextWindow == 400_000)
    }

    private static func fakeOmp(home: URL, agent: URL, tty: String) throws {
        for (name, script) in [
            ("omp", #"echo "${OMP_PROFILE-default}""#),
            ("ps", """
            case "$1" in
              -axo) echo "800002 800001" ;;
              -p) test "$2" = 800002 && echo "\(tty) Mon Jan  1 12:00:00 2024" ;;
            esac
            """),
            ("lsof", """
            case "$*" in
              *800002*) echo p800002; echo "n\(agent.path)/agent.db" ;;
            esac
            """),
        ] {
            let file = home.appendingPathComponent(name)
            try Data(("#!/bin/sh\n" + script).utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
    }

    @Test(arguments: ["agent", "profiles/one/agent", "missing"])
    func ompCommandsUseTheTerminalsProfile(_ profile: String) throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        try Self.fakeOmp(home: home, agent: home.appendingPathComponent(".omp/" + profile), tty: "ttys004")
        let argv = ["OMP_PROFILE=inherited"] + SlashCommand.ompArgv(pid: 800001)
        let output = try Box.run("/usr/bin/env", argv, home: home, status: profile == "missing" ? 1 : 0)
        let expected = ["agent": "default\n", "profiles/one/agent": "one\n", "missing": ""]
        #expect(String(decoding: output, as: UTF8.self) == expected[profile])
    }

    private static func ompBox(home: URL, profile: String) throws -> (Box, URL) {
        let tty = profile == "profiles/two/agent" ? "pts/4" : "ttys004"
        let agent = home.appendingPathComponent(".omp/" + profile)
        let markers = agent.appendingPathComponent("terminal-sessions")
        try FileManager.default.createDirectory(at: markers, withIntermediateDirectories: true)
        let box = Box(home: home, transcript: home.appendingPathComponent("first.jsonl"), context: "[]",
                      source: OmpTranscriptScript.source, pid: "800001")
        try Self.fakeOmp(home: home, agent: agent, tty: tty)
        let marker = markers.appendingPathComponent(tty == "pts/4" ? "pts-4" : "ttys004")
        try Data("/work\n\(box.transcript.path)\n".utf8).write(to: marker)
        return (box, marker)
    }

    @Test func ompShowsOnlySkillPromptsFromCustomMessages() throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let (box, _) = try Self.ompBox(home: home, profile: "agent")
        try box.write([
            #"{"type":"title","v":1,"title":"Skill","updatedAt":1,"pad":" "}"#,
            #"{"type":"session","id":"first"}"#,
            #"{"type":"custom_message","customType":"skill-prompt","attribution":"user","details":{"name":"check","prompt":"/skill:check all"}}"#,
            #"{"type":"custom_message","customType":"other","details":{"prompt":"hidden"}}"#,
        ])
        let prompts = try box.read().entries.compactMap { if case .user(let text, _) = $0 { text } else { nil } }
        #expect(prompts == ["/skill:check all"])
    }

    @Test(arguments: ["agent", "profiles/one/agent", "profiles/two/agent"])
    func ompFollowsTheTTYAndOpenDatabase(_ profile: String) throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let (box, marker) = try Self.ompBox(home: home, profile: profile)
        let other = home.appendingPathComponent("second.jsonl")
        try Data("{\"type\":\"session\",\"id\":\"second\"}\n".utf8).write(to: other)
        let second = Data("/work\n\(other.path)\n".utf8)
        try second.write(to: marker.deletingLastPathComponent().appendingPathComponent("ttys005"))
        if profile != "agent" {
            let base = home.appendingPathComponent(".omp/agent/terminal-sessions")
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try second.write(to: base.appendingPathComponent(marker.lastPathComponent))
        }
        let records = [
            #"{"type":"title","v":1,"title":"Tests","updatedAt":1,"pad":" "}"#,
            #"{"type":"session","version":1,"id":"first","timestamp":"2026-12-01T00:00:00Z","cwd":"/work"}"#,
            #"{"type":"model_change","model":"sample"}"#,
            #"{"type":"thinking_level_change","thinkingLevel":"high"}"#,
            #"{"type":"message","message":{"role":"user","content":[{"type":"text","text":"Run tests"}]}}"#,
            #"{"type":"message","message":{"role":"assistant","content":[{"type":"toolCall","id":"a","name":"bash","arguments":{"command":"make"}}]}}"#,
            #"{"type":"message","message":{"role":"toolResult","toolCallId":"a","isError":true,"content":[{"type":"text","text":"failed"}]}}"#,
            #"{"type":"message","message":{"role":"assistant","usage":{"totalTokens":350},"content":[{"type":"text","text":"Check the logs"}]}}"#,
            #"{"type":"compaction","tokensAfter":123}"#,
        ]
        let reads = try box.inOneReadAndInTwo(records, splitAt: 6)
        func turns(_ reads: [Read]) -> [ChatTurn] {
            ChatFold.turns(reads.flatMap(\.entries).filter { if case .meta = $0 { return false }; return true })
        }
        let one = turns(reads.one)
        #expect(reads.one.first?.session == "first")
        #expect(one == turns(reads.two))
        #expect(one.first?.prompt == .user("Run tests"))
        #expect(one.first?.lastText == "Check the logs")
        #expect(one.last?.compacted == true)
        guard case .tools(_, let calls) = one.first?.steps.first else { Issue.record("Missing tool"); return }
        #expect(calls.first?.summary == "make")
        #expect(calls.first?.output == "failed")
        #expect(calls.first?.isError == true)
        #expect(Self.meta(reads.one) == SessionMeta(model: "sample", effort: "high", used: 123))
        #expect(Self.meta(reads.one) == Self.meta(reads.two))
        try box.write(Array(records.dropLast()))
        #expect(try Self.meta([box.read()]).used == 350)
        try second.write(to: marker)
        #expect(try box.read(session: "first", offset: 10).session == "second")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: marker.path)
        #expect(try box.read().session == "")
    }

    @Test func codexMetaIsTheSameInOneReadAndInTwo() throws {
        let box = try Box.codex()
        defer { try? FileManager.default.removeItem(at: box.home) }
        let records = [
            #"{"type":"session_meta","payload":{"id":"thread-1"}}"#,
            #"{"type":"turn_context","payload":{"model":"gpt-6.2-sol","effort":"high"}}"#,
            #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":1000},"model_context_window":258400}}}"#,
            #"{"type":"turn_context","payload":{"model":"gpt-6.2-sol"}}"#,
            #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#,
            #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":2000}}}}"#,
        ]
        let expected = SessionMeta(model: "gpt-6.2-sol", effort: "high", used: 2000, window: 258400)
        for split in 2..<records.count {
            let reads = try box.inOneReadAndInTwo(records, splitAt: split)
            #expect(Self.meta(reads.one) == expected)
            #expect(Self.meta(reads.two) == expected, "split at \(split)")
        }
    }

    @Test func aLongReplyArrivesWhole() throws {
        let reply = String(repeating: "é", count: 60_000)
        let (claude, codex) = (try Box.claude(), try Box.codex())
        defer { for box in [claude, codex] { try? FileManager.default.removeItem(at: box.home) } }
        try claude.write([#"{"type":"assistant","isSidechain":false,"message":{"content":[{"type":"text","text":"\#(reply)"}]}}"#])
        try codex.write([
            #"{"type":"session_meta","payload":{"id":"thread-1"}}"#,
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"AgentMessage","id":"a","content":[{"type":"text","text":"\#(reply)"}]}}}"#,
        ])
        for box in [claude, codex] {
            let texts = try box.read().entries.compactMap { if case .text(let t) = $0 { t } else { nil } }
            #expect(texts.map(\.count) == [reply.count])
        }
    }

    @Test func codexFoldCountsDistinctChangedFilesAcrossTheTurn() throws {
        let box = try Box.codex()
        defer { try? FileManager.default.removeItem(at: box.home) }
        func ask(_ text: String) -> String {
            #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","id":"u-\#(text)","content":[{"type":"text","text":"\#(text)"}]}}}"#
        }
        func patch(_ id: String, _ files: [String]) -> String {
            let changes = files.map { #""/work/app/\#($0)":{"type":"update","unified_diff":"@@ -1 +1 @@\n-a\n+b\n","move_path":null}"# }
            return #"{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"FileChange","id":"\#(id)","changes":{\#(changes.joined(separator: ","))},"status":"completed","stdout":"","stderr":""}}}"#
        }
        try box.write([
            #"{"type":"session_meta","payload":{"id":"thread-1"}}"#,
            ask("Fix both charts"), patch("p1", ["a.ts", "b.ts"]),
            ask("Tidy the first one"), patch("p2", ["a.ts"]), patch("p3", ["a.ts"]),
        ])
        let turns = ChatFold.turns(try box.read().entries)
        #expect(turns.map { ChatFold.summary($0.steps).text } == ["Edited 2 files", "Edited 1 file"])
    }
}
#endif
