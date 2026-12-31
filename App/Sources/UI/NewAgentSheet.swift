import SwiftUI
import HerdrKit

/// Start an agent (or shell): pick program, where, optional first task.
struct NewAgentSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var initialSpace: String?
    var onCreated: (String) -> Void

    @State private var program = "claude"
    @State private var target: Target = .newFolder
    @State private var folder = ""
    @State private var task = ""
    @State private var busy = false
    @State private var error: String?
    @State private var showAllPrograms = false
    @FocusState private var focus: Field?

    enum Target: Hashable { case space(String), newFolder }
    enum Field { case folder, task }

    private static let featured = ["claude", "codex", "shell"]

    var body: some View {
        let rows = store.spaceRows
        SheetFrame(title: "New agent", close: SheetClose(label: "Cancel", disabled: busy)) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel(title: "Program")
                    programCard
                    SectionLabel(title: "Where")
                    whereSection(rows)
                    if program != "shell" {
                        SectionLabel(title: "Task (optional)")
                        SheetCard {
                            TextField("What should it work on?", text: $task, prompt: HC.placeholder("What should it work on?"), axis: .vertical)
                                .font(HF.ui(17)).foregroundStyle(HC.fg)
                                .lineLimit(3...8)
                                .focused($focus, equals: .task)
                                .sheetRow()
                        }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(HF.ui(14)).foregroundStyle(HC.blocked)
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .accessibilityIdentifier("newAgentSheet")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if busy {
                        ProgressView()
                    } else {
                        Button(action: start) {
                            Image(systemName: "arrow.up")
                                .foregroundStyle(canStart ? HC.accentFg : HC.muted)
                        }
                        .accessibilityLabel("Start")
                        .buttonStyle(.glassProminent)
                        .disabled(!canStart)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(busy)
        .onAppear {
            if let id = SpaceTree.initialSpaceID(in: rows, preferred: initialSpace ?? store.selectedSpaceID) {
                target = .space(id)
            }
        }
    }

    private var canStart: Bool {
        if busy || store.phase != .connected { return false }
        if case .newFolder = target { return !folder.trimmingCharacters(in: .whitespaces).isEmpty }
        return true
    }

    private var programs: [ProgramInfo] {
        Self.featured.compactMap { ProgramCatalog.info($0) } + ProgramCatalog.launchable.filter {
            !Self.featured.contains($0.key) && (showAllPrograms || $0.key == program)
        }
    }

    private var programCard: some View {
        SheetCard {
            ForEach(programs, id: \.key) { item in
                if item.key != Self.featured.first { SheetDivider() }
                Button { program = item.key } label: {
                    HStack(spacing: 12) {
                        ProgramIcon(program: item.key, size: 26).accessibilityHidden(true)
                        Text(item.name).font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                        Spacer(minLength: 0)
                        if program == item.key { checkmark }
                    }
                    .sheetRow()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(program == item.key ? .isSelected : [])
            }
            if !showAllPrograms {
                SheetDivider()
                Button { withAnimation(.smooth) { showAllPrograms = true } } label: {
                    SheetRowLabel(title: "More agents", symbol: "chevron.down", accessory: .none)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More agents")
            }
        }
    }

    private var checkmark: some View {
        Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold))
            .foregroundStyle(HC.accent).accessibilityHidden(true)
    }

    // MARK: Where

    private func whereSection(_ rows: [SpaceTree.Row]) -> some View {
        SheetCard {
            ForEach(rows) { row in
                let selected = row.spaceID.map(Target.space) == target
                SpaceRowView(row: row, action: { target = .space($0) }) { _ in
                    if selected { checkmark }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                SheetDivider()
            }
            Button {
                target = .newFolder
                DispatchQueue.main.async { focus = .folder }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "folder.badge.plus").font(.system(size: 17)).foregroundStyle(HC.muted)
                        .frame(width: 22).accessibilityHidden(true)
                    Text("New space in a folder").font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                    Spacer(minLength: 0)
                    if target == .newFolder { checkmark }
                }
                .sheetRow()
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(target == .newFolder ? .isSelected : [])
            if target == .newFolder {
                SheetDivider()
                TextField("~/projects/my-app", text: $folder, prompt: HC.placeholder("~/projects/my-app"))
                    .font(HF.mono(17)).foregroundStyle(HC.fg)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .folder)
                    .sheetRow()
            }
        }
    }

    // MARK: Start

    private func start() {
        let argv = ProgramCatalog.info(program)?.run
        let taskText = task.trimmingCharacters(in: .whitespacesAndNewlines)
        let t: String? = program == "shell" || taskText.isEmpty ? nil : taskText
        busy = true
        error = nil
        Task {
            do {
                let addr: String
                switch target {
                case .space(let id):
                    addr = try await store.newTab(inSpace: id, argv: argv, task: t, name: nil)
                case .newFolder:
                    addr = try await store.newSpace(folder: expand(folder), argv: argv, task: t)
                }
                busy = false
                dismiss()
                if !addr.isEmpty { onCreated(addr) }
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }

    private func expand(_ path: String) -> String {
        let p = path.trimmingCharacters(in: .whitespaces)
        if p == "~" { return store.home }
        if p.hasPrefix("~/") { return store.home + p.dropFirst(1) }
        if !p.hasPrefix("/") { return store.home + "/" + p }
        return p
    }
}
