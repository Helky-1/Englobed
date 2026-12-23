import Foundation
import Testing
@testable import YouTubeKit

private let captionURL = URL(string: "https://media.example/captions")!
private let captionTracks = [
    YouTubeCaptionTrack(id: "en", languageCode: "en", name: "English", url: captionURL),
    YouTubeCaptionTrack(id: "fr", languageCode: "fr", name: "French", kind: "asr", url: captionURL),
]

@Test func liveCaptionPreferenceDisablesAutomaticSelection() {
    #expect(YouTubeLiveCaptionPolicy.automaticTrackIndex(
        in: captionTracks,
        preferredLanguage: "fr",
        isEnabled: false
    ) == nil)
}

@Test func liveCaptionSelectionUsesLanguageThenSourceFallback() {
    #expect(YouTubeLiveCaptionPolicy.automaticTrackIndex(
        in: captionTracks,
        preferredLanguage: "fr-CA",
        isEnabled: true
    ) == 1)
    #expect(YouTubeLiveCaptionPolicy.automaticTrackIndex(
        in: captionTracks,
        preferredLanguage: "de",
        isEnabled: true
    ) == 0)
    #expect(YouTubeLiveCaptionPolicy.automaticTrackIndex(
        in: [],
        preferredLanguage: "fr",
        isEnabled: true
    ) == nil)
}
