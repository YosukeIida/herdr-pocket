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

    @Test(arguments: ["core.fsmonitor", "filter.a=b.clean", "filter.a=b.process"])
    func changesRunNoCommandFromTheRepositoryConfig(key: String) throws {
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt"), ran = dir.appendingPathComponent(".git/ran")
        func git(_ args: String...) throws {
            #expect(try Self.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"] + args, in: dir).code == 0)
        }
        try git("init", "-q")
        try Data("1\n".utf8).write(to: file)
        try git("add", "a.txt")
        try git("commit", "-q", "-m", "a")
        try Data("a.txt filter=a=b\n".utf8).write(to: dir.appendingPathComponent(".git/info/attributes"))
        try git("config", key, "touch '\(ran.path)'; cat")
        try git("config", "filter.a=b.required", "true")
        try Data("1\n2\n".utf8).write(to: file)
        #expect(try Self.count(in: dir) == ChangeCount(files: 1, added: 1, removed: 0))
        #expect(!FileManager.default.fileExists(atPath: ran.path))
    }
}
#endif
