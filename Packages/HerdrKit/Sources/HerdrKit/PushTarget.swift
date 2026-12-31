import Foundation

public struct PushTarget: Equatable, Sendable {
    public let address: String
    public let coreID: String?

    public init(address: String, coreID: String?) {
        self.address = address
        self.coreID = coreID
    }

    public init?(userInfo: [AnyHashable: Any]) {
        guard let data = userInfo["herdr"] as? [String: Any],
              let address = data["t"] as? String, !address.isEmpty else { return nil }
        self.init(address: address, coreID: data["core"] == nil ? nil : data["core"] as? String ?? "")
    }

    public static func shouldShowBanner(senderCoreID: String?, connectedCoreID: String?, savedMachineCount: Int) -> Bool {
        guard let connectedCoreID, !connectedCoreID.isEmpty else { return true }
        guard let senderCoreID, !senderCoreID.isEmpty else { return savedMachineCount > 1 }
        return senderCoreID != connectedCoreID
    }

    public enum Decision: Equatable {
        case open, connect(MachineConfig), unknownMachine, terminalGone, updateNotifier, identifyMachines
    }

    public func decide(machines: [MachineConfig], connected: (id: UUID, coreID: String)?, live: Bool) -> Decision {
        guard !address.contains("/") else { return .unknownMachine }
        if let coreID {
            guard !coreID.isEmpty else { return .unknownMachine }
            if connected?.coreID != coreID {
                if let machine = machines.first(where: { $0.coreID == coreID && $0.id != connected?.id }) {
                    return .connect(machine)
                }
                let unknown = machines.filter { $0.coreID == nil }
                guard let only = unknown.first else { return .unknownMachine }
                guard unknown.count == 1 else { return .identifyMachines }
                return only.id == connected?.id ? .unknownMachine : .connect(only)
            }
        } else {
            guard let only = machines.first else { return .unknownMachine }
            guard machines.count == 1 else { return .updateNotifier }
            if connected?.id != only.id { return .connect(only) }
        }
        return live ? .open : .terminalGone
    }
}
