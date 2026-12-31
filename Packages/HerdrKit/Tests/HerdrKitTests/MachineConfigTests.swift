import Foundation
import Testing
import HerdrKit

final class MachineConfigTests {
    private let suite = UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let first = #"{"id":"00000000-0000-0000-0000-000000000001","label":"One","host":"one.local","port":2222,"user":"dev","usePassword":true}"#

    deinit { defaults.removePersistentDomain(forName: suite) }

    @Test func firstLaunch() {
        let result = MachineConfig.load(from: defaults)
        #expect(result.machines.isEmpty)
        #expect(!result.hadErrors)
        #expect(defaults.object(forKey: "machines") == nil)
        #expect(defaults.object(forKey: "machines.unreadable") == nil)
    }

    @Test func existingListStaysByteForByte() {
        let data = Data("[ \(first) ]".utf8)
        defaults.set(data, forKey: "machines")
        let result = MachineConfig.load(from: defaults)
        #expect(result.machines == [MachineConfig(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                                                  label: "One", host: "one.local", port: 2222, user: "dev", usePassword: true)])
        #expect(!result.hadErrors)
        #expect(defaults.data(forKey: "machines") == data)
        #expect(defaults.object(forKey: "machines.unreadable") == nil)
    }

    @Test func coreTracksEndpoint() throws {
        defaults.set(Data("[\(first)]".utf8), forKey: "machines")
        var machine = try #require(MachineConfig.load(from: defaults).machines.first)
        #expect(machine.coreID == nil)
        machine.coreID = "one"
        MachineConfig.save([machine], to: defaults)
        #expect(MachineConfig.load(from: defaults).machines.first?.coreID == "one")
        machine.label = "Renamed"
        #expect(machine.coreID == "one")
        var edited = machine
        edited.port = 22
        #expect(edited.coreID == nil)
        edited = machine
        edited.user = "other"
        #expect(edited.coreID == nil)
        machine.host = "other"
        #expect(machine.coreID == nil)
    }

    @Test func keepsBothSidesOfBadEntry() throws {
        let second = MachineConfig(label: "Two")
        let json = String(decoding: try JSONEncoder().encode(second), as: UTF8.self)
        let data = Data("[\(first),{},\(json)]".utf8)
        defaults.set(data, forKey: "machines")
        let result = MachineConfig.load(from: defaults)
        #expect(result.hadErrors)
        #expect(result.machines.map(\.label) == ["One", "Two"])
        #expect(defaults.data(forKey: "machines.unreadable") == data)
        let next = MachineConfig.load(from: defaults)
        #expect(next.machines == result.machines)
        #expect(!next.hadErrors)
    }

    @Test func invalidJSONWarnsOnce() {
        let data = Data("broken".utf8)
        defaults.set(data, forKey: "machines")
        let result = MachineConfig.load(from: defaults)
        #expect(result.hadErrors)
        #expect(result.machines.isEmpty)
        #expect(defaults.data(forKey: "machines.unreadable") == data)
        #expect(!MachineConfig.load(from: defaults).hadErrors)
    }

    @Test func laterFailurePreservesBothOriginals() {
        let earlier = Data("earlier".utf8)
        let later = Data("later".utf8)
        defaults.set(earlier, forKey: "machines.unreadable")
        defaults.set(later, forKey: "machines")
        #expect(MachineConfig.load(from: defaults).hadErrors)
        #expect(defaults.data(forKey: "machines.unreadable") == earlier)
        #expect(defaults.data(forKey: "machines.unreadable.2") == later)
    }
}
