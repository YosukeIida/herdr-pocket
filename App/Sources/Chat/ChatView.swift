import SwiftUI
import HerdrKit

/// An agent's conversation as native messages, read from its transcript.
/// Holds no terminal attach: nothing here types into or resizes the program
/// except Send, Stop and the blocked card's choices.
struct ChatView: View {
    let address: String
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    let model: ChatModel
    let onScreen: Bool
    @State private var shownTurns = ChatView.turnPage
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var pinned = true
    @State private var landed = false
    @State private var showChanges = false

    /// What changes the bottom of the chat.
    private struct BottomKey: Equatable { var revision: Int; var working: Bool; var blocked: Bool; var changes: ChangeCount? }
    private struct ChangesKey: Equatable { var reading: Bool; var lastTurn: Int?; var steps: Int? }
    static let turnPage = 30

    var body: some View {
        let att = store.attention(of: address)
        let rec = store.terminals[address]
        ScrollView {
            // Not Lazy: a LazyVStack bottom-anchored with tall rows loses its rendered
            // rows when a send changes the composer and the last turn at once (the
            // chat went blank until scrolled). Eager rows can't; `shown` caps the cost.
            VStack(alignment: .leading, spacing: 18) {
                content(working: att == .working, blocked: att == .blocked)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        // Follow the conversation while you're at the bottom; leave you be when you've scrolled up.
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { g in
            g.visibleRect.maxY >= g.contentSize.height - 80
        } action: { _, atBottom in
            // Until the chat first lands on its latest turn, keep sending it there: the
            // transcript arrives after the first layout (mid-push from Home), when an
            // earlier scrollTo has nothing to scroll and the eager stack sits at the top.
            if !landed, !model.turns.isEmpty {
                if atBottom { landed = true } else { position.scrollTo(edge: .bottom); return }
            }
            pinned = atBottom
        }
        .onChange(of: BottomKey(revision: model.revision, working: att == .working, blocked: att == .blocked, changes: model.changes)) { _, _ in
            if pinned { position.scrollTo(edge: .bottom) }
        }
        .scrollEdgeEffectStyle(.hard, for: .top)
        .scrollDismissesKeyboard(.interactively)
        .background(HC.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if att == .blocked { BlockedCard(address: address, onScreen: onScreen) }
                ChatComposer(address: address, working: att == .working, blocked: att == .blocked, model: model, onScreen: onScreen)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
            .background(alignment: .bottom) { HC.canvas.ignoresSafeArea(edges: .bottom).frame(height: 16) }
        }
        .onChange(of: onScreen, initial: true) { _, on in if on { model.start(store: store) } else { model.stop() } }
        .task(id: ChangesKey(reading: onScreen && scenePhase == .active && store.phase == .connected && att != .working,
                             lastTurn: model.turns.last?.id, steps: model.turns.last?.steps.count)) {
            if onScreen, scenePhase == .active, store.phase == .connected, att != .working { await model.readChanges(store: store) }
        }
        .sheet(isPresented: $showChanges) { ChangesSheet(folder: rec?.cwd ?? "") }
        .onDisappear { model.stop() }
        .onChange(of: rec?.statusWord) { _, _ in model.nudge() }
        .onChange(of: rec?.title) { if store.chatAgent(address) == .opencode { model.nudge() } }
        .onChange(of: rec?.turn) { _, _ in model.nudge() }
        .onChange(of: store.phase) { _, p in if p == .connected { model.nudge() } }
        .onChange(of: scenePhase) { _, p in if p == .active { model.nudge() } }
    }

    @ViewBuilder private func content(working: Bool, blocked: Bool) -> some View {
        switch model.phase {
        case .loading where model.turns.isEmpty:
            HStack(spacing: 10) { ProgressView(); Text("Reading the conversation…").foregroundStyle(HC.muted) }
                .font(HF.ui(14)).frame(maxWidth: .infinity).padding(.top, 60)
        case .unavailable(let why):
            emptyState("text.bubble", why, hint: "Open the terminal to see the screen.")
        case .failed(let why) where model.turns.isEmpty:
            emptyState("exclamationmark.triangle", "Couldn't read the conversation", hint: why)
        default:
            if model.hasEarlier, shownTurns >= model.turns.count {
                Button { Task { await model.loadEarlier(); shownTurns += Self.turnPage } } label: {
                    HStack(spacing: 8) {
                        if model.loadingEarlier { ProgressView() } else { Image(systemName: "clock.arrow.circlepath") }
                        Text("Show earlier messages")
                    }
                    .font(HF.ui(13)).foregroundStyle(HC.muted).frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .disabled(model.loadingEarlier)
                .accessibilityIdentifier("chatEarlier")
            }
            let shown = model.turns.suffix(shownTurns)
            if shown.count < model.turns.count {
                Button { shownTurns += Self.turnPage } label: {
                    Label("Show \(min(Self.turnPage, model.turns.count - shown.count)) earlier", systemImage: "chevron.up")
                        .font(HF.ui(13, .medium)).foregroundStyle(HC.dim)
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            ForEach(shown) { turn in
                TurnView(turn: turn, isLast: turn.id == model.turns.last?.id, working: working)
            }
            if working { WorkingRow(since: model.turns.last?.startedAt) }
            if !working, !blocked, let changes = model.changes, changes.files > 0 { ChangesPill(changes: changes) { showChanges = true } }
            if model.stale {
                Label("Couldn't refresh. This may be out of date; retrying.", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                    .font(HF.ui(12.5)).foregroundStyle(HC.dim).frame(maxWidth: .infinity)
            }
        }
    }

    private func emptyState(_ symbol: String, _ title: String, hint: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(HC.dim)
            Text(title).font(HF.ui(15, .medium)).foregroundStyle(HC.fg).multilineTextAlignment(.center)
            Text(hint).font(HF.ui(13)).foregroundStyle(HC.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.top, 80).padding(.horizontal, 24)
    }
}

// MARK: Turn

private struct TurnView: View {
    let turn: ChatTurn
    let isLast: Bool
    let working: Bool
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if turn.compacted {
                divider("Conversation compacted")
            }
            switch turn.prompt {
            case .user(let s): UserBubble(text: s)
            case .note(let s): chip("bell", s)
            case .command(let s): chip("command", s, mono: true)
            case nil: EmptyView()
            }
            let running = isLast && turn.durationMs == nil && working
            let (folded, final) = split(running: running)
            if !folded.isEmpty {
                if running {
                    steps(folded, running: true)
                } else {
                    FoldRow(expanded: $expanded, durationMs: turn.durationMs, summary: ChatFold.summary(folded))
                    if expanded { steps(folded, running: false) }
                }
            }
            if let final { ChatMarkdown(text: final).padding(.top, 2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Finished turns show only their last answer; the work folds above it.
    private func split(running: Bool) -> ([ChatStep], String?) {
        if running { return (turn.steps, nil) }
        if case .text(_, let s)? = turn.steps.last { return (Array(turn.steps.dropLast()), s) }
        return (turn.steps, nil)
    }

    private func steps(_ s: [ChatStep], running: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(s) { step in
                switch step {
                case .text(_, let t): ChatMarkdown(text: t, size: 14.5, color: HC.muted)
                case .tools(_, let calls): ToolGroup(calls: calls, running: running)
                }
            }
        }
        .padding(.leading, 10)
        .overlay(alignment: .leading) { HC.border.frame(width: 1.5) }
    }

    private func chip(_ symbol: String, _ text: String, mono: Bool = false) -> some View {
        Label(text, systemImage: symbol)
            .font(mono ? HF.mono(12.5) : HF.ui(12.5))
            .foregroundStyle(HC.muted)
            .lineLimit(2)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(HC.raised, in: .capsule)
            .frame(maxWidth: .infinity)
    }

    private func divider(_ text: String) -> some View {
        HStack(spacing: 10) {
            HC.border.frame(height: 1)
            Text(text).font(HF.ui(11.5, .medium)).foregroundStyle(HC.dim).fixedSize()
            HC.border.frame(height: 1)
        }
    }
}

private struct UserBubble: View {
    let text: String
    var body: some View {
        HStack {
            Spacer(minLength: 48)
            ChatMarkdown.styled(text, size: 15.5)
                .foregroundStyle(HC.fg)
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(HC.accent.opacity(0.16), in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(HC.accent.opacity(0.25), lineWidth: 1))
        }
    }
}

private struct FoldRow: View {
    @Binding var expanded: Bool
    let durationMs: Int?
    let summary: WorkSummary
    var body: some View {
        Button { withAnimation(.smooth(duration: 0.25)) { expanded.toggle() } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .bold))
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                Text("\(summary.text)\(Text(summary.failedText.map { " \($0)" } ?? "").foregroundStyle(HC.blocked))\(durationMs.map { " · \(ToolStyle.duration(ms: $0))" } ?? "")")
                    .font(HF.ui(13))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(HC.muted)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fold")
        .accessibilityHint(expanded ? "Hides the steps" : "Shows the steps")
    }
}

private struct WorkingRow: View {
    let since: Date?
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: 8) {
            PhaseAnimator(still ? [0] : [0, 1, 2]) { p in
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in Circle().frame(width: 5, height: 5).opacity([1, 0.6, 0.3][(i - p + 3) % 3]) }
                }
            } animation: { _ in .easeInOut(duration: 0.35) }
            if let since {
                Text(timerInterval: since...Date.distantFuture, countsDown: false)
                    .font(HF.mono(12.5))
                    .monospacedDigit()
                    .fixedSize()
            }
            Text("Working").font(HF.ui(13))
        }
        .foregroundStyle(HC.working)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    // Why not contentShape(inset(by: -4)): after a trip to the terminal page, taps on such a button did nothing (iOS 27.3).
    func reach44() -> some View { padding(4).contentShape(.rect).padding(-4) }
}

private struct ChangesPill: View {
    let changes: ChangeCount
    let open: () -> Void

    var body: some View {
        let files = "\(changes.files) file\(changes.files == 1 ? "" : "s")"
        let counted = changes.added + changes.removed > 0
        Button(action: open) {
            HStack(spacing: 10) {
                Text("Changes").font(HF.ui(13.5, .semibold)).foregroundStyle(HC.fg)
                HC.border.frame(width: 1, height: 18)
                if counted {
                    HStack(spacing: 6) {
                        Text("+\(changes.added)").foregroundStyle(HC.connected)
                        Text("\u{2212}\(changes.removed)").foregroundStyle(HC.blocked)
                    }
                } else {
                    Text(files).foregroundStyle(HC.muted)
                }
            }
            .font(HF.ui(13.5)).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(HC.popover, in: .capsule)
            .reach44()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Changes, \(counted ? "\(changes.added) lines added, \(changes.removed) removed" : files)")
        .accessibilityIdentifier("changesPill")
    }
}

// MARK: Tools

private struct ToolGroup: View {
    let calls: [ToolCall]
    let running: Bool
    @State private var showAll = false
    private let visible = 4

    var body: some View {
        let shown = showAll || calls.count <= visible + 1 ? calls[...] : calls.suffix(visible)
        VStack(alignment: .leading, spacing: 2) {
            if shown.count < calls.count {
                Button { withAnimation(.smooth(duration: 0.2)) { showAll = true } } label: {
                    Text("\(calls.count - shown.count) earlier step\(calls.count - shown.count == 1 ? "" : "s")")
                        .font(HF.ui(12.5)).foregroundStyle(HC.dim)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            ForEach(shown) { ToolRow(call: $0, running: running) }
        }
    }
}

private struct ToolRow: View {
    let call: ToolCall
    let running: Bool
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { withAnimation(.smooth(duration: 0.2)) { open.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: ToolStyle.symbol(call.name))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(HC.muted)
                        .frame(width: 18)
                    Text(ToolStyle.title(call.name))
                        .font(HF.ui(13.5, .semibold)).foregroundStyle(HC.fg)
                        .lineLimit(1).layoutPriority(1)
                    Text(call.summary)
                        .font(HF.ui(13)).foregroundStyle(HC.muted)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    status
                }
                .frame(minHeight: 28)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(ToolStyle.title(call.name)), \(call.summary)\(call.isError ? ", failed" : "")")
            if open {
                if !call.detail.isEmpty { code(call.detail) }
                if let out = call.output, !out.isEmpty { code(out, error: call.isError) }
            }
        }
    }

    @ViewBuilder private var status: some View {
        if call.output == nil {
            if running { ProgressView().controlSize(.mini) }
        } else if call.isError {
            Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(HC.blocked)
        }
    }

    private func code(_ s: String, error: Bool = false) -> some View {
        ScrollView([.horizontal, .vertical]) {
            Text(s)
                .font(HF.mono(11.5))
                .foregroundStyle(error ? HC.blocked : HC.muted)
                .textSelection(.enabled)
                .padding(10)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: 220, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background(HC.background, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(HC.border, lineWidth: 1))
        .padding(.leading, 26)
    }
}

// MARK: Markdown (ModMarkdown + tables)

struct ChatMarkdown: View {
    let text: String
    var size: Double = 15.5
    var color: Color = HC.fg

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Self.chunks(text).enumerated()), id: \.offset) { _, c in
                switch c {
                case .table(let rows): table(rows)
                case .markdown(let md):
                    ForEach(Array(ModMarkdown.blocks(md).enumerated()), id: \.offset) { _, b in block(b) }
                }
            }
        }
        .font(HF.ui(size))
        .foregroundStyle(color)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func block(_ b: ModMarkdown.Block) -> some View {
        switch b {
        case .heading(let level, let s):
            Self.styled(s, size: size + max(0, 4 - Double(level)) * 1.5, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        case .item(let marker, let indent, let s):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(marker).foregroundStyle(HC.dim)
                Self.styled(s, size: size).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(indent) * 14)
        case .code(let s):
            ScrollView(.horizontal) {
                Text(s).font(HF.mono(size - 3)).padding(10)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HC.background, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(HC.border, lineWidth: 1))
        case .quote(let s):
            Self.styled(s, size: size)
                .foregroundStyle(HC.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 10)
                .overlay(alignment: .leading) { HC.border.frame(width: 2) }
        case .rule:
            HC.border.frame(height: 1).padding(.vertical, 4)
        case .paragraph(let s):
            Self.styled(s, size: size).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func table(_ rows: [[String]]) -> some View {
        ScrollView(.horizontal) {
            let columns = rows.map(\.count).max() ?? 0
            TableLayout(columns: columns) {
                HC.border
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    ForEach(0..<columns, id: \.self) { c in
                        Self.styled(c < row.count ? row[c] : "", size: size - 2, weight: i == 0 ? .semibold : .regular)
                            .foregroundStyle(i == 0 ? HC.fg : HC.muted)
                    }
                }
            }
            .padding(12)
        }
        .scrollIndicators(.hidden)
        .background(HC.background, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(HC.border, lineWidth: 1))
    }

    enum Chunk { case markdown(String), table([[String]]) }

    private static var styledCache: [String: Text] = [:]

    /// Inline markdown as Text segments with explicit fonts: the UI face is a
    /// custom variable font, and SwiftUI doesn't map markdown's bold/italic
    /// intents onto it, so each run gets its weight, face and color directly.
    static func styled(_ s: String, size: Double, weight: Font.Weight = .regular) -> Text {
        let key = "\(size)|\(weight)|\(s)"
        if let t = styledCache[key] { return t }
        let a = ModMarkdown.inline(s)
        var out = Text("")
        for run in a.runs {
            let piece = AttributedString(a[run.range])
            let intent = run.inlinePresentationIntent ?? []
            var t: Text
            if intent.contains(.code) {
                t = Text(piece).font(HF.mono(size - 1.5)).foregroundColor(HC.fg)
            } else {
                let f = HF.ui(size, intent.contains(.stronglyEmphasized) ? .semibold : weight, italic: intent.contains(.emphasized))
                t = Text(piece).font(f)
                if run.link != nil { t = t.foregroundColor(HC.accent) }
            }
            out = Text("\(out)\(t)")
        }
        if styledCache.count > 1024 { styledCache.removeAll() }
        styledCache[key] = out
        return out
    }

    /// Pipe tables ("| a | b |" with a "|---|" rule) come out; the rest is markdown.
    static func chunks(_ text: String) -> [Chunk] {
        var out: [Chunk] = []
        var md: [String] = [], tbl: [String] = []
        var inFence = false
        func flushMD() { if !md.isEmpty { out.append(.markdown(md.joined(separator: "\n"))); md = [] } }
        func flushTable() {
            guard !tbl.isEmpty else { return }
            let rows = tbl.filter { !$0.replacingOccurrences(of: " ", with: "").allSatisfy { "|-:".contains($0) } }
                .map { line in
                    line.trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                        .components(separatedBy: "|")
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                }
            if tbl.count >= 2 { flushMD(); out.append(.table(rows)) } else { md += tbl }
            tbl = []
        }
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { inFence.toggle() }
            if !inFence, t.hasPrefix("|"), t.count > 1 { tbl.append(line); continue }
            flushTable()
            md.append(line)
        }
        flushTable(); flushMD()
        return out
    }
}

/// The rule under the header, then the cells row by row. A Grid in a horizontal scroll sizes a row
/// for unwrapped text, so cells that wrap ran over each other.
private struct TableLayout: SwiftUI.Layout {
    let columns: Int
    private let maxColumn: CGFloat = 260
    private let gap = CGSize(width: 14, height: 7)

    struct Sizes { var widths: [CGFloat], heights: [CGFloat] }

    func makeCache(subviews: Subviews) -> Sizes {
        let cells = subviews.dropFirst()
        var sizes = Sizes(widths: Array(repeating: 0, count: columns), heights: [])
        for (i, cell) in cells.enumerated() {
            sizes.widths[i % columns] = max(sizes.widths[i % columns], min(maxColumn, cell.sizeThatFits(.unspecified).width.rounded(.up)))
        }
        for (i, cell) in cells.enumerated() {
            if i % columns == 0 { sizes.heights.append(0) }
            let height = cell.sizeThatFits(ProposedViewSize(width: sizes.widths[i % columns], height: nil)).height
            sizes.heights[i / columns] = max(sizes.heights[i / columns], height)
        }
        return sizes
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) -> CGSize {
        CGSize(width: cache.widths.reduce(0, +) + gap.width * CGFloat(max(0, columns - 1)),
               height: cache.heights.reduce(0, +) + gap.height * CGFloat(max(0, cache.heights.count)) + 1)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) {
        var y = bounds.minY
        for (r, height) in cache.heights.enumerated() {
            var x = bounds.minX
            for c in 0..<columns {
                subviews[1 + r * columns + c].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: cache.widths[c], height: height))
                x += cache.widths[c] + gap.width
            }
            y += height + gap.height
            if r == 0 {
                subviews[0].place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: 1))
                y += 1 + gap.height
            }
        }
    }
}

// MARK: Blocked card

/// The agent's own dialog (permission or question), read from its screen,
/// as buttons. Sends the option's number key; never resends.
private struct BlockedCard: View {
    let address: String
    let onScreen: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var dialog: AgentDialog?
    @State private var sent: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(dialog?.question ?? "\(store.paneName(of: address)) needs you", systemImage: "hand.raised.fill")
                .font(HF.ui(14.5, .semibold))
                .foregroundStyle(HC.fg)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 8)
            if let dialog, !dialog.options.isEmpty {
                ForEach(dialog.options, id: \.key) { o in
                    Button { choose(o.key) } label: {
                        HStack(spacing: 10) {
                            Text(o.key).font(HF.mono(13, .semibold)).foregroundStyle(HC.dim).frame(width: 16)
                            Text(o.label).font(HF.ui(14.5)).foregroundStyle(HC.fg).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if sent == o.key { ProgressView().controlSize(.small) }
                        }
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .contentShape(.rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .background(HC.raised, in: .rect(cornerRadius: 12))
                    .disabled(sent != nil)
                }
            } else {
                Text("Open the terminal to answer it, or send a reply below.")
                    .font(HF.ui(13)).foregroundStyle(HC.muted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(HC.blocked.opacity(0.12)), in: .rect(cornerRadius: 22))
        .task(id: onScreen) {
            // Another question may be up by the time the chat is back: its options must not send this one's keys.
            if onScreen { await watch() } else { dialog = nil; sent = nil }
        }
    }

    private func watch() async {
        while !Task.isCancelled {
            if let text = try? await store.read(address, lines: 0), !Task.isCancelled {
                let d = AgentDialog.parse(text)
                if d != dialog { dialog = d; sent = nil }
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
    }

    private func choose(_ key: String) {
        sent = key
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            do { try await store.keys(address, [key]) }
            catch {
                sent = nil
                store.toast("Not sent", body: error.localizedDescription, level: "error")
            }
        }
    }
}

// MARK: Composer

private struct ChatComposer: View {
    let address: String
    let working: Bool
    let blocked: Bool
    let model: ChatModel
    let onScreen: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft = ""
    @State private var pickedCommand: String?
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var attachments: [Attachment] = []
    @State private var reading = 0
    @State private var pending: Action?
    @State private var focused = false
    @State private var showAdd = false
    @State private var showPicker = false
    @State private var showModes = false
    @State private var showModels = false
    @State private var mode: PermissionMode?
    @State private var sawBypass = false

    struct Attachment: Identifiable {
        let id = UUID()
        let data: Data
        let preview: UIImage?
        var name: String?
        var path: String?
        var sent = 0.0
        var failed = false
    }

    enum Action { case message, command }

    private var sending: Bool { pending == .message }
    private var loading: Bool { reading > 0 }
    private var takesAttachments: Bool { pending == nil && !loading }

    var body: some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty
        let agent = store.chatAgent(address)
        let claude = agent == .claude
        let codex = agent == .codex
        let expanded = focused || !empty || showModes || showModels || showPicker || showAdd || loading
        let started = store.terminals[address]?.statusWord != nil
        let showCommands = agent != nil && started && focused && attachments.isEmpty && !blocked && verticalSizeClass != .compact
        let query = showCommands && draft != pickedCommand ? SlashCommand.query(draft) : nil
        VStack(alignment: .leading, spacing: 0) {
            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) { ForEach(attachments) { thumbnail($0) } }
                        .padding(.top, 7).padding(.horizontal, 7).padding(.bottom, 10)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            HStack(spacing: 8) {
                if !expanded { attachButton }
                ComposerField(placeholder: "\(blocked ? "Reply to" : "Message") \(store.paneName(of: address))", text: $draft, focused: $focused,
                              takesImages: takesAttachments, onScreen: onScreen) { $0.forEach(add) }
                    .padding(.top, expanded ? 4 : 0).padding(.horizontal, 4).padding(.bottom, expanded ? 20 : 0)
                if !expanded { sendButton(empty: empty) }
            }
            if expanded {
                HStack(spacing: 8) {
                    attachButton
                    if claude {
                        Button { showModes = true } label: {
                            Image(systemName: mode?.symbol ?? "slider.horizontal.3")
                                .font(.system(size: 15, weight: .medium))
                                .frame(width: 36, height: 36)
                                .background(HC.fieldButton, in: .circle)
                                .reach44()
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(mode == nil ? HC.dim : HC.fg)
                        .disabled(blocked || pending != nil)
                        .opacity(blocked ? 0.4 : 1)
                        .accessibilityLabel("Switch permission mode")
                        .accessibilityValue(mode?.title ?? "Unknown")
                    }
                    if codex {
                        Button { openPicker("/permissions") } label: {
                            Image(systemName: "hand.raised").font(.system(size: 15, weight: .medium))
                                .frame(width: 36, height: 36)
                                .background(HC.fieldButton, in: .circle)
                                .reach44()
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(HC.fg)
                        .disabled(blocked || pending != nil)
                        .opacity(blocked ? 0.4 : 1)
                        .accessibilityLabel("Change permissions")
                    }
                    if claude || codex {
                        ModelChip(meta: model.meta ?? SessionMeta()) { if claude { showModels = true } else { openPicker("/model") } }
                            .disabled(codex && (blocked || pending != nil))
                    }
                    Spacer(minLength: 0)
                    sendButton(empty: empty)
                }
            }
        }
        .padding(10)
        .background(HC.field, in: .rect(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(HC.border, lineWidth: 1).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("composer-box")
        .overlay(alignment: .top) {
            ZStack {
                if let query {
                    commandList(query)
                        .frame(maxWidth: .infinity)
                        .background(HC.field)
                        .clipShape(.rect(cornerRadius: 28))
                        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(HC.border, lineWidth: 1).allowsHitTesting(false) }
                }
            }
            .alignmentGuide(.top) { $0.height + 8 }
        }
        .onChange(of: draft) { if draft != pickedCommand { pickedCommand = nil } }
        .task(id: query != nil) { if query != nil { await model.readCommands(store: store) } }
        .padding(.horizontal, expanded ? 0 : 8)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(.smooth(duration: 0.2), value: expanded)
        .sheet(isPresented: $showAdd) { AddSheet(onPhotos: addPhotos, onFiles: addFiles) }
        .sheet(isPresented: $showModels) {
            ModelSheet(meta: model.meta ?? SessionMeta(), models: model.models, ultracode: store.ultracode(address),
                       blocked: blocked, pending: pending != nil, choose: command, setUltracode: setUltracode)
        }
        .sheet(isPresented: $showModes) { ModeSheet(mode: mode, refusal: refusal, choose: switchMode) }
        .task(id: claude && onScreen && scenePhase == .active) { if claude, onScreen, scenePhase == .active { await watchMode() } }
        .onChange(of: mode) { _, new in if new == .bypass { sawBypass = true } }
        .sheet(isPresented: $showPicker, onDismiss: closePicker) { PickerSheet(address: address) }
        .onAppear {
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            // UI tests: a ready draft, so Send can be tapped with no keyboard up.
            if let d = env["HERDR_DEBUG_DRAFT"], draft.isEmpty { draft = d }
            if let codes = env["HERDR_DEBUG_ATTACH"], attachments.isEmpty {
                codes.split(separator: ",").enumerated().forEach { add(Self.debugImage(String($1), $0)) }
            }
            if let bytes = env["HERDR_DEBUG_FILE"].flatMap(Int.init), attachments.isEmpty {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("Report 2026.pdf")
                try? Data(count: bytes).write(to: url)
                addFiles([url])
            }
            #endif
        }
    }

    @ViewBuilder private func commandList(_ query: String) -> some View {
        switch model.commands {
        case .unread, .reading:
            HStack {
                ProgressView().controlSize(.small)
                Text("Reading commands…").font(HF.ui(13)).foregroundStyle(HC.muted)
            }
            .frame(height: 52)
        case .failed:
            Text("Couldn’t read commands. You can still type a command.")
                .font(HF.ui(13)).foregroundStyle(HC.muted).padding(.horizontal, 18).frame(minHeight: 52)
        case .ready(let commands):
            let matches = SlashCommand.matching(commands, query: query)
            if !matches.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(matches) { command in
                            Button {
                                draft = command.insertion
                                pickedCommand = draft
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(command.text).font(HF.mono(14, .semibold)).foregroundStyle(HC.accent)
                                    Text(command.detail).font(HF.ui(13)).foregroundStyle(HC.muted)
                                }
                                .lineLimit(1).padding(.horizontal, 18)
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("command-\(command.name)")
                        }
                    }
                }
                .scrollDismissesKeyboard(.never)
                .frame(height: min(264, CGFloat(matches.count) * 52))
                .accessibilityIdentifier("command-list")
                .id(query)
            }
        }
    }

    private var attachButton: some View {
        Button { showAdd = true } label: {
            Image(systemName: "plus").font(.system(size: 16, weight: .medium))
                .frame(width: 36, height: 36)
                .background(HC.fieldButton, in: .circle)
                .reach44()
        }
        .buttonStyle(.plain)
        .foregroundStyle(HC.fg)
        .disabled(!takesAttachments)
        .opacity(takesAttachments ? 1 : 0.4)
        .accessibilityLabel("Add photos and files")
    }

    @ViewBuilder private func sendButton(empty: Bool) -> some View {
        if working && empty {
            Button(action: stop) {
                RoundedRectangle(cornerRadius: 3).fill(HC.blocked).frame(width: 13, height: 13)
                    .frame(width: 36, height: 36)
                    .background(HC.fieldButton, in: .circle)
                    .reach44()
            }
            .buttonStyle(.plain)
            .disabled(store.chatAgent(address) == .opencode && pending != nil)
            .accessibilityLabel("Stop")
        } else {
            Button(action: send) {
                Group {
                    if sending { ProgressView().tint(HC.accentFg) }
                    else { Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)) }
                }
                .frame(width: 36, height: 36)
                .background(empty || loading ? HC.fieldButton : HC.accent, in: .circle)
                .reach44()
            }
            .buttonStyle(.plain)
            .foregroundStyle(empty || loading ? HC.dim : HC.accentFg)
            .disabled(pending != nil || loading || empty)
            .accessibilityLabel("Send")
        }
    }

    private func thumbnail(_ a: Attachment) -> some View {
        Group {
            if let preview = a.preview {
                Image(uiImage: preview).resizable().scaledToFill().frame(width: 56, height: 56)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "doc").font(.system(size: 18, weight: .medium)).foregroundStyle(HC.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name ?? "File").font(HF.ui(13.5, .medium)).foregroundStyle(HC.fg).truncationMode(.middle)
                        Text(a.data.count.formatted(.byteCount(style: .file))).font(HF.ui(12)).foregroundStyle(HC.muted)
                    }
                    .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .frame(width: 184, height: 56, alignment: .leading)
                .background(HC.fieldButton)
            }
        }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(alignment: .bottom) {
                if sending && !a.failed {
                    Capsule().fill(.black.opacity(0.4)).frame(height: 4)
                        .overlay(alignment: .leading) { Capsule().fill(HC.fg).scaleEffect(x: a.sent, anchor: .leading) }
                        .padding(6)
                        .animation(.smooth, value: a.sent)
                }
            }
            .overlay {
                if a.failed {
                    RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.45))
                        .overlay { Image(systemName: "exclamationmark.triangle").font(.system(size: 17, weight: .semibold)).foregroundStyle(HC.blocked) }
                }
            }
            .overlay(alignment: .topTrailing) {
                if !sending {
                    Button { attachments.removeAll { $0.id == a.id } } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(HC.background)
                            .frame(width: 22, height: 22)
                            .background(HC.fg, in: .circle)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 17, y: -17)
                    .accessibilityLabel("Remove \(a.name ?? "image")")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("attachment")
    }

    private func add(_ image: UIImage) {
        let px = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let k = min(1, 2048 / max(px.width, px.height, 1))
        let size = CGSize(width: (px.width * k).rounded(), height: (px.height * k).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let preview = UIImage(data: jpeg) else { return }
        attachments.append(Attachment(data: jpeg, preview: preview))
    }

    private func addPhotos(_ photos: [AddSheet.Photo]) {
        reading += 1
        Task {
            var missed = 0
            for photo in photos { if let image = await photo() { add(image) } else { missed += 1 } }
            reading -= 1
            if missed > 0 { store.toast("\(missed == 1 ? "A photo" : "\(missed) photos") could not be loaded", level: "error") }
        }
    }

    private func addFiles(_ urls: [URL]) {
        reading += 1
        Task {
            for url in urls {
                do {
                    let data = try await Task.detached { try Self.contents(of: url) }.value
                    attachments.append(Attachment(data: data, preview: nil, name: url.lastPathComponent))
                } catch {
                    store.toast("\(url.lastPathComponent) not added", body: error.localizedDescription, level: "error")
                }
            }
            reading -= 1
        }
    }

    private nonisolated static func contents(of url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= FileUpload.maxBytes else {
            throw HerdrError(kind: "too_large", message: "It is \(size.formatted(.byteCount(style: .file))). Files up to \(FileUpload.maxBytes.formatted(.byteCount(style: .file))) can be added")
        }
        return try Data(contentsOf: url)
    }

    private func canSend() async throws -> Bool {
        guard store.programKey(of: address) == "codex" else { return true }
        let screen = try await store.read(address, lines: 0)
        guard AgentDialog.picker(screen) != nil else { return true }
        pending = .command
        showPicker = true
        store.toast("Not sent", body: "Codex is showing a list. Choose an option or close it, then try again.", level: "error")
        return false
    }

    private func send() {
        let original = draft
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let text: String
        if store.chatAgent(address) == .opencode, trimmed.hasPrefix("/"), case .ready(let list) = model.commands {
            text = list.first { $0.text == trimmed }?.insertion ?? trimmed
        } else {
            text = trimmed
        }
        let batch = Set(attachments.map(\.id))
        guard !text.isEmpty || !batch.isEmpty, pending == nil, !loading else { return }
        pending = .message
        Task {
            do {
                if attachments.contains(where: { $0.path == nil }) {
                    guard let cwd = store.terminals[address]?.cwd, !cwd.isEmpty else { throw HerdrError(kind: "no_folder", message: "The agent's folder is not known yet") }
                    let folder = (cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd) + "/.herdr-pocket/attachments"
                    for i in attachments.indices where attachments[i].path == nil {
                        let id = UUID().uuidString.prefix(8).lowercased()
                        let path = "\(folder)/\(attachments[i].name.map { FileUpload.name($0, id: id) } ?? "\(id).jpg")"
                        attachments[i].failed = false
                        do { try await store.writeFile(path, attachments[i].data) { attachments[i].sent = $0 } }
                        catch { attachments[i].failed = true; attachments[i].sent = 0; throw error }
                        attachments[i].sent = 1
                        attachments[i].path = path
                    }
                }
                if store.programKey(of: address) == "codex" {
                    // Codex takes a path as an image only when it is all that is pasted, and quoted if the folder has a space.
                    for image in attachments where batch.contains(image.id) && image.name == nil {
                        guard let path = image.path else { continue }
                        guard try await canSend() else { return }
                        try await store.send(address, text: "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'")
                        attachments.removeAll { $0.id == image.id }
                    }
                }
                let message = attachments.filter { batch.contains($0.id) }.compactMap(\.path) + (text.isEmpty ? [] : [text])
                if !message.isEmpty {
                    guard try await canSend() else { return }
                    try await store.send(address, text: message.joined(separator: "\n"))
                }
                if draft == original { draft = "" }
                attachments.removeAll { batch.contains($0.id) }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                if attachments.contains(where: \.failed) {
                    store.toast("Not sent", body: "An attachment could not be written to \(store.machineTitle). Your text and attachments are still in the box.", level: "error")
                } else {
                    store.toast("Not sent", body: "\(error.localizedDescription). Your text is still in the box.", level: "error")
                }
            }
            pending = nil
        }
    }

    private func command(_ text: String, _ assumed: SessionMeta, _ title: String) {
        guard pending == nil else { return }
        guard answered() else { return }
        pending = .command
        Task {
            do {
                try await store.send(address, text: text)
                if assumed.model != nil { try await confirmModelSwitch() }
                model.assume(assumed)
                store.toast(title, body: "New Claude Code sessions start with it too.")
            } catch {
                store.toast("Not sent", body: error.localizedDescription, level: "error")
            }
            pending = nil
        }
    }

    private func setUltracode(_ on: Bool) {
        guard pending == nil, answered() else { return }
        pending = .command
        Task {
            do {
                try await store.send(address, text: "/effort ultracode \(on ? "on" : "off")")
                store.setUltracode(address, on)
            } catch {
                showModels = false
                store.toast("Not sent", body: error.localizedDescription, level: "error")
            }
            pending = nil
        }
    }

    private func answered() -> Bool {
        guard store.attention(of: address) == .blocked else { return true }
        store.toast("Not sent", body: "The agent is waiting for your answer. Choose again after it.", level: "error")
        return false
    }

    private func confirmModelSwitch() async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        repeat {
            try await Task.sleep(for: .milliseconds(250))
            if let screen = try? await store.read(address, lines: 0), let d = AgentDialog.parse(screen), d.confirmsModelSwitch {
                try await store.keys(address, [d.options[0].key])
                return
            }
        } while ContinuousClock.now < deadline
    }

    private func openPicker(_ command: String) {
        guard pending == nil, answered() else { return }
        pending = .command
        Task {
            do {
                guard try await canSend() else { return }
                try await store.send(address, text: command)
                showPicker = true
            } catch {
                store.toast("Not sent", body: error.localizedDescription, level: "error")
                pending = nil
            }
        }
    }

    /// Esc also stops a working Codex, so it is pressed only while its list is still on the screen.
    private func closePicker() {
        Task {
            defer { pending = nil }
            for _ in 0..<3 {
                try? await Task.sleep(for: .milliseconds(500))
                guard let screen = try? await store.read(address, lines: 0) else { continue }
                guard AgentDialog.picker(screen) != nil else { return }
                try? await store.keys(address, ["esc"])
            }
        }
    }

    private func watchMode() async {
        while !Task.isCancelled {
            if pending == nil {
                let screen = try? await store.read(address, lines: 0)
                if pending == nil, !Task.isCancelled {
                    if let screen, let shown = PermissionMode(onScreen: screen) { mode = shown }
                    if model.meta?.model == nil, let shown = screen.flatMap(SessionMeta.init(onScreen:)) { model.assume(shown.merged(model.meta ?? SessionMeta())) }
                }
            }
            try? await Task.sleep(for: .seconds(3))
        }
    }

    private func refusal(_ target: PermissionMode) -> PermissionMode.Refusal? {
        mode?.refusal(to: target, working: store.attention(of: address) == .working,
                      offersBypass: sawBypass || PermissionMode.offersBypass(argv: store.terminals[address]?.argv ?? []))
    }

    private func switchMode(to target: PermissionMode) {
        guard pending == nil else { return }
        guard store.attention(of: address) != .blocked else {
            store.toast("Not sent", body: "The agent is waiting for your answer. Switch the mode after it.", level: "error")
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        pending = .command
        Task {
            defer { pending = nil }
            do {
                var screens = [try await store.read(address, lines: 0)]
                mode = PermissionMode(onScreen: screens[0])
                var step = PermissionMode.step(to: target, screens: screens)
                while step == .press, store.attention(of: address) != .blocked {
                    if mode != .bypass || screens.count == 1, let refusal = refusal(target) {
                        store.toast("Mode not switched", body: "\(refusal.reason) \(modeNow)", level: "error")
                        return
                    }
                    try await store.keys(address, ["shift+tab"])
                    screens.append("")
                    let deadline = ContinuousClock.now + .seconds(3)
                    repeat {
                        try await Task.sleep(for: .milliseconds(200))
                        screens[screens.count - 1] = try await store.read(address, lines: 0)
                        step = PermissionMode.step(to: target, screens: screens)
                    } while (step == .unchanged || step == .unreadable) && ContinuousClock.now < deadline
                    mode = PermissionMode(onScreen: screens[screens.count - 1])
                }
                report(step, target)
            } catch {
                mode = nil
                store.toast("Mode not confirmed", body: "\(error.localizedDescription). \(modeNow)", level: "error")
            }
        }
    }

    private var modeNow: String {
        mode.map { "The mode is now \($0.title)." } ?? "The current mode is unknown. Check it in the terminal."
    }

    private func report(_ step: PermissionMode.Step, _ target: PermissionMode) {
        switch step {
        case .reached: store.toast("Mode: \(target.title)")
        case .unavailable: store.toast("\(target.title) is not available in this session", body: modeNow, level: "error")
        case .press, .asking: store.toast("Mode not switched", body: "The agent is asking a question. \(modeNow)", level: "error")
        case .unchanged: store.toast("Mode not switched", body: "The screen did not change. \(modeNow)", level: "error")
        case .unreadable: store.toast("Mode not switched", body: "The mode is not on the screen. \(modeNow)", level: "error")
        }
    }

    private func stop() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let opencode = store.chatAgent(address) == .opencode
        if opencode { pending = .command }
        Task {
            defer { if opencode { pending = nil } }
            do {
                if opencode { try await model.stopOpencode(store: store) }
                else { try await store.keys(address, ["esc"]) }
            } catch { store.toast("Couldn't stop", body: error.localizedDescription, level: "error") }
        }
    }

    #if DEBUG
    static func debugImage(_ code: String, _ n: Int) -> UIImage {
        let size = CGSize(width: 2400, height: 1800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = n % 2 == 0 ? [UIColor(hex: "#3d6b8f"), UIColor(hex: "#9cc3a1")] : [UIColor(hex: "#c98b5a"), UIColor(hex: "#e9d39b")]
            let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            let text = NSAttributedString(string: code, attributes: [.font: UIFont.systemFont(ofSize: 520, weight: .heavy), .foregroundColor: UIColor.white])
            let box = text.size()
            text.draw(at: CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2))
        }
    }
    #endif
}

private extension PermissionMode {
    var title: String {
        switch self {
        case .manual: "Manual"
        case .acceptEdits: "Accept edits"
        case .plan: "Plan"
        case .auto: "Auto"
        case .bypass: "Bypass permissions"
        }
    }

    var symbol: String {
        switch self {
        case .manual: "hand.raised"
        case .acceptEdits: "pencil"
        case .plan: "map"
        case .auto: "bolt"
        case .bypass: "exclamationmark.shield"
        }
    }

    var detail: String {
        switch self {
        case .manual: "Asks before edits and most commands"
        case .acceptEdits: "Edits and deletes project files without asking"
        case .plan: "Researches first, then shows a plan"
        case .auto: "Runs what it judges low risk and blocks the rest. Rarely asks"
        case .bypass: "Runs everything without asking"
        }
    }
}

private extension PermissionMode.Refusal {
    var reason: String {
        switch self {
        case .passesBypass: "Passes through Bypass permissions. Switch in the terminal."
        case .working: "Available when the agent stops working."
        }
    }
}

private struct ModeSheet: View {
    let mode: PermissionMode?
    let refusal: (PermissionMode) -> PermissionMode.Refusal?
    let choose: (PermissionMode) -> Void
    @Environment(\.dismiss) private var dismiss

    private var modes: [PermissionMode] { [.manual, .acceptEdits, .plan, .auto] + (mode == .bypass ? [.bypass] : []) }

    var body: some View {
        NavigationStack {
            ScrollView {
                SheetCard {
                    ForEach(modes, id: \.self) { m in
                        if m != .manual { SheetDivider() }
                        row(m)
                    }
                }
                .padding(16)
            }
            .background(HC.canvas)
            .navigationTitle("Mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetClose() }
        }
        .tint(HC.fg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ m: PermissionMode) -> some View {
        let refused = refusal(m)
        return Button { dismiss(); choose(m) } label: {
            HStack(spacing: 14) {
                Image(systemName: m.symbol).font(.system(size: 17, weight: .medium)).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title).font(HF.ui(17, .medium))
                    Text(refused?.reason ?? m.detail).font(HF.ui(14)).foregroundStyle(HC.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if m == mode { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(HC.accent) }
            }
            .foregroundStyle(HC.fg)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: 72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(refused != nil)
        .opacity(refused == nil ? 1 : 0.5)
        .accessibilityIdentifier("mode-\(m.title)")
        .accessibilityAddTraits(m == mode ? .isSelected : [])
    }
}

/// Codex's own list, one step at a time: picking a model brings up its reasoning levels.
private struct PickerSheet: View {
    let address: String
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var list: AgentDialog?
    @State private var sent = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let list {
                    VStack(alignment: .leading, spacing: 16) {
                        if list.confirmsFullAccess {
                            Text("Codex can edit any file on your computer and run commands with network access, without your approval. This significantly increases the risk of data loss, leaks, or unexpected behavior. It applies to this session only.")
                                .font(HF.ui(17)).foregroundStyle(HC.fg)
                        }
                        SheetCard {
                            ForEach(list.options, id: \.key) { option in
                                if option.key != list.options.first?.key { SheetDivider() }
                                row(option)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .id(list?.question)
            .overlay { if list == nil { ProgressView() } }
            .background(HC.canvas)
            .navigationTitle(list?.question ?? "Codex")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetClose() }
        }
        .tint(HC.fg)
        .presentationDetents(list?.confirmsFullAccess == true ? [.large] : [.medium, .large])
        .safeAreaInset(edge: .bottom) { if !sent, !typeSize.isAccessibilitySize { ToastOverlay() } }
        .presentationDragIndicator(.visible)
        .task { await watch() }
    }

    private func row(_ option: (key: String, label: String)) -> some View {
        let parts = option.label.split(separator: "  ", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let name = parts.first ?? option.label
        let current = name.hasSuffix(" (current)")
        let title = current ? String(name.dropLast(" (current)".count)) : name
        return Button { choose(option.key) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(HF.ui(17, .medium)).foregroundStyle(title == "Yes, continue anyway" ? HC.blocked : HC.fg)
                    if parts.count > 1 { Text(parts[1]).font(HF.ui(14)).foregroundStyle(HC.muted) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if current { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(HC.accent) }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: parts.count > 1 ? 72 : 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(sent)
        .accessibilityIdentifier("pick\(option.key)")
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func watch() async {
        var missed = 0
        while !Task.isCancelled {
            if let screen = try? await store.read(address, lines: 0) {
                let now = AgentDialog.picker(screen)
                if let now { if now != list { list = now; sent = false }; missed = 0 } else { missed += 1 }
                if missed == (list == nil ? 12 : 2) {
                    if list == nil { store.toast("Codex showed no list", body: "Try it in the terminal.", level: "error") }
                    else if sent { store.toast("Set in Codex", body: "Chat shows it from the next reply.") }
                    dismiss()
                    return
                }
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    private func choose(_ key: String) {
        guard !sent else { return }
        sent = true
        let shown = list
        Task {
            do {
                guard AgentDialog.picker(try await store.read(address, lines: 0)) == shown else { sent = false; return }
                try await store.keys(address, [key])
            } catch {
                sent = false
                store.toast("Not sent", body: error.localizedDescription, level: "error")
            }
        }
    }
}

private struct ModelChip: View {
    let meta: SessionMeta
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 6) {
                Text(meta.modelName ?? "Model").font(HF.ui(13.5, .medium)).foregroundStyle(HC.fg)
                if let e = meta.effort { Text(effortName(e)).font(HF.ui(13.5)).foregroundStyle(HC.muted) }
            }
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(HC.fieldButton, in: .capsule)
            .reach44()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Model \(meta.modelName ?? "unknown")\(meta.effort.map { ", effort \(effortName($0))" } ?? "")")
        .accessibilityIdentifier("modelChip")
    }
}

private func effortName(_ e: String) -> String { e.capitalized }

private struct ModelSheet: View {
    let meta: SessionMeta
    let models: [ModelOption]
    let ultracode: Bool
    let blocked: Bool
    let pending: Bool
    let choose: (String, SessionMeta, String) -> Void
    let setUltracode: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let efforts = ["low", "medium", "high", "xhigh", "max"]

    private enum Page: Hashable { case effort, more }

    var body: some View {
        let older = models.filter { !$0.isMain }
        NavigationStack {
            page("Model", note: blocked ? "Available after you answer the agent."
                : "Sends /model or /effort to the agent. Claude Code also keeps it as the default for new sessions.") {
                SheetCard { rows(models.filter(\.isMain)) }
                SheetCard { link("Effort", value: meta.effort.map(effortName), to: .effort) }
                VStack(alignment: .leading, spacing: 8) {
                    SheetCard {
                        Toggle("Ultracode", isOn: Binding(get: { ultracode }, set: setUltracode))
                            .font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                            .tint(HC.accent)
                            .padding(.horizontal, 20).padding(.vertical, 12)
                            .frame(minHeight: 52)
                            .disabled(blocked || pending)
                            .opacity(blocked || pending ? 0.5 : 1)
                            .accessibilityIdentifier("ultracode")
                    }
                    caption("For large tasks, in this session only. Not available on older models. Shows what this app last set.")
                }
                if !older.isEmpty { SheetCard { link("More models", value: nil, to: .more) } }
            }
            .toolbar { SheetClose() }
            .navigationDestination(for: Page.self) { target in
                switch target {
                case .effort:
                    page("Effort", note: "Higher effort gives more thorough responses, but takes longer and uses your limits faster.") {
                        SheetCard {
                            ForEach(Self.efforts, id: \.self) { e in
                                if e != Self.efforts.first { SheetDivider() }
                                row(effortName(e), detail: "", on: meta.effort == e, id: "effort-\(e)") {
                                    choose("/effort \(e)", SessionMeta(effort: e), "Effort set to \(effortName(e))")
                                }
                            }
                        }
                    }
                case .more:
                    page("More models", note: nil) { SheetCard { rows(older) } }
                }
            }
        }
        .tint(HC.fg)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func page(_ title: String, note: String?, @ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content()
                if let note { caption(note) }
            }
            .padding(16)
        }
        .background(HC.canvas)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(HF.ui(13.5)).foregroundStyle(HC.muted).padding(.horizontal, 20)
    }

    private func rows(_ options: [ModelOption]) -> some View {
        ForEach(options) { m in
            if m.id != options.first?.id { SheetDivider() }
            row(m.name, detail: m.detail, on: m.isCurrent(meta), id: "model-\(m.id)") {
                choose(m.command(in: models), SessionMeta(model: m.id), "Model set to \(m.name)")
            }
        }
    }

    private func row(_ title: String, detail: String, on: Bool, id: String, _ action: @escaping () -> Void) -> some View {
        Button { dismiss(); if !on { action() } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                    if !detail.isEmpty { Text(detail).font(HF.ui(14)).foregroundStyle(HC.muted) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(HC.accent) }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: detail.isEmpty ? 52 : 72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(blocked || pending)
        .opacity(blocked || pending ? 0.5 : 1)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func link(_ title: String, value: String?, to target: Page) -> some View {
        NavigationLink(value: target) {
            HStack(spacing: 12) {
                Text(title).font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                Spacer(minLength: 0)
                if let value { Text(value).font(HF.ui(16)).foregroundStyle(HC.muted) }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(HC.dim)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("link-\(title)")
    }
}
