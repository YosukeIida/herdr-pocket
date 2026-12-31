import SwiftUI
import HerdrKit

enum Route: Hashable {
    case space(String)
    case terminal(String)
}

/// Per-window navigation state. iPhone pushes onto `path`; iPad/landscape
/// selects in the sidebar and shows a detail stack.
@MainActor @Observable
final class Navigator {
    var path: [Route] = []
    var selection: Route?
    var split = false
    var showNewAgent = false
    var newAgentSpace: String?
    var showSettings = false
    var modSheet: ModInfo?
    /// The pane an open agent page moved to, by the terminal it was opened with.
    private var moved: [String: String] = [:]

    func terminal(shownBy opened: String) -> String { moved[opened] ?? opened }
    func show(_ terminal: String, in opened: String) { moved[opened] = terminal == opened ? nil : terminal }

    /// The agent page on top, by the terminal it was opened with.
    var openedTerminal: String? {
        guard case .terminal(let a) = split ? path.last ?? selection : path.last else { return nil }
        return a
    }

    /// What the sidebar marks: the pane on screen, wherever its page was opened.
    var selected: Route? {
        guard case .terminal(let a) = selection else { return selection }
        return .terminal(terminal(shownBy: a))
    }

    func open(_ r: Route) {
        if case .terminal(let a) = r {
            if split, path.isEmpty, selected == r { return }
            moved[a] = nil
        }
        if split {
            selection = r
            path = []
        } else {
            path.append(r)
        }
    }

    /// A phone opens a space on the pane last looked at. iPad shows its panes side by side, as does a space without a terminal.
    func openSpace(_ id: String, in store: AppStore) {
        if !split, let space = store.tree.space(id),
           let terminal = space.lastViewed(tabID: store.selectedTabBySpace[id], lastPaneByTab: store.lastPaneByTab) {
            open(.terminal(terminal))
        } else {
            open(.space(id))
        }
    }

    /// Open a freshly created terminal: under its space on phone so Back goes somewhere sensible.
    func openNew(terminal: String) {
        moved[terminal] = nil
        if split { selection = .terminal(terminal); path = [] } else { path = [.terminal(terminal)] }
    }
}

struct MainView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var hsc
    @State private var nav = Navigator()

    var body: some View {
        @Bindable var nav = nav
        Group {
            if hsc == .regular {
                SplitMain()
            } else {
                NavigationStack(path: $nav.path) {
                    HomeView()
                        .navigationDestination(for: Route.self) { RouteView(route: $0) }
                }
            }
        }
        .environment(nav)
        .onChange(of: hsc, initial: true) { _, v in
            nav.split = v == .regular
            // Carry the visible screen across a size-class change.
            if nav.split, let last = nav.path.last { nav.selection = last; nav.path = [] }
            else if !nav.split, let sel = nav.selection, nav.path.isEmpty { nav.path = [sel] }
        }
        .sheet(isPresented: $nav.showNewAgent) {
            NewAgentSheet(initialSpace: nav.newAgentSpace) { addr in
                nav.openNew(terminal: addr)
            }
        }
        .sheet(isPresented: $nav.showSettings) { SettingsView() }
        .sheet(item: $nav.modSheet) { mod in ModFullSheet(mod: mod) }
        .onChange(of: nav.path) { store.pendingOpen = nil }
        .onChange(of: nav.openedTerminal.map(nav.terminal(shownBy:))) { store.pendingOpen = nil }
        .onChange(of: nav.selected) { store.pendingOpen = nil }
        .onChange(of: nav.showSettings || nav.showNewAgent || nav.modSheet != nil) { store.pendingOpen = nil }
        .onChange(of: store.phase == .connected ? store.pendingOpen : nil, initial: true) { _, target in
            guard let target, target == store.pendingOpen else { return }
            store.pendingOpen = nil
            guard store.destination(target) == .open else {
                store.receive(target)
                return
            }
            let a = target.address
            nav.showNewAgent = false; nav.showSettings = false; nav.modSheet = nil
            if let opened = nav.openedTerminal,
               let space = store.tree.places[nav.terminal(shownBy: opened)]?.space,
               store.tree.places[a]?.space.id == space.id {
                nav.show(a, in: opened)
            } else if nav.openedTerminal.map(nav.terminal(shownBy:)) != a {
                nav.open(.terminal(a))
            }
        }
        #if DEBUG
        .task(id: store.tree.spaces.isEmpty) { debugOpen() }
        #endif
    }

    #if DEBUG
    /// Launch-time navigation for verification without taps:
    /// HERDR_DEBUG_OPEN=t1 | <space id> | <space name> | settings | new
    /// HERDR_DEBUG_OPEN_MOD=<mod> (full sheet of a mod)
    @State private var debugOpened = false
    private func debugOpen() {
        guard !debugOpened, !store.tree.spaces.isEmpty else { return }
        let env = ProcessInfo.processInfo.environment
        debugOpened = true
        if let target = env["HERDR_DEBUG_OPEN"], !target.isEmpty {
            if target == "settings" { nav.showSettings = true }
            else if target == "new" { nav.showNewAgent = true }
            else if store.terminals[target] != nil { nav.open(.terminal(target)) }
            else if let s = store.tree.spaces.first(where: { $0.id == target || store.spaceName($0) == target }) { nav.openSpace(s.id, in: store) }
        }
        if let m = env["HERDR_DEBUG_OPEN_MOD"], let mod = ModCatalog.all().first(where: { $0.name == m }) {
            nav.modSheet = mod
        }
    }
    #endif
}

struct RouteView: View {
    var route: Route
    var body: some View {
        switch route {
        case .space(let id): SpaceView(spaceID: id)
        case .terminal(let a): AgentScreen(address: a)
        }
    }
}

// MARK: iPad / landscape

private struct SplitMain: View {
    @Environment(Navigator.self) private var nav
    @State private var visibility: NavigationSplitViewVisibility = .all

    var body: some View {
        @Bindable var nav = nav
        NavigationSplitView(columnVisibility: $visibility) {
            HomeView(sidebar: true)
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 420)
        } detail: {
            NavigationStack(path: $nav.path) {
                Group {
                    if let sel = nav.selection {
                        RouteView(route: sel).id(sel)
                    } else {
                        EmptyDetail()
                    }
                }
                .navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}

private struct EmptyDetail: View {
    @Environment(Navigator.self) private var nav
    var body: some View {
        VStack(spacing: 14) {
            Image("HerdrMark").resizable().frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 12)).opacity(0.9)
            Text("Pick an agent or a space").font(HF.ui(17, .medium)).foregroundStyle(HC.muted)
            Button { nav.showNewAgent = true } label: { Label("New agent", systemImage: "plus") }
                .buttonStyle(.glass)
                .font(HF.ui(15, .medium))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HC.canvas)
    }
}

// MARK: Home

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(Navigator.self) private var nav
    var sidebar = false

    var body: some View {
        let agents = store.tree.agents(store.terminals, tracker: store.attentionState, git: store.spaceGit)
        let spaces = store.spaceRows
        let others = agents.tabless[nil] ?? []
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ConnectionBanner()
                if agents.sections.isEmpty && spaces.isEmpty && others.isEmpty {
                    EmptyHome()
                }
                ForEach(agents.sections) { section in
                    SectionLabel(title: section.attention.label, count: section.count,
                                 tint: section.attention == .blocked ? HC.blocked : nil)
                    CardList(items: section.rows) { row in
                        Button { nav.open(.terminal(row.address)) } label: {
                            AgentRowView(row: row)
                        }
                        .buttonStyle(RowButtonStyle(selected: nav.selected == .terminal(row.address)))
                        .contextMenu { AgentMenu(address: row.address) }
                    }
                }
                if !spaces.isEmpty {
                    SectionLabel(title: "Spaces", count: store.tree.spaces.count)
                    CardList(items: spaces) { row in
                        SpaceRowView(row: row, agentCounts: agents.bySpace, action: { nav.openSpace($0, in: store) }) { space in
                            StatusMark(attention: store.attentionState.display(space, terminals: store.terminals), compact: true)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(HC.dim)
                        }
                        .buttonStyle(RowButtonStyle(selected: row.spaceID.map(Route.space) == nav.selected))
                        if case .space(let space, let worktree) = row {
                            ForEach(agents.tabless[space.id] ?? []) { terminal in
                                SheetDivider()
                                Button { nav.open(.terminal(terminal.address)) } label: {
                                    TerminalRowView(record: terminal, noTab: true)
                                        .padding(.leading, worktree == nil ? 22 : 44)
                                }
                                .buttonStyle(RowButtonStyle(selected: nav.selected == .terminal(terminal.address)))
                            }
                        }
                    }
                }
                if !others.isEmpty {
                    SectionLabel(title: "Other terminals", count: others.count)
                    CardList(items: others) { t in
                        Button { nav.open(.terminal(t.address)) } label: { TerminalRowView(record: t) }
                            .buttonStyle(RowButtonStyle(selected: nav.selected == .terminal(t.address)))
                    }
                }
                ModCardsSection().id("mods")
                Color.clear.frame(height: 90)
            }
            .padding(.horizontal, 16)
        }
        #if DEBUG
        .task(id: store.tree.spaces.count) {
            // HERDR_DEBUG_SCROLL=mods scrolls home to the mod cards (screenshots).
            guard ProcessInfo.processInfo.environment["HERDR_DEBUG_SCROLL"] == "mods", !spaces.isEmpty else { return }
            try? await Task.sleep(for: .seconds(1))
            proxy.scrollTo("mods", anchor: .top)
        }
        #endif
        }
        .scrollIndicators(.hidden)
        .background(sidebar ? HC.chrome : HC.canvas)
        .refreshable { await store.refresh() }
        .navigationTitle(store.machineTitle)
        .toolbarTitleDisplayMode(sidebar ? .inline : .large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { nav.showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
        .safeAreaInset(edge: .bottom) { HomeBottomBar(agents: agents) }
    }
}

struct RowButtonStyle: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if selected || configuration.isPressed {
                    RoundedRectangle(cornerRadius: HM.rowRadius).fill(configuration.isPressed ? HC.hover : HC.selected)
                        .padding(.horizontal, -8).padding(.vertical, 2)
                }
            }
    }
}

struct AgentMenu: View {
    @Environment(AppStore.self) private var store
    var address: String
    var body: some View {
        Button("Interrupt", systemImage: "stop.circle", role: .destructive) { Task { try? await store.interrupt(address) } }
        Button("Copy address", systemImage: "doc.on.doc") { UIPasteboard.general.string = address }
    }
}

private struct EmptyHome: View {
    @Environment(AppStore.self) private var store
    @Environment(Navigator.self) private var nav
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack").font(.system(size: 34, weight: .light)).foregroundStyle(HC.dim)
            Text(store.phase == .connected ? "No agents running" : "Waiting for \(store.machineTitle)")
                .font(HF.ui(16, .medium)).foregroundStyle(HC.muted)
            if store.phase == .connected {
                Button { nav.showNewAgent = true } label: { Label("Start an agent", systemImage: "plus") }
                    .buttonStyle(.glass).font(HF.ui(15, .medium))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

/// Shown above the lists while the connection isn't live.
struct ConnectionBanner: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        switch store.phase {
        case .connected:
            EmptyView()
        case .connecting(let step):
            HStack(spacing: 10) {
                Spinner(color: HC.working, size: 13)
                Text(step.isEmpty ? "Reconnecting…" : "\(step)…").font(HF.ui(14, .medium)).foregroundStyle(HC.fg)
                Spacer()
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(HC.popover, in: .rect(cornerRadius: sheetRadius))
            .padding(.top, 8)
        case .failed(let msg):
            failed(msg)
        case .idle:
            failed("Disconnected")
        }
    }

    private func failed(_ msg: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "bolt.horizontal.circle").foregroundStyle(HC.blocked)
            Text(msg).font(HF.ui(14, .medium)).foregroundStyle(HC.fg).lineLimit(2)
            Spacer()
            Button("Retry") { store.reconnect() }.buttonStyle(.glass).font(HF.ui(14, .semibold))
        }
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
        .background(HC.popover, in: .rect(cornerRadius: sheetRadius))
        .padding(.top, 8)
    }
}

/// Floating glass bar: machine status on the left, New agent on the right.
private struct HomeBottomBar: View {
    @Environment(AppStore.self) private var store
    @Environment(Navigator.self) private var nav
    let agents: SpaceTree.Agents
    @Namespace private var ns

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button { nav.showSettings = true } label: {
                    // Large text: drop the icon, then the name, then the agent count;
                    // "needs you" is the part worth keeping.
                    ViewThatFits(in: .horizontal) {
                        status(icon: true, name: true, count: true)
                        status(icon: false, name: true, count: true)
                        status(icon: false, name: false, count: true)
                        status(icon: false, name: false, count: agents.blocked == 0)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                }
                .accessibilityLabel("\(store.machineTitle), \(summary)\(agents.blocked > 0 ? ", \(agents.blocked) need\(agents.blocked == 1 ? "s" : "") you" : "")")
                .buttonStyle(.plain)
                .contentShape(.capsule)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("status", in: ns)

                Spacer(minLength: 0)

                Button { nav.newAgentSpace = nil; nav.showNewAgent = true } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .foregroundStyle(HC.accentFg)
                .contentShape(.circle)
                .glassEffect(.regular.tint(HC.accent).interactive(), in: .circle)
                .glassEffectID("new", in: ns)
                .accessibilityLabel("New agent")
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private var summary: String {
        agents.count == 1 ? "1 agent" : "\(agents.count) agents"
    }

    private func status(icon: Bool, name: Bool, count: Bool) -> some View {
        HStack(spacing: 8) {
            ConnectionDot(phase: store.phase)
            if icon { Image(systemName: "server.rack").font(.system(size: 12, weight: .medium)).foregroundStyle(HC.muted) }
            if name { Text(store.machineTitle).font(HF.ui(14.5, .semibold)).foregroundStyle(HC.fg).lineLimit(1) }
            if count { Text(summary).font(HF.ui(13)).foregroundStyle(HC.muted).lineLimit(1) }
            if agents.blocked > 0 {
                Text("\(count || name ? "· " : "")\(agents.blocked) need\(agents.blocked == 1 ? "s" : "") you")
                    .font(HF.ui(13, .medium)).foregroundStyle(HC.blocked).lineLimit(1)
            }
        }
        .fixedSize()
    }
}

// MARK: Mods

struct ModCardsSection: View {
    @Environment(Navigator.self) private var nav
    // Demo mode (screenshots) shows no mods: they'd read the builder's real data.
    private let mods = AppStore.isDemoMode ? [] : ModCatalog.all()

    var body: some View {
        if !mods.isEmpty {
            SectionLabel(title: "Mods", count: mods.count)
            VStack(spacing: 12) {
                ForEach(mods) { mod in
                    SheetCard {
                        ModPanelView(mod: mod.name)
                            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 300, alignment: .top)
                    }
                    .clipShape(.rect(cornerRadius: sheetRadius))
                    .contextMenu {
                        Button("Open \(mod.title)", systemImage: "arrow.up.left.and.arrow.down.right") { nav.modSheet = mod }
                    }
                }
            }
        }
    }
}

struct ModFullSheet: View {
    var mod: ModInfo
    var body: some View { ModSheetView(mod: mod.name) }
}
