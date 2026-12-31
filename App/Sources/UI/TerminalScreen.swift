import SwiftUI
import HerdrKit

/// An agent's live terminal. The SwiftTerm view sits in `TerminalHost` and is never
/// rebuilt by store changes: everything that reads the store lives in small
/// sibling views (banners, observers, key bar).
struct TerminalPage: View {
    let controller: TerminalController
    let shown: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TerminalHost(controller: controller, shown: shown)
            .background(Color(uiColor: .herdr("background")))
            .ignoresSafeArea(.container, edges: .horizontal)
            .overlay(alignment: .top) { TerminalBanner(controller: controller) }
            .safeAreaInset(edge: .bottom, spacing: 0) { TerminalBottomBar(input: store.input(controller.address), controller: controller, address: controller.address, shown: shown) }
            .background { TerminalObservers(controller: controller, address: controller.address) }
            .onAppear { controller.appear(store: store) }
            .onDisappear { controller.disappear() }
            .onChange(of: shown && scenePhase == .active, initial: true) { _, on in controller.setOnScreen(on) }
            // SwiftTerm doesn't answer a resign sent to whoever is first responder: ask it by name, or typing goes on reaching a hidden terminal.
            .onChange(of: shown) { _, on in if !on { controller.hideKeyboard() } }
    }
}

/// Invisible: forwards store changes for this one terminal to the controller.
private struct TerminalObservers: View {
    let controller: TerminalController
    let address: String
    @Environment(AppStore.self) private var store

    var body: some View {
        let rec = store.terminals[address]
        let connected = store.phase == .connected
        Color.clear
            .onChange(of: connected) { _, c in controller.storeChanged(connected: c, record: store.terminals[address]) }
            .onChange(of: rec?.isLive) { _, _ in controller.storeChanged(connected: connected, record: rec) }
            .onChange(of: rec?.raw["pid"]) { _, _ in controller.storeChanged(connected: connected, record: rec) }
            .onChange(of: SizeKey(cols: rec?.cols ?? 0, rows: rec?.rows ?? 0)) { _, s in
                controller.recordSizeChanged(cols: s.cols, rows: s.rows)
            }
    }
    private struct SizeKey: Equatable { var cols: Int; var rows: Int }
}

// MARK: Title

struct TerminalTitle: View {
    @Environment(AppStore.self) private var store
    let address: String

    var body: some View {
        let att = store.attention(of: address)
        let rec = store.terminals[address]
        BarTitleLayout {
            VStack(spacing: 0) {
                HStack(spacing: 7) {
                    ProgramIcon(program: store.programKey(of: address), size: 16)
                    Text(store.paneName(of: address))
                        .font(HF.ui(15.5, .semibold))
                        .foregroundStyle(HC.fg)
                        .lineLimit(1)
                    StatusMark(attention: att, compact: true)
                }
                if let place = store.tree.places[address] {
                    let space = store.spaceName(place.space)
                    let tab = place.space.tabs.count > 1 ? "" : " › " + place.tabName
                    Text(space + tab)
                        .lineLimit(1)
                        .font(HF.ui(12)).foregroundStyle(HC.muted)
                        .accessibilityIdentifier("agentPlace")
                } else if let rec {
                    ViewThatFits(in: .horizontal) {
                        ForEach(Names.shortenedPaths(store.tildePath(rec.cwd)), id: \.self) { Text($0).lineLimit(1) }
                    }
                    .font(HF.ui(12)).foregroundStyle(HC.muted)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct BarTitleLayout: SwiftUI.Layout {
    func makeCache(subviews: Subviews) -> CGFloat? { nil }

    func updateCache(_ truncatedWidth: inout CGFloat?, subviews: Subviews) {}

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache truncatedWidth: inout CGFloat?) -> CGSize {
        let title = subviews[0]
        guard let width = proposal.width else {
            return title.sizeThatFits(ProposedViewSize(width: truncatedWidth, height: proposal.height))
        }
        if width > 0 { truncatedWidth = width < title.sizeThatFits(.unspecified).width ? width : nil }
        return title.sizeThatFits(proposal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CGFloat?) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

// MARK: Banner

private struct TerminalBanner: View {
    let controller: TerminalController
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            switch controller.phase {
            case .live:
                EmptyView()
            case .attaching:
                capsule { Spinner(color: HC.working, size: 13); Text("Attaching…") }
            case .restarting:
                capsule { Spinner(color: HC.working, size: 13); Text("Restarting…") }
            case .lost:
                capsule {
                    Spinner(color: HC.working, size: 13)
                    Text(store.phase == .connected ? "Reattaching…" : "Reconnecting to \(store.machineTitle)…")
                }
            case .ended(let reason):
                capsule {
                    Image(systemName: "stop.circle").foregroundStyle(HC.idle)
                    Text("Ended · \(reason)")
                    Button("Output") { controller.showHistory() }.buttonStyle(.glass).controlSize(.small)
                }
            case .failed(let msg):
                capsule {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(HC.blocked)
                    Text(msg).lineLimit(2)
                    Button("Retry") { controller.retry() }.buttonStyle(.glass).controlSize(.small)
                }
            }
        }
        .animation(.smooth, value: controller.phase)
    }

    private func capsule<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 9) { c() }
            .font(HF.ui(14, .medium))
            .foregroundStyle(HC.fg)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 8)
            .padding(.horizontal, 16)
            .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: Bottom bar (key bar / quick actions / compose)

private struct TerminalBottomBar: View {
    @Bindable var input: AgentInput
    let controller: TerminalController
    let address: String
    let shown: Bool
    @Environment(AppStore.self) private var store
    @State private var composing = false
    @State private var confirmInterrupt = false
    @FocusState private var composeFocused: Bool

    var body: some View {
        let rec = store.terminals[address]
        let isAgent = rec?.statusWord != nil || (ProgramCatalog.info(store.programKey(of: address))?.isAgent ?? false)
        let attention = store.attention(of: address)
        let blocked = rec?.statusWord == "blocked"
        VStack(spacing: 0) {
            if composing {
                composeBar(isAgent: isAgent)
            } else if controller.keyboardVisible {
                KeyBar(controller: controller)
            } else {
                if blocked, let shown = input.screen, let dialog = shown.question, !dialog.choices.isEmpty {
                    if dialog.incomplete { OffscreenNotice() }
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(dialog.choices, id: \.key) { choice in
                                let title = "\(choice.key). \(choice.label)"
                                textButton(title, label: title) {
                                    store.answer(address, shown: shown, key: choice.key)
                                }
                                .accessibilityIdentifier("quick-\(choice.key)")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .id(dialog.content)
                    .disabled(input.sending || input.answered == shown)
                }
                actions(isAgent: isAgent, blocked: blocked, working: attention == .working)
                    // Buttons put in while the page is hidden (the keyboard goes down after a switch) miss their first tap.
                    .id(shown)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .composerBox()
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        // Fixed 44-pt controls: past this size the bar would push the terminal off-screen.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .confirmationDialog("Interrupt \(store.paneName(of: address))?", isPresented: $confirmInterrupt, titleVisibility: .visible) {
            Button("Interrupt", role: .destructive) { interrupt() }
        } message: {
            Text("Stops the agent's current turn.")
        }
        .task(id: shown && blocked) { if shown && blocked { await store.watchQuestion(address) } }
        .animation(.smooth(duration: 0.25), value: composing)
        .animation(.smooth(duration: 0.25), value: controller.keyboardVisible)
    }

    // Keyboard hidden: big friendly actions. Interrupt sits on the far left,
    // away from Enter, and asks first (it's also in the … menu).
    private func actions(isAgent: Bool, blocked: Bool, working: Bool) -> some View {
        HStack(spacing: 8) {
            iconButton("keyboard", label: "Show keyboard") { controller.showKeyboard() }
            if working {
                iconButton("stop.fill", label: "Interrupt", tint: HC.blocked) { confirmInterrupt = true }
            }
            if isAgent {
                Button {
                    composing = true
                    composeFocused = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "text.bubble")
                        Text(blocked ? "Show draft" : "Send prompt").lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(HF.ui(15, .medium))
                    .foregroundStyle(HC.muted)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .frame(maxWidth: .infinity)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .contentShape(.capsule)
            } else {
                Spacer(minLength: 0)
            }
            textButton("esc", label: "Escape") { controller.send([0x1b]) }
            iconButton("return", label: "Enter") { controller.send([0x0d]) }
        }
    }

    private func interrupt() {
        Task { do { try await store.interrupt(address) } catch { controller.send([0x03]) } }
    }

    private func composeBar(isAgent: Bool) -> some View {
        let empty = input.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 8) {
            iconButton("xmark", label: "Close") { composing = false; composeFocused = false }
            TextField(isAgent ? "Message \(store.paneName(of: address))" : "Command", text: $input.draft, axis: .vertical)
                .font(HF.ui(15.5))
                .lineLimit(1...5)
                .focused($composeFocused)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.send)
                .onSubmit(submit)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            Button(action: submit) {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                    .composerCircle(active: !empty)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(empty ? HC.dim : HC.accentFg)
            .disabled(input.sending || empty)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("terminal-send")
        }
    }

    /// Keeps the draft until the text is delivered; on failure it stays in the
    /// field and a toast says so (the phone may be reconnecting).
    private func submit() {
        guard store.terminals[address]?.statusWord != "blocked" else { return store.reportInputFailure(InputFailure.choice) }
        let original = input.draft
        let text = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, input.begin() else { return }
        let generation = store.generation
        let record = store.terminals[address]
        let agent = ProgramCatalog.info(store.programKey(of: address))?.isAgent == true
        Task {
            do {
                switch AgentInput.route(record: record, agent: agent, live: controller.phase == .live) {
                case .agent:
                    try await store.send(address, text: text, generation: generation)
                case .shell:
                    guard generation == store.generation else { throw InputFailure.unreadable }
                    controller.send(text)
                    controller.send([0x0d])
                case .unavailable:
                    throw HerdrError(message: "Not connected to \(store.machineTitle).")
                }
                input.finish(sent: original)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                input.finish()
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                store.reportInputFailure(error)
            }
        }
    }

    private func iconButton(_ symbol: String, label: String, tint: Color? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .composerCircle()
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint ?? HC.fg)
        .accessibilityLabel(label)
    }

    private func textButton(_ t: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(HF.mono(14, .semibold)).padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(HC.fg)
        .contentShape(.capsule)
        .background { Capsule().fill(HC.fieldButton).frame(height: 36).padding(.horizontal, 4) }
        .accessibilityLabel(label)
    }
}

struct KeyBar: View {
    let controller: TerminalController

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    key("esc", label: "Escape") { controller.send([0x1b]) }
                    key("tab", label: "Tab") { controller.send([0x09]) }
                    key("⇧tab", label: "Shift Tab") { controller.send([0x1b, 0x5b, 0x5a]) }
                    toggle("ctrl", on: controller.ctrlLatched) { controller.ctrlLatched.toggle() }
                    toggle("alt", on: controller.altLatched) { controller.altLatched.toggle() }
                    symbol("arrow.left", label: "Left") { controller.arrow("D") }
                    symbol("arrow.up", label: "Up") { controller.arrow("A") }
                    symbol("arrow.down", label: "Down") { controller.arrow("B") }
                    symbol("arrow.right", label: "Right") { controller.arrow("C") }
                    key("^C", label: "Control C") { controller.send([0x03]) }
                    key("|", label: "Pipe") { controller.send("|") }
                    key("~", label: "Tilde") { controller.send("~") }
                    key("/", label: "Slash") { controller.send("/") }
                    key("-", label: "Dash") { controller.send("-") }
                    symbol("doc.on.clipboard", label: "Paste") { controller.paste() }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .contentShape(.rect)
            symbol("keyboard.chevron.compact.down", label: "Hide keyboard") { controller.hideKeyboard() }
        }
    }

    private func key(_ t: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(HF.mono(14, .medium)).frame(minWidth: 40, minHeight: 38).padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
        .foregroundStyle(HC.fg)
        .contentShape(.rect(cornerRadius: 10))
        .background { Capsule().fill(HC.fieldButton).frame(height: 36) }
        .accessibilityLabel(label)
    }

    private func toggle(_ t: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(HF.mono(14, on ? .bold : .medium)).frame(minWidth: 44, minHeight: 38).padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
        .foregroundStyle(on ? HC.accentFg : HC.fg)
        .contentShape(.rect(cornerRadius: 10))
        .background { Capsule().fill(on ? HC.accent : HC.fieldButton).frame(height: 36) }
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func symbol(_ s: String, label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: s).font(.system(size: 14, weight: .semibold))
                .composerCircle()
                .frame(minWidth: 40, minHeight: 38)
        }
        .buttonStyle(.plain)
        .foregroundStyle(HC.fg)
        .contentShape(.rect(cornerRadius: 10))
        .accessibilityLabel(label)
    }
}

struct OffscreenNotice: View {
    var body: some View {
        Text("Part of this prompt is off screen. Make the terminal taller on your computer to see more.")
            .font(HF.ui(14, .semibold)).foregroundStyle(HC.blocked)
            .fixedSize(horizontal: false, vertical: true)
    }
}
