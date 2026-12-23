import Foundation
import Testing
import YouTubeKit
@testable import YouTubeMusicKit

@Test func playbackPreferencesDefaultsPreservePreviousBehavior() throws {
    let preferences = YouTubeLocalPlaybackPreferences()

    #expect(preferences.playbackRate == 1)
    #expect(preferences.audioTrack == nil)
    #expect(preferences.subtitleTrack == nil)
    #expect(!preferences.hasExplicitSubtitlePreference)
    #expect(!preferences.subtitlesEnabled)
    #expect(preferences.dvrWindowSeconds == nil)
    try preferences.validate()
}

@Test func playbackPreferencesValidateRatesDVRAndSubtitleState() throws {
    var invalidRate = YouTubeLocalPlaybackPreferences(playbackRate: 3)
    var invalidDVR = YouTubeLocalPlaybackPreferences(dvrWindowSeconds: 60)
    var implicitSubtitle = YouTubeLocalPlaybackPreferences(subtitlesEnabled: true)
    var disabledWithTrack = YouTubeLocalPlaybackPreferences(
        subtitleTrack: YouTubePlaybackTrackPreference(id: "en", languageCode: "en"),
        hasExplicitSubtitlePreference: true,
        subtitlesEnabled: false
    )

    #expect(throws: YouTubeLocalDataError.invalidSettings) { try invalidRate.validate() }
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try invalidDVR.validate() }
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try implicitSubtitle.validate() }
    #expect(throws: YouTubeLocalDataError.invalidSettings) { try disabledWithTrack.validate() }

    invalidRate.playbackRate = 2
    invalidDVR.dvrWindowSeconds = 300
    implicitSubtitle.hasExplicitSubtitlePreference = true
    implicitSubtitle.subtitleTrack = YouTubePlaybackTrackPreference(id: "en", languageCode: "en")
    disabledWithTrack.subtitlesEnabled = true
    try invalidRate.validate()
    try invalidDVR.validate()
    try implicitSubtitle.validate()
    try disabledWithTrack.validate()
}

@Test func playbackPreferencesRoundTripUsesOnlyAllowlistedFields() throws {
    let preferences = YouTubeLocalPlaybackPreferences(
        playbackRate: 1.5,
        audioTrack: YouTubePlaybackTrackPreference(
            id: "audio.fr.aac.2.0.0",
            languageCode: "fr",
            name: "French",
            codec: "aac",
            channels: 2
        ),
        subtitleTrack: YouTubePlaybackTrackPreference(
            id: "fr.asr",
            languageCode: "fr",
            name: "French",
            kind: "asr"
        ),
        hasExplicitSubtitlePreference: true,
        subtitlesEnabled: true,
        dvrWindowSeconds: 300
    )
    let data = try JSONEncoder().encode(preferences)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let json = try #require(String(data: data, encoding: .utf8))

    #expect(Set(object.keys) == Set([
        "playbackRate", "audioTrack", "subtitleTrack", "hasExplicitSubtitlePreference",
        "subtitlesEnabled", "dvrWindowSeconds",
    ]))
    #expect(!json.contains("engineID"))
    #expect(!json.contains("URL"))
    #expect(!json.contains("http"))
    #expect(try JSONDecoder().decode(YouTubeLocalPlaybackPreferences.self, from: data) == preferences)
}
