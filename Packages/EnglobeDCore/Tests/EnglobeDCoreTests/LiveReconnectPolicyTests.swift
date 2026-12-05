import Testing
@testable import EnglobeDCore

@Test func liveReconnectDelaySequenceAndCap() {
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 1, stableSeconds: 0, banSignal: false, networkOnline: true, format: .ts
        ) == .retry(after: 1, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 2, stableSeconds: 0, banSignal: false, networkOnline: true, format: .ts
        ) == .retry(after: 2, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 3, stableSeconds: 0, banSignal: false, networkOnline: true, format: .ts
        ) == .retry(after: 4, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 4, stableSeconds: 0, banSignal: false, networkOnline: true, format: .ts
        ) == .retry(after: 8, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 5, stableSeconds: 0, banSignal: false, networkOnline: true, format: .ts
        ) == .giveUp
    )
    #expect(LiveReconnectPolicy.delays == [1, 2, 4, 8])
    #expect(LiveReconnectPolicy.maxAttempts == 4)
}

@Test func liveReconnectResetsAfterStablePlayback() {
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 4, stableSeconds: 30, banSignal: false, networkOnline: true, format: .ts
        ) == .retry(after: 1, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 5, stableSeconds: 29, banSignal: false, networkOnline: true, format: .ts
        ) == .giveUp
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 5, stableSeconds: 30, banSignal: false, networkOnline: true, format: .hls
        ) == .retry(after: 1, format: .hls)
    )
}

@Test func liveReconnectBanNeverRetries() {
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 1, stableSeconds: 60, banSignal: true, networkOnline: true, format: .auto
        ) == .giveUp
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 1, stableSeconds: 0, banSignal: true, networkOnline: false, format: .ts
        ) == .giveUp
    )
}

@Test func liveReconnectOfflineWaitsWithoutGiveUp() {
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 2, stableSeconds: 0, banSignal: false, networkOnline: false, format: .ts
        ) == .retry(after: 0, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 4, stableSeconds: 0, banSignal: false, networkOnline: false, format: .auto
        ) == .retry(after: 0, format: .hls)
    )
    // Hors plafond : giveUp même hors ligne (évite une boucle infinie au retour réseau).
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 5, stableSeconds: 0, banSignal: false, networkOnline: false, format: .ts
        ) == .giveUp
    )
}

@Test func liveReconnectAutoSwitchesToHLSFromThirdAttempt() {
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 1, stableSeconds: 0, banSignal: false, networkOnline: true, format: .auto
        ) == .retry(after: 1, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 2, stableSeconds: 0, banSignal: false, networkOnline: true, format: .auto
        ) == .retry(after: 2, format: .ts)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 3, stableSeconds: 0, banSignal: false, networkOnline: true, format: .auto
        ) == .retry(after: 4, format: .hls)
    )
    #expect(
        LiveReconnectPolicy.decide(
            attempt: 4, stableSeconds: 0, banSignal: false, networkOnline: true, format: .auto
        ) == .retry(after: 8, format: .hls)
    )
    #expect(LiveReconnectPolicy.resolvedFormat(preference: .hls, attempt: 1) == .hls)
    #expect(LiveReconnectPolicy.resolvedFormat(preference: .ts, attempt: 4) == .ts)
}
