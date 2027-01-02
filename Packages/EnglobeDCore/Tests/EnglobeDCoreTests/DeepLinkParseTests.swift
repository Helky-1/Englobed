import Foundation
import Testing
@testable import EnglobeDCore

@Test func parsesItemAndPlay() {
    #expect(
        DeepLinkParse.parse("englobed://item/tt123")
            == .ok(.content(DeepLinkContent(id: "tt123", shouldPlay: false)))
    )
    #expect(
        DeepLinkParse.parse("englobed://play/tt:1:2")
            == .ok(.content(DeepLinkContent(id: "tt:1:2", shouldPlay: true)))
    )
    if case .ok(let target) = DeepLinkParse.parse("englobed://play/abc") {
        #expect(target.shouldPlay)
        #expect(target.id == "abc")
        #expect(target.type == nil)
        #expect(target.seriesID == nil)
    } else {
        Issue.record("expected ok play")
    }
}

@Test func parsesTypedItemAndPlay() {
    #expect(
        DeepLinkParse.parse("englobed://item/tt123?type=movie")
            == .ok(.content(DeepLinkContent(id: "tt123", type: "movie", shouldPlay: false)))
    )
    #expect(
        DeepLinkParse.parse("englobed://play/tt123?type=series")
            == .ok(.content(DeepLinkContent(id: "tt123", type: "series", shouldPlay: true)))
    )
    if case .ok(let target) = DeepLinkParse.parse("englobed://play/tt123?type=series") {
        #expect(target.shouldPlay)
        #expect(target.type == "series")
    } else {
        Issue.record("expected ok typed play")
    }
}

@Test func parsesEpisodeAndIDsContainingColons() {
    #expect(
        DeepLinkParse.parse("englobed://item/tt123:1:2?type=episode")
            == .ok(.content(DeepLinkContent(id: "tt123:1:2", type: "episode", shouldPlay: false)))
    )
    #expect(
        DeepLinkParse.parse("englobed://item/kitsu:123?type=movie")
            == .ok(.content(DeepLinkContent(id: "kitsu:123", type: "movie", shouldPlay: false)))
    )
}

@Test func parsesSeriesParameter() {
    #expect(
        DeepLinkParse.parse("englobed://play/tt123:1:2?type=episode&series=tt123")
            == .ok(.content(DeepLinkContent(
                id: "tt123:1:2", type: "episode", seriesID: "tt123", shouldPlay: true
            )))
    )
    #expect(
        DeepLinkParse.parse("englobed://item/kitsu:123:5?type=episode&series=kitsu:123")
            == .ok(.content(DeepLinkContent(
                id: "kitsu:123:5", type: "episode", seriesID: "kitsu:123", shouldPlay: false
            )))
    )
    // Paramètre vide ou absent : seriesID nil, anciens liens inchangés.
    if case .ok(let target) = DeepLinkParse.parse("englobed://item/tt123:1:2?type=episode&series=") {
        #expect(target.seriesID == nil)
    } else {
        Issue.record("expected ok episode link")
    }
    if case .ok(let target) = DeepLinkParse.parse("englobed://item/tt123?type=movie") {
        #expect(target.seriesID == nil)
    } else {
        Issue.record("expected ok movie link")
    }
}

@Test func rejectsInvalidAndMissing() {
    #expect(DeepLinkParse.parse("https://example.com/item/1") == .invalid)
    #expect(DeepLinkParse.parse("englobed://other/tt") == .invalid)
    #expect(DeepLinkParse.parse("englobed://item/") == .missingContent)
    #expect(DeepLinkParse.parse("englobed://play") == .missingContent)
    #expect(DeepLinkParse.parse("englobed://youtube") == .missingContent)
    #expect(DeepLinkParse.parse("not a url") == .invalid)
}

@Test func parsesYouTubeIDAndEncodedURL() throws {
    let id = "dQw4w9WgXcQ"
    #expect(DeepLinkParse.parse("englobed://youtube/\(id)") == .ok(.youtube(value: id)))
    #expect(DeepLinkParse.parse("englobed://youtube?id=\(id)") == .ok(.youtube(value: id)))

    let videoURL = "https://youtu.be/\(id)?t=42"
    var components = try #require(URLComponents(string: "englobed://youtube"))
    components.queryItems = [URLQueryItem(name: "url", value: videoURL)]
    let link = try #require(components.url?.absoluteString)
    #expect(DeepLinkParse.parse(link) == .ok(.youtube(value: videoURL)))
}
