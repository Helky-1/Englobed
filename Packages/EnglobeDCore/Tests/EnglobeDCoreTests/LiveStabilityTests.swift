import Foundation
import Testing
@testable import EnglobeDCore

@Test func liveStabilityBalancedLeavesEngineDefaults() {
    let values = LiveStabilityProfile.engineValues(for: .balanced)
    #expect(values.joinProfile == nil)
    #expect(values.edgeCushionSeconds == nil)
}

@Test func liveStabilityFastIsAtMostTheEngineDefaultAndStableIsFurther() throws {
    let fast = LiveStabilityProfile.engineValues(for: .fast)
    let stable = LiveStabilityProfile.engineValues(for: .stable)
    let engineDefault = LiveEngineValues(joinProfile: nil, edgeCushionSeconds: nil)

    #expect(fast.joinProfile == .fastZap)
    #expect(fast.edgeCushionSeconds == nil)

    #expect(stable.joinProfile == .standard)
    let cushion = try #require(stable.edgeCushionSeconds)
    #expect(cushion > 0)
    #expect(cushion <= LiveStabilityProfile.EngineBounds.maximumEdgeCushionSeconds)

    let fastScore = LiveStabilityProfile.latencyScore(fast)
    let defaultScore = LiveStabilityProfile.latencyScore(engineDefault)
    let stableScore = LiveStabilityProfile.latencyScore(stable)
    // `.fastZap` + coussin nil EST le défaut moteur : on ne peut pas être plus près.
    #expect(fastScore == defaultScore)
    #expect(fastScore < stableScore)
    #expect(defaultScore < stableScore)

    #expect(LiveStabilityProfile.EngineBounds.fastZapCutSeconds < LiveStabilityProfile.EngineBounds.standardCutSeconds)
    #expect(LiveStabilityProfile.EngineBounds.standardHoldbackFloorSeconds < cushion)
    #expect(cushion == LiveStabilityProfile.EngineBounds.standardHoldbackDeepSeconds)
}
