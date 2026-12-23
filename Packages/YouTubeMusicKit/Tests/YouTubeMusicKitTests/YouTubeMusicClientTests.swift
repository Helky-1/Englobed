import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeMusicKit
import YouTubeKit

// MARK: - Tests du client InnerTube (HTTP mocké, sans réseau)

@Test func homePostsWEBREMIXContext() async throws {
    let http = MockHTTP([
        .json(jsonString(homeCarouselJSON)),
    ])
    let client = YouTubeMusicClient(http: http, clientVersion: "1.2.3")

    let shelves = try await client.home()

    #expect(shelves.count == 1)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    let request = requests[0]
    #expect(request.url?.absoluteString.hasPrefix("https://music.youtube.com/youtubei/v1/browse") == true)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Name") == "67")
    #expect(request.value(forHTTPHeaderField: "X-YouTube-Client-Version") == "1.2.3")
    #expect(request.value(forHTTPHeaderField: "Origin") == "https://music.youtube.com")

    // Corps : browseId FEmusic_home + contexte WEB_REMIX.
    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
    #expect(body["browseId"] as? String == "FEmusic_home")
    let clientContext = ((body["context"] as? [String: Any])?["client"] as? [String: Any])
    #expect(clientContext?["clientName"] as? String == "WEB_REMIX")
    #expect(clientContext?["clientVersion"] as? String == "1.2.3")
}

@Test func retriesOnceWithVisitorData() async throws {
    // Première réponse : visitor data nouveau + contenu. Le client memorise et
    // rejoue une fois avec l'en-tête X-Goog-Visitor-Id.
    let first = jsonString(#"{"responseContext": {"visitorData": "visitor-123"}, "contents": {}}"#)
    let http = MockHTTP([
        .json(first),
        .json(jsonString(homeCarouselJSON)),
        .json(jsonString(homeCarouselJSON)),
    ])
    let client = YouTubeMusicClient(http: http)

    let shelves = try await client.home()

    #expect(shelves.count == 1)
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    #expect(requests[0].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == nil)
    #expect(requests[1].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "visitor-123")

    // Le visitor data est memorisé pour l'appel suivant (pas de 3e requête).
    _ = try await client.home()
    let after = await http.recordedRequests()
    #expect(after.count == 3)
    #expect(after[2].value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "visitor-123")
}

@Test func searchPassesFilterParams() async throws {
    let http = MockHTTP([
        .json(jsonString(trackShelfJSON)),
    ])
    let client = YouTubeMusicClient(http: http)

    let page = try await client.search("daft punk", filter: .songs)

    #expect(page.songs.count == 1)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://music.youtube.com/youtubei/v1/search") == true)
    let body = try JSONSerialization.jsonObject(with: requests[0].httpBody!) as! [String: Any]
    #expect(body["query"] as? String == "daft punk")
    #expect(body["params"] as? String == MusicSearchFilter.songs.params)
}

@Test func watchQueueSendsRadioPlaylist() async throws {
    let http = MockHTTP([
        .json(jsonString(watchQueueJSON)),
    ])
    let client = YouTubeMusicClient(http: http)
    let videoID = YouTubeVideoID("dQw4w9WgXcQ")!

    let songs = try await client.watchQueue(videoID: videoID)

    #expect(songs.count == 2)
    let requests = await http.recordedRequests()
    let body = try JSONSerialization.jsonObject(with: requests[0].httpBody!) as! [String: Any]
    #expect(body["videoId"] as? String == "dQw4w9WgXcQ")
    #expect(body["playlistId"] as? String == "RDAMVMdQw4w9WgXcQ")
    #expect(body["isAudioOnly"] as? Bool == true)
    #expect(requests[0].url?.absoluteString.hasPrefix("https://music.youtube.com/youtubei/v1/next") == true)
}

@Test func mapsHTTPFailures() async {
    let http = MockHTTP([.json(Data(), status: 503)])
    let client = YouTubeMusicClient(http: http)

    do {
        _ = try await client.home()
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? MusicError == .httpStatus(503))
    }
}

@Test func mapsTransportFailures() async {
    let http = MockHTTP([.transport])
    let client = YouTubeMusicClient(http: http)

    do {
        _ = try await client.home()
        Issue.record("Expected resolution to fail")
    } catch {
        #expect(error as? MusicError == .transport)
    }
}

@Test func explorePageFailsWhenEveryRequestFails() async {
    let http = MockHTTP([.transport, .transport, .transport, .transport])
    let client = YouTubeMusicClient(http: http)

    do {
        _ = try await client.explorePage()
        Issue.record("Expected explore page to fail")
    } catch {
        #expect(error as? MusicError == .transport)
    }
    let requests = await http.recordedRequests()
    #expect(requests.count == 4)
}

@Test func explorePageKeepsContentAndReportsPartialFailure() async throws {
    let http = MockHTTP([
        .json(jsonString(homeCarouselJSON)),
        .transport,
        .json(jsonString(homeCarouselJSON)),
        .json(jsonString(homeCarouselJSON)),
    ])
    let client = YouTubeMusicClient(http: http)

    let page = try await client.explorePage()

    #expect(page.errors == [.transport])
    #expect(page.shelves.count + page.newReleases.count + page.charts.count >= 2)
    #expect(!page.isEmpty)
    let requests = await http.recordedRequests()
    #expect(requests.count == 4)
}

@Test func explorePageDistinguishesEmptySuccessFromFailure() async throws {
    let http = MockHTTP([
        .json(jsonString("{}")),
        .json(jsonString("{}")),
        .json(jsonString("{}")),
        .json(jsonString("{}")),
    ])
    let client = YouTubeMusicClient(http: http)

    let page = try await client.explorePage()

    #expect(page.errors.isEmpty)
    #expect(page.isEmpty)
}

@Test func fetchesLiveClientVersionFromShell() async {
    let html = #"<html><script>ytcfg.set({"INNERTUBE_CLIENT_VERSION":"1.20250721.01.00"});</script></html>"#
    let http = MockHTTP([.json(jsonString(html))])
    let version = await YouTubeMusicClient.fetchLiveClientVersion(http: http)
    #expect(version == "1.20250721.01.00")
}

@Test func liveClientVersionFallsBack() async {
    let http = MockHTTP([.json(jsonString("<html>no config here</html>"))])
    let version = await YouTubeMusicClient.fetchLiveClientVersion(http: http)
    #expect(version == YouTubeMusicClient.fallbackClientVersion)
}

@Test func configurationStoreCachesLiveVersion() async {
    let html = #"<script>{"INNERTUBE_CLIENT_VERSION":"1.20260101.01.00"}</script>"#
    let http = MockHTTP([.json(jsonString(html))])
    let store = YouTubeMusicConfigurationStore(http: http)

    let first = await store.clientVersion()
    let second = await store.clientVersion()

    #expect(first == "1.20260101.01.00")
    #expect(second == first)
    let requests = await http.recordedRequests()
    #expect(requests.count == 1)
}

@Test func configurationStoreRefreshesWhenTTLExpires() async {
    let firstHTML = #"<script>{"INNERTUBE_CLIENT_VERSION":"1.20260101.01.00"}</script>"#
    let secondHTML = #"<script>{"INNERTUBE_CLIENT_VERSION":"1.20260102.01.00"}</script>"#
    let http = MockHTTP([
        .json(jsonString(firstHTML)),
        .json(jsonString(secondHTML)),
    ])
    let store = YouTubeMusicConfigurationStore(http: http, timeToLive: 0)

    let first = await store.clientVersion()
    let second = await store.clientVersion()

    #expect(first == "1.20260101.01.00")
    #expect(second == "1.20260102.01.00")
    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
}

@Test func clientUsesConfigurationStoreVersion() async throws {
    let html = #"<script>{"INNERTUBE_CLIENT_VERSION":"1.20260101.01.00"}</script>"#
    let http = MockHTTP([
        .json(jsonString(html)),
        .json(jsonString(homeCarouselJSON)),
    ])
    let store = YouTubeMusicConfigurationStore(http: http)
    let client = YouTubeMusicClient(http: http, configurationStore: store)

    _ = try await client.home()

    let requests = await http.recordedRequests()
    #expect(requests.count == 2)
    #expect(requests[1].value(forHTTPHeaderField: "X-YouTube-Client-Version") == "1.20260101.01.00")
}

@Test func clientRejectsOversizedResponse() async {
    let http = MockHTTP([.json(jsonString(homeCarouselJSON))])
    let client = YouTubeMusicClient(http: http, maximumResponseBytes: 8)

    do {
        _ = try await client.home()
        Issue.record("Expected oversized response to fail")
    } catch {
        #expect(error as? MusicError == .invalidResponse)
    }
}
