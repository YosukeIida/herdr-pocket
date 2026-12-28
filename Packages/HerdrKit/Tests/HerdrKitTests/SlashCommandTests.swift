import Foundation
import Testing
@testable import HerdrKit

@Suite struct SlashCommandTests {
    @Test func parsesOnlyCommands() {
        let output = #"""
        noise
        {"type":"other","response":{"response":{"commands":[]}}}
        {"type":"control_response","response":{"response":{"account":{},"commands":[{"name":"clear","description":"Long","menuDescription":"  Clear\n history ","aliases":["reset"]},{"name":"__internal"},{"name":"two words"},{"name":"a\tb"},{"name":"style-guide","description":"\#u{65e5}\#u{672c}\#u{8a9e}\n \#u{306e}\#u{8aac}\#u{660e}"}]}}}
        """#
        #expect(SlashCommand.parse(Data(output.utf8)) == [
            SlashCommand(name: "clear", detail: "Clear history", aliases: ["reset"]),
            SlashCommand(name: "style-guide", detail: "\u{65e5}\u{672c}\u{8a9e} \u{306e}\u{8aac}\u{660e}"),
        ])
    }

    @Test func missingCommands() {
        #expect(SlashCommand.parse(Data("garbage".utf8)) == nil)
        #expect(SlashCommand.parse(Data(#"{"type":"control_response","response":{"response":{}}}"#.utf8)) == nil)
    }

    @Test func opencodeCommandsAndSkills() throws {
        let output = #"""
        [[{"name":"check","description":"Run checks"},{"name":"two words"}],[{"name":"check","description":"Skill"},{"name":"bad\u001b"}]]
        """#
        let list = try #require(SlashCommand.parseOpencode(Data(output.utf8)))
        #expect(list.map(\.insertion) == ["/new", "/clear", "/compact", "/copy", "/reload", "/check ", "$check"])
        let checks = SlashCommand.matching(list, query: "check")
        #expect(checks.map(\.insertion) == ["/check ", "$check"])
        #expect(checks.map(\.detail) == ["Run checks", "Skill"])
        #expect(Set(list.map(\.id)).count == list.count)
        #expect(!list.contains { $0.name == "two words" || $0.name.hasPrefix("bad") })
        for invalid in ["[[]]", "[[],null]", "[{},[]]", "[[],[{}]]"] {
            #expect(SlashCommand.parseOpencode(Data(invalid.utf8)) == nil)
        }
    }

    @Test func ompCommands() throws {
        let output = #"""
        {"type":"commands","commands":[]}
        {"type":"response","id":"2","data":{"commands":[]}}
        {"type":"response","id":"1","success":true,"data":{"commands":[{"name":"new","description":"New session"},{"name":"skill:check","source":"skill"},{"name":"two words"},{"name":"x\u001b"},{"name":"a\u200b"},{"name":""}]}}
        """#
        let list = try #require(SlashCommand.parseOmp(Data(output.utf8)))
        #expect(list.map(\.text) == ["/new", "/skill:check"])
        #expect(list.first?.detail == "New session")
        #expect(SlashCommand.parseOmp(Data(#"{"type":"response","id":"1","success":false}"#.utf8)) == nil)
    }

    @Test func codexSkills() throws {
        let output = #"{"id":2,"result":{"data":[{"skills":[{"name":"off","enabled":false},{"name":"style-guide","enabled":true,"description":"Long","interface":{"shortDescription":"  Write\n well "}},{"name":"review","enabled":true,"description":" Review\tcode "}] }]}}"#
        let list = try #require(SlashCommand.parseCodex(Data(output.utf8)))
        #expect(list.map(\.text) == ["$style-guide", "$review"])
        #expect(list.map(\.detail) == ["Write well", "Review code"])
        #expect(SlashCommand.matching(list, query: "st").map(\.name) == ["style-guide"])
        #expect(SlashCommand.parseCodex(Data(#"{"id":2,"error":{"code":-1}}"#.utf8)) == nil)
        #expect(SlashCommand.parseCodex(Data()) == nil)
    }

    @Test func namesThatCouldDriveTheTerminalAreDropped() {
        let names = #"[{"name":"a\u001b[201~b","enabled":true},{"name":"a\u007f","enabled":true},{"name":"a\u202eb","enabled":true},{"name":"ok","enabled":true}]"#
        #expect(SlashCommand.parse(Data(#"{"type":"control_response","response":{"response":{"commands":\#(names)}}}"#.utf8))?.map(\.name) == ["ok"])
        #expect(SlashCommand.parseCodex(Data(#"{"id":2,"result":{"data":[{"skills":\#(names)}]}}"#.utf8))?.map(\.name) == ["ok"])
    }

    #if os(macOS)
    @Test func opencodeReadsBothEndpointsForTheFolder() throws {
        let home = try TranscriptScriptTests.Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let fake = home.appendingPathComponent("opencode")
        let source = #"""
        #!/bin/sh
        case "$*" in
          'api GET /api/command?location[directory]=%2Fwork%20%26%20app') echo '{"data":[{"name":"check"}]}' ;;
          'api GET /api/command?location[directory]=%2Ferror') echo '{"data":[{"name":"check"}]}' ;;
          'api GET /api/skill?location[directory]=%2Ferror') exit 1 ;;
          'api GET /api/skill?location[directory]=%2Fwork%20%26%20app') echo '{"data":[{"name":"guide","content":"body"}]}' ;;
          *) exit 1 ;;
        esac
        """#
        try Data(source.utf8).write(to: fake)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        let argv = ["-I", "-c", SlashCommand.opencodeScript, "/work & app"]
        let data = try TranscriptScriptTests.Box.run("/usr/bin/python3", argv, home: home)
        #expect(SlashCommand.parseOpencode(data)?.suffix(2).map(\.insertion) == ["/check ", "$guide"])
        #expect(!String(decoding: data, as: UTF8.self).contains("body"))
        let failed = try TranscriptScriptTests.Box.run("/usr/bin/python3", argv.dropLast() + ["/error"], home: home, status: 1)
        #expect(failed.isEmpty)
    }

    @Test func codexKeepsInputOpenAndReapsChild() throws {
        let home = try TranscriptScriptTests.Box.newHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let fake = home.appendingPathComponent("codex")
        let source = #"""
        #!/usr/bin/python3
        import json, os, select, sys, time
        assert sys.argv[1:] == ["app-server"]
        assert json.loads(input())["method"] == "initialize"
        print('{"id":1,"result":{}}', flush=True)
        assert json.loads(input())["method"] == "initialized"
        assert json.loads(input()) == {"id":2,"method":"skills/list","params":{"cwds":["/work/app"]}}
        if select.select([sys.stdin], [], [], 0.1)[0]:
            sys.exit(1)
        with open("pid", "w") as f:
            f.write(str(os.getpid()))
        print('{"id":2,"result":{"data":[{"skills":[{"name":"check","enabled":true}]}]}}', flush=True)
        time.sleep(10)
        """#
        try Data(source.utf8).write(to: fake)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", "-c", SlashCommand.codexScript, "/work/app"]
        p.currentDirectoryURL = home
        p.environment = ["PATH": home.path, "HOME": home.path]
        p.standardOutput = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
        #expect(SlashCommand.parseCodex(data)?.first?.text == "$check")
        let pidText = try String(contentsOf: home.appendingPathComponent("pid"), encoding: .utf8)
        let pid = try #require(Int32(pidText))
        #expect(kill(pid, 0) == -1)
    }
    #endif

    @Test func query() {
        #expect(SlashCommand.query("/") == "")
        #expect(SlashCommand.query("/Ar") == "Ar")
        for draft in ["", "hi", " /ar", "/ar ", "/ar\n", "/ar\tx"] {
            #expect(SlashCommand.query(draft) == nil)
        }
    }

    @Test func stableRanksAndAliases() {
        let commands = ["clear", "x:art", "archive", "x-art", "art", "x_art", "card"].map {
            SlashCommand(name: $0, detail: "")
        } + [SlashCommand(name: "save", detail: "", aliases: ["ArchiveIt"])]
        #expect(SlashCommand.matching(commands, query: "") == commands)
        #expect(SlashCommand.matching(commands, query: "AR").map(\.name) ==
                ["archive", "art", "save", "x:art", "x-art", "x_art", "clear", "card"])
    }
}
