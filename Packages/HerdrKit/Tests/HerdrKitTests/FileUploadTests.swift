#if os(macOS)
import Foundation
import Testing
@testable import HerdrKit

@Suite struct FileUploadTests {
    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("herdrkit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    static func run(_ argv: [String], input: Data = Data(), in folder: URL) throws -> (code: Int32, out: Data) {
        let stdin = FileManager.default.temporaryDirectory.appendingPathComponent("stdin-\(UUID().uuidString)")
        try input.write(to: stdin)
        defer { try? FileManager.default.removeItem(at: stdin) }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = argv
        p.currentDirectoryURL = folder
        p.standardInput = try FileHandle(forReadingFrom: stdin)
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, data)
    }

    @Test func namesStayOnOneLineAndKeepTheirExtension() {
        #expect(FileUpload.name("Report 2026.pdf", id: "ab12cd34") == "ab12cd34-Report-2026.pdf")
        let odd = FileUpload.name("a\nb/../c'd.txt", id: "x")
        #expect(!odd.contains { "\n/' ".contains($0) } && odd.hasSuffix(".txt"), "\(odd)")
        #expect(FileUpload.name("Makefile", id: "x") == "x-Makefile")
        #expect(FileUpload.name(String(repeating: "\u{6F22}", count: 200) + ".pdf", id: "ab12cd34").utf8.count <= 240)
        #expect(FileUpload.name(String(repeating: "\u{6F22}", count: 200) + ".pdf", id: "x").hasSuffix(".pdf"))
    }

    @Test func appendedChunksMakeTheWholeFile() throws {
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("one ".utf8).write(to: dir.appendingPathComponent("f.part"))
        let append = ["python3", "-c", FileUpload.appendScript, "f.part"]
        #expect(try Self.run(append + ["4"], input: Data("two ".utf8), in: dir).code == 0)
        #expect(try Self.run(append + ["4"], input: Data("two ".utf8), in: dir).code == 0)
        #expect(try Self.run(append + ["99"], input: Data("gap".utf8), in: dir).code != 0)
        #expect(try Self.run(append + ["8", "f"], input: Data("three".utf8), in: dir).code == 0)
        #expect(try String(contentsOf: dir.appendingPathComponent("f"), encoding: .utf8) == "one two three")
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("f.part").path))
    }

    static func count(in dir: URL) throws -> ChangeCount? {
        ChangeCount(json: try run(["python3", "-c", ChangeCount.script, dir.path], in: dir).out)
    }

    @Test func changesCountEditsAndNewFilesButNotAttachments() throws {
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        func write(_ name: String, _ text: String) throws {
            let url = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        func git(_ args: String...) throws {
            #expect(try Self.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"] + args, in: dir).code == 0)
        }
        #expect(try Self.count(in: dir) == ChangeCount(files: 0, added: 0, removed: 0))
        try git("init", "-q")
        try write("a.txt", "1\n2\n3\n")
        try git("add", "a.txt")
        #expect(try Self.count(in: dir) == ChangeCount(files: 1, added: 3, removed: 0))
        try git("commit", "-q", "-m", "a")
        try write(".herdr-pocket/attachments/x.txt", "sent\n")
        #expect(try Self.count(in: dir) == ChangeCount(files: 0, added: 0, removed: 0))
        try write("a.txt", "1\ntwo\n3\n4\n")
        try write("sub/new file.txt", "x\ny")
        try write("image.bin", "\0\0\n")
        #expect(try Self.count(in: dir) == ChangeCount(files: 3, added: 4, removed: 1))
        #expect(try Self.count(in: dir.appendingPathComponent("sub")) == ChangeCount(files: 3, added: 4, removed: 1))
    }

    enum Trap: CaseIterable { case fsmonitor, clean, process, globalFilter, lazyFetch, gitWithoutOverrides, forgedOverride }

    @Test(arguments: Trap.allCases)
    func changesRunNoCommandFromTheRepositoryConfig(trap: Trap) throws {
        let dir = try Self.folder(), home = try Self.folder()
        defer { for url in [dir, home] { try? FileManager.default.removeItem(at: url) } }
        let file = dir.appendingPathComponent("a.txt"), ran = home.appendingPathComponent("ran"), global = home.appendingPathComponent("config")
        @discardableResult func git(_ args: String...) throws -> String {
            let r = try Self.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"] + args, in: dir)
            #expect(r.code == 0)
            return String(decoding: r.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        try git("init", "-q")
        try Data("1\n".utf8).write(to: file)
        try git("add", "a.txt")
        try git("commit", "-q", "-m", "a")
        try Data("a.txt filter=a=b\n".utf8).write(to: dir.appendingPathComponent(".git/info/attributes"))
        try Data().write(to: global)
        let command = "touch '\(ran.path)'; cat"
        var env = ["GIT_CONFIG_GLOBAL=\(global.path)"]
        switch trap {
        case .fsmonitor: try git("config", "core.fsmonitor", command)
        case .clean, .process:
            try git("config", trap == .clean ? "filter.a=b.clean" : "filter.a=b.process", command)
            try git("config", "filter.a=b.required", "true")
        case .globalFilter: try git("config", "--file", global.path, "filter.a=b.clean", command)
        case .lazyFetch:
            let blob = try git("rev-parse", "HEAD:a.txt")
            try FileManager.default.removeItem(at: dir.appendingPathComponent(".git/objects/\(blob.prefix(2))/\(blob.dropFirst(2))"))
            try git("config", "core.repositoryFormatVersion", "1")
            try git("config", "extensions.partialClone", "origin")
            try git("config", "remote.origin.promisor", "true")
            try git("config", "remote.origin.url", "ext::touch \(ran.path)")
            try git("config", "protocol.ext.allow", "always")
        case .gitWithoutOverrides, .forgedOverride:
            try git("config", "core.fsmonitor", trap == .forgedOverride ? "false" : command)
            try git("config", "filter.a=b.clean", command)
            let real = String(decoding: try Self.run(["sh", "-c", "command -v git"], in: dir).out, as: UTF8.self).trimmingCharacters(in: .newlines)
            let old = home.appendingPathComponent("git")
            try Data("#!/bin/sh\nunset GIT_CONFIG_COUNT\nexec '\(real)' \"$@\"\n".utf8).write(to: old)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old.path)
            env.append("PATH=\(home.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")")
        }
        try Data("1\n2\n".utf8).write(to: file)
        let out = try Self.run(env + ["python3", "-c", ChangeCount.script, dir.path], in: dir).out
        let counts = ![.lazyFetch, .gitWithoutOverrides, .forgedOverride].contains(trap)
        #expect(ChangeCount(json: out) == (counts ? ChangeCount(files: 1, added: 1, removed: 0) : nil))
        #expect(!FileManager.default.fileExists(atPath: ran.path))
    }
}
#endif
