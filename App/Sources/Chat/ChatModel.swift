import SwiftUI
import HerdrKit

enum ChatAgent: String {
    case claude, codex, omp, opencode, antigravity

    func readers(_ terminal: TerminalRecord) -> (script: String, context: JSONValue, argv: [String], input: Data?, parse: (Data) -> [SlashCommand]?) {
        switch self {
        case .claude:
            (TranscriptScript.source, terminal.raw["argv"], SlashCommand.argv, SlashCommand.input, SlashCommand.parse)
        case .codex:
            (CodexTranscriptScript.source, ["title": .string(terminal.title), "cwd": .string(terminal.cwd)],
             ["python3", "-I", "-c", SlashCommand.codexScript, terminal.cwd], nil, SlashCommand.parseCodex)
        case .opencode:
            (OpencodeTranscriptScript.source, ["title": .string(terminal.title), "cwd": .string(terminal.cwd)],
             ["python3", "-I", "-c", SlashCommand.opencodeScript, terminal.cwd], nil, SlashCommand.parseOpencode)
        case .antigravity:
            (AgyTranscriptScript.source, terminal.raw["argv"],
             ["python3", "-I", "-c", SlashCommand.agyScript, terminal.cwd], nil, SlashCommand.parseAgy)
        case .omp:
            (OmpTranscriptScript.source, terminal.raw["argv"], SlashCommand.ompArgv(pid: terminal.raw["pid"].int ?? 0),
             SlashCommand.ompInput, SlashCommand.parseOmp)
        }
    }
}

@MainActor @Observable
final class ChatModel {
    enum Phase: Equatable { case loading, ready, unavailable(String), failed(String) }
    enum Commands { case unread, reading(UUID), ready([SlashCommand]), failed }

    let address: String
    private(set) var phase: Phase = .loading
    private(set) var turns: [ChatTurn] = []
    /// The transcript continues above what was loaded (we only read its tail).
    private(set) var hasEarlier = false
    private(set) var loadingEarlier = false
    private(set) var revision = 0
    /// The last read failed after turns were shown: they may be out of date.
    private(set) var stale = false
    private(set) var meta: SessionMeta?
    private(set) var models = ModelOption.unversioned
    private(set) var changes: ChangeCount?
    private(set) var commands: Commands = .unread

    private var entries: [ChatEntry] = []
    private var session = ""
    private var offset: Int64 = -1
    /// Where the loaded part of the transcript begins.
    private var start: Int64 = 0
    /// The sequence number of `entries[0]`; earlier windows count down, so ids already shown never change.
    private var firstSeq = 0
    private var loop: Task<Void, Never>?
    private var wake: CheckedContinuation<Void, Never>?
    private var sleeper: Task<Void, Never>?
    /// A nudge arrived while no pause was waiting (mid-load): skip the next pause.
    private var nudged = false
    private weak var store: AppStore?
    #if DEBUG
    @ObservationIgnored fileprivate var demoObserver: NSObjectProtocol?
    #endif

    init(address: String) { self.address = address }

    func start(store: AppStore) {
        self.store = store
        #if DEBUG
        if AppStore.isDemo { if demoObserver == nil { loadDemo() }; return }
        #endif
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.load()
                guard !Task.isCancelled else { return }
                await self.pause()
            }
        }
    }

    func stop() {
        loop?.cancel(); loop = nil
        sleeper?.cancel(); sleeper = nil
        wake?.resume(); wake = nil
        nudged = false
    }

    /// Something changed (status, turn): read now instead of waiting.
    func nudge() {
        if let w = wake { w.resume(); wake = nil } else if loop != nil { nudged = true }
    }

    private func pause() async {
        let busy = store.map { [.working, .blocked].contains($0.attention(of: address)) } ?? false
        let delay: Duration = busy ? .milliseconds(1500) : .seconds(6)
        if nudged { nudged = false; return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            wake = c
            // Cancelled so an earlier pause's timer can never end this one early.
            sleeper?.cancel()
            sleeper = Task { [weak self] in
                try? await Task.sleep(for: delay)
                // Not nudge(): a timer firing mid-load would count as a nudge and skip the next pause.
                guard !Task.isCancelled, let self else { return }
                self.wake?.resume(); self.wake = nil
            }
        }
    }

    /// The transcript script and its leading arguments for this terminal.
    private func invocation(_ store: AppStore) -> [String]? {
        guard let rec = store.terminals[address], let agent = store.chatAgent(address) else { return nil }
        let reader = agent.readers(rec)
        return ["python3", "-c", reader.script,
                rec.raw["pid"].int.map(String.init) ?? "0", String(decoding: reader.context.encoded(), as: UTF8.self)]
    }

    /// Reads the window above what is loaded and puts it in front.
    func loadEarlier() async {
        guard hasEarlier, !loadingEarlier, let store, store.phase == .connected, let call = invocation(store) else { return }
        loadingEarlier = true
        defer { loadingEarlier = false }
        guard let r = try? await store.exec(argv: call + [session, "-1", String(start)], cwd: nil, on: nil, timeout: 20, input: nil),
              r.code == 0, !r.truncated else { return }
        var lines = r.stdout.split(separator: UInt8(ascii: "\n"))
        // Anything else (the session changed meanwhile) leaves the chat as it is.
        guard !lines.isEmpty, let head = try? JSONValue.parse(Data(lines.removeFirst())), head["earlier"].bool == true,
              head["session"].string == session else { return }
        let earlier = lines.compactMap { (try? JSONValue.parse(Data($0))).flatMap(ChatEntry.init(line:)) }
        entries = earlier + entries
        firstSeq -= earlier.count
        start = Int64(head["start"].double ?? 0)
        hasEarlier = start > 0
        rebuild()
    }

    func readCommands(store: AppStore) async {
        if case .ready = commands { return }
        guard let agent = store.chatAgent(address) else { return }
        let id = UUID()
        commands = .reading(id)
        #if DEBUG
        if AppStore.isDemo {
            switch ProcessInfo.processInfo.environment["HERDR_DEBUG_COMMANDS"] {
            case "reading": return
            case "failed": commands = .failed; return
            default: break
            }
            switch agent {
            case .opencode:
                commands = .ready([
                    .init(name: "new", detail: "Start a new session", space: false),
                    .init(name: "check", detail: "Run checks"),
                    .init(name: "style-guide", detail: "Apply the writing style guide", prefix: "$", space: false),
                ])
            case .antigravity:
                commands = .ready([
                    .init(name: "compact", detail: "Summarize the conversation", space: false),
                    .init(name: "style-guide", detail: "Apply the writing style guide", space: false),
                ])
            case .omp:
                commands = .ready([
                    .init(name: "new", detail: "Start a new session"),
                    .init(name: "skill:style-guide", detail: "Apply the writing style guide"),
                ])
            case .codex:
                commands = .ready([
                    .init(name: "style-guide", detail: "Apply the writing style guide", prefix: "$"),
                    .init(name: "skill-creator", detail: "Create a skill", prefix: "$"),
                ])
            case .claude:
                commands = .ready([
                    .init(name: "clear", detail: "Clear conversation history"),
                    .init(name: "artifacts", detail: "Create interactive artifacts"),
                    .init(name: "architecture-deliberation", detail: "Compare architecture options"),
                    .init(name: "anthropic-skills:deep-research", detail: "Research a topic in depth"),
                    .init(name: "compact", detail: "Summarize the conversation"),
                    .init(name: "style-guide", detail: "\u{6587}\u{7ae0}\u{306e}\u{8868}\u{8a18}\u{3068}\u{6587}\u{4f53}\u{3092}\u{7d71}\u{4e00}\u{3059}\u{308b}"),
                    .init(name: "help", detail: "Show available commands"),
                    .init(name: "model", detail: "Select a model"),
                    .init(name: "review", detail: "Review code changes"),
                ])
            }
            return
        }
        #endif
        guard let rec = store.terminals[address], !rec.cwd.isEmpty else { commands = .failed; return }
        let reader = agent.readers(rec)
        let result = try? await store.exec(argv: reader.argv, cwd: rec.cwd, on: nil, timeout: 20, input: reader.input)
        guard case .reading(let current) = commands, current == id else { return }
        guard !Task.isCancelled else { commands = .unread; return }
        guard let result, result.code == 0, !result.truncated, !result.timedOut,
              let list = reader.parse(result.stdout) else { commands = .failed; return }
        commands = .ready(list)
    }

    func readChanges(store: AppStore) async {
        #if DEBUG
        if AppStore.isDemo { changes = turns.isEmpty ? nil : ChangeCount(files: 3, added: 102, removed: 13); return }
        #endif
        guard let cwd = store.terminals[address]?.cwd, !cwd.isEmpty,
              let r = try? await store.exec(argv: ["python3", "-c", ChangeCount.script, cwd], cwd: nil, on: nil, timeout: 20, input: nil),
              !Task.isCancelled else { return }
        changes = r.code == 0 ? ChangeCount(json: r.stdout) : nil
    }

    func stopOpencode(store: AppStore) async throws {
        if turns.last?.steps.isEmpty != true { await load() }
        guard store.chatAgent(address) == .opencode else { return }
        let (previousSession, previousOffset) = (session, offset)
        let turn = turns.last
        try await store.keys(address, ["esc", "esc"])
        guard let turn, case .user = turn.prompt, turn.steps.isEmpty else { return }
        for _ in 0..<3 {
            try await Task.sleep(for: .milliseconds(150))
            await load()
            guard session == previousSession, store.chatAgent(address) == .opencode else { return }
            if offset < previousOffset {
                try await store.keys(address, ["shift+home", "backspace"])
                return
            }
        }
    }

    private func load() async {
        guard let store, store.phase == .connected, let call = invocation(store) else { return }
        let terminal = store.terminals[address]
        for _ in 0..<4 {   // follow "more" a few times on a big backlog
            do {
                let cursor = (session, offset)
                let r = try await store.exec(argv: call + [session, String(offset)],
                                             cwd: nil, on: nil, timeout: 20, input: nil)
                // Stopped meanwhile: the next start reads from the same offset, so using this would show it twice.
                guard !Task.isCancelled, cursor == (session, offset) else { return }
                if store.chatAgent(address) == .opencode, let current = store.terminals[address],
                   current.title != terminal?.title || current.cwd != terminal?.cwd {
                    nudge()
                    return
                }
                guard r.code == 0 else {
                    let err = String(decoding: r.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    let why = err.isEmpty ? "Couldn't read the conversation." : String(err.suffix(300))
                    if turns.isEmpty { phase = .failed(why) } else { stale = true }
                    return
                }
                if !apply(r.stdout) { return }
            } catch {
                // Leaving the chat cancels the read: not a failure to show.
                if Task.isCancelled || error is CancellationError { return }
                if turns.isEmpty { phase = .failed(error.localizedDescription) } else { stale = true }
                return
            }
        }
    }

    /// Returns true when the box has more to send right away.
    private func apply(_ data: Data) -> Bool {
        var lines = data.split(separator: UInt8(ascii: "\n"))
        guard !lines.isEmpty, let head = try? JSONValue.parse(Data(lines.removeFirst())) else { return false }
        let headSession = head["session"].string ?? ""
        let fresh = head["fresh"].bool ?? false || headSession != session
        if headSession != session { meta = nil }
        let listed = (head["models"].array ?? []).compactMap(ModelOption.init)
        if !listed.isEmpty { models = listed }
        if fresh {
            entries = []
            firstSeq = 0
            session = headSession
            offset = -1
            start = Int64(head["start"].double ?? 0)
            hasEarlier = start > 0
        }
        if let why = head["why"].string {
            if fresh { rebuild() }
            let agent = ProgramCatalog.info(store?.programKey(of: address))?.name ?? "Agent"
            if store?.chatAgent(address) == .opencode {
                phase = .unavailable(why == "ambiguous"
                    ? "Multiple OpenCode conversations match this terminal."
                    : "No OpenCode conversation matches this terminal.")
                return false
            }
            phase = .unavailable(why == "no-session"
                ? "No \(agent) conversation found for this terminal yet."
                : "\(agent) is ready in \(Names.folderName(store?.terminals[address]?.cwd ?? "")). Send a message to start.")
            return false
        }
        offset = Int64(head["next"].double ?? Double(offset))
        var added = false
        for line in lines {
            guard let e = try? JSONValue.parse(Data(line)), let entry = ChatEntry(line: e) else { continue }
            if case .meta(let m) = entry { meta = (meta ?? SessionMeta()).merged(m); continue }
            entries.append(entry); added = true
        }
        if fresh || added { rebuild() }
        phase = .ready
        stale = false
        return head["more"].bool ?? false
    }

    // shortcut: a reopened chat shows the model of the transcript's last reply until the next reply, upgrade when Claude Code records /model and /effort switches in a field
    func assume(_ m: SessionMeta) { meta = (meta ?? SessionMeta()).merged(m) }

    private func rebuild() {
        turns = ChatFold.turns(entries, firstSeq: firstSeq)
        revision += 1
    }
}

// MARK: Display helpers

enum ToolStyle {
    static func symbol(_ name: String) -> String {
        switch name.prefix(1).uppercased() + name.dropFirst() {
        case "Bash", "Shell", "BashOutput", "KillShell": "terminal"
        case "Read": "doc.text"
        case "Edit", "MultiEdit": "pencil"
        case "Write", "NotebookEdit": "square.and.pencil"
        case "Grep", "Glob", "ToolSearch": "magnifyingglass"
        case "WebSearch", "WebFetch": "globe"
        case "Agent", "Task", "SendMessage": "person.2"
        case "TodoWrite": "checklist"
        case "Skill": "sparkles"
        case "Workflow": "point.3.connected.trianglepath.dotted"
        default: name.hasPrefix("mcp__") ? "puzzlepiece.extension" : "wrench.and.screwdriver"
        }
    }

    /// "mcp__claude-artifacts__get_artifact" -> "claude-artifacts · get_artifact"
    static func title(_ name: String) -> String {
        guard name.hasPrefix("mcp__") else { return name }
        let parts = name.dropFirst(5).components(separatedBy: "__")
        return parts.count >= 2 ? "\(parts[0]) · \(parts.dropFirst().joined(separator: "__"))" : String(name.dropFirst(5))
    }

    static func duration(ms: Int) -> String {
        let s = ms / 1000
        if s < 60 { return "\(max(s, 1))s" }
        if s < 3600 { return "\(s / 60)m \(String(format: "%02d", s % 60))s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}

#if DEBUG
// A canned conversation for screenshots (HERDR_DEMO=1).
extension ChatModel {
    fileprivate func loadDemo() {
        let untouched = ProcessInfo.processInfo.environment["HERDR_DEBUG_FRESH"] == "1"
        let now = Date()
        // Older turns first, so the chat is several screens tall like a real one.
        let older: [ChatEntry] = (1...12).flatMap { i -> [ChatEntry] in [
            .user("Earlier request \(i): tidy up module \(i)", now.addingTimeInterval(Double(-4000 + i * 200))),
            .tool(id: "o\(i)", name: "Read", summary: "src/module\(i).ts", detail: "", at: nil),
            .result(id: "o\(i)", isError: false, output: "120 lines"),
            .text("Module \(i) is tidy now.\n\n" + (1...(i % 3 == 0 ? 40 : 6)).map { "- Change \($0): removed dead code and renamed a helper so call sites read better" }.joined(separator: "\n")),
            .duration(ms: 20_000 + i * 1000),
        ] }
        entries = older + [
            .user("Add a global time slider to the analytics dashboard so every chart shares one range", now.addingTimeInterval(-900)),
            .text("I'll start by looking at how the dashboard wires its charts together."),
            .tool(id: "a", name: "Read", summary: "~/projects/webapp/src/dashboard/Dashboard.tsx", detail: "", at: nil),
            .result(id: "a", isError: false, output: "214 lines"),
            .tool(id: "b", name: "Edit", summary: "~/projects/webapp/src/dashboard/useTimeRange.ts", detail: "", at: nil),
            .result(id: "b", isError: false, output: "Updated"),
            .tool(id: "c", name: "Edit", summary: "~/projects/webapp/src/dashboard/TimeSlider.tsx", detail: "+ export function TimeSlider({ range, onChange }: TimeSliderProps) {\n+   const [draft, setDraft] = useState(range);", at: nil),
            .result(id: "c", isError: false, output: "Updated with 48 additions and 3 removals"),
            .tool(id: "c2", name: "Bash", summary: "npm run typecheck", detail: "npm run typecheck", at: nil),
            .result(id: "c2", isError: true, output: "src/dashboard/useTimeRange.ts:41:9 error TS2322: Type 'string' is not assignable to type 'Range'."),
            .tool(id: "c3", name: "Bash", summary: "npm run typecheck", detail: "npm run typecheck", at: nil),
            .result(id: "c3", isError: false, output: "No errors"),
            .tool(id: "d", name: "Bash", summary: "Run the dashboard tests", detail: "npm test -- dashboard", at: nil),
            .result(id: "d", isError: false, output: "Tests: 42 passed, 42 total"),
            .text("""
            Every chart on the dashboard now follows **one shared time range**.

            **What changed**
            - A new `TimeSlider` sits in the dashboard header; dragging it updates every chart after a short debounce.
            - Charts read the range from `useTimeRange()` instead of keeping their own.

            | Chart | Before | After |
            |---|---|---|
            | Net flow | own range | shared |
            | Volume | own range | shared |
            | Latency | fixed 24h | shared |

            Tests pass (42/42). Want me to persist the range in the URL so links keep it?
            """),
            .duration(ms: 318_000),
            .user("Yes, put it in the URL", now.addingTimeInterval(-95)),
            .text("Adding a `range` query parameter and reading it on load."),
            .tool(id: "e", name: "Edit", summary: "~/projects/webapp/src/dashboard/useTimeRange.ts", detail: "", at: nil),
            .result(id: "e", isError: false, output: "Updated"),
            .tool(id: "f", name: "Bash", summary: "Type-check the project", detail: "npx tsc --noEmit", at: nil),
        ]
        if let reply = ProcessInfo.processInfo.environment["HERDR_DEBUG_REPLY"] {
            entries += [.user("Show me the result", now.addingTimeInterval(-60)), .text(reply), .duration(ms: 20_000)]
        }
        if untouched { entries = [] }
        rebuild()
        models = [
            ModelOption(id: "claude-opus-5-6", detail: "For complex work and everyday tasks"),
            ModelOption(id: "claude-fable-5-2", detail: "For your toughest challenges"),
            ModelOption(id: "claude-sonnet-5-6", detail: "Most efficient for simpler tasks"),
            ModelOption(id: "claude-haiku-5-5", detail: "Fastest for quick answers"),
            ModelOption(id: "claude-opus-5-5", isMain: false),
            ModelOption(id: "claude-sonnet-5-5", isMain: false),
        ]
        let known: SessionMeta? = switch untouched ? nil : store?.chatAgent(address) {
        case .codex: SessionMeta(model: "gpt-6.2-sol", effort: "medium", used: 104_922, window: 475_000)
        case .claude: SessionMeta(model: "claude-opus-5-5", effort: "medium", used: store?.attention(of: address) == .working ? 281_200 : 260_410)
        case .antigravity: SessionMeta(model: "gemini-4-neon", effort: "xhigh")
        case .omp, .opencode, nil: nil
        }
        if let seconds = ProcessInfo.processInfo.environment["HERDR_DEBUG_LATE_META"].flatMap(Double.init) {
            Task { try? await Task.sleep(for: .seconds(seconds)); meta = known }
        } else { meta = known }
        let agent = ProgramCatalog.info(store?.programKey(of: address))?.name ?? "Agent"
        phase = untouched ? .unavailable("\(agent) is ready in dotfiles. Send a message to start.") : .ready
        demoObserver = NotificationCenter.default.addObserver(forName: Self.demoNote, object: nil, queue: .main) { [weak self] n in
            guard let add = n.userInfo?["entries"] as? [ChatEntry], n.userInfo?["address"] as? String == self?.address else { return }
            MainActor.assumeIsolated {
                self?.entries += add
                self?.rebuild()
            }
        }
    }

    static let demoNote = Notification.Name("herdr.demoChat")
    /// Demo mode: append entries to an open Chat, as if the transcript grew.
    static func demoPost(_ address: String, _ entries: [ChatEntry]) {
        NotificationCenter.default.post(name: demoNote, object: nil, userInfo: ["address": address, "entries": entries])
    }
}
#endif
