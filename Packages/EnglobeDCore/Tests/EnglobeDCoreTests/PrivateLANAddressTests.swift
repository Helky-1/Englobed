import Testing
@testable import EnglobeDCore

@Test func privateLANAcceptsRFC1918() {
    #expect(PrivateLANAddress.isPrivateIPv4("10.0.0.1"))
    #expect(PrivateLANAddress.isPrivateIPv4("10.255.255.254"))
    #expect(PrivateLANAddress.isPrivateIPv4("192.168.1.1"))
    #expect(PrivateLANAddress.isPrivateIPv4("172.16.0.1"))
    #expect(PrivateLANAddress.isPrivateIPv4("172.31.255.255"))
}

@Test func privateLANRejectsNonPrivateAndMalformed() {
    #expect(!PrivateLANAddress.isPrivateIPv4("172.15.0.1"))
    #expect(!PrivateLANAddress.isPrivateIPv4("172.32.0.1"))
    #expect(!PrivateLANAddress.isPrivateIPv4("8.8.8.8"))
    #expect(!PrivateLANAddress.isPrivateIPv4("127.0.0.1"))
    #expect(!PrivateLANAddress.isPrivateIPv4("172."))
    #expect(!PrivateLANAddress.isPrivateIPv4("192.168.1"))
    #expect(!PrivateLANAddress.isPrivateIPv4("not-an-ip"))
}

@Test func preferredAddressFavorsEn0() {
    let interfaces: [(name: String, address: String)] = [
        ("en1", "192.168.0.10"),
        ("en0", "192.168.0.20"),
        ("bridge100", "10.0.0.1"),
    ]
    #expect(PrivateLANAddress.preferredAddress(from: interfaces) == "192.168.0.20")
}

@Test func preferredAddressSkipsPublicThenFallsBack() {
    let withPublic: [(name: String, address: String)] = [
        ("en0", "8.8.8.8"),
        ("en1", "10.1.2.3"),
    ]
    #expect(PrivateLANAddress.preferredAddress(from: withPublic) == "10.1.2.3")

    let onlyPublic: [(name: String, address: String)] = [
        ("en0", "1.2.3.4"),
    ]
    #expect(PrivateLANAddress.preferredAddress(from: onlyPublic) == nil)
}
