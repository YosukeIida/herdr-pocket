import Foundation

// The Chat model: entries from the box-side transcript script, folded into
// turns. Pure, so it is unit-tested here.

/// One entry the box-side script emitted (TranscriptScript).
public enum ChatEntry: Sendable {
    case user(String, Date?)
    case note(String)
    case command(String)
    case compact
    case text(String)
    case tool(id: String, name: String, summary: String, detail: String, at: Date?)
    case result(id: String, isError: Bool, output: String)
    case duration(ms: Int)
    case meta(SessionMeta)
}

extension ChatEntry {
    public init?(line e: JSONValue) {
        let t = e["t"].string ?? ""
        let ts = e["ts"].string.flatMap { Self.fractionalISO.date(from: $0) ?? Self.iso.date(from: $0) }
        switch e["k"].string {
        case "user": self = .user(t, ts)
        case "note": self = .note(t)
        case "cmd": self = .command(t)
        case "compact": self = .compact
        case "text": self = .text(t)
        case "tool": self = .tool(id: e["id"].string ?? "", name: e["name"].string ?? "Tool",
                                  summary: e["sum"].string ?? "", detail: e["detail"].string ?? "", at: ts)
        case "result": self = .result(id: e["id"].string ?? "", isError: e["err"].bool ?? false, output: e["out"].string ?? "")
        case "dur": self = .duration(ms: e["ms"].int ?? 0)
        case "meta": self = .meta(SessionMeta(model: e["model"].string, effort: e["effort"].string, used: e["used"].int, window: e["window"].int, peak: e["peak"].int))
        default: return nil
        }
    }

    private static let iso = ISO8601DateFormatter()
    private static let fractionalISO: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
}

/// The agent's own dialog (permission or question), read from its screen.
public struct AgentDialog: Equatable, Sendable {
    private static let fullAccessTitle = "Enable full access?"
    private static let fullAccessChoice = "Yes, continue anyway"
    public let question: String
    public let options: [(key: String, label: String)]
    public let content: String
    private let hasBack: Bool
    private let toggles: Bool
    public let selected: String
    public let context: String
    public enum Missing: Sendable { case beginning, end, subject }
    public let missing: Missing?
    public var incomplete: Bool { missing != nil }
    private let editing: Bool

    public static func == (a: AgentDialog, b: AgentDialog) -> Bool { a.content == b.content && a.toggles == b.toggles && a.editing == b.editing }

    private func textField(_ label: String) -> Bool {
        ["Type something", "Type here", "Tell Claude", "Write-in"].contains { label.hasPrefix($0) }
    }

    public var takingText: Bool { editing || options.contains { $0.key == selected && textField($0.label) } }
    public var choices: [(key: String, label: String)] {
        takingText || toggles ? [] : options.filter { !textField($0.label) }
    }

    /// The bottom-most "❯ 1. Yes" / "  2. No" options, counting down to 1, and the text above them.
    /// Options may be separated by description lines and rules (Claude Code's AskUserQuestion).
    /// Nil unless one option carries the cursor (❯ or ›) and the list counts down to 1.
    public static func parse(_ screen: String) -> AgentDialog? {
        guard let dialog = read(screen), !dialog.confirmsFullAccess else { return nil }
        return dialog
    }

    private static func rule(_ line: String) -> Bool {
        line.count >= 3 && line.allSatisfy { "─━═-╭╮╰╯".contains($0) }
    }

    private static func fence(_ line: String) -> Bool {
        line.count >= 3 && line.allSatisfy { $0 == "╌" }
    }

    private static func statusLine(_ line: String) -> Bool {
        line.contains(#/^(?:[⏵⏸⠁-⣿]|[?] for shortcuts|(?:enter|esc|tab|ctrl\+.)\s)/#)
            || line.contains(#/\b\d+s (?:remaining|left|elapsed)\b/#)
    }

    private static func start(_ above: ArraySlice<String>) -> (top: Int, missing: Missing?)? {
        var frameStart: Int {
            let edge = above.lastIndex { $0.count >= 3 && $0.allSatisfy { $0 == "▔" } }
            return edge.map { $0 + 1 } ?? above.startIndex
        }
        var top: Int?
        var inside = false
        for i in above.indices.reversed() {
            let line = above[i]
            if line.isEmpty { continue }
            if fence(line) {
                inside.toggle()
            } else if !inside {
                if rule(line) {
                    let before = above[..<i].last { !$0.isEmpty }
                    if let before, before.hasPrefix("↓") || before.hasSuffix("↓") {
                        let opening = above[..<i].lastIndex(where: fence)
                        return (opening ?? frameStart, .end)
                    }
                    if before.map(fence) != true { break }
                }
                if ["Bash command", "Edit file", "Folder access", "Ready to code?", "Switch model?", fullAccessTitle,
                    "Select Model and Effort", "Update Model Permissions"].contains(line) || line.hasPrefix("Select Reasoning Level") {
                    return (i, nil)
                }
                if top != nil && (line.hasPrefix("⏺") || line.hasPrefix("❯") || line.hasPrefix("›")) { break }
                if statusLine(line) { continue }
            }
            top = i
        }
        if inside { return (frameStart, .beginning) }
        guard let top else { return nil }
        return (top, fence(above[top]) ? .beginning : nil)
    }

    /// Antigravity draws the title and its rule at the left edge and indents the command under them.
    private static func agyStart(_ above: ArraySlice<String>) -> (top: Int, missing: Missing?) {
        let title = above.indices.dropLast().last {
            above[$0].first?.isWhitespace == false && !rule(above[$0]) && above[$0 + 1].hasPrefix("───")
        }
        guard let title else { return (above.startIndex, .beginning) }
        return (title, above[title...].contains { $0.contains(#/^\s+⋯ \(\d+ lines? hidden\)/#) } ? .end : nil)
    }

    private static func read(_ screen: String) -> AgentDialog? {
        let raw = screen.components(separatedBy: "\n")
        let lines = raw.map { l in
            l.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "│┃|"))
                .trimmingCharacters(in: .whitespaces)
        }
        let rx = #/^(?:[❯›>]\s*)?(\d)[.)]\s+(.+)$/#
        var options: [(String, String)] = []
        var firstOption = -1
        var selected: String?
        var lastOption = -1
        var agy = false
        let agyFooter = lines.lastIndex { $0.hasPrefix("↑/↓ navigate") } ?? -1
        for i in stride(from: lines.count - 1, through: 0, by: -1) {
            if let m = lines[i].wholeMatch(of: rx), let n = Int(m.1),
               options.isEmpty || n == Int(options[0].0)! - 1 {
                if options.isEmpty { lastOption = i }
                options.insert((String(m.1), String(m.2)), at: 0); firstOption = i
                let agyCursor = i < agyFooter && lines[i].hasPrefix(">")
                if agyCursor || lines[i].hasPrefix("❯") || lines[i].hasPrefix("›") {
                    guard selected == nil else { return nil }
                    selected = String(m.1)
                    agy = agyCursor
                }
                if n == 1 { break }
            } else if lines[i].contains(#/^(?:[❯›>]\s*)?\d+[.)]\s/#) || lines[i].hasPrefix("❯") || lines[i].hasPrefix("›") {
                return nil
            }
        }
        guard let selected, options.count >= 2, options.first?.0 == "1",
              let (top, missing) = agy ? agyStart(raw[..<firstOption]) : start(lines[..<firstOption]) else { return nil }
        var bottom = lastOption
        let indent = raw[lastOption].prefix(while: \.isWhitespace).count
        for i in (lastOption + 1)..<lines.count {
            let line = lines[i]
            if line.isEmpty || statusLine(line) || rule(line) { break }
            guard raw[i].prefix(while: \.isWhitespace).count > indent else { break }
            bottom = i
        }
        let footer = lines[(bottom + 1)...].filter { !$0.isEmpty }
        guard !footer.contains(where: { $0.hasPrefix("⏺") }) else { return nil }
        let hasBack = footer.contains { $0.contains("esc back") }
        let toggles = options.contains { $0.1.hasPrefix("[") } || footer.contains { $0.lowercased().contains("to toggle") }
        let content = raw[top...bottom].joined(separator: "\n")
        if options[0].1.hasPrefix(fullAccessChoice), lines[top..<firstOption].contains(where: { $0.contains(fullAccessTitle) }) {
            return AgentDialog(question: fullAccessTitle, options: options, content: content, hasBack: hasBack, toggles: toggles, selected: selected, context: "", missing: nil, editing: false)
        }
        var question: [String] = []
        var i = firstOption - 1
        while i >= top {
            let l = lines[i]
            if l.isEmpty || rule(l) || fence(l) {
                if !question.isEmpty { break }
            } else {
                question.insert(l, at: 0)
            }
            i -= 1
        }
        guard !question.isEmpty else { return nil }
        let editing = selected == options.last?.0 && lines[top].hasPrefix("Ask ") &&
            footer.contains { $0.contains("enter to submit") && $0.contains("ctrl+g to edit") }
        var details = lines[top..<(i + 1)]
        if !agy, missing != .end, let end = details.lastIndex(where: fence), !["Edit file", "Create file"].contains(lines[top]) {
            let begin = details[..<end].lastIndex(where: fence).map { $0 + 1 } ?? top
            details = details[begin..<end]
        }
        let shown = agy ? raw[top..<(i + 1)].dropFirst(missing == .beginning ? 0 : 2) : details.filter { !rule($0) && !fence($0) }[...]
        let context = shown.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let missingSubject = context.isEmpty && (options[0].1.hasPrefix("Yes") || !agy &&
            lines[..<top].last(where: { !$0.isEmpty }).map(rule) == true)
        return AgentDialog(question: question.joined(separator: " "), options: options, content: content, hasBack: hasBack, toggles: toggles, selected: selected,
                           context: context, missing: missing ?? (missingSubject ? .subject : nil), editing: editing)
    }

    public static func picker(_ screen: String) -> AgentDialog? {
        guard screen.contains("esc back"), let dialog = read(screen), dialog.hasBack else { return nil }
        if dialog.options[0].label.hasPrefix(fullAccessChoice), !dialog.confirmsFullAccess { return nil }
        return dialog
    }

    public var confirmsFullAccess: Bool {
        question == Self.fullAccessTitle && options.first?.label.hasPrefix(Self.fullAccessChoice) == true
    }

    /// Claude Code asks this after /model once the conversation is cached.
    public var confirmsModelSwitch: Bool { options.first?.label.hasPrefix("Yes, switch to ") == true }
}

/// Claude Code's permission mode, from the footer it draws ("⏵⏵ accept edits on (shift+tab to cycle)").
public enum PermissionMode: String, CaseIterable, Sendable {
    case manual = "manual mode"
    case acceptEdits = "accept edits"
    case plan = "plan mode"
    case bypass = "bypass permissions"
    case auto = "auto mode"

    public enum Refusal: Sendable { case passesBypass, working }
    public enum Step: Equatable, Sendable { case press, reached, unavailable, asking, unreadable, unchanged }

    private static let footer = try! Regex<(Substring, Substring)>(#"[⏵⏸]+\s+(.+?)\s+on\b"#)

    /// Nil when the footer shows neither a known mode nor the older default "? for shortcuts".
    public init?(onScreen screen: String) {
        guard AgentDialog.parse(screen) == nil else { return nil }
        let tail = screen.split(separator: "\n").suffix(8)
        if let name = tail.reversed().lazy.compactMap({ $0.firstMatch(of: Self.footer)?.1 }).first {
            self.init(rawValue: String(name))
        } else if tail.contains(where: { $0.contains("? for shortcuts") }) {
            self = .manual
        } else {
            return nil
        }
    }

    public static func offersBypass(argv: [String]) -> Bool {
        let flags = argv.prefix { $0 != "--" }
        return flags.contains { ["--dangerously-skip-permissions", "--allow-dangerously-skip-permissions", "--permission-mode=bypassPermissions"].contains($0) }
            || zip(flags, flags.dropFirst()).contains { $0 == "--permission-mode" && $1 == "bypassPermissions" }
    }

    public func refusal(to target: PermissionMode, working: Bool, offersBypass: Bool) -> Refusal? {
        let cycle = Self.allCases
        let start = cycle.firstIndex(of: self)!
        let presses = (cycle.firstIndex(of: target)! - start + cycle.count) % cycle.count
        let passed = (1..<max(presses, 1)).map { cycle[(start + $0) % cycle.count] }
        if offersBypass, passed.contains(.bypass) { return .passesBypass }
        return working && (passed.contains(.auto) || passed.contains(.bypass)) ? .working : nil
    }

    public static func step(to target: PermissionMode, screens: [String]) -> Step {
        guard let screen = screens.last else { return .unreadable }
        guard AgentDialog.parse(screen) == nil else { return .asking }
        guard let now = PermissionMode(onScreen: screen) else { return .unreadable }
        if now == target { return .reached }
        let earlier = screens.dropLast().map(PermissionMode.init(onScreen:))
        if earlier.last == now { return .unchanged }
        return earlier.contains(now) ? .unavailable : .press
    }
}

public struct ModelOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let detail: String
    public let isMain: Bool
    public var name: String { SessionMeta(model: id).modelName ?? id }
    private var family: Substring { id.split(separator: "-").dropFirst().first ?? id[...] }

    public init(id: String, detail: String = "", isMain: Bool = true) { self.id = id; self.detail = detail; self.isMain = isMain }

    public init?(_ v: JSONValue) {
        guard let id = v["id"].string, id.hasPrefix("claude-") else { return nil }
        self.init(id: id, detail: v["detail"].string ?? "", isMain: v["main"].bool ?? false)
    }

    public static let unversioned = ["opus", "fable", "sonnet", "haiku"].map { ModelOption(id: "claude-\($0)") }

    /// The alias keeps the user's default on the newest version; only an older model needs its full id.
    public func command(in options: [ModelOption]) -> String {
        "/model \(options.first { $0.family == family }?.id == id ? String(family) : id)"
    }

    public func isCurrent(_ meta: SessionMeta) -> Bool {
        guard let current = meta.modelName else { return false }
        return current == name || current.hasPrefix(name + " ")
    }
}

public struct SessionMeta: Equatable, Sendable {
    public var model: String?
    public var effort: String?
    public var used: Int?
    public var window: Int?
    public var peak: Int?
    public init(model: String? = nil, effort: String? = nil, used: Int? = nil, window: Int? = nil, peak: Int? = nil) {
        self.model = model; self.effort = effort; self.used = used; self.window = window; self.peak = peak
    }

    private static let shown = try! Regex<(Substring, Substring, Substring?)>(#"(?:▜\S*|Set model to)\s+([A-Z][a-z]+ \d[\d.]*)(?:.* with ([a-z]+) effort)?"#)

    public init?(onScreen screen: String) {
        guard let last = screen.matches(of: Self.shown).last else { return nil }
        self.init(model: String(last.output.1), effort: last.output.2.map(String.init))
    }

    public func merged(_ newer: SessionMeta) -> SessionMeta {
        let sameModel = newer.model == nil || newer.model == model
        return SessionMeta(model: newer.model ?? model, effort: newer.effort ?? effort, used: newer.used ?? used, window: newer.window ?? window,
                           peak: [newer.peak, sameModel ? peak : nil].compactMap { $0 }.max())
    }

    public var contextWindow: Int? {
        if let window { return window }
        guard let model else { return nil }
        // shortcut: windows are what /context printed in Claude Code 2.1.341 (Opus 500k, Sonnet and Haiku 400k), upgrade when the transcript records the window
        let base = model.hasSuffix("[1m]") ? 1_000_000 : model.contains("opus") ? 500_000 : 400_000
        return max(used ?? 0, peak ?? 0) > base ? 1_000_000 : base
    }

    public var percent: Int? {
        guard let used, let w = contextWindow, w > 0 else { return nil }
        return min(100, Int((Double(used) * 100 / Double(w)).rounded()))
    }

    public var modelName: String? {
        guard var id = model?.split(separator: "/").last.map(String.init) else { return nil }
        if id.hasSuffix("[1m]") { id.removeLast(4) }
        guard id.hasPrefix("claude-") else { return id }
        var parts = id.dropFirst(7).split(separator: "-").map(String.init)
        if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) { parts.removeLast() }
        guard let family = parts.first, family.allSatisfy(\.isLetter) else { return id }
        let version = parts.dropFirst().joined(separator: ".")
        return version.isEmpty ? family.capitalized : "\(family.capitalized) \(version)"
    }
}

public struct WorkSummary: Equatable, Sendable {
    public var text: String
    public var failed: Int
    public var failedText: String? { failed > 0 ? "(\(failed) failed)" : nil }
}

public struct ToolCall: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var detail: String
    public var output: String?
    public var isError = false
    public init(id: String, name: String, summary: String, detail: String, output: String? = nil, isError: Bool = false) {
        self.id = id; self.name = name; self.summary = summary; self.detail = detail; self.output = output; self.isError = isError
    }
}

public enum ChatStep: Identifiable, Equatable, Sendable {
    case text(Int, String)
    case tools(Int, [ToolCall])
    public var id: Int { switch self { case .text(let i, _), .tools(let i, _): i } }
}

/// One prompt and everything the agent did in answer.
public struct ChatTurn: Identifiable, Equatable, Sendable {
    public enum Prompt: Equatable, Sendable { case user(String), note(String), command(String) }
    public var id: Int
    public var prompt: Prompt?
    public var compacted = false
    public var steps: [ChatStep] = []
    public var durationMs: Int?
    public var startedAt: Date?
    public init(id: Int, prompt: Prompt? = nil, compacted: Bool = false, steps: [ChatStep] = [], durationMs: Int? = nil, startedAt: Date? = nil) {
        self.id = id; self.prompt = prompt; self.compacted = compacted; self.steps = steps; self.durationMs = durationMs; self.startedAt = startedAt
    }

    /// The agent's last text in this turn: its answer once the turn is over.
    public var lastText: String? {
        steps.reversed().lazy.compactMap { step -> String? in
            if case .text(_, let s) = step { return s } else { return nil }
        }.first
    }
}

public enum ChatFold {
    /// Folds entries into turns: a prompt starts one; texts and tool calls
    /// follow; consecutive tool calls share a group; results attach by id.
    /// `firstSeq` is the sequence number of `entries[0]`: ids derive from it, so
    /// putting earlier entries in front (with a lower `firstSeq`) changes no id already shown.
    public static func turns(_ entries: [ChatEntry], firstSeq: Int = 0) -> [ChatTurn] {
        var out: [ChatTurn] = []
        var where_: [String: (turn: Int, step: Int, call: Int)] = [:]
        // A turn takes its entry's sequence number times two, a step that number plus one: one entry makes at most one of each.
        var seq = firstSeq
        func next() -> Int { seq * 2 }
        func step() -> Int { seq * 2 + 1 }
        func current() -> Int {
            if out.isEmpty { out.append(ChatTurn(id: next())) }
            return out.count - 1
        }
        for (i, e) in entries.enumerated() {
            seq = firstSeq + i
            switch e {
            case .user(let s, let at): out.append(ChatTurn(id: next(), prompt: .user(s), startedAt: at))
            case .note(let s): out.append(ChatTurn(id: next(), prompt: .note(s)))
            case .command(let s): out.append(ChatTurn(id: next(), prompt: .command(s)))
            case .compact:
                // A boundary and its "continued from" summary arrive together: one marker.
                if let last = out.last, last.compacted, last.prompt == nil, last.steps.isEmpty { continue }
                out.append(ChatTurn(id: next(), compacted: true))
            case .text(let s):
                let i = current(); out[i].steps.append(.text(step(), s))
            case .tool(let id, let name, let sum, let detail, let at):
                let i = current()
                if out[i].startedAt == nil { out[i].startedAt = at }
                let call = ToolCall(id: id, name: name, summary: sum, detail: detail)
                if case .tools(let sid, var calls)? = out[i].steps.last {
                    calls.append(call)
                    out[i].steps[out[i].steps.count - 1] = .tools(sid, calls)
                    where_[id] = (i, out[i].steps.count - 1, calls.count - 1)
                } else {
                    out[i].steps.append(.tools(step(), [call]))
                    where_[id] = (i, out[i].steps.count - 1, 0)
                }
            case .result(let id, let err, let output):
                guard let w = where_[id], case .tools(let sid, var calls) = out[w.turn].steps[w.step] else { continue }
                calls[w.call].output = output
                calls[w.call].isError = err
                out[w.turn].steps[w.step] = .tools(sid, calls)
            case .duration(let ms):
                if !out.isEmpty { out[out.count - 1].durationMs = ms }
            case .meta:
                break
            }
        }
        return out
    }

    enum WorkKind: CaseIterable { case edited, ran, read, searched, other }

    static func kind(_ tool: String) -> WorkKind {
        switch tool.prefix(1).uppercased() + tool.dropFirst() {
        case "Edit", "MultiEdit", "Write", "NotebookEdit", "FileChange": .edited
        case "Bash", "Shell": .ran
        case "Read", "ImageView": .read
        case "Grep", "Glob", "WebSearch": .searched
        default: .other
        }
    }

    public static func summary(_ steps: [ChatStep]) -> WorkSummary {
        let calls = steps.flatMap { step -> [ToolCall] in if case .tools(_, let c) = step { c } else { [] } }
        let byKind = Dictionary(grouping: calls) { kind($0.name) }
        let parts = WorkKind.allCases.compactMap { k -> String? in
            guard let c = byKind[k] else { return nil }
            let files = Set(c.map { $0.summary.isEmpty ? $0.id : $0.summary }).count
            switch k {
            case .edited: return "edited \(files) file\(files == 1 ? "" : "s")"
            case .ran: return "ran \(c.count) command\(c.count == 1 ? "" : "s")"
            case .read: return "read \(files) file\(files == 1 ? "" : "s")"
            case .searched: return "searched \(c.count) time\(c.count == 1 ? "" : "s")"
            case .other: return "used \(c.count) tool\(c.count == 1 ? "" : "s")"
            }
        }
        let joined = parts.joined(separator: ", ")
        return WorkSummary(text: joined.isEmpty ? "Worked" : joined.prefix(1).uppercased() + joined.dropFirst(), failed: calls.filter(\.isError).count)
    }
}
