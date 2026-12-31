import SwiftUI
import UIKit
import CryptoKit
import Network
import HerdrKit

enum ConnectionPhase: Equatable {
    case idle
    case connecting(String)            // human step: "Opening SSH", "Saying hello"...
    case connected
    case failed(String)                // message shown to the user, with retry
}

@MainActor
@Observable
final class AppStore {
    // MARK: Connection
    var machines: [MachineConfig] {
        didSet { MachineConfig.save(machines, to: defaults) }
    }
    var activeMachineID: UUID? {
        didSet { defaults.set(activeMachineID?.uuidString, forKey: "activeMachine") }
    }
    var phase: ConnectionPhase = .idle
    var hello: HelloInfo?
    /// Last stderr from the remote, for the failure screen.
    var diagnostics: String = ""

    // MARK: Live state
    var terminals: [String: TerminalRecord] = [:]
    var doc: LayoutDoc = LayoutDoc(value: .null, version: 0)
    var tree = SpaceTree([])
    var spaceGit: [String: SpaceTree.Checkout] = [:]
    @ObservationIgnored private var gitPlaces: (spaces: Set<String>, terminals: [String: String])?
    @ObservationIgnored private var spaceGitTask: Task<Void, Never>?
    /// Remote $HOME, learned at connect (for names).
    var home: String = "~"

    // MARK: Per-device view state
    var selectedSpaceID: String? { didSet { persistView() } }
    var selectedTabBySpace: [String: String] = [:] { didSet { persistView() } }
    /// The pane last looked at in each tab.
    var lastPaneByTab: [String: String] = [:] { didSet { persistView() } }
    /// Terminals whose page opens in the terminal view; every other agent opens in Chat.
    var terminalViews: Set<String> = [] { didSet { persistView() } }
    /// Terminal screen currently on screen (marks it seen).
    private var visibleTarget: PushTarget?
    var visibleTerminal: String? {
        get { visibleTarget?.coreID == hello?.coreID ? visibleTarget?.address : nil }
        set {
            visibleTarget = newValue.map { PushTarget(address: $0, coreID: hello?.coreID) }
            if let newValue { markSeen(newValue) }
        }
    }

    /// Toasts (in-app notifications; mods' notify() lands here too).
    struct Toast: Identifiable, Equatable {
        var id = UUID(); var title: String; var body: String?; var level: String = "info"
        /// Terminal the toast is about: tapping it opens that terminal.
        var target: PushTarget?
        /// Seconds on screen; nil = the level's default.
        var duration: Double? = nil
    }
    var toasts: [Toast] = []
    /// A terminal the UI should open (tapped alert); the navigator clears it.
    var pendingOpen: PushTarget?

    func destination(_ target: PushTarget) -> PushTarget.Decision {
        let connected = phase == .connected ? activeMachineID.map { ($0, hello?.coreID ?? "") } : nil
        return target.decide(machines: machines, connected: connected, live: terminals[target.address]?.isLive == true)
    }

    func receive(_ target: PushTarget) {
        pendingOpen = nil
        switch destination(target) {
        case .connect(let machine):
            if case .connecting = phase, activeMachineID == machine.id {
                pendingOpen = target
                return
            }
            connect(to: machine)
            pendingOpen = target
        case .open:
            pendingOpen = target
        case .unknownMachine:
            toast("Couldn’t open the agent", body: "The machine that sent this notification isn’t saved on this iPhone.", level: "warning")
        case .terminalGone:
            toast("Couldn’t open the agent", body: "The terminal in this notification has already closed.", level: "warning")
        case .identifyMachines:
            toast("Couldn’t open the agent", body: "Connect to each machine once so we can identify the sender.", level: "warning")
        case .updateNotifier:
            toast("Couldn’t open the agent",
                  body: "We can’t tell which machine sent this. Connect to each machine and tap Settings → Notifications → Update notifier on [machine].",
                  level: "warning", address: nil, duration: 8)
        }
    }

    /// Attention words and seen state, persisted per machine.
    private(set) var attentionState = AttentionTracker()

    // MARK: Private connection state
    @ObservationIgnored private var client: HerdrClient?
    @ObservationIgnored private var subscription: EventSubscription?
    /// Bumped per connection attempt; callbacks from older ones are dropped.
    private(set) var generation = 0
    @ObservationIgnored private var inputs: [String: AgentInput] = [:]
    @ObservationIgnored private var connectTask: Task<Void, Never>?
    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundTask: Task<Void, Never>?
    @ObservationIgnored private var recovery = Reconnection()
    @ObservationIgnored private var deadlineTask: Task<Void, Never>?
    @ObservationIgnored private var probeTask: Task<Void, Never>?
    @ObservationIgnored private var lastFailure = "Lost the core"
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var receivedPath = false
    @ObservationIgnored private var sceneActive = true
    /// Skip alerts until the first snapshot after a connect has been absorbed.
    @ObservationIgnored private var alertsArmed = false
    @ObservationIgnored private var docRefresh: Task<Void, Never>?
    @ObservationIgnored private var docRefreshAgain = false
    @ObservationIgnored private var docGeneration = -1
    @ObservationIgnored private var saveAttentionTask: Task<Void, Never>?
    @ObservationIgnored private var restoringView = false
    @ObservationIgnored private var cachedPublicKey: String?
    private let defaults = UserDefaults.standard
    private var ultracodeAgents = UserDefaults.standard.stringArray(forKey: "ultracodeAgents") ?? []

    init() {
        let saved = MachineConfig.load(from: defaults)
        machines = saved.machines
        let active = defaults.string(forKey: "activeMachine").flatMap(UUID.init(uuidString:))
        activeMachineID = saved.machines.first { $0.id == active }?.id ?? saved.machines.first?.id
        if saved.hadErrors {
            toast("Some saved machines could not be read", level: "warning")
        }
        loadMachineState()
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                guard self.receivedPath else { self.receivedPath = true; return }
                guard self.sceneActive, path.status == .satisfied else { return }
                self.perform(self.recovery.resume(foreground: false, now: .now))
            }
        }
        monitor.start(queue: .main)
        #if DEBUG
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_AUTOCONNECT"] == "1", let m = currentMachine() {
            connect(to: m)
        }
        #endif
    }

    // MARK: Lifecycle

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            markSeenVisible()
            guard !sceneActive else { return }
            sceneActive = true
            backgroundTask?.cancel(); backgroundTask = nil
            perform(recovery.resume(foreground: true, now: .now))
        case .background:
            sceneActive = false
            reconnectTask?.cancel()
            deadlineTask?.cancel(); deadlineTask = nil
            saveAttentionNow()
            guard client != nil, backgroundTask == nil else { return }
            // iOS kills sockets in the background: close cleanly after a short grace.
            let bgID = UIApplication.shared.beginBackgroundTask(withName: "herdr.disconnect")
            backgroundTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled, let self, !self.sceneActive, self.client != nil {
                    self.dropConnection(phase: .idle)
                    self.recovery.suspend()
                }
                UIApplication.shared.endBackgroundTask(bgID)
            }
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    private func cancelPendingOpen(_ reason: String) {
        guard pendingOpen != nil else { return }
        pendingOpen = nil
        toast("Couldn’t open the agent", body: reason, level: "warning")
    }

    func connect(to machine: MachineConfig) {
        cancelPendingOpen("A new connection was started.")
        if !machines.contains(where: { $0.id == machine.id }) { machines.append(machine) }
        if activeMachineID != machine.id {
            dropConnection(phase: .idle)
            flushAttentionSave()
            activeMachineID = machine.id
            clearLiveState()
            loadMachineState()
        }
        recovery.begin()
        deadlineTask?.cancel(); deadlineTask = nil
        startConnect(machine, reconnecting: false)
    }

    func reconnect() {
        guard let m = currentMachine() else { return }
        if unknownHostKey != nil { cancelPendingOpen("The host key wasn’t approved.") }
        recovery.begin()
        deadlineTask?.cancel(); deadlineTask = nil
        startConnect(m, reconnecting: hello != nil)
    }

    func disconnect() {
        cancelPendingOpen("The connection was cancelled.")
        recovery.disconnect()
        dropConnection(phase: .idle)
    }

    func saveMachine(_ m: MachineConfig, password: String?) {
        let old = machines.first { $0.id == m.id }
        if let i = machines.firstIndex(where: { $0.id == m.id }) { machines[i] = m } else { machines.append(m) }
        if let password { KeyStore.setPassword(password, for: m.id) }
        if activeMachineID == nil { activeMachineID = m.id }
        guard let old else { return }
        let moved = (old.host, old.port, old.user) != (m.host, m.port, m.user)
        // The same address on another box is another terminal.
        if moved { if m.id == activeMachineID { terminalViews = [] } else { defaults.removeObject(forKey: "view." + m.id.uuidString) } }
        if moved, m.id == activeMachineID {
            disconnect()
            saveAttentionTask?.cancel(); saveAttentionTask = nil
            defaults.removeObject(forKey: "attention." + m.id.uuidString)
            clearLiveState()
        }
    }

    private func makeClient(_ m: MachineConfig) throws -> HerdrClient {
        let auth: CitadelTransport.Auth
        if m.usePassword, let password = KeyStore.password(for: m.id) {
            auth = .password(password)
        } else {
            auth = .key(try KeyStore.machineKey(for: m.id) ?? KeyStore.signingKey())
        }
        let pinned = try HostKeys.pinned(host: m.host, port: m.port)
        return HerdrClient(transport: CitadelTransport(host: m.host, port: m.port, user: m.user, auth: auth, pinned: pinned))
    }

    func removeMachine(_ id: UUID) {
        guard let m = machines.first(where: { $0.id == id }) else { return }
        let shared = m.coreID != nil && machines.contains { $0.id != id && $0.coreID == m.coreID }
        if !shared && !Self.isDemoMode {
            let client = Result { try makeClient(m) }
            Task {
                do {
                    let c = try client.get()
                    defer { c.close() }
                    try await Push.shared.unregister(m, from: self, using: c)
                } catch {
                    toast("Notifications may continue", body: "Could not unregister this phone on \(m.label).", level: "warning")
                }
            }
        }
        if id == activeMachineID {
            disconnect()
            saveAttentionTask?.cancel(); saveAttentionTask = nil
            clearLiveState()
            activeMachineID = machines.first { $0.id != id }?.id
            loadMachineState()
        }
        machines.removeAll { $0.id == id }
        KeyStore.setPassword(nil, for: id)
        try? KeyStore.setMachineKey(nil, for: id)
        HostKeys.forget(host: m.host, port: m.port)
        for k in ["attention.", "view.", "home."] { defaults.removeObject(forKey: k + id.uuidString) }
    }

    /// The app's own SSH public key, OpenSSH one-line form ("ssh-ed25519 AAAA... herdr-ios").
    func publicKeyLine() -> String {
        if let k = cachedPublicKey { return k }
        let k = KeyStore.publicKeyLine()
        if !k.isEmpty { cachedPublicKey = k }
        return k
    }

    /// Adds the machine a `scripts/pair.sh` code describes, with its own key and its host key pinned, and connects.
    func pair(_ offer: PairingOffer) throws {
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: offer.seed)
        let m = machines.first { $0.host == offer.host && $0.port == offer.port && $0.user == offer.user }
            ?? MachineConfig(label: offer.host, host: offer.host, port: offer.port, user: offer.user)
        // A code never replaces a pinned host key: that is what a Mismatch guards against.
        if let pinned = try HostKeys.pinned(host: offer.host, port: offer.port), pinned != offer.hostKey {
            throw HerdrError(code: -1, kind: "host_key_differs",
                             message: "The code's host key (\(HostKeys.fingerprint(offer.hostKey))) differs from the one pinned for \(offer.host) (\(HostKeys.fingerprint(pinned))). If the machine was reinstalled, forget its host key in Settings first.")
        }
        // Pin before the key: if the key write fails, the old key stays (Keychain updates in place).
        try HostKeys.pin(offer.hostKey, host: offer.host, port: offer.port)
        try KeyStore.setMachineKey(key, for: m.id)
        var saved = m
        saved.usePassword = false
        saveMachine(saved, password: nil)
        connect(to: saved)
    }

    /// The public key a machine is reached with: its own from pairing, else the app key.
    func publicKeyLine(for machine: UUID) -> String {
        if let k = try? KeyStore.machineKey(for: machine) { return KeyStore.publicKeyLine(for: k.publicKey, comment: "herdr-pocket-pair") }
        return publicKeyLine()
    }

    func isPaired(_ machine: UUID) -> Bool { (try? KeyStore.machineKey(for: machine)) != nil }

    /// Replace the app key with a pasted OpenSSH ed25519 private key.
    func importPrivateKey(_ text: String) throws {
        try KeyStore.importPrivateKey(text)
        cachedPublicKey = nil
    }

    /// Forget a machine's pinned host key (after a legitimate reinstall).
    func forgetHostKey(_ machine: MachineConfig) { HostKeys.forget(host: machine.host, port: machine.port) }

    /// The pinned host key fingerprint (SHA256:…), nil before the first connect.
    func hostKeyFingerprint(_ machine: MachineConfig) -> String? { HostKeys.pinnedFingerprint(host: machine.host, port: machine.port) }

    /// The last connect failed because the host key changed.
    private(set) var hostKeyMismatch = false

    /// The last connect stopped at a host seen for the first time; its key waits for approval.
    private(set) var unknownHostKey: HostKeys.Unknown?

    /// Pins the approved first-seen host key and connects again.
    func trustHostKey(_ key: HostKeys.Unknown) {
        do {
            try HostKeys.pin(key.line, host: key.host, port: key.port)
        } catch {
            cancelPendingOpen("The host key couldn’t be saved.")
            phase = .failed("Couldn't save the host key: \(error.localizedDescription)")
            return
        }
        unknownHostKey = nil
        reconnect()
    }

    /// Pull-to-refresh / screens that want a step index rather than text.
    /// 0 SSH, 1 starting core, 2 hello, 3 events + layout; -1 when not connecting.
    private(set) var connectStep = -1

    // MARK: Derived views

    var spaceRows: [SpaceTree.Row] {
        SpaceTree.ordered(tree.spaces, terminals: terminals, git: spaceGit)
    }

    func spaceName(_ space: SpaceRef) -> String {
        Names.spaceName(space, terminals: terminals, home: home)
    }

    func tildePath(_ path: String) -> String {
        Names.tildePath(path, home: home)
    }

    func attention(of address: String) -> Attention {
        attentionState.display(address, terminals: terminals)
    }

    func noteViewed(_ address: String) {
        guard let place = tree.places[address] else { return }
        selectedSpaceID = place.space.id
        selectedTabBySpace[place.space.id] = place.tab.id
        lastPaneByTab[place.tab.id] = place.pane.id
    }

    func paneName(of address: String) -> String {
        tree.paneName(of: address, terminals: terminals)
    }

    func programKey(of address: String) -> String? {
        terminals[address].map { Programs.identify($0).key }
    }

    func chatAgent(_ address: String) -> ChatAgent? { programKey(of: address).flatMap(ChatAgent.init(rawValue:)) }
    func hasChat(_ address: String) -> Bool { chatAgent(address) != nil }

    /// What the agent's page and its card show: Chat unless this terminal was last left in the terminal view.
    func opensChat(_ address: String) -> Bool { hasChat(address) && !terminalViews.contains(address) }

    // MARK: Terminal streams

    /// Attach for the terminal screen. Size policy: mirror the record's size by default.
    func attach(_ address: String, cols: Int?, rows: Int?, observe: Bool) async throws -> TerminalStream {
        guard phase == .connected else { throw HerdrError.lost }
        let c = try connectedClient()
        let rec = terminals[address]
        var observe = observe
        #if DEBUG
        // Verification against a live machine: watch only, never type or resize.
        if ProcessInfo.processInfo.environment["HERDR_DEBUG_OBSERVE"] == "1" { observe = true }
        #endif
        let dark = UITraitCollection.current.userInterfaceStyle != .light
        let tok = HerdrTheme.tokens(dark: dark)
        var display: JSONValue = [:]
        if let fg = tok["terminal_foreground"] { display["fg"] = .string(fg) }
        if let bg = tok["background"] { display["bg"] = .string(bg) }
        if let cur = tok["cursor"] { display["cursor"] = .string(cur) }
        return try await c.attach(terminal: address, cols: cols ?? rec?.cols ?? 80, rows: rows ?? rec?.rows ?? 24,
                                  history: 2000, display: display.object?.isEmpty == false ? display : nil, observe: observe)
    }

    func read(_ address: String, lines: Int) async throws -> String {
        #if DEBUG
        if Self.isDemo { return try demoRead(address, lines: lines) }
        #endif
        return try await connectedClient().read(terminal: address, lines: lines)
    }

    func markSeen(_ address: String) {
        guard sceneActive else { return }
        if attentionState.markSeen([address]) { scheduleAttentionSave() }
    }

    // MARK: Actions (doc-write recipes; CAS with one retry)

    /// Starts a terminal (an agent if `argv` is given) in a new tab after the
    /// space's selected one. Returns the terminal address.
    func newTab(inSpace spaceID: String, argv: [String]?, task: String?, name: String?) async throws -> String {
        try await newTab(inSpace: spaceID, argv: argv, task: task, name: name, folder: nil)
    }

    /// As above, starting in `folder` when given (mods' run("tab.new", {folder})).
    func newTab(inSpace spaceID: String, argv: [String]?, task: String?, name: String?, folder: String?) async throws -> String {
        let c = try connectedClient()
        guard let space = tree.space(spaceID) else { throw HerdrKit.Layout.EditError.notFound("That space") }
        let tabID = HerdrKit.Layout.newID("tb"), paneID = HerdrKit.Layout.newID("p")
        let after = selectedTabBySpace[spaceID].flatMap { id in space.tabs.contains { $0.id == id } ? id : nil } ?? space.tabs.last?.id
        let folder = folder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let addr = try await run(c, argv: argv, task: task, cwd: folder.isEmpty ? startFolder(for: space) : folder, space: spaceID, tab: tabID)
        try await placeOrKill(addr, c) {
            try await self.writeDoc { v in
                try HerdrKit.Layout.addTab(v, space: spaceID, after: after,
                                  tab: HerdrKit.Layout.tabJSON(id: tabID, name: name ?? "", paneID: paneID, terminal: addr))
            }
        }
        selectedSpaceID = spaceID
        selectedTabBySpace[spaceID] = tabID
        return addr
    }

    /// Starts a terminal in a new space for `folder`. Returns the terminal address.
    func newSpace(folder: String, argv: [String]?, task: String?) async throws -> String {
        try await newSpace(folder: folder, argv: argv, task: task, name: nil, tabName: nil)
    }

    /// As above, naming the space and its first tab (mods' run("space.new", {name, tab})).
    func newSpace(folder: String, argv: [String]?, task: String?, name: String?, tabName: String?) async throws -> String {
        let c = try connectedClient()
        let spaceID = HerdrKit.Layout.newID("sp"), tabID = HerdrKit.Layout.newID("tb"), paneID = HerdrKit.Layout.newID("p")
        let folder = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        let addr = try await run(c, argv: argv, task: task, cwd: folder.isEmpty ? home : folder, space: spaceID, tab: tabID)
        let after = selectedSpaceID
        try await placeOrKill(addr, c) {
            try await self.writeDoc { v in
                HerdrKit.Layout.addSpace(v, id: spaceID, name: name ?? "", folder: folder == self.home ? "" : folder,
                                tab: HerdrKit.Layout.tabJSON(id: tabID, name: tabName ?? "", paneID: paneID, terminal: addr), after: after)
            }
        }
        selectedSpaceID = spaceID
        selectedTabBySpace[spaceID] = tabID
        return addr
    }

    /// Removes a pane (collapsing the tree, closing an emptied tab/space).
    /// killTerminal: kill its program afterwards; else park it (unlabeled, not kept).
    func closePane(_ paneID: String, killTerminal: Bool) async throws {
        let c = try connectedClient()
        let terminal = HerdrKit.Layout.locate(pane: paneID, in: doc.value).flatMap { loc in
            tree.space(loc.space)?.tabs.first { $0.id == loc.tab }?.panes.first { $0.id == paneID }?.terminal
        }
        if !killTerminal, let terminal {
            _ = try await c.call("terminal.label", ["terminal": .string(terminal), "labels": ["herdr.space": "", "herdr.tab": ""]])
            _ = try await c.call("terminal.keep", ["terminal": .string(terminal), "keep": false])
        }
        try await writeDoc { v in try HerdrKit.Layout.removePane(v, pane: paneID).value }
        if killTerminal, let terminal {
            _ = try? await c.call("terminal.kill", ["terminal": .string(terminal)], timeout: 15)
        }
        fixSelection()
    }

    func renameTab(_ tabID: String, to name: String) async throws {
        _ = try connectedClient()
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await writeDoc { v in try HerdrKit.Layout.renameTab(v, tab: tabID, to: name) }
    }

    func renameSpace(_ spaceID: String, to name: String) async throws {
        _ = try connectedClient()
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try await writeDoc { v in try HerdrKit.Layout.renameSpace(v, space: spaceID, to: name) }
    }

    func input(_ address: String) -> AgentInput {
        let key = "\(activeMachineID?.uuidString ?? "")/\(address)"
        if let existing = inputs[key] { return existing }
        let input = AgentInput()
        inputs[key] = input
        return input
    }

    func screen(_ address: String, generation expected: Int) async -> PromptScreen? {
        guard expected == generation, let text = try? await read(address, lines: 0),
              expected == generation, !Task.isCancelled else { return nil }
        let screen = PromptScreen(text: text, record: terminals[address], generation: expected)
        guard let visible = screen?.question, visible.beginningOffscreen else { return screen }
        guard let history = try? await read(address, lines: 2000), expected == generation, !Task.isCancelled,
              let expanded = PromptScreen(text: history, record: terminals[address], generation: expected),
              let question = expanded.question, question.content.hasSuffix(visible.content) else { return nil }
        if !question.beginningOffscreen { return expanded }
        return PromptScreen(text: text, record: terminals[address], generation: expected)
    }

    func watchQuestion(_ address: String) async {
        let input = input(address)
        while !Task.isCancelled, input === self.input(address), terminals[address]?.statusWord == "blocked" {
            if !input.sending {
                let current = await screen(address, generation: generation)
                if !Task.isCancelled, !input.sending { input.observe(current) }
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
    }

    func answer(_ address: String, shown: PromptScreen, key: String, inPicker: Bool = false) {
        let input = input(address)
        guard !input.sending else { return }
        Task {
            do {
                try await input.answer(key, shown: shown, inPicker: inPicker) {
                    await self.screen(address, generation: shown.generation)
                } send: { key in
                    guard self.generation == shown.generation else { throw InputFailure.unreadable }
                    try await self.keys(address, [key])
                }
            } catch InputFailure.changed where !inPicker && opensChat(address) && terminals[address]?.statusWord == "blocked" {
                return
            } catch { reportInputFailure(error) }
        }
    }

    func reportInputFailure(_ error: Error) {
        toast(error as? InputFailure == .uncertain ? "May have been sent" : "Not sent", body: error.localizedDescription, level: "error")
    }

    func send(_ address: String, text: String, generation expected: Int, shown: PromptScreen?) async throws {
        guard let current = await screen(address, generation: expected) else { throw InputFailure.unreadable }
        let params = try current.messageParameters(text, terminal: address, shown: shown)
        do {
            #if DEBUG
            if Self.isDemo { try await demoSend(address, text: text); return }
            #endif
            _ = try await connectedClient().call("terminal.send", params, timeout: 15)
        } catch { throw InputFailure.delivery(error) }
    }

    func writeFile(_ path: String, _ data: Data, progress: @escaping @MainActor @Sendable (Double) -> Void) async throws {
        #if DEBUG
        if Self.isDemo { try await demoWriteFile(progress); return }
        #endif
        try await connectedClient().upload(data, to: path) { await progress($0) }
    }

    private func agentProcess(_ address: String) -> String {
        "\(activeMachineID?.uuidString ?? "")/\(address)/\(terminals[address]?.raw["pid"].int ?? 0)"
    }
    func ultracode(_ address: String) -> Bool { ultracodeAgents.contains(agentProcess(address)) }
    func setUltracode(_ address: String, _ on: Bool) {
        let agent = agentProcess(address)
        ultracodeAgents = Array((ultracodeAgents.filter { $0 != agent } + (on ? [agent] : [])).suffix(100))
        defaults.set(ultracodeAgents, forKey: "ultracodeAgents")
    }
    func keys(_ address: String, _ keys: [String]) async throws {
        #if DEBUG
        if Self.isDemo { try demoKeys(address, keys); return }
        #endif
        _ = try await connectedClient().call("terminal.keys", ["terminal": .string(address), "keys": .array(keys.map { .string($0) })])
    }
    func interrupt(_ address: String) async throws {
        _ = try await connectedClient().call("terminal.interrupt", ["terminal": .string(address), "timeout": 10], timeout: 20)
    }
    func kill(_ address: String) async throws {
        _ = try await connectedClient().call("terminal.kill", ["terminal": .string(address)], timeout: 20)
    }

    // MARK: For mods
    func exec(argv: [String], cwd: String?, on: String?, timeout: Int, input: Data?) async throws -> ExecResult {
        try await connectedClient().exec(argv: argv, cwd: cwd, on: on, timeout: timeout, input: input)
    }
    func call(_ method: String, _ params: JSONValue) async throws -> JSONValue {
        try await connectedClient().call(method, params)
    }
    func toast(_ title: String, body: String? = nil, level: String = "info") {
        toast(title, body: body, level: level, address: nil, duration: nil)
    }
    func toast(_ title: String, body: String?, level: String, address: String?, duration: Double?) {
        toasts.append(Toast(title: title, body: body, level: level, target: address.map { PushTarget(address: $0, coreID: hello?.coreID) }, duration: duration))
        if toasts.count > 8 { toasts.removeFirst(toasts.count - 8) }
    }

    /// Pull-to-refresh: re-read the layout and terminal table on a healthy
    /// connection; reconnect only when there isn't one.
    func refresh() async {
        guard phase == .connected, let c = client else { reconnect(); return }
        let gen = generation
        // Terminals stay current through the event stream; the doc is the one worth re-reading.
        let d = try? await c.docGet(HerdrKit.Layout.docName)
        guard gen == generation else { return }
        gitPlaces = nil
        if let d { applyDoc(d) }
        refreshSpaceGit()
    }

    private func refreshSpaceGit() {
        guard phase == .connected, let client else { return }
        let spaces = Set(tree.spaces.map { SpaceTree.place($0, terminals: terminals) })
        let folders = Dictionary(uniqueKeysWithValues: tree.tablessTerminals(terminals).map { ($0.address, $0.cwd) })
        guard spaces != gitPlaces?.spaces || folders != gitPlaces?.terminals else { return }
        gitPlaces = (spaces, folders)
        let places = spaces.union(folders.values).subtracting([""])
        spaceGitTask?.cancel()
        spaceGit = spaceGit.filter { places.contains($0.key) }
        guard !places.isEmpty else { return }
        let gen = generation
        spaceGitTask = Task { [weak self] in
            let result = try? await client.exec(argv: ["python3", "-c", SpaceTree.script] + places.sorted(), timeout: 30)
            guard let self, !Task.isCancelled, gen == self.generation else { return }
            self.spaceGit = result.map { SpaceTree.parse($0.stdout) } ?? [:]
        }
    }

    // MARK: - Connect pipeline

    private func currentMachine() -> MachineConfig? {
        machines.first { $0.id == activeMachineID } ?? machines.first
    }

    func connectedClient() throws -> HerdrClient {
        guard let client, phase == .connected || client.isConnected else {
            throw HerdrError(code: -1, kind: "lost", message: "Not connected", hint: "reconnecting to the machine")
        }
        return client
    }

    private func startConnect(_ m: MachineConfig, reconnecting: Bool) {
        reconnectTask?.cancel(); reconnectTask = nil
        connectTask?.cancel()
        teardownClient()
        generation += 1
        let gen = generation
        // Synchronously, so no frame shows the idle/failure screen before the task runs.
        connectStep = 0
        phase = .connecting(reconnecting ? "Reconnecting to \(m.host)" : "Opening SSH to \(m.host)")
        connectTask = Task { [weak self] in await self?.runConnect(m, gen: gen, reconnecting: reconnecting) }
    }

    private func step(_ s: String, _ index: Int, _ gen: Int) -> Bool {
        guard gen == generation, !Task.isCancelled else { return false }
        connectStep = index
        phase = .connecting(s)
        return true
    }

    private func runConnect(_ m: MachineConfig, gen: Int, reconnecting: Bool) async {
        let verb = reconnecting ? "Reconnecting" : "Opening SSH"
        guard step("\(verb) to \(m.host)", 0, gen) else { return }
        let c: HerdrClient
        do { c = try makeClient(m) } catch {
            fail(error, gen: gen, localKeyFailure: true); return
        }
        c.onTimeout = { [weak self] in
            Task { @MainActor in
                guard let self, gen == self.generation else { return }
                self.perform(self.recovery.check())
            }
        }
        c.onDisconnect = { [weak self] err in self?.connectionLost(err, gen: gen) }
        client = c
        do {
            _ = step("Starting herdr-core", 1, gen)
            let info = try await c.connect()
            guard gen == generation else { c.close(); return }
            hello = info
            diagnostics = ""

            guard step("Subscribing to events", 2, gen) else { return }
            let sub = try await c.subscribe()
            guard gen == generation else { return }
            wire(sub, gen: gen)
            absorbSnapshot(sub.snapshot)

            guard step("Reading the layout", 3, gen) else { return }
            let d = try await c.docGet(HerdrKit.Layout.docName)
            guard gen == generation else { return }
            guard c.isConnected else { throw HerdrError.lost }
            applyDoc(d)

            if let i = machines.firstIndex(where: { $0.id == m.id }) {
                machines[i].coreID = info.coreID.isEmpty ? nil : info.coreID
            }
            phase = .connected
            refreshSpaceGit()
            connectStep = -1
            hostKeyMismatch = false
            unknownHostKey = nil
            deadlineTask?.cancel(); deadlineTask = nil
            perform(recovery.connected())
            Task { [weak self] in await self?.learnHome(gen: gen) }
        } catch {
            guard gen == generation else { return }
            diagnostics = c.stderrText
            fail(error, gen: gen)
        }
    }

    private func fail(_ error: Error, gen: Int, localKeyFailure: Bool = false) {
        guard gen == generation else { return }
        hostKeyMismatch = error is HostKeys.Mismatch
        unknownHostKey = error as? HostKeys.Unknown
        lastFailure = (error as? LocalizedError)?.errorDescription ?? "\(error)"
        let blocked = localKeyFailure || hostKeyMismatch || unknownHostKey != nil
        let kind = blocked ? "auth" : (error as? HerdrError)?.kind
        perform(recovery.failed(known: currentMachine()?.coreID != nil, kind: kind, now: .now))
    }

    private func connectionLost(_ error: HerdrError, gen: Int) {
        guard gen == generation, phase == .connected else { return }
        fail(error, gen: gen)
    }

    func checkConnection() async {
        perform(recovery.check())
        await probeTask?.value
    }

    private func perform(_ action: Reconnection.Action) {
        switch action {
        case .none: break
        case .fail:
            if unknownHostKey == nil { cancelPendingOpen("We couldn’t reach the machine that sent this notification.") }
            dropConnection(phase: .failed(lastFailure))
        case .probe:
            guard let client else { return }
            let gen = generation
            probeTask = Task { [weak self] in
                let alive = await client.probe()
                guard let self, gen == self.generation else { return }
                self.probeTask = nil
                if !alive { self.lastFailure = "Lost the core" }
                self.perform(self.recovery.checked(alive: alive, now: .now))
            }
        case .connect:
            guard let m = currentMachine() else { return }
            startConnect(m, reconnecting: true)
        case .wait(let delay):
            dropConnection(phase: .connecting("Reconnecting"))
            connectStep = 0
            guard sceneActive else { return }
            reconnectTask = Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self, self.sceneActive else { return }
                self.perform(self.recovery.retry(now: .now))
            }
        }
        if sceneActive, let deadline = recovery.deadline {
            deadlineTask?.cancel()
            deadlineTask = Task { [weak self] in
                try? await Task.sleep(until: deadline, clock: .continuous)
                guard !Task.isCancelled, let self else { return }
                self.perform(self.recovery.expire())
            }
        }
    }

    /// Closes the connection quietly (no reconnect from its callbacks).
    private func dropConnection(phase newPhase: ConnectionPhase) {
        generation += 1
        deadlineTask?.cancel(); deadlineTask = nil
        connectTask?.cancel(); connectTask = nil
        reconnectTask?.cancel(); reconnectTask = nil
        teardownClient()
        alertsArmed = false
        connectStep = -1
        phase = newPhase
    }

    private func teardownClient() {
        probeTask?.cancel(); probeTask = nil
        spaceGitTask?.cancel()
        spaceGitTask = nil
        gitPlaces = nil
        spaceGit = [:]
        subscription?.onUpdate = nil; subscription?.onClose = nil; subscription?.onLost = nil
        subscription = nil
        if let c = client { c.onDisconnect = nil; c.close() }
        client = nil
    }

    private func clearLiveState() {
        visibleTarget = nil
        terminals = [:]; doc = LayoutDoc(value: .null, version: 0); tree = SpaceTree([]); hello = nil
        attentionState = AttentionTracker()
    }

    private func learnHome(gen: Int) async {
        guard let c = client,
              let r = try? await c.exec(argv: ["sh", "-c", "printf %s \"$HOME\""], timeout: 10),
              r.code == 0, gen == generation else { return }
        let h = String(decoding: r.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard h.hasPrefix("/"), h != home else { return }
        home = h
        if let id = activeMachineID { defaults.set(h, forKey: "home." + id.uuidString) }
    }

    // MARK: Events

    private func wire(_ sub: EventSubscription, gen: Int) {
        subscription = sub
        sub.onUpdate = { [weak self] u in
            guard let self, gen == self.generation else { return }
            self.apply(u)
        }
        sub.onClose = { [weak self] in
            // The core closed the events channel: subscribe again, then re-read the doc.
            guard let self, gen == self.generation, let c = self.client else { return }
            Task { [weak self] in
                guard let self else { return }
                do {
                    let s = try await c.subscribe()
                    guard gen == self.generation else { s.cancel(); return }
                    self.wire(s, gen: gen)
                    self.absorb(records: s.snapshot, alerts: true)
                    self.refreshDoc()
                } catch {
                    self.connectionLost(HerdrError(code: -1, kind: "lost", message: "Lost the event stream"), gen: gen)
                }
            }
        }
    }

    /// The first snapshot after connecting: restore saved attention, no alerts.
    private func absorbSnapshot(_ records: [TerminalRecord]) {
        alertsArmed = false
        // In-memory state is newer than what's saved (reconnects); saved state covers launches.
        let saved = attentionState.agents.isEmpty ? loadAttention() : attentionState
        var fresh = AttentionTracker()
        fresh.restore(saved, current: records)
        attentionState = fresh
        absorb(records: records, alerts: false)
        alertsArmed = true
        scheduleAttentionSave()
    }

    private func apply(_ u: EventUpdate) {
        if u.pushed.terminals { absorb(records: u.terminals, alerts: alertsArmed && !u.pushed.missed) }
        if u.pushed.missed || u.pushed.docs.contains(where: { $0.name == HerdrKit.Layout.docName && $0.machine == nil && $0.version != doc.version }) {
            refreshDoc()
        }
    }

    /// Replaces the terminal table (one observable write) and runs the seen
    /// state machine plus alerts for changed words.
    private func absorb(records: [TerminalRecord], alerts: Bool) {
        var next: [String: TerminalRecord] = [:]
        next.reserveCapacity(records.count)
        for r in records where !r.address.isEmpty { next[r.address] = r }
        if next != terminals {
            terminals = next
            refreshSpaceGit()
        }
        let kept = terminalViews.filter { next[$0] != nil }
        if kept != terminalViews { terminalViews = kept }

        var tracker = attentionState
        for t in records where t.isLive {
            let prev = tracker.agents[t.address]?.word
            let looking = isLooking(t.address)
            guard tracker.setWord(t.address, t.statusWord, looking: looking, turn: t.turn) else { continue }
            guard alerts, t.parent == nil, let place = tree.places[t.address],
                  let alert = AttentionTracker.alert(prev: prev, new: t.statusWord, looking: looking) else { continue }
            raise(alert, for: t, place: place)
        }
        if sceneActive, let v = visibleTerminal { tracker.markSeen([v]) }
        tracker.prune(keeping: Set(records.lazy.filter(\.isLive).map(\.address)))
        if tracker != attentionState {
            attentionState = tracker
            scheduleAttentionSave()
        }
    }

    private func isLooking(_ address: String) -> Bool { sceneActive && visibleTerminal == address }

    private func markSeenVisible() {
        if let v = visibleTerminal { markSeen(v) }
    }

    private func raise(_ alert: AttentionTracker.Alert, for terminal: TerminalRecord, place: SpaceTree.Place) {
        let address = terminal.address
        let name = tree.displayName(of: terminal)
        let body = "\(spaceName(place.space)) / \(place.tabName)"
        switch alert {
        case .blocked:
            toast("\(name) needs you", body: body, level: "blocked", address: address, duration: 12)
            Sounds.play("request")
            // RootView plays the warning haptic when the blocked count rises.
        case .done:
            toast("\(name) finished", body: body, level: "done", address: address, duration: nil)
            Sounds.play("done")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    // MARK: Doc

    private func applyDoc(_ d: LayoutDoc) {
        guard d != doc else { return }
        // Channel-0 replies can arrive out of order: never roll back within a connection.
        if docGeneration == generation, d.version < doc.version { return }
        docGeneration = generation
        doc = d
        let next = d.spaces
        if next != tree.spaces {
            tree = SpaceTree(next)
            refreshSpaceGit()
        }
        fixSelection()
    }

    /// Re-reads the doc; overlapping requests coalesce into one follow-up read.
    private func refreshDoc() {
        if docRefresh != nil { docRefreshAgain = true; return }
        let gen = generation
        docRefresh = Task { [weak self] in
            defer { self?.docRefresh = nil }
            repeat {
                guard let self, let c = self.client else { return }
                self.docRefreshAgain = false
                let d = try? await c.docGet(HerdrKit.Layout.docName)
                guard gen == self.generation else { return }
                // A failed read still honours a doc event that arrived meanwhile.
                if let d { self.applyDoc(d) }
            } while self?.docRefreshAgain == true
        }
    }

    /// CAS write of the layout doc: mutate the latest raw JSON, `doc.set` with
    /// its version; on conflict re-read, re-apply once, else give up with a toast.
    private func writeDoc(_ mutate: (JSONValue) throws -> JSONValue) async throws {
        let c = try connectedClient()
        var base = doc
        for attempt in 0..<2 {
            let value = try mutate(base.value)
            do {
                let v = try await c.docSet(HerdrKit.Layout.docName, value: value, version: base.version)
                applyDoc(LayoutDoc(value: value, version: v))
                return
            } catch let e as HerdrError where e.kind == "conflict" {
                base = try await c.docGet(HerdrKit.Layout.docName)
                applyDoc(base)
                if attempt == 1 {
                    toast("Layout changed elsewhere", body: "The other screen's layout is shown.", level: "warning")
                    throw e
                }
            }
        }
    }

    private func placeOrKill(_ addr: String, _ c: HerdrClient, _ place: () async throws -> Void) async throws {
        do {
            try await place()
        } catch {
            _ = try? await c.call("terminal.kill", ["terminal": .string(addr)], timeout: 15)
            throw error
        }
    }

    /// `terminal.run` with the herdr labels: agents run inside the
    /// person's shell wrapper so the shell takes over when they exit.
    private func run(_ c: HerdrClient, argv: [String]?, task: String?, cwd: String, space: String, tab: String) async throws -> String {
        var argvOut: [String] = []
        if let argv, !argv.isEmpty {
            argvOut = ["sh", "-c", "\"$@\"; exec \"${SHELL:-sh}\" -i", "sh"] + argv
            if let task, !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { argvOut.append(task) }
        }
        let r = try await c.call("terminal.run", [
            "argv": .array(argvOut.map { .string($0) }),
            "cwd": .string(cwd.isEmpty ? home : cwd),
            "env": ["TERM": "xterm-256color", "COLORTERM": "truecolor", "TERM_PROGRAM": "herdr"],
            "labels": ["herdr.space": .string(space), "herdr.tab": .string(tab)],
            "keep": true,
        ], timeout: 20)
        guard let addr = r["address"].string, !addr.isEmpty else {
            throw HerdrError(code: -32603, kind: "internal", message: "terminal.run returned no address")
        }
        return addr
    }

    /// The selected tab's first terminal's live folder, else the space folder, else home.
    func startFolder(for space: SpaceRef) -> String {
        let tab = space.selectedTab(selectedTabBySpace[space.id])
        if let addr = tab?.firstTerminal, let cwd = terminals[addr]?.cwd, !cwd.isEmpty { return cwd }
        return space.folder.isEmpty ? home : space.folder
    }

    /// A box path with "~" expanded: argv reaches programs without a shell.
    func absolutePath(_ p: String) -> String {
        if p.isEmpty || p == "~" { return home }
        if p.hasPrefix("~/") { return home + p.dropFirst(1) }
        return p
    }

    /// The git repository `folder` is in, else `folder` itself.
    func projectRoot(_ folder: String) async -> String {
        let dir = absolutePath(folder)
        guard let r = try? await exec(argv: ["git", "-C", dir, "rev-parse", "--show-toplevel"], cwd: nil, on: nil, timeout: 20, input: nil),
              r.code == 0 else { return dir }
        let top = String(decoding: r.stdout, as: UTF8.self).trimmingCharacters(in: .newlines)
        return top.isEmpty ? dir : top
    }

    /// Keeps the selection pointing at things that exist.
    private func fixSelection() {
        guard !tree.spaces.isEmpty else { return }
        if selectedSpaceID.flatMap(tree.space) == nil {
            selectedSpaceID = tree.spaces.first?.id
        }
        var fixed: [String: String] = [:]
        for s in tree.spaces {
            fixed[s.id] = s.selectedTab(selectedTabBySpace[s.id])?.id
        }
        if fixed != selectedTabBySpace { selectedTabBySpace = fixed }
        let tabs = Set(tree.spaces.flatMap(\.tabs).map(\.id))
        if lastPaneByTab.keys.contains(where: { !tabs.contains($0) }) { lastPaneByTab = lastPaneByTab.filter { tabs.contains($0.key) } }
    }

    // MARK: Persistence

    private struct ViewState: Codable {
        var space: String?
        var tabs: [String: String]
        var panes: [String: String]?
        var terminalViews: Set<String>?
    }

    private func loadMachineState() {
        guard let id = activeMachineID else { return }
        home = defaults.string(forKey: "home." + id.uuidString) ?? "~"
        restoringView = true
        defer { restoringView = false }
        if let d = defaults.data(forKey: "view." + id.uuidString), let v = try? JSONDecoder().decode(ViewState.self, from: d) {
            selectedSpaceID = v.space
            selectedTabBySpace = v.tabs
            lastPaneByTab = v.panes ?? [:]
            terminalViews = v.terminalViews ?? []
        } else {
            selectedSpaceID = nil
            selectedTabBySpace = [:]
            lastPaneByTab = [:]
            terminalViews = []
        }
    }

    private func persistView() {
        guard !restoringView, let id = activeMachineID,
              let d = try? JSONEncoder().encode(ViewState(space: selectedSpaceID, tabs: selectedTabBySpace, panes: lastPaneByTab, terminalViews: terminalViews)) else { return }
        defaults.set(d, forKey: "view." + id.uuidString)
    }

    private func loadAttention() -> AttentionTracker {
        guard let id = activeMachineID, let d = defaults.data(forKey: "attention." + id.uuidString),
              let t = try? JSONDecoder().decode(AttentionTracker.self, from: d) else { return AttentionTracker() }
        return t
    }

    private func scheduleAttentionSave() {
        guard saveAttentionTask == nil else { return }
        let machine = activeMachineID
        saveAttentionTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            // Cancelled, or the machine changed: this state isn't the current machine's to save.
            guard let self, !Task.isCancelled else { return }
            self.saveAttentionTask = nil
            if self.activeMachineID == machine { self.saveAttentionNow() }
        }
    }

    /// Saves now and drops the pending save (before switching machines).
    private func flushAttentionSave() {
        saveAttentionTask?.cancel(); saveAttentionTask = nil
        saveAttentionNow()
    }

    private func saveAttentionNow() {
        guard let id = activeMachineID, let d = try? JSONEncoder().encode(attentionState) else { return }
        defaults.set(d, forKey: "attention." + id.uuidString)
    }
}
