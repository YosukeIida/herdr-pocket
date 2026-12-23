import Foundation

// The `herdr-app` layout document: parsing into SpaceRef/TabRef/
// PaneRef, and edit recipes applied to the RAW JSON so fields this client
// doesn't model (sizes, styles, floating blocks, ...) survive the round trip.

extension LayoutDoc {
    /// Spaces in document order, with defaults for missing fields.
    public var spaces: [SpaceRef] { Layout.spaces(from: value) }
}

public enum Layout {
    public static let docName = "herdr-app"

    // MARK: Ids

    /// `prefix` + 32 lowercase hex from 128 random bits (app `model.rs:157-161`).
    public static func newID(_ prefix: String) -> String {
        var g = SystemRandomNumberGenerator()
        let a = g.next() as UInt64, b = g.next() as UInt64
        return prefix + hex16(a) + hex16(b)
    }

    private static func hex16(_ v: UInt64) -> String {
        let s = String(v, radix: 16)
        return String(repeating: "0", count: 16 - s.count) + s
    }

    // MARK: Parse

    public static func spaces(from value: JSONValue) -> [SpaceRef] {
        (value["spaces"].array ?? []).compactMap { sp in
            guard sp.object != nil else { return nil }
            return SpaceRef(id: sp["id"].string ?? "", name: sp["name"].string ?? "", folder: sp["folder"].string ?? "",
                            tabs: (sp["tabs"].array ?? []).compactMap(tab(from:)))
        }
    }

    static func tab(from t: JSONValue) -> TabRef? {
        guard t.object != nil else { return nil }
        return TabRef(id: t["id"].string ?? "", name: t["name"].string ?? "", panes: panes(of: t["root"]))
    }

    /// Pre-order DFS (node, then children left to right) of blocks holding a
    /// terminal or a mod.
    public static func panes(of node: JSONValue) -> [PaneRef] {
        var out: [PaneRef] = []
        func place(_ n: JSONValue, _ rect: PaneRect) {
            guard n.object != nil else { return }
            let c = n["content"]
            let terminal = c["terminal"].string, mod = c["mod"].string
            if terminal != nil || mod != nil {
                out.append(PaneRef(id: n["id"].string ?? "", terminal: terminal, mod: mod, modProps: c["props"], rect: rect))
            }
            let children = n["children"].array ?? []
            for (child, r) in zip(children, split(rect, n["type"].string, children.map { $0["size"] })) { place(child, r) }
        }
        place(node, .whole)
        return out
    }

    /// The window's size isn't in the layout: pixel sizes are read against this one, which is near enough for a small picture.
    private static let assumedWindow = (width: 1200.0, height: 800.0)

    /// The children's rects: a row shares its width, a column its height, by weight (1 when unset); anything else stacks them.
    private static func split(_ rect: PaneRect, _ type: String?, _ sizes: [JSONValue]) -> [PaneRect] {
        guard type == "row" || type == "column" else { return sizes.map { _ in rect } }
        let row = type == "row"
        let total = row ? rect.width : rect.height
        let fixed = sizes.map { s in s["px"].double.map { max($0, 1) / (row ? assumedWindow.width : assumedWindow.height) } }
        let weights = zip(sizes, fixed).map { s, f in f == nil ? max(s["weight"].double ?? 1, 0.01) : 0 }
        let fixedSum = fixed.compactMap(\.self).reduce(0, +), weightSum = weights.reduce(0, +)
        // Only pixels: they fill the parent. Else they leave the weighted children at least a fifth.
        let fixedShare = weightSum == 0 ? total : min(fixedSum, total * 0.8)
        var at = row ? rect.x : rect.y
        return zip(fixed, weights).map { f, w in
            let length = f.map { $0 / fixedSum * fixedShare } ?? (total - fixedShare) * w / weightSum
            defer { at += length }
            return row ? PaneRect(x: at, y: rect.y, width: length, height: rect.height)
                       : PaneRect(x: rect.x, y: at, width: rect.width, height: length)
        }
    }

    static func walk(_ node: JSONValue, _ visit: (JSONValue) -> Void) {
        guard node.object != nil else { return }
        visit(node)
        for c in node["children"].array ?? [] { walk(c, visit) }
    }

    // MARK: Lookups

    public struct PaneLocation: Equatable, Sendable {
        public var space: String, tab: String, pane: String
        public var spaceIndex: Int, tabIndex: Int
        public init(space: String, tab: String, pane: String, spaceIndex: Int, tabIndex: Int) {
            self.space = space; self.tab = tab; self.pane = pane
            self.spaceIndex = spaceIndex; self.tabIndex = tabIndex
        }
    }

    public static func locate(pane: String, in value: JSONValue) -> PaneLocation? {
        for (si, sp) in spaces(from: value).enumerated() {
            for (ti, t) in sp.tabs.enumerated() where t.panes.contains(where: { $0.id == pane }) {
                return PaneLocation(space: sp.id, tab: t.id, pane: pane, spaceIndex: si, tabIndex: ti)
            }
        }
        return nil
    }

    /// The first pane showing `terminal`.
    public static func locate(terminal: String, in value: JSONValue) -> PaneLocation? {
        for (si, sp) in spaces(from: value).enumerated() {
            for (ti, t) in sp.tabs.enumerated() {
                if let p = t.panes.first(where: { $0.terminal == terminal }) {
                    return PaneLocation(space: sp.id, tab: t.id, pane: p.id, spaceIndex: si, tabIndex: ti)
                }
            }
        }
        return nil
    }

    // MARK: Edits (raw JSON in, raw JSON out)

    public enum EditError: Error, Equatable, LocalizedError {
        case notFound(String)
        public var errorDescription: String? {
            if case .notFound(let what) = self { return "\(what) is no longer in the layout" }
            return nil
        }
    }

    /// A one-pane tab (the root id equals the tab id).
    public static func tabJSON(id: String, name: String, paneID: String, terminal: String) -> JSONValue {
        ["id": .string(id), "name": .string(name),
         "root": ["id": .string(id), "type": "row",
                  "children": [["id": .string(paneID), "type": "block", "content": ["terminal": .string(terminal)]]]]]
    }

    /// Puts a new tab after `after` (or at the end) in `space`. The desktop app
    /// may have adopted the labeled terminal into the same tab id first: that tab
    /// is kept, moved and named instead of added twice.
    public static func addTab(_ value: JSONValue, space: String, after: String?, tab: JSONValue) throws -> JSONValue {
        var v = normalized(value)
        var spaces = v["spaces"].array ?? []
        guard let si = spaces.firstIndex(where: { $0["id"].string == space }) else { throw EditError.notFound("That space") }
        spaces[si]["tabs"] = .array(place(tab, in: spaces[si]["tabs"].array ?? [], after: after, taking: ["name"]))
        v["spaces"] = .array(spaces)
        return v
    }

    /// `{"id":SP,"name":NAME,"folder":FOLDER,"tabs":[TAB]}`, put after `after` (or at the end).
    /// A space the desktop app already adopted under this id is kept, as in `addTab`.
    public static func addSpace(_ value: JSONValue, id: String, name: String = "", folder: String, tab: JSONValue,
                                after: String? = nil) -> JSONValue {
        var v = normalized(value)
        let spaces = v["spaces"].array ?? []
        let adopted = spaces.first { $0["id"].string == id }?["tabs"].array ?? []
        let sp: JSONValue = ["id": .string(id), "name": .string(name), "folder": .string(folder),
                             "tabs": .array(place(tab, in: adopted, after: nil, taking: ["name"]))]
        v["spaces"] = .array(place(sp, in: spaces, after: after, taking: ["name", "folder", "tabs"]))
        return v
    }

    /// `item` after `after` (or at the end). An entry with its id already there
    /// moves to that place and takes only `fields` from `item`.
    private static func place(_ item: JSONValue, in list: [JSONValue], after: String?, taking fields: [String]) -> [JSONValue] {
        var list = list, item = item
        if let i = list.firstIndex(where: { $0["id"] == item["id"] }) {
            var kept = list.remove(at: i)
            for f in fields { kept[f] = item[f] }
            item = kept
        }
        let at = after.flatMap { a in list.firstIndex { $0["id"].string == a } }.map { $0 + 1 } ?? list.count
        list.insert(item, at: at)
        return list
    }

    public static func renameTab(_ value: JSONValue, tab: String, to name: String) throws -> JSONValue {
        var v = normalized(value)
        var spaces = v["spaces"].array ?? []
        for si in spaces.indices {
            var tabs = spaces[si]["tabs"].array ?? []
            if let ti = tabs.firstIndex(where: { $0["id"].string == tab }) {
                tabs[ti]["name"] = .string(name)
                spaces[si]["tabs"] = .array(tabs)
                v["spaces"] = .array(spaces)
                return v
            }
        }
        throw EditError.notFound("That tab")
    }

    public static func renameSpace(_ value: JSONValue, space: String, to name: String) throws -> JSONValue {
        var v = normalized(value)
        var spaces = v["spaces"].array ?? []
        guard let si = spaces.firstIndex(where: { $0["id"].string == space }) else { throw EditError.notFound("That space") }
        spaces[si]["name"] = .string(name)
        v["spaces"] = .array(spaces)
        return v
    }

    public struct Removal: Equatable, Sendable {
        public var value: JSONValue
        /// The tab that went away because it had no panes left.
        public var removedTab: String?
        /// The space that went away because it had no tabs left.
        public var removedSpace: String?
        /// The terminal the pane showed.
        public var terminal: String?
    }

    /// Removes a pane: its weight goes to the previous sibling (else the next),
    /// rows/columns left empty vanish, ones left with one child give way to it
    /// (which takes their size); the root is never replaced. A tab left without
    /// panes is removed, and a space left without tabs.
    public static func removePane(_ value: JSONValue, pane: String) throws -> Removal {
        var v = normalized(value)
        var spaces = v["spaces"].array ?? []
        for si in spaces.indices {
            var tabs = spaces[si]["tabs"].array ?? []
            for ti in tabs.indices {
                var root = tabs[ti]["root"]
                let terminal = panes(of: root).first { $0.id == pane }?.terminal
                let wasThere = panes(of: root).contains { $0.id == pane }
                guard wasThere else { continue }
                var r = Removal(value: .null, terminal: terminal)
                if root["id"].string == pane {
                    root = ["id": tabs[ti]["id"], "type": "row", "children": []]
                } else {
                    _ = removeNode(&root, pane)
                    collapse(&root)
                }
                if panes(of: root).isEmpty {
                    r.removedTab = tabs[ti]["id"].string
                    tabs.remove(at: ti)
                } else {
                    tabs[ti]["root"] = root
                }
                if tabs.isEmpty {
                    r.removedSpace = spaces[si]["id"].string
                    spaces.remove(at: si)
                } else {
                    spaces[si]["tabs"] = .array(tabs)
                }
                v["spaces"] = .array(spaces)
                r.value = v
                return r
            }
        }
        throw EditError.notFound("That pane")
    }

    /// `null` (never written) reads as `{spaces:[]}`.
    static func normalized(_ value: JSONValue) -> JSONValue {
        value.object == nil ? ["spaces": []] : value
    }

    private static func isLine(_ n: JSONValue) -> Bool {
        let t = n["type"].string
        return t == "row" || t == "column"
    }

    private static func weight(_ size: JSONValue) -> Double? {
        if size.isNull { return 1 }
        if let w = size["weight"].double { return w }
        return nil   // px
    }

    @discardableResult
    static func removeNode(_ node: inout JSONValue, _ id: String) -> Bool {
        guard var c = node["children"].array else { return false }
        if let i = c.firstIndex(where: { $0["id"].string == id }) {
            let removed = c.remove(at: i)
            if isLine(node), let gone = weight(removed["size"]) {
                let n = max(i - 1, 0)
                if c.indices.contains(n), let w = weight(c[n]["size"]) {
                    c[n]["size"] = ["weight": .number(w + gone)]
                }
            }
            if node["type"].string == "stack", node["active"].string == id {
                node["active"] = c.indices.contains(i) ? c[i]["id"] : (c.last?["id"] ?? .null)
            }
            node["children"] = .array(c)
            return true
        }
        for j in c.indices {
            var child = c[j]
            if removeNode(&child, id) {
                c[j] = child
                node["children"] = .array(c)
                return true
            }
        }
        return false
    }

    static func collapse(_ node: inout JSONValue) {
        guard var c = node["children"].array else { return }
        for j in c.indices { collapse(&c[j]) }
        if node["type"].string != "stack" {
            c.removeAll { isLine($0) && ($0["children"].array ?? []).isEmpty }
            for j in c.indices where isLine(c[j]) && (c[j]["children"].array?.count ?? 0) == 1 {
                let size = c[j]["size"]
                guard var only = c[j]["children"].array?.first else { continue }
                if size.isNull { only.removeValue(forKey: "size") } else { only["size"] = size }
                c[j] = only
            }
        }
        node["children"] = .array(c)
    }
}
