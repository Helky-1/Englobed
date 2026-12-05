import Foundation
import Testing
@testable import EnglobeDCore

@Test func versionHeadlineFallsBackWhenNothingIsKnown() {
    let fallback = "Movie.2024.mkv 🎬"
    #expect(VersionHeadline.make(resolutionBadge: nil, hdrBadge: nil, qualityBadge: nil, fallback: fallback) == fallback)
    #expect(VersionHeadline.make(resolutionBadge: "", hdrBadge: "  ", qualityBadge: nil, fallback: fallback) == fallback)
}

@Test func versionHeadlineJoins4KAndDolbyVision() {
    #expect(
        VersionHeadline.make(
            resolutionBadge: "4K",
            hdrBadge: "Dolby Vision",
            qualityBadge: "WEB-DL",
            fallback: "ignored.mkv"
        ) == "4K · Dolby Vision"
    )
    #expect(VersionHeadline.qualityRemainsChip(hdrBadge: "Dolby Vision"))
}

@Test func versionHeadlineJoins1080pAndWebDL() {
    #expect(
        VersionHeadline.make(
            resolutionBadge: "1080p",
            hdrBadge: nil,
            qualityBadge: "WEB-DL",
            fallback: "ignored.mkv"
        ) == "1080p · WEB-DL"
    )
    #expect(!VersionHeadline.qualityRemainsChip(hdrBadge: nil))
}

@Test func versionHeadlineKeepsQualityAlone() {
    #expect(
        VersionHeadline.make(
            resolutionBadge: nil,
            hdrBadge: nil,
            qualityBadge: "WEB-DL",
            fallback: "file.mkv"
        ) == "WEB-DL"
    )
}

@Test func versionHeadlineDoesNotRewriteAddonText() {
    let addon = "🌟 Torrentio | FR 🇫🇷 — 4K DV"
    #expect(VersionHeadline.make(resolutionBadge: nil, hdrBadge: nil, qualityBadge: nil, fallback: addon) == addon)
}
