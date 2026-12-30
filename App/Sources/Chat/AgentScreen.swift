import SwiftUI
import HerdrKit

/// The page of a space on a phone, and of an agent everywhere: the space's other tabs and the tab's other
/// panes are one tap away under the bar, whichever list it was opened from.
/// What was shown is kept until the page is left, so moving about loses neither a draft nor the place.
struct AgentScreen: View {
    /// The terminal the page was opened with; `current` is the one it shows.
    let address: String
    @Environment(AppStore.self) private var store
    @Environment(Navigator.self) private var nav
    @Environment(\.scenePhase) private var scenePhase
    @State private var pages: [AgentPage]
    @State private var keyboardUp = false
    /// Left with the keyboard up: no view follows it down, or what was being read would move.
    @State private var keyboardLeaving = false
    @State private var modPane: PaneRef?

    init(address: String) {
        self.address = address
        _pages = State(initialValue: [AgentPage(address)])
    }

    private var current: String { nav.terminal(shownBy: address) }

    var body: some View {
        let current = current
        let page = pages.first { $0.address == current }
        let showsChat = store.opensChat(current)
        let place = store.tree.places[current]
        ZStack {
            ForEach(pages.filter { $0.address == current || store.terminals[$0.address] != nil }) {
                AgentPageView(page: $0, shown: $0.address == current, still: keyboardLeaving)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaBar(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if let place, place.space.tabs.count > 1 {
                    TabChipBar(space: place.space, selected: place.tab.id) { tab in
                        guard tab.id != place.tab.id else { return }
                        if let terminal = tab.lastViewed(paneID: store.lastPaneByTab[tab.id]) {
                            leave { nav.show(terminal, in: address) }
                        } else if let pane = tab.panes.first { modPane = pane }
                        else { store.toast("Empty tab") }
                    }
                }
                if let place, place.tab.panes.count > 1 {
                    PaneStrip(tab: place.tab, shown: place.pane.id) { pane in
                        if let terminal = pane.terminal { leave { nav.show(terminal, in: address) } } else { modPane = pane }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { TerminalTitle(address: current) }
            if showsChat, let meta = page?.chat.meta, meta.percent != nil {
                ToolbarItem(placement: .topBarTrailing) { ContextRing(meta: meta) }
                    .sharedBackgroundVisibility(.hidden)
            }
            if store.hasChat(current) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(showsChat ? "Show terminal" : "Show chat", systemImage: showsChat ? "terminal" : "text.bubble") {
                        leave { if showsChat { store.terminalViews.insert(current) } else { store.terminalViews.remove(current) } }
                    }
                    .accessibilityIdentifier("agentSwitch")
                }
            }
            ToolbarItem(placement: .topBarTrailing) { AgentMore(address: current, terminal: showsChat ? nil : page?.terminal) }
        }
        .sheet(item: $modPane) { ModSheetView(mod: $0.mod ?? "", props: $0.modProps.object?.mapValues(\.any)) }
        .onChange(of: current, initial: true) { _, now in
            if !pages.contains(where: { $0.address == now }) { pages.append(AgentPage(now)) }
        }
        .onChange(of: place?.pane.id, initial: true) { _, _ in store.noteViewed(current) }
        .onAppear { look() }
        .onChange(of: current) { _, _ in look() }
        // Not every change goes through `leave` (a notification moves the pane, an agent exits):
        // what is hidden must not go on taking the typing.
        .onChange(of: [current, showsChat ? "chat" : "terminal"]) { _, _ in dropKeyboard() }
        .onDisappear { if store.visibleTerminal == current { store.visibleTerminal = nil } }
        .onChange(of: store.terminals[current]?.statusWord) { _, _ in store.markSeen(current) }
        .onChange(of: scenePhase) { _, p in if p == .active { store.markSeen(current) } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true; keyboardLeaving = false }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in keyboardUp = false; keyboardLeaving = false }
    }

    private func look() { store.visibleTerminal = current }

    private func dropKeyboard() {
        keyboardLeaving = keyboardUp
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func leave(_ change: () -> Void) {
        dropKeyboard()
        withAnimation(.smooth(duration: 0.25), change)
    }
}

/// One pane's chat and terminal, each made when first shown.
@MainActor @Observable
private final class AgentPage: Identifiable {
    nonisolated let id: String
    let chat: ChatModel
    let terminal: TerminalController
    var chatMade = false
    var terminalMade = false
    var address: String { id }

    init(_ address: String) {
        id = address
        chat = ChatModel(address: address)
        let size = UserDefaults.standard.object(forKey: "terminalFontSize") as? Double ?? 13
        terminal = TerminalController(address: address, fontSize: CGFloat(size))
    }
}

private struct AgentPageView: View {
    let page: AgentPage
    let shown: Bool
    let still: Bool
    @Environment(AppStore.self) private var store

    var body: some View {
        let chat = shown && store.opensChat(page.address)
        let terminal = shown && !chat
        ZStack {
            if page.terminalMade || terminal {
                TerminalPage(controller: page.terminal, shown: terminal).modifier(Kept(shown: terminal, still: still))
            }
            if page.chatMade || chat {
                ChatView(address: page.address, model: page.chat, onScreen: chat).modifier(Kept(shown: chat, still: still))
            }
        }
        .onChange(of: chat, initial: true) { _, on in if on { page.chatMade = true } }
        .onChange(of: terminal, initial: true) { _, on in if on { page.terminalMade = true } }
    }
}

private struct Kept: ViewModifier {
    let shown: Bool
    let still: Bool

    func body(content: Content) -> some View {
        content
            .ignoresSafeArea(shown && !still ? [] : .keyboard)
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
    }
}

private struct AgentMore: View {
    let address: String
    /// Set while the terminal is on screen: its own actions join the menu.
    let terminal: TerminalController?
    @Environment(AppStore.self) private var store
    @Environment(Navigator.self) private var nav
    @State private var confirmKill = false
    @State private var showFiles = false
    @State private var showChanges = false

    var body: some View {
        // The agent process's folder: its own shell commands run in child shells, so it stays where the agent started.
        let folder = store.terminals[address]?.cwd ?? ""
        Menu("More", systemImage: "ellipsis") {
            if let space = store.tree.places[address]?.space.id {
                Section {
                    Button("New agent in this space", systemImage: "plus") { nav.newAgentSpace = space; nav.showNewAgent = true }
                }
            }
            Section {
                Button {
                    UIPasteboard.general.string = store.tildePath(folder)
                    store.toast("Copied", body: store.tildePath(folder))
                } label: {
                    Text("Copy folder path")
                    Text(store.tildePath(folder))
                    Image(systemName: "doc.on.doc")
                }
            }
            Section {
                Button("Files", systemImage: "folder") { showFiles = true }
                Button("Changes", systemImage: "plusminus") { showChanges = true }
            }
            if let terminal {
                Section {
                    Toggle(isOn: Binding(get: { terminal.fitToPhone }, set: { terminal.setFitToPhone($0) })) {
                        Label("Fit to phone", systemImage: "iphone")
                    }
                    Button("Reset zoom", systemImage: "arrow.up.left.and.down.right.magnifyingglass") { terminal.viewport.resetZoom() }
                }
                Section {
                    Button("Interrupt", systemImage: "stop.circle") { interrupt(terminal) }
                    Button("Reload screen", systemImage: "arrow.clockwise") { terminal.retry() }
                    Button("Copy address (\(address))", systemImage: "doc.on.doc") { UIPasteboard.general.string = address }
                }
                Section {
                    Button("Kill terminal", systemImage: "xmark.octagon", role: .destructive) { confirmKill = true }
                }
            }
        }
        .accessibilityIdentifier("agentMore")
        .confirmationDialog("Kill \(store.paneName(of: address))?", isPresented: $confirmKill, titleVisibility: .visible) {
            Button("Kill", role: .destructive) {
                Task {
                    do { try await store.kill(address) } catch { store.toast("Couldn't kill", body: error.localizedDescription, level: "error") }
                }
            }
        } message: {
            Text("The program stops on \(store.machineTitle).")
        }
        .sheet(isPresented: $showFiles) { FilesSheet(folder: folder) }
        .sheet(isPresented: $showChanges) { ChangesSheet(folder: folder) }
    }

    private func interrupt(_ terminal: TerminalController) {
        Task {
            do { try await store.interrupt(address) } catch { terminal.send([0x03]) }
        }
    }
}

private struct ContextRing: View {
    let meta: SessionMeta
    @State private var open = false

    var body: some View {
        let pct = meta.percent ?? 0
        Button { open = true } label: {
            ZStack {
                Circle().stroke(HC.border, lineWidth: 3)
                Circle().trim(from: 0, to: Double(pct) / 100)
                    .stroke(pct >= 95 ? HC.blocked : pct >= 80 ? HC.working : HC.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(pct)").font(HF.ui(12.5, .semibold)).monospacedDigit().foregroundStyle(HC.fg)
            }
            .padding(3.5)
            .frame(width: 40, height: 40)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Context \(pct) percent used")
        .accessibilityIdentifier("contextRing")
        .popover(isPresented: $open) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Context").font(HF.ui(15, .semibold)).foregroundStyle(HC.fg)
                Text("\((meta.used ?? 0).formatted()) of \((meta.contextWindow ?? 0).formatted()) tokens")
                    .font(HF.ui(14)).monospacedDigit().foregroundStyle(HC.fg)
                if meta.window == nil {
                    Text("Window assumed for Claude Code: the transcript does not record it.")
                        .font(HF.ui(12.5)).foregroundStyle(HC.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(width: 236, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
    }
}
