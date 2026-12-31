import Foundation
import HerdrKit

extension AppStore {
    /// HERDR_DEMO=1 (DEBUG builds only): fake data for screenshots.
    static var isDemoMode: Bool {
        #if DEBUG
        isDemo
        #else
        false
        #endif
    }
}

#if DEBUG

// Demo content for screenshots before the real store lands.
// Launch with HERDR_DEMO=1 (e.g. SIMCTL_CHILD_HERDR_DEMO=1 xcrun simctl launch ...).

extension AppStore {
    static var isDemo: Bool { ProcessInfo.processInfo.environment["HERDR_DEMO"] == "1" }

    func loadDemo() {
        let now = Date().timeIntervalSince1970 * 1000
        let longTitle = ProcessInfo.processInfo.environment["HERDR_DEBUG_TITLE"]
        func rec(_ addr: String, title: String, cwd: String, space: String?, tab: String?, status: String?,
                 app: String? = "claude-code", argv: [String] = ["claude"], parent: String? = nil,
                 cols: Int = 133, rows: Int = 33, turn: Int = 3, agoMin: Double = 2, name: String? = nil) -> TerminalRecord {
            var labels: [String: JSONValue] = [:]
            if let space { labels["herdr.space"] = .string(space) }
            if let tab { labels["herdr.tab"] = .string(tab) }
            var o: [String: JSONValue] = [
                "address": .string(addr), "state": "live", "title": .string(status == nil ? title : longTitle ?? title), "cwd": .string(cwd),
                "argv": .array(argv.map(JSONValue.string)), "labels": .object(labels),
                "foreground": .object(["cwd": .string(cwd), "argv": .array(argv.map(JSONValue.string))]),
                "cols": .number(Double(cols)), "rows": .number(Double(rows)), "turn": .number(Double(turn)),
                "status_ms": .number(now - agoMin * 60_000), "created_ms": .number(now - 3_600_000), "keep": true,
                "pid": .number(Double(2_400_000 + (Int(addr.dropFirst()) ?? 0))),
            ]
            if let status { o["status"] = .object(["state": .string(status), "app": app.map(JSONValue.string) ?? .null]) }
            if let parent { o["parent"] = .string(parent) }
            if let name { o["name"] = .string(name) }
            return TerminalRecord(raw: .object(o))
        }
        let h = "/home/dev/projects"
        let qd = "sp0e8740efde1fda7f685c0830eccaf96", hi = "sp949e2b1c0f3a4d7e8b6c5a4f3e2d1c0b", df = "sp3c1d9a7e5b2f4c6d8e0a1b3c5d7e9f1a", hm = "sp7a5b3c1d9e8f7a6b5c4d3e2f1a0b9c8d"
        let records = [
            rec("t14", title: "✻ Global time slider for analytics dashboard", cwd: "\(h)/webapp", space: qd, tab: "tbe1c617622ecfb9c2bc24abdb3c5c02e3", status: "working", agoMin: 1),
            rec("t21", title: "Explore chart components", cwd: "\(h)/webapp", space: qd, tab: "tbe1c617622ecfb9c2bc24abdb3c5c02e3", status: "working", parent: "t14", agoMin: 0.5, name: "Explore"),
            rec("t27", title: "Check chart axes", cwd: "\(h)/webapp", space: qd, tab: nil, status: "working", parent: "t21", agoMin: 0.2, name: "Check axes"),
            rec("t23", title: "dev@my-box: ~/projects/webapp", cwd: "\(h)/webapp", space: qd, tab: "tbe1c617622ecfb9c2bc24abdb3c5c02e3", status: nil, app: nil, argv: ["bash"], cols: 66, rows: 16),
            rec("t15", title: "Migrate auth to OAuth device flow", cwd: "\(h)/herdr-ios", space: hi, tab: "tb11aa22bb33cc44dd55ee66ff77889900", status: "blocked", agoMin: 4),
            rec("t16", title: "Fix flaky e2e tests in CI", cwd: "\(h)/webapp", space: qd, tab: "tb2b3c4d5e6f708192a3b4c5d6e7f80910", status: "done", app: "codex", argv: ["codex"], agoMin: 12),
            rec("t18", title: "Tidy nvim config", cwd: "/home/dev/dotfiles", space: df, tab: "tb3c4d5e6f708192a3b4c5d6e7f8091021", status: "idle",
                argv: Self.demoBypass ? ["claude", "--allow-dangerously-skip-permissions"] : ["claude"], turn: 9, agoMin: 180),
            rec("t17", title: "dev@my-box: ~/projects/herdr-ios", cwd: "\(h)/herdr-ios", space: hi, tab: "tb4d5e6f708192a3b4c5d6e7f809102132", status: nil, app: nil, argv: ["bash"], cols: 120, rows: 30),
            rec("t20", title: "htop", cwd: "/home/dev", space: nil, tab: nil, status: nil, app: nil, argv: ["htop"], cols: 120, rows: 40),
            rec("t22", title: "docker compose logs -f", cwd: "\(h)/webapp/api", space: nil, tab: nil, status: nil, app: nil, argv: ["docker", "compose", "logs", "-f"]),
        ]
        terminals = Dictionary(uniqueKeysWithValues: records.map { ($0.address, $0) })
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_AGY"] == "1" {
            terminals["t26"] = rec("t26", title: "Run tests", cwd: "\(h)/webapp", space: nil, tab: nil, status: "idle", app: "antigravity", argv: ["agy"])
        }
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_OPENCODE"] == "1" {
            terminals["t25"] = rec("t25", title: "OC | Run tests", cwd: "\(h)/webapp", space: nil, tab: nil, status: "idle", app: "opencode", argv: ["opencode"])
        }
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_OMP"] == "1" {
            terminals["t24"] = rec("t24", title: "Run tests", cwd: "\(h)/webapp", space: nil, tab: nil, status: "idle", app: "omp", argv: ["omp"])
        }
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_STARTUP_PROMPT"] == "1" {
            terminals["t16"]?.raw["status"] = .null
            terminals["t16"]?.raw["records"] = ["startup/trust": ["app": "codex", "kind": "permission", "state": "blocked"]]
            terminals["t16"]?.raw["cols"] = 60
        }

        func pane(_ t: String, _ rect: PaneRect = .whole) -> PaneRef { PaneRef(id: "p" + t, terminal: t, mod: nil, modProps: .null, rect: rect) }
        var spaces = [
            SpaceRef(id: qd, name: "", folder: "\(h)/webapp", tabs: [
                TabRef(id: "tbe1c617622ecfb9c2bc24abdb3c5c02e3", name: "Global time slider", panes: [
                    pane("t14", PaneRect(x: 0, y: 0, width: 0.5, height: 1)),
                    pane("t21", PaneRect(x: 0.5, y: 0, width: 0.5, height: 0.5)),
                    pane("t23", PaneRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)),
                ]),
                TabRef(id: "tb2b3c4d5e6f708192a3b4c5d6e7f80910", name: "Flaky e2e", panes: [pane("t16")]),
            ]),
            SpaceRef(id: hi, name: "herdr-ios", folder: "\(h)/herdr-ios", tabs: [
                TabRef(id: "tb11aa22bb33cc44dd55ee66ff77889900", name: "OAuth", panes: [pane("t15")]),
                TabRef(id: "tb4d5e6f708192a3b4c5d6e7f809102132", name: "", panes: [pane("t17")]),
            ]),
            SpaceRef(id: df, name: "dotfiles", folder: "/home/dev/dotfiles", tabs: [
                TabRef(id: "tb3c4d5e6f708192a3b4c5d6e7f8091021", name: longTitle == nil ? "nvim" : "", panes: [pane("t18")]),
            ]),
            SpaceRef(id: hm, name: "", folder: "", tabs: []),
        ]
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_MOD_TABS"] == "1" {
            func mods(_ id: String) -> TabRef {
                TabRef(id: id, name: "Widgets", panes: [PaneRef(id: "p" + id, terminal: nil, mod: "usage", modProps: .null, rect: .whole)])
            }
            spaces[2].tabs.append(mods("tbmod1"))
            spaces.append(SpaceRef(id: "spmods", name: "widgets", folder: "", tabs: [mods("tbmod2")]))
        }
        let web = "\(h)/webapp"
        let checkout = SpaceTree.Checkout(top: web, common: web + "/.git", branch: "main")
        spaceGit = [web: checkout, web + "/api": checkout]
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_WORKTREES"] == "1" {
            let charts = "\(h)/charts", docs = "\(h)/guides"
            spaces.insert(SpaceRef(id: "spguides", name: "Guides", folder: docs, tabs: []), at: 1)
            spaces.append(SpaceRef(id: "spcharts", name: "Charts", folder: charts, tabs: []))
            spaceGit[charts] = .init(top: charts, common: checkout.common, branch: "feature/charts")
            spaceGit[docs] = .init(top: docs, common: "\(h)/manual/.bare", branch: "Guides")
        }
        tree = SpaceTree(spaces)
        hello = HelloInfo(coreID: "c0ffee42deadbeef", coreName: "my-box", version: "0.1.14", methods: [])
        home = "/home/dev"
        if machines.isEmpty { machines = [MachineConfig(label: "my-box", host: "my-box.local", user: "dev")] }
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_SECOND_MACHINE"] == "1",
           !machines.contains(where: { $0.host == "192.0.2.1" }) {
            machines.append(MachineConfig(label: "Offline", host: "192.0.2.1", user: "dev"))
        }
        activeMachineID = machines.first?.id
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_KEEP_VIEWS"] != "1" { terminalViews = []; selectedTabBySpace = [:]; lastPaneByTab = [:] }
        phase = .connected
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_FAILED_TAP"] == "1", var machine = activeMachine {
            machines[0].coreID = hello?.coreID
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(15))
                machine.port = 0
                connect(to: machine)
                receive(PushTarget(address: "t14", coreID: hello?.coreID))
                try? await Task.sleep(for: .seconds(1))
                if case .failed = phase { phase = .connected }
            }
        }
        if let address = ProcessInfo.processInfo.environment["HERDR_DEBUG_ALERT"] {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(15))
                if address.isEmpty {
                    receive(PushTarget(address: "t1", coreID: nil))
                    return
                }
                toast("Demo alert", body: nil, level: "blocked", address: address, duration: 120)
            }
        }
    }
}

extension AppStore {
    /// Demo send: Chat shows the prompt, the agent works for a few seconds, then answers.
    /// Lets the composer → turns → reply path run in the simulator without a box.
    func demoSend(_ address: String, text: String) async throws {
        try await Task.sleep(for: .milliseconds(300))
        if text == "timeout-send" { throw HerdrError(kind: "timeout", message: "Demo timeout") }
        if text.contains("fail-send") { throw DemoError() }
        if Self.demoPicker[address] == .fullAccess { try demoKeys(address, ["1"]); return }
        let now = Date()
        if programKey(of: address) == "codex", text == "/model" || text == "/permissions" { Self.demoPicker[address] = text == "/model" ? .model : .permissions; return }
        if text.contains(/^\/[a-z]+( |$)/) { ChatModel.demoPost(address, [.command(text)]); return }
        ChatModel.demoPost(address, [.user(text, now)])
        setDemoStatus(address, "working")
        let images = text.split(separator: "\n").filter { $0.contains("/.herdr-pocket/attachments/") }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            ChatModel.demoPost(address, images.isEmpty
                ? [.text("Looking into it."), .tool(id: "demo\(now.timeIntervalSince1970)", name: "Bash", summary: "Run the tests", detail: "", at: now)]
                : [.text("Looking at the \(images.count == 1 ? "screenshot" : "\(images.count) screenshots").")]
                    + images.map { .tool(id: "demo\($0)", name: "Read", summary: String($0.split(separator: "/").suffix(3).joined(separator: "/")), detail: "", at: now) })
            try? await Task.sleep(for: .seconds(2))
            ChatModel.demoPost(address, [.text("Done. **All 42 tests pass.**\n\nSecond paragraph that should not be spoken."), .duration(ms: 3800)])
            self.setDemoStatus(address, "done")
        }
    }

    func demoWriteFile(_ progress: @MainActor (Double) -> Void) async throws {
        try await Task.sleep(for: .milliseconds(400))
        progress(0.6)
        try await Task.sleep(for: .milliseconds(400))
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_UPLOAD_FAIL"] == "1" { throw DemoError() }
    }

    private static var demoModes: [String: PermissionMode] = [:]
    private static var demoFooterReads: [String: Int] = [:]
    private enum DemoPicker { case model, effort, permissions, fullAccess }
    private static var demoPicker: [String: DemoPicker] = ProcessInfo.processInfo.environment["HERDR_DEBUG_CODEX_CONFIRM"] == "1" ? ["t16": .fullAccess] : [:]
    private static var demoPermission: [String: String] = [:]
    private static var demoBypass: Bool { ProcessInfo.processInfo.environment["HERDR_DEBUG_BYPASS"] == "1" }

    private static var changeQuestion = ProcessInfo.processInfo.environment["HERDR_DEBUG_CHANGE_QUESTION"] == "1"

    func demoRead(_ address: String, lines: Int) throws -> String {
        if lines == 0, terminals[address]?.raw["records"]["startup/trust"].isNull == false {
            return """
              Folder access
              /path/to/folder

              Trust this folder? Codex can read, edit, and run files
              here, subject to your permission settings. Folder settings
              can run code automatically, even without a model request.
              Continue only if you trust these files. Your trust
              decision will be saved.

            › 1. Trust and continue
              2. Back to Agent Command Center

              enter continue · esc back · ⌃c quit
            """
        }
        if address == "t15", terminals[address]?.statusWord == "blocked" {
            if let question = ProcessInfo.processInfo.environment["HERDR_DEBUG_QUESTION"] { return question }
            if input(address).sending { Self.changeQuestion = false }
            let long = ProcessInfo.processInfo.environment["HERDR_DEBUG_CHANGE_QUESTION"] == "1" && !Self.changeQuestion
            let command = Self.changeQuestion ? "npm run lint" : "npm run test -- --runInBand"
            let details = long ? "\nRun the test suite\nWorking directory: webapp\nPackage manager: npm" : ""
            return """
            Bash command
            \(command)\(details)

            Do you want to proceed?
            ❯ 1. Yes
              2. Yes, and don't ask again for npm run test commands
              3. No, and tell Claude what to do differently (esc)
            """
        }
        guard lines == 0, terminals[address]?.statusWord != "blocked" else { throw DemoError() }
        if let list = Self.demoPicker[address] {
            let screen: String
            switch list {
            case .model:
                screen = "  Select Model and Effort\n\n› 1. GPT-6.3 Astra            Our most capable and intuitive model.\n  2. GPT-6.2 Sol (current)    Fast, go-to model for coding and everyday work."
            case .effort:
                screen = "  Select Reasoning Level\n\n  1. Low               Fast responses with lighter reasoning\n› 2. Medium (current)  Balances speed and reasoning depth for everyday tasks\n  3. High              Greater reasoning depth for complex problems"
            case .permissions:
                let current = Self.demoPermission[address] ?? "2"
                let rows = [("1", "Ask for approval", "Read and edit workspace files and run commands"),
                            ("2", "Approve for me", "Only ask for actions detected as potentially unsafe"),
                            ("3", "Full Access", "Use with caution"),
                            ("4", "Read Only", "Read workspace files")]
                screen = "  Update Model Permissions\n\n" + rows.map { key, title, detail in
                    "\(key == current ? "›" : " ") \(key). \(title)\(key == current ? " (current)" : "")  \(detail)"
                }.joined(separator: "\n")
            case .fullAccess:
                screen = """
                  Enable full access?
                  When Codex runs with full access, it can edit any file on your
                  computer and run commands with network, without your approval.
                  Exercise caution when enabling full access. This significantly
                  increases the risk of data loss, leaks, or unexpected behavior.

                › 1. Yes, continue anyway  Apply full access for this session
                  2. Cancel                Go back without enabling full access
                """
            }
            return screen + "\n\n  enter select · esc back"
        }
        let mode = Self.demoModes[address] ?? .acceptEdits
        if mode == .plan, let question = ProcessInfo.processInfo.environment["HERDR_DEBUG_QUESTION"] {
            if Self.demoFooterReads[address, default: 0] > 0 { return question }
            Self.demoFooterReads[address] = 1
        }
        let banner = ProcessInfo.processInfo.environment["HERDR_DEBUG_FRESH"] == "1" ? "▝▜██████▀  Opus 5.6 with medium effort · Claude Team\n\n" : ""
        if let limit = ProcessInfo.processInfo.environment["HERDR_DEBUG_MODE_READS"].flatMap(Int.init) {
            guard Self.demoFooterReads[address, default: 0] < limit else { return banner + "❯ " }
            Self.demoFooterReads[address, default: 0] += 1
        }
        return banner + "❯ \n  \(mode == .manual || mode == .plan ? "⏸" : "⏵⏵") \(mode.rawValue) on (shift+tab to cycle)"
    }

    func demoKeys(_ address: String, _ keys: [String]) throws {
        if address == "t15", terminals[address]?.statusWord == "blocked" {
            setDemoStatus(address, "working")
            return
        }
        if terminals[address]?.raw["records"]["startup/trust"].isNull == false, keys == ["1"] || keys == ["2"] {
            terminals[address]?.raw["records"] = [:]
            terminals[address]?.raw["status"] = ["app": "codex", "state": "idle"]
            return
        }
        if let list = Self.demoPicker[address] {
            switch list {
            case .model: Self.demoPicker[address] = keys == ["esc"] ? nil : .effort
            case .effort: Self.demoPicker[address] = keys == ["esc"] ? .model : nil
            case .permissions:
                if keys == ["3"] { Self.demoPicker[address] = .fullAccess; return }
                if keys != ["esc"] { Self.demoPermission[address] = keys.first }
                Self.demoPicker[address] = nil
            case .fullAccess:
                if keys == ["1"] { Self.demoPermission[address] = "3" }
                Self.demoPicker[address] = keys == ["1"] ? nil : .permissions
            }
            return
        }
        guard keys == ["shift+tab"] else { throw DemoError() }
        var cycle: [PermissionMode] = [.manual, .acceptEdits, .plan]
        if Self.demoBypass { cycle.append(.bypass) }
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_NO_AUTO"] != "1" { cycle.append(.auto) }
        let i = cycle.firstIndex(of: Self.demoModes[address] ?? .acceptEdits)!
        Self.demoModes[address] = cycle[(i + 1) % cycle.count]
    }

    struct DemoError: LocalizedError { var errorDescription: String? { "Demo send failed" } }

    func setDemoStatus(_ address: String, _ word: String) {
        guard let r = terminals[address], var o = r.raw.object else { return }
        var st = o["status"]?.object ?? [:]
        st["state"] = .string(word)
        o["status"] = .object(st)
        terminals[address] = TerminalRecord(raw: .object(o))
    }
}

enum DemoData {
    /// A plausible first paint for the terminal screen (VT bytes).
    static func screen(for address: String, record: TerminalRecord?) -> [UInt8] {
        if address == "t15", record?.statusWord == "blocked", let question = ProcessInfo.processInfo.environment["HERDR_DEBUG_QUESTION"] {
            return Array(question.replacingOccurrences(of: "\n", with: "\r\n").utf8)
        }
        let cols = record?.cols ?? 133
        let e = "\u{1b}["
        let dim = "\(e)38;5;8m", reset = "\(e)0m", orange = "\(e)38;2;217;119;87m", bold = "\(e)1m"
        let green = "\(e)32m", yellow = "\(e)33m", blue = "\(e)34m", cyan = "\(e)36m", red = "\(e)31m"
        var s = "\(e)H\(e)2J"
        func line(_ t: String = "") { s += t + "\r\n" }
        func box(_ title: String, _ body: [String]) {
            let w = min(cols - 2, 120)
            line("\(dim)╭\(String(repeating: "─", count: w))╮\(reset)")
            line("\(dim)│\(reset) \(title)")
            for b in body { line("\(dim)│\(reset) \(b)") }
            line("\(dim)╰\(String(repeating: "─", count: w))╯\(reset)")
        }
        if record?.statusWord == nil {
            let cwd = record?.cwd.replacingOccurrences(of: "/home/dev", with: "~") ?? "~"
            line("\(green)dev@my-box\(reset):\(blue)\(cwd)\(reset)$ git status")
            line("On branch \(bold)main\(reset)")
            line("Your branch is up to date with 'origin/main'.")
            line()
            line("Changes not staged for commit:")
            line("  \(red)modified:   App/Sources/UI/TerminalScreen.swift\(reset)")
            line("  \(red)modified:   App/Sources/UI/Theme.swift\(reset)")
            line()
            line("\(green)dev@my-box\(reset):\(blue)\(cwd)\(reset)$ ls")
            line("\(blue)App\(reset)  \(blue)Packages\(reset)  \(blue)docs\(reset)  project.yml  \(blue)scripts\(reset)  README.md")
            s += "\(green)dev@my-box\(reset):\(blue)\(cwd)\(reset)$ "
            return Array(s.utf8)
        }
        box("\(orange)✻\(reset) \(bold)Welcome to Claude Code\(reset)", ["", "  \(dim)/help for help, /status for your current setup\(reset)", "", "  \(dim)cwd: \(record?.cwd ?? "~")\(reset)"])
        line()
        line("\(dim)>\(reset) Add a global time slider to the analytics dashboard so every chart shares one range")
        line()
        line("\(orange)⏺\(reset) I'll start by looking at how the dashboard wires its charts together.")
        line()
        line("\(orange)⏺\(reset) \(bold)Read\(reset)(src/dashboard/Dashboard.tsx)")
        line("  ⎿  Read \(bold)214\(reset) lines")
        line()
        line("\(orange)⏺\(reset) \(bold)Search\(reset)(pattern: \"useTimeRange\", path: \"src\")")
        line("  ⎿  Found \(bold)7\(reset) files")
        line()
        line("\(orange)⏺\(reset) \(bold)Update\(reset)(src/dashboard/TimeSlider.tsx)")
        line("  ⎿  Updated src/dashboard/TimeSlider.tsx with \(green)48 additions\(reset) and \(red)3 removals\(reset)")
        line("     \(dim)12\(reset) \(green)+ export function TimeSlider({ range, onChange }: TimeSliderProps) {\(reset)")
        line("     \(dim)13\(reset) \(green)+   const [draft, setDraft] = useState(range);\(reset)")
        line("     \(dim)14\(reset) \(green)+   const commit = useDebouncedCallback(onChange, 120);\(reset)")
        line()
        if record?.statusWord == "blocked" {
            box("\(bold)Bash command\(reset)", ["", "  \(cyan)npm run test -- --runInBand\(reset)", "  Run the test suite", "",
                                                "Do you want to proceed?", "\(cyan)❯ 1. Yes\(reset)", "  2. Yes, and don't ask again for npm run test commands", "  3. No, and tell Claude what to do differently \(dim)(esc)\(reset)"])
        } else {
            line("\(yellow)✶\(reset) \(yellow)Wiring the slider into chart queries…\(reset) \(dim)(42s · ↓ 1.9k tokens · esc to interrupt)\(reset)")
            line()
            box("\(dim)>\(reset) ", [])
            line("  \(dim)⏵⏵ accept edits on (shift+tab to cycle)\(reset)")
        }
        return Array(s.utf8)
    }
}
#endif
