import SwiftUI
import PhotosUI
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

    /// What changes the bottom of the chat.
    private struct BottomKey: Equatable { var revision: Int; var working: Bool; var blocked: Bool }
    static let turnPage = 30

    var body: some View {
        let att = store.attention(of: address)
        let rec = store.terminals[address]
        ScrollView {
            // Not Lazy: a LazyVStack bottom-anchored with tall rows loses its rendered
            // rows when a send changes the composer and the last turn at once (the
            // chat went blank until scrolled). Eager rows can't; `shown` caps the cost.
            VStack(alignment: .leading, spacing: 18) {
                content(working: att == .working)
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
        .onChange(of: BottomKey(revision: model.revision, working: att == .working, blocked: att == .blocked)) { _, _ in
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
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .background(alignment: .bottom) { HC.canvas.ignoresSafeArea(edges: .bottom).frame(height: 16) }
        }
        .onChange(of: onScreen, initial: true) { _, on in if on { model.start(store: store) } else { model.stop() } }
        .onDisappear { model.stop() }
        .onChange(of: rec?.statusWord) { _, _ in model.nudge() }
        .onChange(of: rec?.turn) { _, _ in model.nudge() }
        .onChange(of: store.phase) { _, p in if p == .connected { model.nudge() } }
        .onChange(of: scenePhase) { _, p in if p == .active { model.nudge() } }
    }

    @ViewBuilder private func content(working: Bool) -> some View {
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
    @State private var dialog: AgentDialog?
    @State private var sent: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(dialog?.question ?? "\(store.paneName(of: address)) needs you", systemImage: "hand.raised.fill")
                .font(HF.ui(14.5, .semibold))
                .foregroundStyle(HC.fg)
                .lineLimit(4)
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
    @State private var images: [Attachment] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var pending: Action?
    @State private var showPicker = false
    @State private var showModes = false
    @State private var mode: PermissionMode?
    @State private var sawBypass = false

    struct Attachment: Identifiable {
        let id = UUID()
        let jpeg: Data
        let preview: UIImage
        var path: String?
        var failed = false
    }

    enum Action { case message, command }

    private var sending: Bool { pending == .message }
    private var loading: Bool { !picked.isEmpty }
    private var takesImages: Bool { pending == nil && !loading }

    var body: some View {
        let empty = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty
        let claude = store.programKey(of: address) == "claude"
        let codex = store.programKey(of: address) == "codex"
        VStack(alignment: .leading, spacing: 0) {
            if !images.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) { ForEach(images) { thumbnail($0) } }
                        .padding(.top, 7).padding(.horizontal, 7).padding(.bottom, 10)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            ComposerField(placeholder: "\(blocked ? "Reply to" : "Message") \(store.paneName(of: address))", text: $draft,
                          takesImages: takesImages, onScreen: onScreen) { $0.forEach(add) }
                .padding(.top, 4).padding(.horizontal, 6).padding(.bottom, 10)
            HStack(spacing: 8) {
                PhotosPicker(selection: $picked, matching: .images) {
                    Image(systemName: "plus").font(.system(size: 16, weight: .medium))
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(HC.border, lineWidth: 1))
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(HC.fg)
                .disabled(!takesImages)
                .opacity(takesImages ? 1 : 0.4)
                .accessibilityLabel("Attach images")
                if claude {
                    Button { showModes = true } label: {
                        Group {
                            if let mode { Image(systemName: mode.symbol).font(.system(size: 15, weight: .medium)) }
                            else { Text("⇧⇥").font(HF.mono(14, .medium)) }
                        }
                        .frame(width: 38, height: 38)
                        .overlay(Circle().strokeBorder(HC.border, lineWidth: 1))
                        .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(HC.fg)
                    .disabled(blocked || pending != nil)
                    .opacity(blocked ? 0.4 : 1)
                    .accessibilityLabel("Switch permission mode")
                    .accessibilityValue(mode?.title ?? "")
                    .sheet(isPresented: $showModes) { ModeSheet(mode: mode, refusal: refusal, choose: switchMode) }
                }
                if codex {
                    Button { openPicker("/permissions") } label: {
                        Image(systemName: "hand.raised").font(.system(size: 15, weight: .medium))
                            .frame(width: 38, height: 38)
                            .overlay(Circle().strokeBorder(HC.border, lineWidth: 1))
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(HC.fg)
                    .disabled(blocked || pending != nil)
                    .opacity(blocked ? 0.4 : 1)
                    .accessibilityLabel("Change permissions")
                }
                if let meta = model.meta, meta.modelName != nil {
                    ModelChip(meta: meta, claude: claude, blocked: blocked, pending: pending != nil, choose: command) { openPicker("/model") }
                }
                Spacer(minLength: 0)
                if working && empty {
                    Button(action: stop) {
                        RoundedRectangle(cornerRadius: 3).fill(HC.blocked).frame(width: 13, height: 13)
                            .frame(width: 38, height: 38)
                            .overlay(Circle().strokeBorder(HC.border, lineWidth: 1))
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop")
                } else {
                    Button(action: send) {
                        Group {
                            if sending { ProgressView().tint(HC.accentFg) }
                            else { Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)) }
                        }
                        .frame(width: 38, height: 38)
                        .background(HC.accent, in: .circle)
                        .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(HC.accentFg)
                    .disabled(pending != nil || loading || empty)
                    .opacity((empty || loading) && !sending ? 0.4 : 1)
                    .accessibilityLabel("Send")
                }
            }
        }
        .padding(10)
        .glassEffect(.regular.tint(HC.raised), in: .rect(cornerRadius: 29))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .task(id: claude && onScreen && scenePhase == .active) { if claude, onScreen, scenePhase == .active { await watchMode() } }
        .onChange(of: mode) { _, new in if new == .bypass { sawBypass = true } }
        .sheet(isPresented: $showPicker, onDismiss: closePicker) { PickerSheet(address: address) }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { add(image) }
                }
                picked = []
            }
        }
        .onAppear {
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            // UI tests: a ready draft, so Send can be tapped with no keyboard up.
            if let d = env["HERDR_DEBUG_DRAFT"], draft.isEmpty { draft = d }
            if let codes = env["HERDR_DEBUG_ATTACH"], images.isEmpty {
                codes.split(separator: ",").enumerated().forEach { add(Self.debugImage(String($1), $0)) }
            }
            #endif
        }
    }

    private func thumbnail(_ a: Attachment) -> some View {
        Image(uiImage: a.preview).resizable().scaledToFill()
            .frame(width: 56, height: 56)
            .clipShape(.rect(cornerRadius: 12))
            .overlay(alignment: .bottom) {
                if sending && !a.failed {
                    Capsule().fill(.black.opacity(0.4)).frame(height: 4)
                        .overlay(alignment: .leading) { Capsule().fill(HC.fg).frame(width: a.path == nil ? 0 : 44, height: 4) }
                        .padding(6)
                        .animation(.smooth, value: a.path)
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
                    Button { images.removeAll { $0.id == a.id } } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(HC.background)
                            .frame(width: 22, height: 22)
                            .background(HC.fg, in: .circle)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 17, y: -17)
                    .accessibilityLabel("Remove image")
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
        images.append(Attachment(jpeg: jpeg, preview: preview))
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let batch = Set(images.map(\.id))
        guard !text.isEmpty || !batch.isEmpty, pending == nil, !loading else { return }
        pending = .message
        Task {
            do {
                if images.contains(where: { $0.path == nil }) {
                    guard let cwd = store.terminals[address]?.cwd, !cwd.isEmpty else { throw HerdrError(kind: "no_folder", message: "The agent's folder is not known yet") }
                    let folder = (cwd.hasSuffix("/") ? String(cwd.dropLast()) : cwd) + "/.herdr-pocket/attachments"
                    for i in images.indices where images[i].path == nil {
                        let path = "\(folder)/\(UUID().uuidString.prefix(8).lowercased()).jpg"
                        images[i].failed = false
                        do { try await store.writeFile(path, images[i].jpeg) } catch { images[i].failed = true; throw error }
                        images[i].path = path
                    }
                }
                if store.programKey(of: address) == "codex" {
                    // Codex takes a path as an image only when it is all that is pasted, and quoted if the folder has a space.
                    for image in images where batch.contains(image.id) {
                        guard let path = image.path else { continue }
                        try await store.send(address, text: "'\(path.replacingOccurrences(of: "'", with: "'\\''"))'")
                        images.removeAll { $0.id == image.id }
                    }
                    if !text.isEmpty { try await store.send(address, text: text) }
                } else {
                    let paths = images.filter { batch.contains($0.id) }.compactMap(\.path)
                    try await store.send(address, text: (paths + (text.isEmpty ? [] : [text])).joined(separator: "\n"))
                }
                if draft.trimmingCharacters(in: .whitespacesAndNewlines) == text { draft = "" }
                images.removeAll { batch.contains($0.id) }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                if images.contains(where: \.failed) {
                    store.toast("Not sent", body: "An image could not be written to \(store.machineTitle). Your text and images are still in the box.", level: "error")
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
                guard let screen = try? await store.read(address, lines: 0), AgentDialog.picker(screen) != nil else { return }
                try? await store.keys(address, ["esc"])
            }
        }
    }

    private func watchMode() async {
        while !Task.isCancelled {
            if pending == nil {
                let screen = try? await store.read(address, lines: 0)
                if pending == nil, !Task.isCancelled { mode = screen.flatMap(PermissionMode.init(onScreen:)) }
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

    /// Claude Code stops its turn on Esc.
    private func stop() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            do { try await store.keys(address, ["esc"]) }
            catch { store.toast("Couldn't stop", body: error.localizedDescription, level: "error") }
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach([.manual, .acceptEdits, .plan, .auto] + (mode == .bypass ? [.bypass] : []), id: \.self, content: row)
                }
                .padding(.horizontal, 16)
            }
            .background(HC.canvas)
            .navigationTitle("Mode")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ m: PermissionMode) -> some View {
        let refused = refusal(m)
        return Button { dismiss(); choose(m) } label: {
            HStack(spacing: 14) {
                Image(systemName: m.symbol).font(.system(size: 17, weight: .medium)).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title).font(HF.ui(15.5, .medium))
                    Text(refused?.reason ?? m.detail).font(HF.ui(13)).foregroundStyle(HC.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if m == mode { Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)) }
            }
            .foregroundStyle(HC.fg)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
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
    @State private var list: AgentDialog?
    @State private var sent = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // Full Access runs everything without asking: like Claude Code's Bypass, only the terminal turns it on.
                    ForEach((list?.options ?? []).filter { !$0.label.hasPrefix("Full Access") }, id: \.key, content: row)
                }
                .padding(.horizontal, 16)
            }
            .overlay { if list == nil { ProgressView() } }
            .background(HC.canvas)
            .navigationTitle(list?.question ?? "Codex")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await watch() }
    }

    private func row(_ option: (key: String, label: String)) -> some View {
        let parts = option.label.split(separator: "  ", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return Button { choose(option.key) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(parts.first ?? option.label).font(HF.ui(15.5, .medium)).foregroundStyle(HC.fg)
                if parts.count > 1 { Text(parts[1]).font(HF.ui(13)).foregroundStyle(HC.muted) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(sent)
        .accessibilityIdentifier("pick\(option.key)")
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
    let claude: Bool
    let blocked: Bool
    let pending: Bool
    let choose: (String, SessionMeta, String) -> Void
    let pick: () -> Void

    static let models = ["Opus", "Sonnet", "Haiku"]
    static let efforts = ["low", "medium", "high", "xhigh", "max"]

    var body: some View {
        let name = meta.modelName ?? ""
        Group {
            if claude { menu(name) } else {
                Button(action: pick) { chip(name) }.buttonStyle(.plain).disabled(blocked || pending)
            }
        }
        .accessibilityLabel("Model \(name)\(meta.effort.map { ", effort \(Self.effortName($0))" } ?? "")")
        .accessibilityIdentifier("modelChip")
    }

    private func menu(_ name: String) -> some View {
        Menu {
            Section("Model") {
                ForEach(Self.models, id: \.self) { m in
                    row(m, on: name.hasPrefix(m)) { choose("/model \(m.lowercased())", SessionMeta(model: m), "Model set to \(m)") }
                }
            }
            Section("Effort") {
                ForEach(Self.efforts, id: \.self) { e in
                    row(Self.effortName(e), on: meta.effort == e) { choose("/effort \(e)", SessionMeta(effort: e), "Effort set to \(Self.effortName(e))") }
                }
            }
            Section {
                if blocked {
                    Text("Available after you answer the agent.")
                } else {
                    Button {} label: {
                        Text("Sends /model or /effort to the agent.")
                        Text("Claude Code also keeps it as the default for new sessions.")
                    }
                    .disabled(true)
                }
            }
        } label: { chip(name) }
        .menuOrder(.fixed)
    }

    private func chip(_ name: String) -> some View {
        HStack(spacing: 5) {
            Text(name).font(HF.ui(13.5, .medium)).foregroundStyle(HC.fg)
            if let e = meta.effort { Text("· \(Self.effortName(e))").font(HF.ui(13.5)).foregroundStyle(HC.muted) }
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(HC.muted)
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .overlay(Capsule().strokeBorder(HC.border, lineWidth: 1))
        .contentShape(.capsule)
    }

    private func row(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { on }, set: { _ in if !on { action() } }))
            .disabled(blocked || pending)
    }

    static func effortName(_ e: String) -> String { e.capitalized }
}
