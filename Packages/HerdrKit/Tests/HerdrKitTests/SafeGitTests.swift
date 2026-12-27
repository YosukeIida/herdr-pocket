#if os(macOS)
import Foundation
import Testing
@testable import HerdrKit

@Suite struct SafeGitTests {
    enum Trap: CaseIterable {
        case fsmonitor, clean, process, globalFilter, textconv, lazyFetch, submoduleFilter, submoduleTextconv, hook, configHook, invalidFilterName, invalidHookName, otherWorktree, gitWithoutOverrides, forgedOverride
        var touchesFile: Bool { [.hook, .configHook, .invalidHookName].contains(self) }
        var hidesOverrides: Bool { self == .gitWithoutOverrides || self == .forgedOverride }
    }
    enum Reader: CaseIterable { case pill, status, diff, newFileDiff, search }

    @Test(arguments: Trap.allCases, Reader.allCases)
    func runsNoCommandFromTheRepositoryConfig(trap: Trap, reader: Reader) throws {
        let dir = try FileUploadTests.folder(), home = try FileUploadTests.folder()
        defer { for url in [dir, home] { try? FileManager.default.removeItem(at: url) } }
        let outer = home.appendingPathComponent("outer"), ran = home.appendingPathComponent("ran"), global = home.appendingPathComponent("config")
        @discardableResult func git(_ args: String..., at folder: URL? = nil) throws -> String {
            let r = try FileUploadTests.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", "-c", "protocol.file.allow=always"] + args, in: folder ?? dir)
            #expect(r.code == 0)
            return String(decoding: r.out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func write(_ text: String, _ path: String, at folder: URL? = nil) throws {
            try Data(text.utf8).write(to: (folder ?? dir).appendingPathComponent(path))
        }
        func append(_ before: String, _ after: String) throws {
            let config = dir.appendingPathComponent(".git/config")
            try (Data(contentsOf: config) + Data(before.utf8) + [0xff] + Data(after.utf8)).write(to: config)
        }
        try git("init", "-q")
        try write("1\n", "a.txt")
        try git("add", "a.txt")
        try git("commit", "-q", "-m", "a")
        try Data().write(to: global)
        let command = "touch '\(ran.path)'; cat"
        var env = ["GIT_CONFIG_GLOBAL=\(global.path)", "LC_ALL=en_US.UTF-8"]
        switch trap {
        case .fsmonitor: try git("config", "core.fsmonitor", command)
        case .clean, .process:
            try git("config", trap == .clean ? "filter.a=b.clean" : "filter.a=b.process", command)
            try git("config", "filter.a=b.required", "true")
        case .globalFilter: try git("config", "--file", global.path, "filter.a=b.clean", command)
        case .textconv: try git("config", "diff.x.textconv", command)
        case .lazyFetch:
            let blob = try git("rev-parse", "HEAD:a.txt")
            try FileManager.default.removeItem(at: dir.appendingPathComponent(".git/objects/\(blob.prefix(2))/\(blob.dropFirst(2))"))
            try git("config", "core.repositoryFormatVersion", "1")
            try git("config", "extensions.partialClone", "origin")
            try git("config", "remote.origin.promisor", "true")
            try git("config", "remote.origin.url", "ext::touch \(ran.path)")
            try git("config", "protocol.ext.allow", "always")
        case .submoduleFilter, .submoduleTextconv:
            let sub = dir.appendingPathComponent("sub")
            try git("clone", "-q", dir.path, home.appendingPathComponent("origin").path)
            try git("submodule", "add", "-q", home.appendingPathComponent("origin").path, "sub")
            try git("commit", "-q", "-m", "sub")
            try write("2\n", "a.txt", at: sub)
            if trap == .submoduleFilter {
                try write("*.txt filter=x\n", ".git/modules/sub/info/attributes")
                try git("config", "filter.x.clean", command, at: sub)
            } else {
                try git("commit", "-q", "-a", "-m", "b", at: sub)
                try git("config", "diff.submodule", "diff")
                try write("*.txt diff=x\n", ".git/modules/sub/info/attributes")
                try git("config", "diff.x.textconv", command, at: sub)
            }
        case .invalidFilterName:
            try append("[filter \"", "\"]\n\tclean = \"\(command)\"\n")
        case .hook, .configHook, .invalidHookName:
            if trap == .invalidHookName {
                try append("[hook \"", "\"]\n\tevent = post-index-change\n\tcommand = \"touch '\(ran.path)'; :\"\n")
            } else if trap == .configHook {
                try git("config", "hook.a=b.c.event", "post-index-change")
                try git("config", "hook.a=b.c.command", "touch '\(ran.path)'; :")
            } else {
                let hook = dir.appendingPathComponent(".git/hooks/post-index-change")
                try FileManager.default.createDirectory(at: hook.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data("#!/bin/sh\n\(command) </dev/null\n".utf8).write(to: hook)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
            }
            try write("same\n", "same.txt")
            try git("add", "same.txt")
            try git("commit", "-q", "-m", "same")
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: dir.appendingPathComponent("same.txt").path)
        case .otherWorktree:
            try git("init", "-q", outer.path)
            try git("config", "core.worktree", dir.path, at: outer)
            try git("config", "filter.a=b.clean", command)
        case .gitWithoutOverrides, .forgedOverride:
            try git("config", "core.fsmonitor", trap == .forgedOverride ? "false" : command)
            try git("config", "filter.a=b.clean", command)
            let real = String(decoding: try FileUploadTests.run(["sh", "-c", "command -v git"], in: dir).out, as: UTF8.self).trimmingCharacters(in: .newlines)
            let old = home.appendingPathComponent("git")
            try Data("#!/bin/sh\nunset GIT_CONFIG_COUNT\nexec '\(real)' \"$@\"\n".utf8).write(to: old)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old.path)
            env.append("PATH=\(home.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")")
        }
        let driver = trap == .invalidFilterName ? Data([0xff]) : Data("a=b".utf8)
        try (Data("*.txt diff=x filter=".utf8) + driver + Data("\n".utf8)).write(to: dir.appendingPathComponent(".git/info/attributes"))
        try write("2\n", "a.txt")
        try write("n\n", "new.txt")
        try? FileManager.default.removeItem(at: ran)

        let submoduleMoved = trap == .submoduleTextconv
        let argv: [String], shown: String
        switch reader {
        case .pill:
            argv = ["python3", "-c", ChangeCount.script, trap == .otherWorktree ? outer.path : dir.path]
            shown = submoduleMoved ? #"{"files": 3, "added": 3, "removed": 2}"# : #"{"files": 2, "added": 2, "removed": 1}"#
        case .status: (argv, shown) = (SafeGit.status(in: dir.path), " M a.txt\0")
        case .diff: (argv, shown) = (SafeGit.diff(in: dir.path, base: "HEAD", paths: ["a.txt"] + (submoduleMoved ? ["sub"] : trap.touchesFile ? ["same.txt"] : [])), "\n+2\n")
        case .newFileDiff: (argv, shown) = (SafeGit.diff(in: dir.path, base: nil, paths: ["new.txt"]), "\n+n\n")
        case .search: (argv, shown) = (["python3", "-c", FileSearch.script, dir.path, "new", "names"], #"["new.txt", false, 2, null]"#)
        }
        let r = try FileUploadTests.run(env + argv, in: dir)
        #expect(!FileManager.default.fileExists(atPath: ran.path))
        let refused = trap.hidesOverrides ? reader != .search : trap == .lazyFetch && (reader == .pill || reader == .diff)
        #expect(String(decoding: r.out, as: UTF8.self).contains(shown) != refused)
        if refused { #expect(r.code > (reader == .newFileDiff ? 1 : 0)) } else { #expect(r.code == (reader == .newFileDiff ? 1 : 0)) }
    }
}
#endif
