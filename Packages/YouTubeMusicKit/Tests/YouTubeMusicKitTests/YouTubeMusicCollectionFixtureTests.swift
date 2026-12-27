import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeMusicKit

@Test func realEditorialPlaylistLoadsTracksWithoutFollowingRelatedContinuation() async throws {
    let http = MockHTTP([
        .json(try collectionFixtureData("playlist-editorial")),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let page = try await client.collection(
        browseID: "VLRDCLAK5uy_m0wlRoNn5iCTTgBedfoOQ19Jq9P3XTLIA",
        params: "ggMEgAKPAw%3D%3D"
    )

    #expect(page.title == "Feel-Good Pop & Rock")
    #expect(page.author == nil)
    #expect(page.detailsText == "81\u{00a0}titres • 5\u{00a0}heures et 11 minutes")
    #expect(page.songs.count == 81)
    #expect(page.songs.first?.title == "Shape of You")
    #expect(page.songs.last?.title == "I Know You (avec Bastille)")

    let first = try collectionFixture("playlist-editorial")
    let relatedToken = fixtureValue(at: [
        "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
        "sectionListRenderer", "continuations", "0", "nextContinuationData", "continuation",
    ], in: first)
    #expect(relatedToken is String)

    let requests = await http.recordedRequests()
    try #require(requests.count == 1)
}

@Test func realAlbumLoadsTracksFromSecondaryContents() async throws {
    let http = MockHTTP([
        .json(try collectionFixtureData("album")),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let page = try await client.collection(browseID: "MPREb_K8qWMWVqXGi")

    #expect(page.title == "Random Access Memories")
    #expect(page.author == "Daft Punk")
    #expect(page.authorBrowseID == "UCRr1xG_2WIDs18a6cIiCxeA")
    #expect(page.detailsText == "13\u{00a0}titres • 1\u{00a0}heure et 14 minutes")
    #expect(page.songs.count == 13)
    #expect(page.songs.first?.title == "Give Life Back to Music")
    #expect(page.songs.last?.title == "Contact")
    let requests = await http.recordedRequests()
    try #require(requests.count == 1)
}

@Test func realLongPlaylistLoadsEveryTrackAndPreservesListIdentity() async throws {
    let http = MockHTTP([
        .json(try collectionFixtureData("playlist-long-page-1")),
        .json(try collectionFixtureData("playlist-long-page-2")),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let page = try await client.collection(browseID: "VLPLiwrOeBh8jHwy5UFIjS3K_TnEQRs--xHW")

    #expect(page.songs.count == 171)
    try #require(page.shelves.count == 1)
    #expect(page.shelves[0].songs.count == 171)
    #expect(page.playbackTracks.count == 171)
    #expect(page.songs.first?.title == "What A Girl Wants (Official Video)")
    #expect(page.songs.last?.title == "Dear Maria, Count Me In")
    #expect(Set(page.songs.map(\.videoID)).count == 165)
    #expect(Set(page.songs.map(\.id)).count == 171)

    let first = try collectionFixture("playlist-long-page-1")
    let expectedToken = try #require(fixtureValue(at: [
        "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
        "sectionListRenderer", "contents", "0", "musicPlaylistShelfRenderer",
        "contents", "100", "continuationItemRenderer", "continuationEndpoint",
        "continuationCommand", "token",
    ], in: first) as? String)
    let requests = await http.recordedRequests()
    try #require(requests.count == 2)
    let bodyData = try #require(requests[1].httpBody)
    let bodyObject = try JSONSerialization.jsonObject(with: bodyData)
    let body = try #require(bodyObject as? [String: Any])
    #expect(body["continuation"] as? String == expectedToken)
    #expect(body["browseId"] == nil)
}

@Test func artistBrowseDoesNotAutoPaginate() async throws {
    var answer = try collectionFixture("album")
    var contents = try #require(answer["contents"] as? [String: Any])
    var twoColumn = try #require(contents["twoColumnBrowseResultsRenderer"] as? [String: Any])
    var secondary = try #require(twoColumn["secondaryContents"] as? [String: Any])
    var sectionList = try #require(secondary["sectionListRenderer"] as? [String: Any])
    var shelfContents = try #require(sectionList["contents"] as? [[String: Any]])
    var shelf = try #require(shelfContents.first)
    var renderer = try #require(shelf["musicShelfRenderer"] as? [String: Any])
    renderer["nextContinuationData"] = ["continuation": "artist-token"]
    shelf["musicShelfRenderer"] = renderer
    shelfContents[0] = shelf
    sectionList["contents"] = shelfContents
    secondary["sectionListRenderer"] = sectionList
    twoColumn["secondaryContents"] = secondary
    contents["twoColumnBrowseResultsRenderer"] = twoColumn
    answer["contents"] = contents
    let http = MockHTTP([
        .json(try JSONSerialization.data(withJSONObject: answer)),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let page = try await client.collection(browseID: "UC123artist")

    #expect(page.songs.count == 13)
    let requests = await http.recordedRequests()
    try #require(requests.count == 1)
}

@Test func repeatedContinuationTokenStopsPagination() async throws {
    let first = try collectionFixture("playlist-long-page-1")
    let expectedToken = try #require(fixtureValue(at: [
        "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
        "sectionListRenderer", "contents", "0", "musicPlaylistShelfRenderer",
        "contents", "100", "continuationItemRenderer", "continuationEndpoint",
        "continuationCommand", "token",
    ], in: first) as? String)
    var second = try collectionFixture("playlist-long-page-2")
    var actions = try #require(second["onResponseReceivedActions"] as? [[String: Any]])
    var action = try #require(actions.first)
    var append = try #require(action["appendContinuationItemsAction"] as? [String: Any])
    var items = try #require(append["continuationItems"] as? [[String: Any]])
    items.append([
        "continuationItemRenderer": [
            "continuationEndpoint": [
                "continuationCommand": ["token": expectedToken],
            ],
        ],
    ])
    append["continuationItems"] = items
    action["appendContinuationItemsAction"] = append
    actions[0] = action
    second["onResponseReceivedActions"] = actions
    let http = MockHTTP([
        .json(try collectionFixtureData("playlist-long-page-1")),
        .json(try JSONSerialization.data(withJSONObject: second)),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let page = try await client.collection(browseID: "VLPLiwrOeBh8jHwy5UFIjS3K_TnEQRs--xHW")

    #expect(page.songs.count == 171)
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
}

@Test func realMixQueueFixtureLoadsFiftyTracks() async throws {
    let http = MockHTTP([
        .json(try collectionFixtureData("mix")),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let songs = try await client.watchQueue(
        playlistID: "RDAMPLRDCLAK5uy_m0wlRoNn5iCTTgBedfoOQ19Jq9P3XTLIA",
        params: "wAEB"
    )

    #expect(songs.count == 50)
    let requests = await http.recordedRequests()
    try #require(requests.count == 1)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://music.youtube.com/youtubei/v1/next") == true)
}

@Test func realMixOpensAsACollectionThroughWatchQueue() async throws {
    let http = MockHTTP([
        .json(try collectionFixtureData("mix")),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")
    let mix = MusicCollection(
        browseID: "RDAMPLRDCLAK5uy_m0wlRoNn5iCTTgBedfoOQ19Jq9P3XTLIA",
        title: "Feel-Good Pop & Rock",
        subtitle: "Mix",
        kind: .station,
        params: "wAEB"
    )

    let page = try await client.collection(mix)

    #expect(page.title == "Feel-Good Pop & Rock")
    #expect(page.subtitle == "Mix")
    #expect(page.playbackTracks.count == 50)
    let requests = await http.recordedRequests()
    try #require(requests.count == 1)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://music.youtube.com/youtubei/v1/next") == true)
    let bodyData = try #require(requests[0].httpBody)
    let bodyObject = try JSONSerialization.jsonObject(with: bodyData)
    let body = try #require(bodyObject as? [String: Any])
    #expect(body["playlistId"] as? String == mix.browseID)
    #expect(body["params"] as? String == "wAEB")
    #expect(body["browseId"] == nil)
}

private func collectionFixtureData(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(
        forResource: name,
        withExtension: "json",
        subdirectory: "Fixtures"
    ))
    return try Data(contentsOf: url)
}

private func collectionFixture(_ name: String) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: collectionFixtureData(name))
    return try #require(object as? [String: Any])
}

private func fixtureValue(at path: [String], in object: Any) -> Any? {
    var current = object
    for component in path {
        if let index = Int(component), let array = current as? [Any], array.indices.contains(index) {
            current = array[index]
        } else if let dictionary = current as? [String: Any], let next = dictionary[component] {
            current = next
        } else {
            return nil
        }
    }
    return current
}
