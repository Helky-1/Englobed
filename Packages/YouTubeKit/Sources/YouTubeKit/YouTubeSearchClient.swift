import Foundation

public final class YouTubeSearchClient: Sendable {
    private let web: YouTubeUpNextClient

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String = YouTubeUpNextClient.fallbackClientVersion,
        localeProvider: @escaping YouTubeInnerTubeLocaleProvider = { .localFallback }
    ) {
        web = YouTubeUpNextClient(
            http: http,
            clientVersion: clientVersion,
            localeProvider: localeProvider
        )
    }

    public func search(
        _ query: String,
        limit: Int = 20
    ) async throws -> [YouTubeUpNextItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let answer = try await web.post("search", body: ["query": trimmed])
        return YouTubeSearchParser.items(from: answer, limit: limit)
    }
}
