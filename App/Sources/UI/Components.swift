import SwiftUI
import HerdrKit

// MARK: Status marks

extension Attention {
    var label: String {
        switch self {
        case .working: "Working"
        case .blocked: "Needs you"
        case .done: "Done"
        case .idle: "Idle"
        case .none: ""
        }
    }
}

/// Herdr's status mark: spinner (working), "Needs you" pill (blocked),
/// filled dot (done), hollow ring (idle). `.none` draws nothing.
struct StatusMark: View {
    var attention: Attention
    /// Compact form: blocked becomes a small "!" square (tabs, chips, nav bar).
    var compact = false

    var body: some View {
        mark.accessibilityLabel(attention.label)
    }

    @ViewBuilder private var mark: some View {
        switch attention {
        case .working:
            Spinner(color: HC.working, size: 12)
        case .blocked:
            if compact {
                Text("!")
                    .font(HF.ui(10.5, .bold))
                    .foregroundStyle(HC.blocked)
                    .frame(width: 15, height: 15)
                    .background(HC.blocked.opacity(0.15), in: .rect(cornerRadius: 4))
            } else {
                Text("Needs you")
                    .font(HF.ui(11, .semibold, relativeTo: .caption))
                    .foregroundStyle(HC.blocked)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 19)
                    .background(HC.blocked.opacity(0.15), in: .rect(cornerRadius: 5))
                    .fixedSize()
            }
        case .done:
            Circle().fill(HC.done).frame(width: 7, height: 7).frame(width: 12, height: 12)
        case .idle:
            Circle().strokeBorder(HC.idle, lineWidth: 1.5).frame(width: 7, height: 7).frame(width: 12, height: 12)
        case .none:
            EmptyView()
        }
    }
}

/// 24-unit spinner: 0.24-opacity ring + quarter arc, stroke 3.2/24, one turn per 900 ms.
struct Spinner: View {
    var color: Color
    var size: CGFloat = 12
    @State private var spinning = false

    var body: some View {
        let stroke = size * 3.2 / 24
        ZStack {
            Circle().stroke(color.opacity(0.24), lineWidth: stroke)
            Circle().trim(from: 0, to: 0.25)
                .stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spinning)
        }
        .padding(stroke / 2 + size * 0.1)
        .frame(width: size, height: size)
        .onAppear { spinning = true }
        .accessibilityLabel("Working")
    }
}

// MARK: Space badge

struct SpaceBadge: View {
    var name: String
    let spaceID: String
    var size: CGFloat = 22

    var body: some View {
        let noColor = name == "~"
        Text(name.first.map { String($0).uppercased() } ?? "?")
            .font(.system(size: size * 0.55, weight: .bold, design: .rounded))
            .foregroundStyle(noColor ? HC.muted : .white)
            .frame(width: size, height: size)
            .background(noColor ? HC.selected : HC.badge(colorKey), in: .rect(cornerRadius: size * 5 / 18))
    }

    /// Stable color for a space when the desktop's shared.json assignment isn't known.
    private var colorKey: String {
        var h: UInt32 = 2166136261
        for b in spaceID.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return HerdrTheme.badgeOrder[Int(h % UInt32(HerdrTheme.badgeOrder.count))]
    }
}

// MARK: Program icon

struct ProgramIcon: View {
    var program: String?
    var size: CGFloat = 18

    var body: some View {
        let info = ProgramCatalog.info(program) ?? ProgramCatalog.info(program == nil ? "shell" : "program")
        if let info {
            Image("prog-\(Programs.iconKey(info.key))")
                .resizable()
                .renderingMode(info.tint ? .template : .original)
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(HC.muted)
                .frame(width: size, height: size)
                .accessibilityLabel(info.name)
        } else {
            Image(systemName: "terminal").font(.system(size: size * 0.8)).foregroundStyle(HC.muted)
                .frame(width: size, height: size)
        }
    }
}

// MARK: Rows

private struct RepoHeading: View {
    let repo: SpaceTree.Checkout

    var body: some View {
        Text(repo.name)
            .font(HF.ui(15.5, .semibold)).foregroundStyle(HC.fg)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SpaceRowView<Trailing: View>: View {
    @Environment(AppStore.self) private var store
    let row: SpaceTree.Row
    var agentCounts: [String: Int]?
    let action: (String) -> Void
    @ViewBuilder let trailing: (SpaceRef) -> Trailing

    var body: some View {
        let inSheet = agentCounts == nil
        switch row {
        case .heading(let repo):
            RepoHeading(repo: repo)
                .padding(.horizontal, inSheet ? 20 : 0)
                .frame(minHeight: inSheet ? 52 : 44)
        case .space(let space, let worktree):
            let name = store.spaceName(space)
            let subtitle = Names.spaceSubtitle(space, name: name, worktree: worktree, home: store.home,
                                               agents: agentCounts?[space.id, default: 0])
            Button { action(space.id) } label: {
                let label = HStack(spacing: 12) {
                    if worktree != nil {
                        Image(systemName: "arrow.triangle.branch").font(.system(size: 15)).foregroundStyle(HC.dim)
                            .frame(width: 22).accessibilityHidden(true)
                    } else {
                        SpaceBadge(name: name, spaceID: space.id)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(HF.ui(inSheet ? 17 : 15.5, .medium)).foregroundStyle(HC.fg).lineLimit(inSheet ? nil : 1)
                            .accessibilityLabel(worktree.map { "\(name), \($0.name)" } ?? name)
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(inSheet ? HF.ui(14) : HF.ui(12.5, relativeTo: .caption))
                                .foregroundStyle(inSheet ? HC.muted : HC.dim).lineLimit(inSheet ? nil : 1)
                        }
                    }
                    Spacer(minLength: 6)
                    trailing(space)
                }
                .padding(.leading, worktree == nil ? 0 : 22)
                if inSheet {
                    label.sheetRow(hasSubtitle: !subtitle.isEmpty)
                } else {
                    label.frame(minHeight: 52).contentShape(.rect)
                }
            }
        }
    }
}

struct TerminalAddress: View {
    var address: String

    var body: some View {
        Text(address.split(separator: "/").last.map(String.init) ?? address)
            .font(HF.mono(11)).foregroundStyle(HC.dim)
            .lineLimit(1).fixedSize()
    }
}

struct TerminalRowView: View {
    @Environment(AppStore.self) private var store
    var record: TerminalRecord
    var body: some View {
        HStack(spacing: 10) {
            ProgramIcon(program: store.programKey(of: record.address), size: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(store.tree.displayName(of: record)).font(HF.ui(15.5, .medium)).foregroundStyle(HC.fg).lineLimit(1)
                Text(store.tildePath(record.cwd)).font(HF.ui(12.5, relativeTo: .caption)).foregroundStyle(HC.dim).lineLimit(1)
            }
            Spacer(minLength: 6)
            TerminalAddress(address: record.address)
        }
        .frame(minHeight: 50)
        .contentShape(.rect)
    }
}

/// Agent row: program icon, label, time since, status mark. 44pt touch row.
struct AgentRowView: View {
    let row: SpaceTree.Agent
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Accessibility sizes: time and status move under the name so it isn't squeezed to "OAu…".
        if typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 10) {
                if row.isChild { elbow }
                ProgramIcon(program: row.program, size: row.isChild ? 15 : 18).padding(.top, 3)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 10) {
                        name.lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        TerminalAddress(address: row.address)
                    }
                    HStack(spacing: 8) {
                        StatusMark(attention: row.attention)
                        if let since = herdrSince(row.since) {
                            Text(since).font(HF.ui(12.5, relativeTo: .caption)).foregroundStyle(HC.dim).monospacedDigit()
                        }
                    }
                }
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        } else {
            row1
        }
    }

    private var elbow: some View {
        TreeElbow().stroke(HC.input, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            .frame(width: 14, height: 22)
            .padding(.leading, 10)
    }

    private var name: some View {
        Text(row.label)
            .font(HF.ui(row.isChild ? 14.5 : 15.5, .medium))
            .foregroundStyle(row.attention == .idle ? HC.muted : HC.fg)
    }

    private var row1: some View {
        HStack(spacing: 10) {
            if row.isChild { elbow }
            ProgramIcon(program: row.program, size: row.isChild ? 15 : 18)
            name.lineLimit(1)
            Spacer(minLength: 6)
            if let since = herdrSince(row.since) {
                Text(since).font(HF.ui(12.5, relativeTo: .caption)).foregroundStyle(HC.dim).monospacedDigit()
            }
            StatusMark(attention: row.attention)
            TerminalAddress(address: row.address)
        }
        .frame(minHeight: row.isChild ? 38 : HM.rowHeight)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The 1.5pt rounded tree line for sub-agents.
struct TreeElbow: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY - 6))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY - 6))
        p.addQuadCurve(to: CGPoint(x: r.minX + 6, y: r.midY), control: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        return p
    }
}

extension View {
    func composerBox() -> some View {
        background(HC.field, in: .rect(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(HC.border, lineWidth: 1).allowsHitTesting(false) }
    }

    func composerCircle(active: Bool = false) -> some View {
        frame(width: 36, height: 36)
            .background(active ? HC.accent : HC.fieldButton, in: .circle)
    }
}

struct SelectionChip<Icon: View>: View {
    let name: String
    let maxWidth: CGFloat
    let selected: Bool
    let tint: Color
    let status: Attention?
    @ViewBuilder let icon: Icon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                icon
                Text(name)
                    .font(HF.ui(13.5, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? HC.fg : HC.muted)
                    .lineLimit(1)
                    .frame(maxWidth: maxWidth)
                    .fixedSize()
                if let status { StatusMark(attention: status, compact: true) }
            }
            .padding(.horizontal, 9)
            .frame(height: 34)
            .background(tint, in: .rect(cornerRadius: HM.chipRadius))
            .overlay(RoundedRectangle(cornerRadius: HM.chipRadius).strokeBorder(HC.border, lineWidth: 1))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CardList<Item: Identifiable, Row: View>: View {
    let title: String
    let count: Int
    var tint: Color?
    let items: [Item]
    var rowInset: CGFloat = 14
    var spacing: CGFloat = HM.hairline
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        SheetCard {
            SectionLabel(title: title, count: count, tint: tint, topInset: 10)
                .padding(.horizontal, 8)
            ForEach(items) { item in
                if item.id != items.first?.id { SheetDivider().frame(height: spacing) }
                row(item).padding(.horizontal, rowInset)
            }
        }
        .clipShape(.rect(cornerRadius: sheetRadius))
        .padding(.top, 8)
    }
}

struct SectionLabel: View {
    var title: String
    var count: Int? = nil
    var tint: Color? = nil
    var topInset: CGFloat = 18
    var body: some View {
        HStack(spacing: 6) {
            Text(title).herdrSectionHeader().foregroundStyle(tint ?? HC.dim)
            if let count { Text("\(count)").herdrSectionHeader().monospacedDigit() }
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, topInset)
        .padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Connection dot: ansi2 when connected, working while connecting, blocked when failed, dim otherwise.
struct ConnectionDot: View {
    var phase: ConnectionPhase
    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7)
    }
    private var color: Color {
        switch phase {
        case .connected: HC.connected
        case .connecting: HC.working
        case .failed: HC.blocked
        case .idle: HC.dim
        }
    }
}

// MARK: Helpers

extension AppStore {
    /// Display title for the active machine (core name once connected).
    var machineTitle: String {
        if let h = hello, !h.coreName.isEmpty { return h.coreName }
        return machines.first(where: { $0.id == activeMachineID })?.label ?? machines.first?.label ?? "Herdr Pocket"
    }

    var activeMachine: MachineConfig? {
        machines.first(where: { $0.id == activeMachineID }) ?? machines.first
    }
}

// MARK: Sheets

let sheetRadius: CGFloat = 26

struct SheetCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { VStack(spacing: 0) { content }.background(HC.popover, in: .rect(cornerRadius: sheetRadius)) }
}

struct SheetDivider: View {
    var body: some View { HC.border.frame(height: 1).padding(.horizontal, 20) }
}

struct SheetSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    let top = row.id == rows.first?.id ? sheetRadius : 0
                    let bottom = row.id == rows.last?.id ? sheetRadius : 0
                    row
                        .font(HF.ui(17, .medium))
                        .listRowInsets(.horizontal, 20)
                        .listRowInsets(.vertical, 12)
                        .listRowSeparator(.hidden)
                        .listRowBackground(
                            UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                                   bottomTrailingRadius: bottom, topTrailingRadius: top)
                                .fill(HC.popover)
                                .overlay(alignment: .bottom) {
                                    if bottom == 0 { SheetDivider() }
                                }
                        )
                }
            }
        } header: {
            if let title { Text(title).font(HF.ui(14, .medium)).foregroundStyle(HC.muted) }
        } footer: {
            if let footer { Text(footer).font(HF.ui(14)).foregroundStyle(HC.muted) }
        }
    }
}

struct LazySheetCard<Item: Identifiable, Row: View>: View {
    let items: [Item]
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        SheetCard {
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    VStack(spacing: 0) {
                        if item.id != items.first?.id { SheetDivider() }
                        row(item)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct SheetChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(HC.dim)
    }
}

struct SheetRowLabel: View {
    enum Accessory {
        case none
        case choice(Bool)
        case link(String?)
    }

    let title: String
    var subtitle: String?
    var symbol: String?
    var titleColor = HC.fg
    let accessory: Accessory

    var body: some View {
        let hasIconAndDetail = symbol != nil && subtitle != nil
        HStack(spacing: hasIconAndDetail ? 14 : 12) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 26)
            }
            VStack(alignment: .leading, spacing: hasIconAndDetail ? 2 : 4) {
                Text(title).font(HF.ui(17, .medium)).foregroundStyle(titleColor)
                if let subtitle { Text(subtitle).font(HF.ui(14)).foregroundStyle(HC.muted) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            switch accessory {
            case .none:
                EmptyView()
            case .choice(let selected):
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(HC.accent)
                }
            case .link(let value):
                if let value { Text(value).font(HF.ui(16)).foregroundStyle(HC.muted) }
                SheetChevron()
            }
        }
        .foregroundStyle(HC.fg)
        .sheetRow(hasSubtitle: subtitle != nil)
    }
}

struct SheetFrame<Content: View>: View {
    let title: String
    var close = SheetClose()
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            content
                .sheetPage(title)
                .toolbar { close }
        }
        .tint(HC.fg)
        .presentationDragIndicator(.visible)
    }
}

extension View {
    func sheetForm() -> some View {
        scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 52)
            .listSectionSpacing(16)
    }

    func sheetRow(hasSubtitle: Bool = false) -> some View {
        padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: hasSubtitle ? 72 : 52)
            .contentShape(.rect)
    }

    func sheetPage(_ title: String) -> some View {
        background(HC.canvas)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct SheetClose: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    var label = "Close"
    var disabled = false
    var identifier: String?

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            let button = Button(label, systemImage: "xmark") { dismiss() }.disabled(disabled)
            if let identifier { button.accessibilityIdentifier(identifier) } else { button }
        }
    }
}
