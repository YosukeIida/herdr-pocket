import HerdrKit
import Testing

@Test func sshPort() {
    #expect(MachineConfig.parsePort("") == 22)
    #expect(MachineConfig.parsePort("1") == 1)
    #expect(MachineConfig.parsePort("0022") == 22)
    #expect(MachineConfig.parsePort("65535") == 65535)
    #expect(MachineConfig.parsePort("  2222 \n") == 2222)
    for input in [" ", "2 2", "0", "-1", "+1", "1.0", "22x", "65536", String(repeating: "9", count: 50)] {
        #expect(MachineConfig.parsePort(input) == nil)
    }
}

@Test func replacingAPNsKey() {
    var id = APNsKeyID()
    id.select("AuthKey_ABCDE12345.p8")
    #expect(id.value == "ABCDE12345")
    id.value = id.value
    id.select("AuthKey_FGHIJ67890.p8")
    #expect(id.value == "FGHIJ67890")
    id.select("AuthKey_KLMNO12345 2.p8")
    #expect(id.value == "KLMNO12345")
    id.select("AuthKey_FGHIJ678901.p8")
    #expect(id.value.isEmpty)
    id.value = "CUSTOM1234"
    id.select("AuthKey_ABCDE12345.p8")
    id.select("renamed.p8")
    #expect(id.value == "CUSTOM1234")
    id.value = ""
    id.select("AuthKey_ABCDE12345.p8")
    #expect(id.value == "ABCDE12345")
    id.select("renamed.p8")
    #expect(id.value.isEmpty)
}
