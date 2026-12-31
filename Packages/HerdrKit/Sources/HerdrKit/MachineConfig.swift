import Foundation

public struct MachineConfig: Codable, Hashable, Identifiable {
    public var id: UUID
    public var label: String
    public var host: String
    public var port: Int
    public var user: String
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
