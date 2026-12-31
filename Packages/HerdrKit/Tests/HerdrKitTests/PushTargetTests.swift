import Testing
import HerdrKit

@Test func notificationDestination() throws {
    var a = MachineConfig(), b = MachineConfig()
    a.coreID = "a"
    b.coreID = "b"
    let target = try #require(PushTarget(userInfo: ["herdr": ["t": "t1", "core": "a"]]))
    #expect(target.address == "t1")
    #expect(target.decide(machines: [b, a], connected: (a.id, "a"), live: true) == .open)
    #expect(target.decide(machines: [a], connected: (a.id, "a"), live: false) == .terminalGone)
    #expect(target.decide(machines: [b, a], connected: (b.id, "b"), live: true) == .connect(a))
    #expect(target.decide(machines: [a], connected: nil, live: false) == .connect(a))
    #expect(target.decide(machines: [a], connected: (a.id, "changed"), live: true) == .unknownMachine)
    #expect(target.decide(machines: [b], connected: (b.id, "b"), live: true) == .unknownMachine)
    #expect(target.decide(machines: [], connected: nil, live: false) == .unknownMachine)
    #expect(target.decide(machines: [MachineConfig()], connected: (a.id, "a"), live: true) == .open)
    let remote = PushTarget(address: "other/t1", coreID: "a")
    #expect(remote.decide(machines: [a], connected: (a.id, "a"), live: true) == .unknownMachine)
    let old = try #require(PushTarget(userInfo: ["herdr": ["t": "t1"]]))
    #expect(old.decide(machines: [], connected: nil, live: false) == .unknownMachine)
    #expect(old.decide(machines: [a], connected: (b.id, "b"), live: true) == .connect(a))
    #expect(old.decide(machines: [a], connected: nil, live: false) == .connect(a))
    #expect(old.decide(machines: [a], connected: (a.id, "a"), live: true) == .open)
    #expect(old.decide(machines: [a], connected: (a.id, "a"), live: false) == .terminalGone)
    #expect(old.decide(machines: [a, b], connected: (a.id, "a"), live: true) == .updateNotifier)
    #expect(old.decide(machines: [a, b], connected: nil, live: false) == .updateNotifier)
    #expect(PushTarget(userInfo: ["herdr": ["core": "a"]]) == nil)
    let malformed = try #require(PushTarget(userInfo: ["herdr": ["t": "t1", "core": 1]]))
    #expect(malformed.decide(machines: [a], connected: (a.id, "a"), live: true) == .unknownMachine)
}

@Test func foregroundBannerDependsOnTheSenderOnlyWhileConnected() {
    #expect(!PushTarget.shouldShowBanner(senderCoreID: "a", connectedCoreID: "a", savedMachineCount: 2))
    #expect(PushTarget.shouldShowBanner(senderCoreID: "b", connectedCoreID: "a", savedMachineCount: 1))
    #expect(!PushTarget.shouldShowBanner(senderCoreID: nil, connectedCoreID: "a", savedMachineCount: 1))
    #expect(PushTarget.shouldShowBanner(senderCoreID: nil, connectedCoreID: "a", savedMachineCount: 2))
    #expect(PushTarget.shouldShowBanner(senderCoreID: "a", connectedCoreID: nil, savedMachineCount: 1))
    #expect(PushTarget.shouldShowBanner(senderCoreID: nil, connectedCoreID: nil, savedMachineCount: 1))
    #expect(PushTarget.shouldShowBanner(senderCoreID: "a", connectedCoreID: "", savedMachineCount: 1))
}

@Test func notificationWaitsForTheOnlyUnidentifiedMachine() {
    let target = PushTarget(address: "t1", coreID: "sender")
    var current = MachineConfig()
    current.coreID = "other"
    var sender = MachineConfig()
    sender.coreID = "sender"
    let candidate = MachineConfig()
    #expect(target.decide(machines: [candidate, sender], connected: nil, live: true) == .connect(sender))
    #expect(target.decide(machines: [candidate], connected: nil, live: true) == .connect(candidate))
    #expect(target.decide(machines: [current, candidate], connected: (current.id, "other"), live: true) == .connect(candidate))
    #expect(target.decide(machines: [candidate], connected: (candidate.id, "sender"), live: true) == .open)
    #expect(target.decide(machines: [candidate], connected: (candidate.id, "other"), live: true) == .unknownMachine)
    #expect(target.decide(machines: [candidate, MachineConfig()], connected: nil, live: true) == .identifyMachines)
}
