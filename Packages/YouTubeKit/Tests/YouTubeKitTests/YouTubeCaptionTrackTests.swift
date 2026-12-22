import Foundation
import Testing
@testable import YouTubeKit

@Test func parsesCaptionTracksInSourceOrder() {
    let answer: [String: Any] = [
        "captions": [
            "playerCaptionsTracklistRenderer": [
                "captionTracks": [
                    [
                        "id": "en",
                        "languageCode": "en",
                        "name": ["simpleText": "English"],
                        "baseUrl": "https://media.example/captions/en?v=abc",
                    ],
                    [
                        "id": "fr.asr",
                        "languageCode": "fr",
                        "name": [
                            "runs": [
                                ["text": "French "],
                                ["text": "(auto)"],
                            ],
                        ],
                        "kind": "asr",
                        "baseUrl": "https://media.example/captions/fr?v=abc",
                    ],
                ],
            ],
        ],
    ]

    let tracks = YouTubeCaptionParser.tracks(from: answer)

    #expect(tracks.count == 2)
    #expect(tracks[0].id == "en")
    #expect(tracks[0].languageCode == "en")
    #expect(tracks[0].name == "English")
    #expect(tracks[0].url.absoluteString == "https://media.example/captions/en?v=abc")
    #expect(!tracks[0].isAutomatic)
    #expect(tracks[1].id == "fr.asr")
    #expect(tracks[1].name == "French (auto)")
    #expect(tracks[1].kind == "asr")
    #expect(tracks[1].isAutomatic)
}

@Test func captionParserRejectsMalformedTracks() {
    let answer: [String: Any] = [
        "captions": [
            "playerCaptionsTracklistRenderer": [
                "captionTracks": [
                    ["languageCode": "en", "name": ["simpleText": "Missing URL"]],
                    ["baseUrl": "https://media.example/missing-language"],
                    ["languageCode": "fr", "baseUrl": "ftp://media.example/invalid-scheme"],
                    ["languageCode": "de", "baseUrl": "https://media.example/captions/de"],
                ],
            ],
        ],
    ]

    let tracks = YouTubeCaptionParser.tracks(from: answer)

    #expect(tracks.count == 1)
    #expect(tracks[0].id == "de")
    #expect(tracks[0].languageCode == "de")
    #expect(tracks[0].name == "de")
    #expect(tracks[0].kind == nil)
}

@Test func captionParserReturnsEmptyWhenMetadataIsMissing() {
    #expect(YouTubeCaptionParser.tracks(from: [:]).isEmpty)
    #expect(YouTubeCaptionParser.tracks(from: ["captions": [:]]).isEmpty)
}

@Test func captionWebVTTURLAppendsFormatAndPreservesQuery() {
    let track = YouTubeCaptionTrack(
        id: "en",
        languageCode: "en",
        name: "English",
        url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&lang=en")!
    )

    #expect(track.webVTTURL?.absoluteString == "https://www.youtube.com/api/timedtext?v=abc&lang=en&fmt=vtt")
}

@Test func captionWebVTTURLReplacesExistingFormat() {
    let track = YouTubeCaptionTrack(
        id: "fr",
        languageCode: "fr",
        name: "French",
        url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&fmt=srv3&lang=fr")!
    )

    #expect(track.webVTTURL?.absoluteString == "https://www.youtube.com/api/timedtext?v=abc&lang=fr&fmt=vtt")
}

@Test func captionWebVTTURLPreservesPercentEncodedParameters() {
    let track = YouTubeCaptionTrack(
        id: "fr",
        languageCode: "fr",
        name: "French",
        url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&fmt=srv3&name=French%20%28auto%29")!
    )

    #expect(track.webVTTURL?.absoluteString == "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&name=French%20%28auto%29&fmt=vtt")
}

@Test func captionParserAddsStableTranslationVariants() {
    let answer: [String: Any] = [
        "captions": [
            "playerCaptionsTracklistRenderer": [
                "captionTracks": [
                    [
                        "id": "en.asr",
                        "languageCode": "en",
                        "name": ["simpleText": "English (auto)"],
                        "kind": "asr",
                        "baseUrl": "https://media.example/captions/en?v=abc",
                    ],
                ],
                "translationLanguages": [
                    ["languageCode": "fr", "languageName": "French"],
                    ["languageCode": "pt-BR", "languageName": "Portuguese (Brazil)"],
                    ["languageCode": "fr", "languageName": "Duplicate"],
                    ["languageCode": "en", "languageName": "English"],
                    ["languageCode": "fr&fmt=srv3", "languageName": "Invalid"],
                ],
            ],
        ],
    ]

    let tracks = YouTubeCaptionParser.tracks(from: answer)

    #expect(tracks.count == 3)
    #expect(!tracks[0].isTranslation)
    #expect(tracks[1].id == "en.asr.translated.fr")
    #expect(tracks[1].languageCode == "fr")
    #expect(tracks[1].name == "French — English (auto)")
    #expect(tracks[1].translationLanguageCode == "fr")
    #expect(tracks[1].isTranslation)
    #expect(tracks[1].isAutomatic)
    #expect(tracks[2].id == "en.asr.translated.pt-BR")
    #expect(tracks[2].name == "Portuguese (Brazil) — English (auto)")
}

@Test func translatedCaptionWebVTTURLReplacesLanguageAndPreservesSignature() {
    let track = YouTubeCaptionTrack(
        id: "en.translated.pt-BR",
        languageCode: "pt-BR",
        name: "Portuguese — English",
        translationLanguageCode: "pt-BR",
        url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&tlang=en&fmt=srv3&name=English%20%28auto%29")!
    )

    #expect(track.webVTTURL?.absoluteString == "https://www.youtube.com/api/timedtext?v=abc&signature=a%2Bb%2F%3D&name=English%20%28auto%29&fmt=vtt&tlang=pt-BR")
}

@Test func translatedCaptionWebVTTURLRejectsInvalidLanguageCode() {
    let track = YouTubeCaptionTrack(
        id: "en.translated.invalid",
        languageCode: "invalid",
        name: "Invalid",
        translationLanguageCode: "fr&fmt=srv3",
        url: URL(string: "https://www.youtube.com/api/timedtext?v=abc&lang=en")!
    )

    #expect(track.webVTTURL == nil)
}
