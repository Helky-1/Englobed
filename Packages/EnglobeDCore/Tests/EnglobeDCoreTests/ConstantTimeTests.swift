import Testing
@testable import EnglobeDCore

@Test func constantTimeEqualMatches() {
    #expect(ConstantTime.equal("ABC123", "ABC123"))
    #expect(ConstantTime.equal("", ""))
}

@Test func constantTimeEqualRejects() {
    #expect(!ConstantTime.equal("ABC123", "ABC124"))
    #expect(!ConstantTime.equal("ABC", "ABCD"))
    #expect(!ConstantTime.equal("ABCD", "ABC"))
    #expect(!ConstantTime.equal("token", ""))
}
