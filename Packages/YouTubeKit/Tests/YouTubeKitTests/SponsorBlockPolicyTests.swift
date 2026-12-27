import Foundation
import Testing
@testable import YouTubeKit

@Test func rendererFilterRemovesOnlyDeniedKeysAtAnyDepth() {
    let input: [String: Any] = [
        "contents": [
            [
                "richItemRenderer": [
                    "content": [
                        "videoRenderer": ["videoId": "abcdefghijk"],
                        "adRenderer": ["tracking": "secret"],
                    ],
                ],
            ],
            [
                "promotedVideoRenderer": ["videoId": "promoted"],
            ],
        ],
        "adSlotRenderer": ["slot": 1],
    ]

    let output = YouTubeRendererFilterPolicy.filtered(input) as! [String: Any]
    let contents = output["contents"] as! [[String: Any]]
    let rich = contents[0]["richItemRenderer"] as! [String: Any]
    let content = rich["content"] as! [String: Any]

    #expect(output["adSlotRenderer"] == nil)
    #expect(contents[1]["promotedVideoRenderer"] == nil)
    #expect(content["adRenderer"] == nil)
    #expect((content["videoRenderer"] as? [String: Any])?["videoId"] as? String == "abcdefghijk")
    #expect(YouTubeRendererFilterPolicy.isBlocked("movingThumbnailRenderer"))
    #expect(!YouTubeRendererFilterPolicy.isBlocked("richItemRenderer"))
    #expect(!YouTubeRendererFilterPolicy.isBlocked("shortsLockupViewModel"))
}

@Test func sponsorBlockUsesStartInclusiveAndEndExclusiveBoundaries() {
    let segment = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)
    let automatic: SponsorBlockMode = .automatic

    #expect(SponsorBlockPolicy.evaluate(position: 9.99, duration: 100, segments: [segment], mode: automatic) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 10, duration: 100, segments: [segment], mode: automatic) == .skip(segment))
    #expect(SponsorBlockPolicy.evaluate(position: 19.99, duration: 100, segments: [segment], mode: automatic) == .skip(segment))
    #expect(SponsorBlockPolicy.evaluate(position: 20, duration: 100, segments: [segment], mode: automatic) == .none)
}

@Test func sponsorBlockRejectsInvalidExcludedAndNearEndSegments() {
    let valid = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)
    let invalid = SponsorBlockSegment(category: .sponsor, start: 20, end: 10)
    let nearEnd = SponsorBlockSegment(category: .outro, start: 90, end: 99)

    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [invalid], mode: .automatic) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [valid], mode: .automatic, minimumDuration: 11) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [valid], mode: .automatic, excludedCategories: [.sponsor]) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [valid], mode: .automatic, isChannelExcluded: true) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 95, duration: 100, segments: [nearEnd], mode: .automatic) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 95, duration: nil, segments: [nearEnd], mode: .automatic) == .skip(nearEnd))
}

@Test func sponsorBlockSuppressesSeekLoopsAndSupportsManualToast() {
    let segment = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)

    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [segment], mode: .automatic, isSeekInProgress: true) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [segment], mode: .automatic, hasJustSeeked: true) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [segment], mode: .manual) == .showToast(segment))
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [segment], mode: .off) == .none)
}

@Test func sponsorBlockChoosesEarliestThenLongestOverlap() {
    let early = SponsorBlockSegment(category: .sponsor, start: 5, end: 15)
    let long = SponsorBlockSegment(category: .intro, start: 5, end: 25)
    let later = SponsorBlockSegment(category: .outro, start: 10, end: 30)

    #expect(SponsorBlockPolicy.evaluate(position: 12, duration: 100, segments: [later, early, long], mode: .automatic) == .skip(long))
    #expect(SponsorBlockPolicy.evaluate(position: 16, duration: 100, segments: [early, long, later], mode: .automatic) == .skip(long))
}

@Test func sponsorBlockCategoryModesSelectManualAutomaticAndOff() {
    let sponsor = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)
    let intro = SponsorBlockSegment(category: .intro, start: 30, end: 40)
    let outro = SponsorBlockSegment(category: .outro, start: 50, end: 60)
    let modes: [SponsorBlockCategory: SponsorBlockMode] = [
        .sponsor: .manual,
        .intro: .automatic,
        .outro: .off,
    ]

    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [sponsor, intro, outro], modes: modes) == .showToast(sponsor))
    #expect(SponsorBlockPolicy.evaluate(position: 35, duration: 100, segments: [sponsor, intro, outro], modes: modes) == .skip(intro))
    #expect(SponsorBlockPolicy.evaluate(position: 55, duration: 100, segments: [sponsor, intro, outro], modes: modes) == .none)
    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [sponsor], modes: [:]) == .none)
}

@Test func sponsorBlockManualOverlapWinsOverAutomatic() {
    let manual = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)
    let automatic = SponsorBlockSegment(category: .intro, start: 10, end: 30)
    let modes: [SponsorBlockCategory: SponsorBlockMode] = [
        .sponsor: .manual,
        .intro: .automatic,
    ]

    #expect(SponsorBlockPolicy.evaluate(position: 15, duration: 100, segments: [automatic, manual], modes: modes) == .showToast(manual))
}

@Test func sponsorBlockSettingsMigrateLegacyValueAndRoundTripWireNames() throws {
    var settings = SponsorBlockSettings(legacySponsorBlockEnabled: true)
    #expect(settings.enabledCategories == [.sponsor])
    #expect(settings.mode(for: .sponsor) == .automatic)

    settings.set(.manual, for: .intro)
    settings.set(.off, for: .sponsor)
    let decoded = try JSONDecoder().decode(
        SponsorBlockSettings.self,
        from: JSONEncoder().encode(settings)
    )

    #expect(decoded == settings)
    #expect(decoded.mode(for: .sponsor) == .off)
    #expect(decoded.mode(for: .intro) == .manual)
    #expect(SponsorBlockCategory(wireValue: "music_offtopic") == .musicOffTopic)
    #expect(SponsorBlockCategory(wireValue: "musicOffTopic") == .musicOffTopic)
    #expect(SponsorBlockCategory(wireValue: "poi_highlight") == .highlight)
}

@Test func sponsorBlockSkipConsumptionSuppressesRepeatsAndReclaimsAfterRewind() {
    let segment = SponsorBlockSegment(category: .sponsor, start: 10, end: 20)
    var consumed: Set<String> = []

    #expect(SponsorBlockSkipPolicy.consume(segment, consumed: &consumed))
    #expect(!SponsorBlockSkipPolicy.consume(segment, consumed: &consumed))
    #expect(SponsorBlockSkipPolicy.reclaimConsumed(position: 15, segments: [segment], consumed: consumed) == consumed)
    #expect(SponsorBlockSkipPolicy.reclaimConsumed(position: 9, segments: [segment], consumed: consumed).isEmpty)
}
