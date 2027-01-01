#if os(macOS)
import Foundation
import Testing
@testable import HerdrKit

@Suite struct TranscriptScriptTests {
    struct Read { var session: String; var next: Int; var entries: [ChatEntry]; var models: [ModelOption]; var head: JSONValue }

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

        func read(session: String = "", offset: Int = -1, before: Int? = nil) throws -> Read {
            var lines = try Box.run("/usr/bin/python3", ["-c", source, pid, context, session, String(offset)] + (before.map { [String($0)] } ?? []), home: home)
                .split(separator: UInt8(ascii: "\n"))
            let head = try JSONValue.parse(Data(lines.removeFirst()))
            return Read(session: head["session"].string ?? "", next: head["next"].int ?? -1,
                        entries: lines.compactMap { (try? JSONValue.parse(Data($0))).flatMap(ChatEntry.init(line:)) },
                        models: (head["models"].array ?? []).compactMap(ModelOption.init), head: head)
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
            p.environment?["XDG_DATA_HOME"] = home.path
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

    private func turns(_ reads: [Read]) -> [ChatTurn] {
        ChatFold.turns(reads.flatMap(\.entries).filter { if case .meta = $0 { return false }; return true })
    }

    @Test func agyFollowsOnlyOneOpenLockAndMatchesResultsAcrossReads() throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let root = home.appendingPathComponent(".gemini/antigravity-cli")
        let logs = root.appendingPathComponent("brain/first/.system_generated/logs")
        let presence = root.appendingPathComponent("presence")
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: presence, withIntermediateDirectories: true)
        try Data().write(to: presence.appendingPathComponent("first.lock"))
        try Data().write(to: presence.appendingPathComponent("second.lock"))
        let box = Box(home: home, transcript: logs.appendingPathComponent("transcript_full.jsonl"),
                      context: #"["wrapper"]"#, source: AgyTranscriptScript.source, pid: "800001")
        func locks(_ ids: [String]) throws {
            let files = ids.map { "echo 'n\(presence.path)/\($0).lock'" }.joined(separator: "\n")
            try Self.executables(home: home, scripts: [
                ("ps", "echo '800002 800001'"),
                ("lsof", "case \"$*\" in *800002*) echo p800002\n\(files)\n;; esac"),
            ])
        }
        try locks([])
        #expect(try box.read().head["why"].string == "no-session")
        try locks(["first"])
        #expect(try box.read().head["why"].string == "no-file")
        let records = [
            #"{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","created_at":"2026-12-01T00:00:00Z","content":"<USER_REQUEST>\n<hc from=\"t1\">Check\n<b>this</b></hc>\n</USER_REQUEST>\n<ADDITIONAL_METADATA>hidden</ADDITIONAL_METADATA>\n<USER_SETTINGS_CHANGE>hidden</USER_SETTINGS_CHANGE>"}"#,
            #"{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-01T00:00:01Z","model":"gemini-4-neon-xhigh","input_tokens":100,"cache_read_tokens":20,"output_tokens":30,"content":"Checking","thinking":"hidden","tool_calls":[{"name":"read_file","args":{"Path":"a","StartLine":1,"EndLine":2}},{"name":"edit_file","args":{"Path":"b","Target":"old","Replacement":"new"}},{"name":"write_file","args":{"Path":"c","Content":"new"}},{"name":"search_web","args":{"query":"swift"}},{"name":"run_command","args":{"CommandLine":"make","toolSummary":"Build"}}]}"#,
            #"{"step_index":2,"source":"MODEL","type":"GENERIC","status":"DONE","created_at":"2026-12-01T00:00:02Z","content":"Created At: 02\nCompleted At: 03\nCreated At: 02\nCompleted At: 03\nlines\nCreated At: body"}"#,
            #"{"step_index":3,"source":"MODEL","type":"GENERIC","status":"ERROR","created_at":"2026-12-01T00:00:03Z","content":"Created At: 03\nCompleted At: 04\nfailed"}"#,
            #"{"step_index":4,"source":"MODEL","type":"GENERIC","status":"CANCELED","created_at":"2026-12-01T00:00:04Z","content":"Created At: 04\nCompleted At: 05\ncanceled"}"#,
            #"{"step_index":5,"source":"MODEL","type":"GENERIC","status":"DONE","created_at":"2026-12-01T00:00:05Z","content":"Created At: 05\nCompleted At: 06\nfound"}"#,
            #"{"step_index":6,"source":"MODEL","type":"GENERIC","status":"RUNNING","created_at":"2026-12-01T00:00:06Z","content":"Created At: 06\nbackground"}"#,
            #"{"step_index":7,"source":"SYSTEM","type":"SYSTEM_MESSAGE","status":"DONE","created_at":"2026-12-01T00:00:24Z","content":"finished"}"#,
            #"{"step_index":8,"source":"SYSTEM","type":"CHECKPOINT","status":"DONE","created_at":"2026-12-01T00:00:25Z","content":"summary"}"#,
        ]
        let reads = try box.inOneReadAndInTwo(records, splitAt: 2)
        guard case .tools(_, let pending) = turns([reads.two[0]]).first?.steps.last else { Issue.record("Missing pending tools"); return }
        #expect(pending.count == 5 && pending.allSatisfy { $0.output == nil })
        let one = turns(reads.one)
        #expect(one == turns(reads.two))
        #expect(Self.meta(reads.one) == Self.meta(reads.two))
        #expect(one.count == 2)
        #expect(one.first?.startedAt == Date(timeIntervalSince1970: 1_796_083_200))
        #expect(one.first?.prompt == .user("Check\n<b>this</b>"))
        #expect(one.first?.lastText == "Checking")
        #expect(one.first?.steps.count == 2)
        #expect(one.last?.compacted == true)
        guard case .tools(_, let calls) = one.first?.steps.last else { Issue.record("Missing tools"); return }
        #expect(calls.map(\.id) == ["2", "3", "4", "5", "6"])
        #expect(calls.map(\.name) == ["Read", "Edit", "Write", "WebSearch", "Bash"])
        #expect(calls.map(\.summary) == ["a", "b", "c", "swift", "make"])
        #expect(calls.map(\.output) == ["lines\nCreated At: body", "failed", "canceled", "found", "background"])
        #expect(calls.map(\.isError) == [false, true, true, false, false])
        #expect(Self.meta(reads.two) == SessionMeta(model: "gemini-4-neon", effort: "xhigh", used: 150))
        try box.write([
            #"{"step_index":0,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-01T00:00:00Z","content":"First"}"#,
            #"{"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-01T00:00:01Z","model":null,"content":"Second","output_tokens":7}"#,
        ])
        let withoutModel = try box.read()
        #expect(withoutModel.entries.compactMap { if case .text(let text) = $0 { return text }; return nil } == ["First", "Second"])
        #expect(Self.meta([withoutModel]) == SessionMeta(used: 7))
        try box.write([
            #"{"step_index":0,"type":"PLANNER_RESPONSE","content":"Done \n\n<!-- GOAL_COMPLETE -->\n"}"#,
            #"{"step_index":1,"type":"PLANNER_RESPONSE","content":"<!-- GOAL_COMPLETE -->"}"#,
            #"{"step_index":2,"type":"PLANNER_RESPONSE","content":"Keep <!-- GOAL_COMPLETE --> here"}"#,
        ])
        let replies = try box.read()
        #expect(replies.entries.compactMap { if case .text(let text) = $0 { return text }; return nil } == ["Done", "Keep <!-- GOAL_COMPLETE --> here"])
        try locks(["first", "second"])
        #expect(try box.read(session: "first", offset: 0).session == "")
        try locks(["second"])
        #expect(try box.read(session: "first", offset: 0).session == "second")
    }

    private static func fakeOmp(home: URL, agent: URL, tty: String) throws {
        try executables(home: home, scripts: [
            ("omp", #"echo "${OMP_PROFILE-default}""#),
            ("ps", """
            case "$1" in
              -axo) echo "800002 800001" ;;
              -p) if test "$4" = stat=; then cat "\(home.path)/stat-$2" 2>/dev/null || echo S+
                  else echo "\(tty) Mon Jan  1 12:00:00 2024"; fi ;;
            esac
            """),
            ("lsof", """
            case "$*" in
              *800002*) echo p800002; echo "n\(agent.path)/agent.db"; cat "\(home.path)/open" 2>/dev/null ;;
            esac
            """),
        ])
    }

    private static func executables(home: URL, scripts: [(String, String)]) throws {
        for (name, script) in scripts {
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

    private static func age(_ file: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: file.path)
    }

    @Test func ompShowsASessionResumedInTheSameTerminal() throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let (box, marker) = try Self.ompBox(home: home, profile: "agent")
        try box.write([#"{"type":"session","id":"first"}"#])
        try Self.age(marker)
        #expect(try box.read().session == "")
        try Data("n\(box.transcript.path)\n".utf8).write(to: home.appendingPathComponent("open"))
        #expect(try box.read().session == "first")
    }

    @Test(arguments: [false, true], ["T", "S"])
    func ompFollowsTheProcessInTheForeground(resumed: Bool, other: String) throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let (box, marker) = try Self.ompBox(home: home, profile: "profiles/one/agent")
        try box.write([#"{"type":"session","id":"first"}"#])
        let second = home.appendingPathComponent("second.jsonl")
        try Data("{\"type\":\"session\",\"id\":\"second\"}\n".utf8).write(to: second)
        let agent = home.appendingPathComponent(".omp/profiles/two/agent")
        let secondMarker = agent.appendingPathComponent("terminal-sessions/ttys004")
        try FileManager.default.createDirectory(at: secondMarker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("/work\n\(second.path)\n".utf8).write(to: secondMarker)
        try Data("n\(box.transcript.path)\np800003\nn\(agent.path)/agent.db\nn\(second.path)\n".utf8)
            .write(to: home.appendingPathComponent("open"))
        if resumed { try Self.age(marker); try Self.age(secondMarker) }
        for (front, back, session, profile) in [(800002, 800003, "first", "one\n"), (800003, 800002, "second", "two\n")] {
            try Data("S+\n".utf8).write(to: home.appendingPathComponent("stat-\(front)"))
            try Data("\(other)\n".utf8).write(to: home.appendingPathComponent("stat-\(back)"))
            #expect(try box.read().session == session)
            let output = try Box.run("/usr/bin/env", SlashCommand.ompArgv(pid: 800001), home: home)
            #expect(String(decoding: output, as: UTF8.self) == profile)
        }
    }

    @Test func opencodeFollowsTitleAndStreamsFinishedBlocks() throws {
        let home = try Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let folder = home.appendingPathComponent("opencode")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let db = folder.appendingPathComponent("opencode.db")
        func sql(_ statement: String) throws {
            try Box.run("/usr/bin/sqlite3", [db.path, statement], home: home)
        }
        func box(_ title: String) -> Box {
            Box(home: home, transcript: db, context: #"{"cwd":"/work","title":"\#(title)"}"#, source: OpencodeTranscriptScript.source)
        }
        let prefix = String(repeating: "x", count: 37)
        try sql("""
            CREATE TABLE session_v2(id TEXT, directory TEXT, title TEXT, revert TEXT);
            CREATE TABLE session_message(id TEXT PRIMARY KEY, session_id TEXT, seq INTEGER, type TEXT, data TEXT, time_created INTEGER, time_updated INTEGER);
            CREATE TABLE session_part(message_id TEXT, session_id TEXT, ordinal INTEGER, type TEXT, call_id TEXT, time_created INTEGER, time_updated INTEGER, data TEXT, PRIMARY KEY(message_id,ordinal));
            INSERT INTO session_v2 VALUES ('a','/work','Tests',NULL),('b','/work','\(prefix) long',NULL),('c','/other','Tests',NULL);
            INSERT INTO session_message VALUES
            ('u','a',0,'user','{"text":"Run tests"}',1,1),
            ('m','a',1,'assistant','{"model":{"id":"sample"},"time":{},"content":[]}',2,2);
            INSERT INTO session_part VALUES
            ('m','a',1,'tool','x',2,2,'{"type":"tool","id":"x","name":"bash","state":{"status":"running","input":{"command":"make"}},"time":{}}'),
            ('m','a',0,'text',NULL,2,2,'{"type":"text","text":"Starting"}');
            """)
        let chat = box("OC | Tests")
        let first = try chat.read()
        #expect(first.session == "a")
        #expect(first.entries.count == 2)
        #expect(turns([first]).first?.lastText == "Starting")
        try sql("""
            UPDATE session_part SET time_updated=4, data=json_set(data,'$.state.status','completed',
                '$.state.content',json('[{"type":"text","text":"passed"}]')) WHERE ordinal=1;
            INSERT INTO session_part VALUES ('m','a',2,'text',NULL,4,4,'{"type":"text","text":"Do"}');
            """)
        let second = try chat.read(session: "a", offset: first.next)
        #expect(second.entries.count == 2)
        guard case .tools(_, let calls) = turns([second]).first?.steps.first else { Issue.record("Missing tool"); return }
        #expect(calls.first?.summary == "make")
        #expect(calls.first?.output == "passed")
        try sql("""
            UPDATE session_part SET data=json_set(data,'$.text','Done') WHERE ordinal=2;
            UPDATE session_message SET time_updated=5, data=json_set(data,'$.time.completed',5,
                '$.tokens',json('{"input":100,"output":20,"reasoning":3,"cache":{"read":4,"write":5}}')) WHERE seq=1;
            """)
        let third = try chat.read(session: "a", offset: second.next)
        let full = try chat.read()
        let reads = [first, second, third]
        let result = turns([full])
        #expect(result == turns(reads))
        #expect(result.first?.prompt == .user("Run tests"))
        #expect(result.first?.lastText == "Done")
        #expect(Self.meta(reads) == Self.meta([full]))
        #expect(Self.meta(reads) == SessionMeta(model: "sample", used: 132))
        #expect(try chat.read(session: "a", offset: third.next).entries.isEmpty)
        try sql("""
            INSERT INTO session_message VALUES
            ('withdraw','a',4,'user','{"text":"Withdraw"}',6,6),
            ('waiting','a',6,'assistant','{"model":{"id":"sample"},"time":{},"content":[]}',7,7);
            """)
        let waiting = try chat.read(session: "a", offset: third.next)
        #expect(turns([waiting]).last?.prompt == .user("Withdraw"))
        try sql("DELETE FROM session_message WHERE session_id='a' AND seq >= 4")
        let withdrawn = try chat.read(session: "a", offset: waiting.next)
        #expect(withdrawn.head["fresh"].bool == true)
        #expect(turns([withdrawn]) == result)
        #expect(withdrawn.next == third.next)
        try sql(#"INSERT INTO session_message VALUES ('next','a',9,'user','{"text":"Next alone"}',8,8)"#)
        let next = try chat.read(session: "a", offset: withdrawn.next)
        #expect(next.head["fresh"].bool == false)
        #expect(turns([next]).map(\.prompt) == [.user("Next alone")])
        let missed = try chat.read(session: "a", offset: waiting.next)
        #expect(missed.head["fresh"].bool == true)
        #expect(turns([missed]) == turns([withdrawn, next]))
        try sql("DELETE FROM session_message WHERE id='next'")
        let switched = try box("OC | \(prefix)…").read(session: "a", offset: third.next)
        #expect(switched.session == "b")
        #expect(switched.head["fresh"].bool == true)
        for title in ["OpenCode", "OC | Test"] {
            let missing = try box(title).read(session: "a", offset: third.next)
            #expect(missing.head["why"].string == "no-session")
            #expect(missing.session.isEmpty && missing.entries.isEmpty)
        }
        try sql("""
            WITH RECURSIVE n(i) AS (VALUES(2) UNION ALL SELECT i+1 FROM n WHERE i<152)
            INSERT INTO session_message SELECT 'u'||i,'a',i,'user','{"text":"Next"}',i,i FROM n;
            UPDATE session_message SET type='assistant', data='{"model":{"id":"sample"},"time":{"completed":6},"content":[]}' WHERE id='u3';
            INSERT INTO session_message VALUES ('last','a',153,'assistant','{"model":{"id":"sample"},"time":{"completed":6},"content":[]}',6,6);
            WITH RECURSIVE n(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM n WHERE i<99)
            INSERT INTO session_part SELECT id,'a',i,'text',NULL,6,6,json_object('type','text','text',id||'-'||i) FROM n,session_message WHERE id IN ('u3','last');
            """)
        let tail = try chat.read()
        let start = try #require(tail.head["start"].int)
        #expect(start > 0)
        let earlier = try chat.read(session: "a", before: start)
        #expect(earlier.head["earlier"].bool == true)
        #expect(earlier.head["start"].int == 0)
        let all = turns([earlier, tail])
        try #require(all.count == 151)
        #expect(all.first == result.first)
        #expect(all[1].steps.count == 100)
        #expect(all[1].lastText == "u3-99")
        #expect(all.last?.steps.count == 100)
        #expect(all.last?.lastText == "last-99")
        try sql(#"UPDATE session_v2 SET revert='{"messageID":"u2"}' WHERE id='a'"#)
        let undone = try chat.read(session: "a", offset: tail.next)
        #expect(undone.session != "a")
        #expect(turns([undone]) == result)
        try sql(#"UPDATE session_v2 SET revert='{"messageID":"u"}' WHERE id='a'"#)
        let empty = try chat.read(session: undone.session, offset: undone.next)
        #expect(empty.session != undone.session)
        #expect(empty.entries.isEmpty)
        try sql("""
            DELETE FROM session_part;
            DELETE FROM session_message;
            UPDATE session_v2 SET revert=NULL;
            INSERT INTO session_message VALUES ('new','a',0,'user','{"text":"Again"}',7,7);
            """)
        let cleared = try chat.read(session: empty.session, offset: empty.next)
        #expect(cleared.session == "a")
        #expect(cleared.head["fresh"].bool == true)
        #expect(turns([cleared]).first?.prompt == .user("Again"))
        try sql("""
            INSERT INTO session_message VALUES
            ('b0','b',0,'assistant','{"model":{"id":"sample"},"time":{},"content":[{"type":"text","text":"Started"},{"type":"tool","id":"y","name":"bash","state":{"status":"running","input":{"command":"test"}}}]}',1,1),
            ('b1','b',1,'user','{"text":"Continue"}',2,2);
            """)
        let resumed = box("OC | \(prefix)…")
        let pending = try resumed.read()
        #expect(turns([pending]).first?.lastText == "Started")
        try sql("DROP TABLE session_part")
        try sql("""
            INSERT INTO session_message VALUES
            ('b2','b',2,'assistant','{"model":{"id":"sample"},"time":{"completed":3},"content":[{"type":"text","text":"Resumed"}]}',3,3);
            """)
        let continued = try resumed.read(session: "b", offset: pending.next)
        let resumedTurns = turns([pending, continued])
        #expect(resumedTurns == turns([try resumed.read()]))
        #expect(resumedTurns.first?.lastText == "Started")
        #expect(resumedTurns.last?.prompt == .user("Continue"))
        #expect(resumedTurns.last?.lastText == "Resumed")
        guard case .tools(_, let unfinished) = resumedTurns.first?.steps.last else { Issue.record("Missing unfinished tool"); return }
        #expect(unfinished.first?.summary == "test")
        #expect(unfinished.first?.output == nil)
        try sql("INSERT INTO session_v2 VALUES ('d','/work','Tests',NULL)")
        let ambiguous = try chat.read(session: "a", offset: third.next)
        #expect(ambiguous.head["why"].string == "ambiguous")
        #expect(ambiguous.session.isEmpty && ambiguous.entries.isEmpty)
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
