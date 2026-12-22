import Foundation
import Testing
@testable import StremioKit

@Test func stremioAnimeMetadataSurvivesJSONRoundTrip() throws {
    let json = """
    {
        "id": "anilist:123",
        "type": "series",
        "name": "Example",
        "genres": ["Animation"],
        "tags": ["anime"],
        "country": "JP",
        "language": "ja"
    }
    """
    let data = Data(json.utf8)
    let meta = try JSONDecoder().decode(StremioMeta.self, from: data)
    #expect(meta.tags == ["anime"])
    #expect(meta.country == "JP")
    #expect(meta.language == "ja")

    let encoded = try JSONEncoder().encode(meta)
    let decoded = try JSONDecoder().decode(StremioMeta.self, from: encoded)
    #expect(decoded == meta)
}

@Test func stremioAnimeMetadataAcceptsAddonVariants() throws {
    let json = """
    {
        "id": "kitsu:abc",
        "type": "series",
        "name": "Example",
        "tags": "anime",
        "country": ["JP"],
        "language": ["ja"]
    }
    """
    let meta = try JSONDecoder().decode(StremioMeta.self, from: Data(json.utf8))
    #expect(meta.tags == ["anime"])
    #expect(meta.country == "JP")
    #expect(meta.language == "ja")
}

@Test func tmdbOriginalLanguageSurvivesJSONRoundTrip() throws {
    let original = TMDBDisplay(title: "Example", originalLanguage: "ja")
    let encoded = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(TMDBDisplay.self, from: encoded)
    #expect(decoded == original)
    #expect(decoded.originalLanguage == "ja")
}
