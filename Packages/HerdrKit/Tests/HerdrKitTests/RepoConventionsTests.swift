#if os(macOS)
import Foundation
import Testing

// Why not a git hook or CI: the repo has neither, and `swift test` is the one command run before every commit.
@Suite struct RepoConventionsTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../..").standardizedFileURL
    // Why not \p{Han}: Swift reads it as Script_Extensions, which takes in the middle dot.
    static let japanese = try! Regex(#"[\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}]"#)

    // Why not tracked files only: a new file would go unchecked until `git add`.
    static func files() throws -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git", "-C", root.path, "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        try #require(p.terminationStatus == 0, "git ls-files failed")
        return Set(String(decoding: data, as: UTF8.self).split(separator: "\0").map(String.init))
            .filter { FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) }
            .sorted()
    }

    static func isSpecKit(_ path: String) -> Bool {
        path.hasPrefix(".specify/") || path.hasPrefix(".claude/skills/speckit-")
    }

    static func text(_ path: String) -> String? {
        (try? Data(contentsOf: root.appendingPathComponent(path))).flatMap { String(data: $0, encoding: .utf8) }
    }

    static func lines(_ path: String, matching regex: Regex<AnyRegexOutput>) -> [String] {
        (text(path) ?? "").split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            .filter { $0.element.contains(regex) }
            .map { "\(path):\($0.offset + 1)" }
    }

    @Test func markdownHasJapaneseTranslation() throws {
        let all = try Self.files().filter { !Self.isSpecKit($0) }
        let untranslated: Set = ["docs/HANDOVER.md", "docs/reviews/PENDING.md"]
        let missing = all.filter {
            $0.hasSuffix(".md") && !$0.hasSuffix(".ja.md") && !$0.hasSuffix("-codex.md") && !untranslated.contains($0) && !$0.hasPrefix("backlog/")
        }.filter { !all.contains(String($0.dropLast(3)) + ".ja.md") }
        #expect(missing.isEmpty, "Each Markdown file needs <name>.ja.md next to it (not HANDOVER, PENDING, backlog/ or raw *-codex.md): \(missing)")
    }

    @Test func translationsHaveNoSpaceBetweenDigitsAndJapanese() throws {
        let rule = try Regex(#"[0-9] [\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}]|[\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}] [0-9]"#)
        let hits = try Self.files().filter { $0.hasSuffix(".ja.md") }.flatMap { Self.lines($0, matching: rule) }
        #expect(hits.isEmpty, "In *.ja.md, write no space between half-width digits and Japanese: \(hits)")
    }

    @Test func translationsUseFullWidthCommaAndPeriod() throws {
        let rule = try Regex("[\u{3001}\u{3002}]")
        let hits = try Self.files().filter { $0.hasSuffix(".ja.md") }.flatMap { Self.lines($0, matching: rule) }
        #expect(hits.isEmpty, "In *.ja.md, write the full-width comma and period (U+FF0C, U+FF0E), not U+3001 and U+3002: \(hits)")
    }

    @Test func noJapaneseOutsideDocsAndTranslations() throws {
        let hits = try Self.files().filter { !$0.hasPrefix("docs/") && !$0.hasPrefix("backlog/") && !$0.hasSuffix(".ja.md") && !Self.isSpecKit($0) }
            .flatMap { Self.lines($0, matching: Self.japanese) }
        #expect(hits.isEmpty, "Code, comments, README and AGENTS.md are English; Japanese goes in <name>.ja.md: \(hits)")
    }

    @Test func reviewFilesAreNamedByDateAndUnit() throws {
        let all = try Self.files()
        let reviews = all.filter { $0.hasPrefix("docs/reviews/") && $0 != "docs/reviews/PENDING.md" }
        let name = try Regex(#"^docs/reviews/\d{4}-\d{2}-\d{2}-[a-z0-9-]+-(codex|judgement(\.ja)?)\.md$"#)
        let misnamed = reviews.filter { (try? name.wholeMatch(in: $0)) == nil }
        #expect(misnamed.isEmpty, "Name review files docs/reviews/<date>-<unit>-codex.md and -judgement.md: \(misnamed)")
        let orphans = reviews.filter { $0.hasSuffix("-judgement.md") }
            .filter { !all.contains($0.replacingOccurrences(of: "-judgement.md", with: "-codex.md")) }
        #expect(orphans.isEmpty, "A judgement needs the Codex review it judges, <date>-<unit>-codex.md: \(orphans)")
    }

    @Test func codexReviewsCarryNoHomePaths() throws {
        // Why not delete these: removing them from the public history needs the owner's decision (it rewrites main).
        let sessionLogs: Set = [
            "docs/reviews/2026-11-01-codex-chat-codex.md",
            "docs/reviews/2026-11-01-files-changes-notifier-codex.md",
            "docs/reviews/2026-11-01-files-changes-notifier-fixes-codex.md",
            "docs/reviews/2026-11-01-files-codex.md",
            "docs/reviews/2026-11-01-fixes-codex.md",
            "docs/reviews/2026-11-01-review-fixes-codex.md",
            "docs/reviews/2026-11-02-files-search-chat-window-codex.md",
            "docs/reviews/2026-11-02-pairing-codex.md",
            "docs/reviews/2026-11-02-pairing-v2-codex.md",
        ]
        let home = try Regex("/Users/")
        let hits = try Self.files().filter { $0.hasPrefix("docs/reviews/") && $0.hasSuffix("-codex.md") && !sessionLogs.contains($0) }
            .flatMap { Self.lines($0, matching: home) }
        #expect(hits.isEmpty, "The repo is public: save only Codex's final answer, without home paths: \(hits)")
    }

    @Test func upstreamNoticeAndLicenseAreKept() {
        let missing = ["NOTICE", "LICENSE"].filter { !FileManager.default.fileExists(atPath: Self.root.appendingPathComponent($0).path) }
        #expect(missing.isEmpty, "Apache-2.0 requires upstream's NOTICE and LICENSE to stay: \(missing)")
    }

    @Test func herdrKitHasNoPackageDependencies() throws {
        let manifest = try #require(Self.text("Packages/HerdrKit/Package.swift"))
        #expect(!manifest.contains(".package("), "HerdrKit stays free of external packages")
    }
}
#endif
