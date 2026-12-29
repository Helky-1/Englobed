import Foundation
import Testing
@testable import StremioKit

private struct StreamCase {
    let name: String
    let badges: [String]
    let audio: [String]
    let channels: String?
    let languages: [String]
    let group: String?
    let size: Int64?
    let cached: Bool
}

private let streamCases = [
    StreamCase(
        name: "Dune.Part.Two.2024.2160p.BluRay.REMUX.DV.HEVC.TrueHD.Atmos.7.1.VFF-FRATERNiTY.mkv",
        badges: ["4K", "Dolby Vision", "REMUX", "HEVC"],
        audio: ["Atmos", "TrueHD"], channels: "7.1", languages: ["VFF"],
        group: "FRATERNiTY", size: nil, cached: false
    ),
    StreamCase(
        name: "Oppenheimer.2023.2160p.UHD.BluRay.Dolby.Vision.HDR10+.AV1.DTS-HD.MA.5.1.MULTi-EVO.mkv",
        badges: ["4K", "Dolby Vision", "BluRay", "AV1"],
        audio: ["DTS-HD"], channels: "5.1", languages: ["MULTi"],
        group: "EVO", size: nil, cached: false
    ),
    StreamCase(
        name: "The.Batch.1080p.WEB-DL.HDR10+.HEVC.DD+.5.1.VFQ-NTb.mkv",
        badges: ["1080p", "HDR10+", "WEB-DL", "HEVC"],
        audio: ["DD+"], channels: "5.1", languages: ["VFQ"],
        group: "NTb", size: nil, cached: false
    ),
    StreamCase(
        name: "Severance.S02E01.1080p.WEB-DL.AVC.5.1.VOSTFR-GECKOS.mkv",
        badges: ["1080p", "WEB-DL", "AVC"],
        audio: [], channels: "5.1", languages: ["VOSTFR"],
        group: "GECKOS", size: nil, cached: false
    ),
    StreamCase(
        name: "Past.Lives.2023.720p.WEBRip.x264.VF-RARBG.mkv",
        badges: ["720p", "WEBRip", "AVC"],
        audio: [], channels: nil, languages: ["VF"],
        group: "RARBG", size: nil, cached: false
    ),
    StreamCase(
        name: "Nosferatu.2024.2160p.WEB-DL.DV.AV1.Atmos.DD+.7.1.VFF-FLUX.mkv",
        badges: ["4K", "Dolby Vision", "WEB-DL", "AV1"],
        audio: ["Atmos", "DD+"], channels: "7.1", languages: ["VFF"],
        group: "FLUX", size: nil, cached: false
    ),
    StreamCase(
        name: "Equalizer.3.1080p.BluRay.x264.DTS-HD.5.1.VF-YTS.mkv",
        badges: ["1080p", "BluRay", "AVC"],
        audio: ["DTS-HD"], channels: "5.1", languages: ["VF"],
        group: "YTS", size: nil, cached: false
    ),
    StreamCase(
        name: "Film.sans.metadata.2024.mkv",
        badges: [], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "DV",
        badges: [], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "DV.2160p.WEB-DL.HEVC.mkv",
        badges: ["4K", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "Movie.DV.2160p.WEB-DL.HEVC.mkv",
        badges: ["4K", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "Movie.2160p.DV.HEVC.mkv",
        badges: ["4K", "Dolby Vision", "HEVC"], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "Spider-Man.2160p.WEB-DL.HEVC-GROUP.mkv",
        badges: ["4K", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: nil, cached: false
    ),
    StreamCase(
        name: "Spider-Man.mkv",
        badges: [], audio: [], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "Movie.1080p.WEB-DL.HEVC.15.5GB-GROUP.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: 15_500_000_000, cached: false
    ),
    StreamCase(
        name: "Movie.1080p.WEB-DL.HEVC.8,5Go-GROUP.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: 9_126_805_504, cached: false
    ),
    StreamCase(
        name: "Movie.1080p.WEB-DL.HEVC.7.1.4.Atmos.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: ["Atmos"], channels: nil, languages: [],
        group: nil, size: nil, cached: false
    ),
    StreamCase(
        name: "Movie.1080p.WEB-DL.HEVC.Cached-GROUP.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: nil, cached: true
    ),
    StreamCase(
        name: "Movie.1080p.WEB-DL.HEVC-GROUP.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: nil, cached: false
    ),
    StreamCase(
        name: "[GROUP] Movie.1080p.WEB-DL.HEVC.mkv",
        badges: ["1080p", "WEB-DL", "HEVC"], audio: [], channels: nil, languages: [],
        group: "GROUP", size: nil, cached: false
    ),
]

@Test func parsesTwentyVariedReleaseNames() {
    #expect(streamCases.count == 20)
    for testCase in streamCases {
        let meta = StreamTriage.parse(testCase.name)
        #expect(meta.badges == testCase.badges, "Badges: \(testCase.name)")
        #expect(meta.audioBadges == testCase.audio, "Audio: \(testCase.name)")
        #expect(meta.channels.badge == testCase.channels, "Canaux: \(testCase.name)")
        #expect(meta.languageBadges == testCase.languages, "Langues: \(testCase.name)")
        #expect(meta.releaseGroup == testCase.group, "Groupe: \(testCase.name)")
        #expect(meta.fileSize == testCase.size, "Taille: \(testCase.name)")
        #expect(meta.isCached == testCase.cached, "Cache: \(testCase.name)")
    }
}

@Test func badgeOrderIsCanonical() {
    let meta = StreamTriage.parse(
        "Movie.2160p.BluRay.REMUX.DV.HEVC.DD+.DTS-HD.TrueHD.Atmos.5.1.VOSTFR.MULTi.VF.VFQ.VFF-GROUP.mkv"
    )
    #expect(meta.badges == ["4K", "Dolby Vision", "REMUX", "HEVC"])
    #expect(meta.audioBadges == ["Atmos", "TrueHD", "DTS-HD", "DD+"])
    #expect(meta.languageBadges == ["VFF", "VFQ", "VF", "MULTi", "VOSTFR"])
}

@Test func metaReadsEveryFieldAndPrefersVideoSize() {
    let stream = StremioStream(
        url: "https://example.invalid/movie.mkv",
        title: "TrueHD Atmos 7.1 VFF 12 GB",
        name: "MULTi",
        description: "Cached",
        behaviorHints: StreamBehaviorHints(
            filename: "Movie.2160p.WEB-DL.DV.HEVC-GROUP.mkv",
            videoSize: 42
        )
    )
    let option = StreamOption(addonID: "addon", addonName: "Real-Debrid", stream: stream)
    let meta = StreamTriage.meta(for: option)
    #expect(meta.resolution == .p2160)
    #expect(meta.hdr == .dolbyVision)
    #expect(meta.audio == Set([StreamAudio.atmos, .trueHD]))
    #expect(meta.channels == .p71)
    #expect(meta.languages == Set([StreamLanguage.vff, .multi]))
    #expect(meta.fileSize == 42)
    #expect(meta.releaseGroup == "GROUP")
    #expect(meta.isCached)
    #expect(StreamTriage.haystack(for: option).contains("TrueHD Atmos"))
    #expect(StreamTriage.haystack(for: option).contains("Movie.2160p"))
}

@Test func cacheRequiresAnExplicitPositiveIndication() {
    #expect(StreamTriage.parse("Movie.1080p.Cached-GROUP.mkv").isCached)
    #expect(!StreamTriage.parse("Movie.1080p.Not.Cached-GROUP.mkv").isCached)
    #expect(!StreamTriage.parse("Movie.1080p-GROUP.mkv").isCached)
}

@Test func behaviorHintsVideoSizeRoundTripsAndIgnoresInvalidValues() throws {
    let valid = Data(#"{"filename":"movie.mkv","videoSize":123456789}"#.utf8)
    let hints = try JSONDecoder().decode(StreamBehaviorHints.self, from: valid)
    #expect(hints.videoSize == 123_456_789)
    let encoded = try JSONEncoder().encode(hints)
    #expect(try JSONDecoder().decode(StreamBehaviorHints.self, from: encoded) == hints)

    let invalid = Data(#"{"filename":"movie.mkv","videoSize":"large"}"#.utf8)
    let invalidHints = try JSONDecoder().decode(StreamBehaviorHints.self, from: invalid)
    #expect(invalidHints.videoSize == nil)
    #expect(invalidHints.filename == "movie.mkv")
}

@Test func triageKeepsPlayableSourcesBeforeTorrent() {
    let playable = StreamOption(
        addonID: "a",
        addonName: "A",
        stream: StremioStream(
            url: "https://example.invalid/movie.mkv",
            name: "Movie.1080p.WEB-DL.HEVC-GROUP.mkv"
        )
    )
    let torrent = StreamOption(
        addonID: "b",
        addonName: "B",
        stream: StremioStream(
            name: "Movie.2160p.REMUX.HEVC-GROUP.mkv",
            infoHash: "abcdef"
        )
    )
    #expect(StreamTriage.compare(playable, torrent))
    #expect(!StreamTriage.compare(torrent, playable))
}
