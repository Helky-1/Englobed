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
    #expect(limiter.recordInvalidToken())
    #expect(limiter.isExhausted)
    #expect(limiter.invalidTokenCount == 5)
}

@Test func attemptLimiterResetClearsCount() {
    var limiter = PairingAttemptLimiter(maxInvalidTokens: 2)
    #expect(!limiter.recordInvalidToken())
    #expect(limiter.recordInvalidToken())
    limiter.reset()
    #expect(!limiter.isExhausted)
    #expect(limiter.invalidTokenCount == 0)
}
