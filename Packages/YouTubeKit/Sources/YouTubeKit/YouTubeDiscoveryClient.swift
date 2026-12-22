import Foundation

public final class YouTubeDiscoveryClient: Sendable {
    private let web: YouTubeUpNextClient

    public init(
        http: any YouTubeHTTPPerforming = YouTubeURLSessionHTTP(),
        clientVersion: String = YouTubeUpNextClient.fallbackClientVersion
    ) {
        web = YouTubeUpNextClient(http: http, clientVersion: clientVersion)
    }

    public func home(limit: Int = 30) async throws -> [YouTubeDiscoveryItem] {
        try await browse("FEwhat_to_watch", limit: limit)
    }

    public func trending(limit: Int = 30) async throws -> [YouTubeDiscoveryItem] {
        try await browse("FEtrending", limit: limit)
    }

    public func search(
        _ query: String,
        limit: Int = 20
    ) async throws -> [YouTubeDiscoveryItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let answer = try await web.post("search", body: ["query": trimmed])
        return YouTubeDiscoveryParser.items(from: answer, limit: limit)
    }

    public func collection(
        browseID: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: String? = nil,
        limit: Int = 100
    ) async throws -> YouTubeCollectionPage {
        let trimmed = browseID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw YouTubeError.invalidResponse }
        let answer = try await web.post("browse", body: ["browseId": trimmed])
        let items = trimmed.hasPrefix("VL")
            ? YouTubeDiscoveryParser.playlistItems(from: answer, limit: limit)
            : YouTubeDiscoveryParser.items(from: answer, limit: limit)
        return YouTubeCollectionPage(
            id: trimmed,
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnailURL,
            items: items
        )
    }

    private func browse(
        _ browseID: String,
        limit: Int
    ) async throws -> [YouTubeDiscoveryItem] {
        let answer = try await web.post("browse", body: ["browseId": browseID])
        return YouTubeDiscoveryParser.items(from: answer, limit: limit)
    }
}
