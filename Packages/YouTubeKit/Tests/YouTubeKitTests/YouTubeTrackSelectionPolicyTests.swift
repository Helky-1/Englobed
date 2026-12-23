import Foundation
import Testing
@testable import YouTubeKit

@Test func stableTrackMatchSurvivesEngineIndexAndDisplayNameChanges() {
    let saved = YouTubePlaybackTrackPreference.audio(
        languageCode: "fr",
        name: "French",
        codec: "aac",
        channels: 2,
        isCommentary: false,
        isVisualImpaired: false
    )
    let moved = YouTubePlaybackTrackPreference.audio(
        languageCode: "FR",
        name: "Track 8 (aac)",
        codec: "aac",
        channels: 2,
        isCommentary: false,
        isVisualImpaired: false
    )
    let candidate = YouTubePlaybackTrackCandidate(engineID: 8, preference: moved)

    let match = YouTubeTrackSelectionPolicy.match(saved, in: [candidate])

    #expect(match?.engineID == 8)
    #expect(saved.id == moved.id)
}

@Test func missingStableIDUsesOnlyAnUnambiguousLanguageFallback() {
    let saved = YouTubePlaybackTrackPreference(
        id: "en.asr.translated.fr",
        languageCode: "fr",
        name: "French — English",
        kind: "asr",
        translationLanguageCode: "fr"
    )
    let fallback = YouTubePlaybackTrackPreference(
        id: "new-caption-id",
        languageCode: "fr",
        name: "French",
        kind: "asr",
        translationLanguageCode: "fr"
    )
    let candidate = YouTubePlaybackTrackCandidate(
        engineID: 42,
        preference: fallback
    )

    #expect(YouTubeTrackSelectionPolicy.match(saved, in: [candidate])?.engineID == 42)
}

@Test func ambiguousTrackFallbackIsRejected() {
    let saved = YouTubePlaybackTrackPreference.audio(
        languageCode: "en",
        name: "English",
        codec: "aac",
        channels: 2,
        isCommentary: false,
        isVisualImpaired: false
    )
    let first = YouTubePlaybackTrackCandidate(
        engineID: 1,
        preference: YouTubePlaybackTrackPreference(
            id: "other-1",
            languageCode: "en",
            name: "English one",
            codec: "aac",
            channels: 2
        )
    )
    let second = YouTubePlaybackTrackCandidate(
        engineID: 2,
        preference: YouTubePlaybackTrackPreference(
            id: "other-2",
            languageCode: "en",
            name: "English two",
            codec: "aac",
            channels: 2
        )
    )

    #expect(YouTubeTrackSelectionPolicy.match(saved, in: [first, second]) == nil)
}

@Test func trackPreferenceRejectsURLsAndInvalidBounds() {
    let signed = YouTubePlaybackTrackPreference(
        id: "https://media.example/signed",
        name: "Track"
    )
    let excessive = YouTubePlaybackTrackPreference(
        id: String(repeating: "a", count: 257),
        name: "Track"
    )
    let invalidChannels = YouTubePlaybackTrackPreference(
        id: "audio.en.aac.2.0.0",
        channels: 65
    )

    #expect(!signed.isValid)
    #expect(!excessive.isValid)
    #expect(!invalidChannels.isValid)
}

@Test func captionPreferenceDerivesAStableIDWithoutPersistingRawTrackIDOrURL() throws {
    let rawID = "private-raw-caption-id"
    let track = YouTubeCaptionTrack(
        id: rawID,
        languageCode: "fr",
        name: "French",
        kind: "asr",
        translationLanguageCode: "en",
        url: try #require(URL(string: "https://media.example/signed-caption"))
    )

    let preference = YouTubePlaybackTrackPreference.caption(track)
    let data = try JSONEncoder().encode(preference)
    let json = try #require(String(data: data, encoding: .utf8))

    #expect(preference.id == "caption.fr.asr.en")
    #expect(!json.contains(rawID))
    #expect(!json.contains("signed-caption"))
    #expect(!json.contains("https://"))
}

@Test func trackPreferenceCodingContainsNoEngineIndexOrURL() throws {
    let preference = YouTubePlaybackTrackPreference(
        id: "en.asr",
        languageCode: "en",
        name: "English",
        kind: "asr"
    )
    let data = try JSONEncoder().encode(preference)
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let json = try #require(String(data: data, encoding: .utf8))

    #expect(Set(object.keys) == Set([
        "id", "languageCode", "name", "kind", "isCommentary", "isVisualImpaired",
    ]))
    #expect(!json.contains("engineID"))
    #expect(!json.contains("http://"))
    #expect(!json.contains("https://"))
    #expect(try JSONDecoder().decode(YouTubePlaybackTrackPreference.self, from: data) == preference)
}
