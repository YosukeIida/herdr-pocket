import Foundation

extension SpaceTree {
    public struct Agent: Identifiable, Sendable {
        public let address: String
        let name: String
        public let program: String
        public let attention: Attention
        public let since: Date?
        let parent: String?

        public var id: String { address }
        public fileprivate(set) var isChild = false
        public var label: String { parent != nil && !isChild ? "Sub-agent: \(name)" : name }
        var section: Attention { attention == .none ? .idle : attention }
        var urgency: Int { attention == .blocked ? 2 : attention == .working ? 1 : 0 }
    }

    public struct Section: Identifiable, Sendable {
        public let attention: Attention
        public let rows: [Agent]
        public let count: Int
        public var id: Attention { attention }
    }

    public struct Agents: Sendable {
        public let sections: [Section]
        public let count: Int
        public let bySpace: [String: Int]
        public let tabless: [String?: [TerminalRecord]]
        public var blocked: Int { sections.first { $0.attention == .blocked }?.count ?? 0 }
    }

    public func agents(_ terminals: [String: TerminalRecord], tracker: AttentionTracker, git: [String: Checkout]) -> Agents {
        let folders = spaces.map { (id: $0.id, path: Self.place($0, terminals: terminals)) }
        let sorted = tablessTerminals(terminals).sorted { $0.address.localizedStandardCompare($1.address) == .orderedAscending }
        let tabless = Dictionary(grouping: sorted) { terminal -> String? in
            if let id = terminal.spaceID, space(id) != nil { return id }
            let cwd = terminal.cwd
            guard !cwd.isEmpty else { return nil }
            guard let checkout = git[cwd] else { return folders.first { $0.path == cwd }?.id }
            if let exact = folders.first(where: { git[$0.path]?.top == checkout.top }) { return exact.id }
            let repo = folders.filter { git[$0.path]?.common == checkout.common }
            return repo.first { git[$0.path]?.linked == false }?.id ?? repo.first?.id
        }
        let live = terminals.values.filter { $0.isLive && $0.statusWord != nil }
        var counts: [String: Int] = [:]
        for (id, records) in tabless {
            guard let id else { continue }
            let count = records.count { $0.statusWord != nil }
            if count > 0 { counts[id] = count }
        }
        let rows = live.map { t in
            if let id = places[t.address]?.space.id {
                counts[id, default: 0] += 1
            } else if t.parent != nil, let id = t.spaceID {
                counts[id, default: 0] += 1
            }
            let since = tracker.agents[t.address]?.since ?? 0
            let ms = since > 0 ? Double(since) : t.raw["status_ms"].double
            return Agent(address: t.address, name: displayName(of: t), program: Programs.identify(t).key,
                         attention: tracker.display(t.address, terminals: terminals),
                         since: ms.map { Date(timeIntervalSince1970: $0 / 1000) },
                         parent: t.parent)
        }.sorted { a, b in
            if a.attention != b.attention { return a.attention > b.attention }
            if a.since != b.since { return (a.since ?? .distantPast) > (b.since ?? .distantPast) }
            return a.address.localizedStandardCompare(b.address) == .orderedAscending
        }
        let listed = Dictionary(uniqueKeysWithValues: rows.map { ($0.address, $0) })
        let byParent = Dictionary(grouping: rows) { row -> String? in
            guard let id = row.parent, let parent = listed[id], parent.urgency >= row.urgency else { return nil }
            return id
        }
        var placed = Set<String>()
        var grouped: [Attention: [Agent]] = [:]
        func appendTree(_ root: Agent) {
            var stack = [root]
            while var row = stack.popLast() {
                guard placed.insert(row.address).inserted else { continue }
                row.isChild = row.address != root.address
                grouped[root.section, default: []].append(row)
                stack.append(contentsOf: (byParent[row.address] ?? []).reversed())
            }
        }
        for root in byParent[nil] ?? [] { appendTree(root) }
        for row in rows where !placed.contains(row.address) {
            var root = row
            var path = Set<String>()
            while path.insert(root.address).inserted, let id = root.parent, let parent = listed[id] {
                root = parent
            }
            appendTree(root)
        }
        let sections = [Attention.blocked, .working, .done, .idle].compactMap { attention -> Section? in
            let count = rows.count { $0.section == attention }
            guard count > 0 else { return nil }
            return Section(attention: attention, rows: grouped[attention] ?? [], count: count)
        }
        return Agents(sections: sections, count: rows.count, bySpace: counts, tabless: tabless)
    }

    public func tablessTerminals(_ terminals: [String: TerminalRecord]) -> [TerminalRecord] {
        terminals.values.filter { $0.isLive && $0.parent == nil && places[$0.address] == nil }
    }
}
