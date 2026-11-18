import Testing
@testable import EnglobeDCore

@Test func attemptLimiterStopsAfterFiveInvalidTokens() {
    var limiter = PairingAttemptLimiter(maxInvalidTokens: 5)
    for i in 1...4 {
        let exhausted = limiter.recordInvalidToken()
        #expect(!exhausted)
        #expect(limiter.invalidTokenCount == i)
        #expect(!limiter.isExhausted)
    }
    // Appel mutateur hors de `#expect` (Testing macro : `$0` immutable).
    let fifthExhausted = limiter.recordInvalidToken()
    #expect(fifthExhausted)
    #expect(limiter.isExhausted)
    #expect(limiter.invalidTokenCount == 5)
}

@Test func attemptLimiterResetClearsCount() {
    var limiter = PairingAttemptLimiter(maxInvalidTokens: 2)
    let firstExhausted = limiter.recordInvalidToken()
    #expect(!firstExhausted)
    let secondExhausted = limiter.recordInvalidToken()
    #expect(secondExhausted)
    limiter.reset()
    #expect(!limiter.isExhausted)
    #expect(limiter.invalidTokenCount == 0)
}
