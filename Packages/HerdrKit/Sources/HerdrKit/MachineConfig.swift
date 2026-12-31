import Foundation

public struct MachineConfig: Codable, Hashable, Identifiable {
    public var id: UUID
    public var coreID: String?
    public var label: String
    public var host: String { didSet { if host != oldValue { coreID = nil } } }
    public var port: Int { didSet { if port != oldValue { coreID = nil } } }
    public var user: String { didSet { if user != oldValue { coreID = nil } } }
    public var usePassword: Bool

    public init(id: UUID = UUID(), label: String = "", host: String = "", port: Int = 22,
                user: String = "", usePassword: Bool = false) {
        self.id = id
        self.label = label
        self.host = host
        self.port = port
        self.user = user
        self.usePassword = usePassword
    }

    public static func parsePort(_ text: String) -> Int? {
        if text.isEmpty { return 22 }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.wholeMatch(of: #/[0-9]+/#) != nil, let port = Int(text), (1...65535).contains(port) else { return nil }
        return port
    }

    public static func load(from defaults: UserDefaults) -> (machines: [MachineConfig], hadErrors: Bool) {
        guard let saved = defaults.object(forKey: "machines") else { return ([], false) }
        let entries = (saved as? Data).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) }
        let machines = entries?.compactMap(\.machine) ?? []
        if entries?.count == machines.count { return (machines, false) }

        var key = "machines.unreadable"
        var index = 1
        while defaults.object(forKey: key) != nil {
            index += 1
            key = "machines.unreadable.\(index)"
        }
        defaults.set(saved, forKey: key)
        save(machines, to: defaults)
        return (machines, true)
    }

    public static func save(_ machines: [MachineConfig], to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(machines) {
            defaults.set(data, forKey: "machines")
        }
    }

    private struct Entry: Decodable {
        let machine: MachineConfig?

        init(from decoder: Decoder) {
            machine = try? MachineConfig(from: decoder)
        }
    }
}
