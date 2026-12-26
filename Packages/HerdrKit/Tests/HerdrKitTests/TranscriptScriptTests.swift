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
            var lines = try Box.run("/usr/bin/python3", ["-c", source, "0", context, session, String(offset)], home: home)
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
        static func run(_ tool: String, _ args: [String], home: URL) throws -> Data {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: tool)
            p.arguments = args
            p.environment = ProcessInfo.processInfo.environment.merging(["HOME": home.path]) { $1 }
            let out = Pipe()
            p.standardOutput = out
            try p.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            try #require(p.terminationStatus == 0, "\(tool) failed")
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
