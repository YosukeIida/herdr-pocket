import Foundation

extension SpaceTree {
    public struct Agent: Identifiable, Sendable {
        public let address: String
        public let label: String
        public let program: String
        public let attention: Attention
        public let since: Date?
        let parent: String?

        public var id: String { address }
        public var isChild: Bool { parent != nil }
    }

    public struct Section: Identifiable, Sendable {
        public let attention: Attention
        public let rows: [Agent]
        public var id: Attention { attention }
    }

    public struct Agents: Sendable {
        public let sections: [Section]
        public let count: Int
        public let bySpace: [String: Int]
        public let tabless: [String?: [TerminalRecord]]
        public var blocked: Int { sections.first { $0.attention == .blocked }?.rows.count ?? 0 }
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
        let present = Set(live.map(\.address))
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
            return Agent(address: t.address, label: displayName(of: t), program: Programs.identify(t).key,
                         attention: tracker.display(t.address, terminals: terminals),
                         since: ms.map { Date(timeIntervalSince1970: $0 / 1000) },
                         parent: t.parent.flatMap { present.contains($0) ? $0 : nil })
        }.sorted { a, b in
            if a.attention != b.attention { return a.attention > b.attention }
            if a.since != b.since { return (a.since ?? .distantPast) > (b.since ?? .distantPast) }
            return a.address.localizedStandardCompare(b.address) == .orderedAscending
        }
        let byParent = Dictionary(grouping: rows, by: \.parent)
        let roots = Dictionary(grouping: byParent[nil] ?? []) { $0.attention == .none ? .idle : $0.attention }
        let sections = [Attention.blocked, .working, .done, .idle].compactMap { attention -> Section? in
            guard let parents = roots[attention] else { return nil }
            return Section(attention: attention, rows: parents.flatMap { [$0] + (byParent[$0.address] ?? []) })
        }
        return Agents(sections: sections, count: rows.count, bySpace: counts, tabless: tabless)
    }

    public func tablessTerminals(_ terminals: [String: TerminalRecord]) -> [TerminalRecord] {
        terminals.values.filter { $0.isLive && $0.parent == nil && places[$0.address] == nil }
    }
}
