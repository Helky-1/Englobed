import Foundation

public final class YouTubeDiscoveryClient: Sendable {
    private let web: YouTubeUpNextClient
    private let refreshesLiveConfiguration: Bool
    private let popularTitle: String

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String? = nil,
        apiKey: String? = nil,
        authorizationProvider: (any YouTubeInnerTubeAuthorizationProviding)? = nil,
        localeProvider: @escaping YouTubeInnerTubeLocaleProvider = { .localFallback },
        popularTitle: String = "Popular"
    ) {
        self.popularTitle = popularTitle
        refreshesLiveConfiguration = clientVersion == nil && apiKey == nil && authorizationProvider == nil
        web = YouTubeUpNextClient(
            http: http,
            clientVersion: clientVersion ?? YouTubeUpNextClient.fallbackClientVersion,
            apiKey: apiKey,
            authorizationProvider: authorizationProvider,
            localeProvider: localeProvider
        )
    }

    public func homePage(
        continuation: String? = nil,
        limit: Int = 24
    ) async throws -> YouTubeDiscoveryPage {
        var body: [String: Any] = [:]
        if let continuation {
            body["continuation"] = continuation
        } else {
            body["browseId"] = "FEwhat_to_watch"
        }
        let answer = try await post("browse", body: body)
        let page = YouTubeDiscoveryPageParser.page(from: answer, limit: limit, source: .browse)
        guard continuation == nil, page.isEmpty else { return page }
        let fallback = try await searchPage("popular", limit: limit)
        return YouTubeDiscoveryPage(
            shelves: [
                YouTubeDiscoveryShelf(id: "popular", title: popularTitle, items: fallback.items),
            ],
            nextContinuation: fallback.nextContinuation,
            source: .popularFallback,
            isPersonalizationLimited: page.isPersonalizationLimited
        )
    }

    public func home(limit: Int = 30) async throws -> [YouTubeDiscoveryItem] {
        try await homePage(limit: limit).items
    }

    public func explore(
        _ category: YouTubeExploreCategory,
        continuation: String? = nil,
        limit: Int = 24
    ) async throws -> YouTubeDiscoveryPage {
        try await searchPage(category.query, continuation: continuation, limit: limit)
    }

    public func searchPage(
        _ query: String,
        continuation: String? = nil,
        limit: Int = 20,
        filter: YouTubeSearchFilter = .all
    ) async throws -> YouTubeDiscoveryPage {
        guard let trimmed = YouTubeSearchQuery.normalized(query) else {
            return YouTubeDiscoveryPage(shelves: [], source: .search)
        }
        var body: [String: Any] = [:]
        if let continuation {
            body["continuation"] = continuation
        } else {
            body["query"] = trimmed
            if let params = filter.params {
                body["params"] = params
            }
        }
        let answer = try await post("search", body: body)
        return YouTubeDiscoveryPageParser.page(from: answer, limit: limit, source: .search)
    }

    public func search(
        _ query: String,
        limit: Int = 20,
        filter: YouTubeSearchFilter = .all
    ) async throws -> [YouTubeDiscoveryItem] {
        try await searchPage(query, limit: limit, filter: filter).items
    }

    public func collection(
        browseID: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: String? = nil,
        continuation: String? = nil,
        limit: Int = 100
    ) async throws -> YouTubeCollectionPage {
        let trimmed = browseID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw YouTubeError.invalidResponse }
        var body: [String: Any] = [:]
        if let continuation {
            body["continuation"] = continuation
        } else {
            body["browseId"] = trimmed
        }
        let answer = try await post("browse", body: body)
        let items = trimmed.hasPrefix("VL")
            ? YouTubeDiscoveryParser.playlistItems(from: answer, limit: limit)
            : YouTubeDiscoveryParser.items(from: answer, limit: limit)
        return YouTubeCollectionPage(
            id: trimmed,
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnailURL,
            items: items,
            nextContinuation: YouTubeDiscoveryPageParser.continuation(from: answer)
        )
    }

    private func post(_ endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        if refreshesLiveConfiguration {
            await web.refreshLiveConfigurationIfNeeded()
        }
        do {
            return try await web.post(endpoint, body: body)
        } catch let error as YouTubeError {
            guard refreshesLiveConfiguration,
                  error == .httpStatus(400) || error == .httpStatus(403) else {
                throw error
            }
            await web.refreshLiveConfigurationIfNeeded(force: true)
            return try await web.post(endpoint, body: body)
        }
    }
}
