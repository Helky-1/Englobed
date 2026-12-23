import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import YouTubeKit

private actor MockConfigurationHTTP: YouTubeHTTPPerforming {
    enum Step {
        case data(Data, status: Int)
        case transport
    }

    private var steps: [Step]
    private var requests: [URLRequest] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        guard let url = request.url, !steps.isEmpty else { throw URLError(.badServerResponse) }
        switch steps.removeFirst() {
        case .transport:
            throw URLError(.notConnectedToInternet)
        case .data(let data, let status):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: nil
            ) else { throw URLError(.badServerResponse) }
            return (data, response)
        }
    }

    func recordedRequests() -> [URLRequest] {
        requests
    }
}

private func configuration(version: Int, clients: [YouTubeClientProfile]? = nil) -> YouTubePlaybackConfiguration {
    let client = YouTubeClientProfile(
        name: "TEST",
        id: "1",
        version: "1.0",
        userAgent: "TestAgent/1.0",
        prefersHLS: false
    )
    return YouTubePlaybackConfiguration(version: version, clients: clients ?? [client])
}

private func remoteURL() throws -> URL {
    try #require(URL(string: "https://config.example/youtube.json"))
}

private func temporaryCacheURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("configuration.json")
}

@Test func remoteConfigurationIsCachedAndFreshRefreshDoesNotRefetch() async throws {
    let remote = configuration(version: 2)
    let http = MockConfigurationHTTP([.data(try JSONEncoder().encode(remote), status: 200)])
    let cacheURL = temporaryCacheURL()
    defer { try? FileManager.default.removeItem(at: cacheURL.deletingLastPathComponent()) }
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: try remoteURL(),
        cacheURL: cacheURL,
        refreshInterval: 3600
    )

    let refreshed = await store.refresh()
    let fresh = await store.refreshIfNeeded()

    #expect(refreshed.source == .remote)
    #expect(refreshed.configuration == remote)
    #expect(refreshed.lastError == nil)
    #expect(fresh.configuration == remote)
    #expect(await http.recordedRequests().count == 1)

    let restoredStore = YouTubePlaybackConfigurationStore(
        http: MockConfigurationHTTP([]),
        remoteURL: try remoteURL(),
        cacheURL: cacheURL
    )
    let restored = await restoredStore.snapshot()
    #expect(restored.source == .cache)
    #expect(restored.configuration == remote)
}

@Test func invalidRemoteConfigurationKeepsBundledFallback() async throws {
    let remote = configuration(version: 2, clients: [])
    let http = MockConfigurationHTTP([.data(try JSONEncoder().encode(remote), status: 200)])
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: try remoteURL(),
        cacheURL: nil
    )

    let snapshot = await store.refresh()

    #expect(snapshot.source == .bundled)
    #expect(snapshot.configuration == .bundled)
    #expect(snapshot.lastError == .invalidConfiguration)
}

@Test func remoteConfigurationCannotDowngradeCurrentVersion() async throws {
    let fallback = configuration(version: 2)
    let http = MockConfigurationHTTP([
        .data(try JSONEncoder().encode(configuration(version: 1)), status: 200),
    ])
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: try remoteURL(),
        cacheURL: nil,
        fallback: fallback
    )

    let snapshot = await store.refresh()

    #expect(snapshot.configuration == fallback)
    #expect(snapshot.lastError == .invalidConfiguration)
}

@Test func httpFailureKeepsCurrentConfigurationAndReportsStatus() async throws {
    let http = MockConfigurationHTTP([.data(Data(), status: 503)])
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: try remoteURL(),
        cacheURL: nil
    )

    let snapshot = await store.refresh()

    #expect(snapshot.configuration == .bundled)
    #expect(snapshot.lastError == .httpStatus(503))
}

@Test func missingRemoteConfigurationKeepsCurrentWithoutError() async throws {
    let http = MockConfigurationHTTP([.data(Data(), status: 404)])
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: try remoteURL(),
        cacheURL: nil
    )

    let snapshot = await store.refresh()

    #expect(snapshot.source == .bundled)
    #expect(snapshot.configuration == .bundled)
    #expect(snapshot.lastError == nil)
}

@Test func nonHTTPSConfigurationURLIsRejectedWithoutRequest() async throws {
    let http = MockConfigurationHTTP([])
    let insecureURL = try #require(URL(string: "http://config.example/youtube.json"))
    let store = YouTubePlaybackConfigurationStore(
        http: http,
        remoteURL: insecureURL,
        cacheURL: nil
    )

    let snapshot = await store.refresh()

    #expect(snapshot.lastError == .invalidURL)
    #expect(await http.recordedRequests().isEmpty)
}
