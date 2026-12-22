import SwiftUI
import HerdrKit

/// An agent's page: its conversation (Chat) or its live terminal. Chat is
/// offered for Claude Code and Codex, whose transcripts the box can read; the choice is
/// app-wide and remembered.
struct AgentScreen: View {
    let address: String
    @Environment(AppStore.self) private var store
    @AppStorage("agentViewMode") private var mode = "chat"

    var body: some View {
        if ["claude", "codex"].contains(store.programKey(of: address)) && mode == "chat" {
            ChatScreen(address: address)
        } else {
            TerminalScreen(address: address)
        }
    }
}

private struct ChatScreen: View {
    let address: String
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("agentViewMode") private var mode = "chat"
    @State private var model: ChatModel
    @State private var showFiles = false
    @State private var showChanges = false

    init(address: String) {
        self.address = address
        _model = State(initialValue: ChatModel(address: address))
    }

    var body: some View {
        let folder = store.terminals[address]?.cwd ?? ""
        ChatView(address: address, model: model)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { TerminalTitle(address: address) }
                if let meta = model.meta, meta.percent != nil {
                    ToolbarItem(placement: .topBarTrailing) { ContextRing(meta: meta) }
                        .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis") {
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
                            Button("Show terminal", systemImage: "terminal") { withAnimation(.smooth(duration: 0.25)) { mode = "terminal" } }
                            Button("Files", systemImage: "folder") { showFiles = true }
                            Button("Changes", systemImage: "plusminus") { showChanges = true }
                        }
                    }
                    .accessibilityIdentifier("agentMore")
                }
            }
            // The agent process's folder: its own shell commands run in child shells, so it stays where the agent started.
            .sheet(isPresented: $showFiles) { FilesSheet(folder: folder) }
            .sheet(isPresented: $showChanges) { ChangesSheet(folder: folder) }
            .onAppear {
                store.visibleTerminal = address
                store.markSeen(address)
            }
            .onDisappear { if store.visibleTerminal == address { store.visibleTerminal = nil } }
            .onChange(of: store.terminals[address]?.statusWord) { _, _ in store.markSeen(address) }
            .onChange(of: scenePhase) { _, p in if p == .active { store.markSeen(address) } }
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
