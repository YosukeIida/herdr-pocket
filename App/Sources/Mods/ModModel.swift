import Foundation

/// The synthetic layout() the mods read: a 268 px sidebar holding one block per
/// mod (fold = px ≤ 45) and a work body with the "big" stack.
struct ModLayoutModel {
    /// Block id per mod, as in the desktop layout (a mod finds itself by it to
    /// fold). Defaults to the mod's name; Config/mods.txt can name another.
    static func blockID(for mod: String) -> String { blocks[mod] ?? mod }
    /// Filled from the bundled catalog by ModHub.
    nonisolated(unsafe) static var blocks: [String: String] = [:]
    static let foldedMaxPx = 45.0
    static let sidebarPx = 268.0

    /// block id -> {"px": n} or {"weight": n}
    var sizes: [String: [String: Double]] = [:]
    var mods: [String] = []

    func size(of block: String) -> [String: Double] { sizes[block] ?? ["weight": 1] }

    func isFolded(_ mod: String) -> Bool {
        guard let px = size(of: Self.blockID(for: mod))["px"] else { return false }
        return px <= Self.foldedMaxPx
    }

    func foldedHeight(_ mod: String) -> Double? {
        guard let px = size(of: Self.blockID(for: mod))["px"], px <= Self.foldedMaxPx else { return nil }
        return px
    }

    /// layout.resize {id, px | weight}. Returns false when nothing changed.
    mutating func resize(_ args: [String: Any]) -> Bool {
        guard let id = args["id"] as? String else { return false }
        var next: [String: Double]
        if let px = (args["px"] as? NSNumber)?.doubleValue { next = ["px": px] }
        else if let w = (args["weight"] as? NSNumber)?.doubleValue { next = ["weight": w] }
        else { return false }
        if next == size(of: id) { return false }
        if next == ["weight": 1] { sizes[id] = nil } else { sizes[id] = next }
        return true
    }

    func tree() -> [String: Any] {
        let blocks: [[String: Any]] = mods.map { mod in
            ["id": Self.blockID(for: mod), "type": "block", "size": size(of: Self.blockID(for: mod)), "content": ["mod": mod]]
        }
        let full: [[String: Any]] = mods.map { mod in
            ["id": "\(Self.blockID(for: mod))-full", "type": "block", "size": ["weight": 1],
             "content": ["mod": mod, "props": ["view": "full", "slot": "big"]]]
        }
        return [
            "id": "root", "type": "row", "size": ["weight": 1],
            "children": [
                ["id": "sidebar", "type": "column", "size": ["px": Self.sidebarPx], "children": blocks],
                ["id": "work-body", "type": "column", "size": ["weight": 1], "floating": [] as [Any],
                 "children": [["id": "big", "type": "stack", "size": ["weight": 1], "children": full]]],
            ],
        ]
    }
}

enum ModKeys {
    /// Canonical JSON of a copy's props ("null" for the compact copy).
    static func propsJSON(_ props: [String: Any]?) -> String {
        guard let props, JSONSerialization.isValidJSONObject(props),
              let data = try? JSONSerialization.data(withJSONObject: props, options: [.sortedKeys]) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }

    static func copyKey(mod: String, props: [String: Any]?) -> String { "\(mod)|\(propsJSON(props))" }
    static func localStorageKey(mod: String, props: [String: Any]?) -> String { "ls.\(mod).\(propsJSON(props))" }

    /// readTextFile paths served from the Keychain: "<anything>/.config/herdr-secrets/<name>" -> name.
    static func secretName(forPath path: String) -> String? {
        let marker = "/.config/herdr-secrets/"
        guard let r = path.range(of: marker, options: .backwards) else { return nil }
        let name = String(path[r.upperBound...])
        return name.isEmpty || name.contains("/") ? nil : name
    }

    /// The text written to the clipboard by `sh -c '... | pbcopy' sh <text>`, if this is that call.
    static func pbcopyText(cmd: String, args: [String]) -> String? {
        if cmd == "pbcopy" { return "" }
        guard cmd == "sh", args.count >= 3, args[0] == "-c", args[1].contains("pbcopy") else { return nil }
        return args.count >= 4 ? args[3] : ""
    }
}
