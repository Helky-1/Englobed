import Foundation

/// Client Helix (`api.twitch.tv/helix`) avec Client-ID + Bearer.
public struct TwitchHelixClient: Sendable {
    private let config: TwitchConfig
    private let resolveToken: @Sendable (_ forceRefresh: Bool) async throws -> String

    public init(
        config: TwitchConfig = .default,
        resolveToken: @escaping @Sendable (_ forceRefresh: Bool) async throws -> String
    ) {
        self.config = config
        self.resolveToken = resolveToken
    }

    public init(config: TwitchConfig = .default, accessToken: String) {
        self.config = config
        self.resolveToken = { _ in accessToken }
    }

    public func getStreams(
        first: Int = 20,
        after: String? = nil,
        userLogins: [String] = [],
        userIDs: [String] = [],
        gameIDs: [String] = []
    ) async throws -> TwitchHelixPage<TwitchStreamDTO> {
        var query: [URLQueryItem] = [URLQueryItem(name: "first", value: String(clamped(first)))]
        if let after { query.append(URLQueryItem(name: "after", value: after)) }
        for login in userLogins { query.append(URLQueryItem(name: "user_login", value: login)) }
        for id in userIDs { query.append(URLQueryItem(name: "user_id", value: id)) }
        for gameID in gameIDs { query.append(URLQueryItem(name: "game_id", value: gameID)) }
        return try await decodePage(path: "/helix/streams", query: query)
    }

    public func getFollowedStreams(
        userId: String,
        first: Int = 20,
        after: String? = nil
    ) async throws -> TwitchHelixPage<TwitchStreamDTO> {
        var query: [URLQueryItem] = [
            URLQueryItem(name: "user_id", value: userId),
            URLQueryItem(name: "first", value: String(clamped(first))),
        ]
        if let after { query.append(URLQueryItem(name: "after", value: after)) }
        return try await decodePage(path: "/helix/streams/followed", query: query)
    }

    public func getTopGames(first: Int = 20, after: String? = nil) async throws -> TwitchHelixPage<TwitchGameDTO> {
        var query: [URLQueryItem] = [URLQueryItem(name: "first", value: String(clamped(first)))]
        if let after { query.append(URLQueryItem(name: "after", value: after)) }
        return try await decodePage(path: "/helix/games/top", query: query)
    }

    public func getFollowedChannels(
        userId: String,
        first: Int = 20,
        after: String? = nil
    ) async throws -> TwitchHelixPage<TwitchFollowedChannelDTO> {
        var query: [URLQueryItem] = [
            URLQueryItem(name: "user_id", value: userId),
            URLQueryItem(name: "first", value: String(clamped(first))),
        ]
        if let after { query.append(URLQueryItem(name: "after", value: after)) }
        return try await decodePage(path: "/helix/channels/followed", query: query)
    }

    public func getUsers(ids: [String] = [], logins: [String] = []) async throws -> [TwitchUserDTO] {
        guard !ids.isEmpty || !logins.isEmpty else { return [] }
        var query: [URLQueryItem] = []
        for id in ids { query.append(URLQueryItem(name: "id", value: id)) }
        for login in logins { query.append(URLQueryItem(name: "login", value: login)) }
        return try await decodePage(path: "/helix/users", query: query).data
    }

    public func getUser() async throws -> TwitchUserDTO {
        let page: TwitchHelixPage<TwitchUserDTO> = try await decodePage(path: "/helix/users", query: [])
        guard let user = page.data.first else { throw TwitchError.notFound }
        return user
    }

    /// `GET /helix/search/channels` — login / display name (et catégorie si `liveOnly`).
    public func searchChannels(
        query: String,
        first: Int = 20,
        after: String? = nil,
        liveOnly: Bool = false
    ) async throws -> TwitchHelixPage<TwitchSearchChannelDTO> {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return TwitchHelixPage(data: [], cursor: nil) }
        var items: [URLQueryItem] = [
            URLQueryItem(name: "query", value: trimmed),
            URLQueryItem(name: "first", value: String(clamped(first))),
            URLQueryItem(name: "live_only", value: liveOnly ? "true" : "false"),
        ]
        if let after { items.append(URLQueryItem(name: "after", value: after)) }
        return try await decodePage(path: "/helix/search/channels", query: items)
    }

    private func decodePage<T: Decodable & Sendable>(
        path: String,
        query: [URLQueryItem]
    ) async throws -> TwitchHelixPage<T> {
        do {
            return try await decodePageOnce(path: path, query: query, forceRefresh: false)
        } catch TwitchError.unauthorized {
            return try await decodePageOnce(path: path, query: query, forceRefresh: true)
        }
    }

    private func decodePageOnce<T: Decodable & Sendable>(
        path: String,
        query: [URLQueryItem],
        forceRefresh: Bool
    ) async throws -> TwitchHelixPage<T> {
        let root = config.helixBaseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var comps = URLComponents(string: root + path)
        comps?.queryItems = query.isEmpty ? nil : query
        guard let url = comps?.url else { throw TwitchError.message("Invalid Helix URL") }

        let token = try await resolveToken(forceRefresh)
        let headers = [
            "Client-ID": config.clientID,
            "Authorization": "Bearer \(token)",
            "Accept": "application/json",
        ]
        let list: TwitchHelixList<T> = try await TwitchHTTP.getJSON(TwitchHelixList<T>.self, url: url, headers: headers)
        return TwitchHelixPage(data: list.data, cursor: list.pagination?.cursor)
    }

    private func clamped(_ first: Int) -> Int { min(max(first, 1), 100) }
}
