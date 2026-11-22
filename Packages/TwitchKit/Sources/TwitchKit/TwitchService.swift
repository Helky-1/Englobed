import Foundation

/// Façade browse Twitch (Following / Recommended / Trending / Categories).
public actor TwitchService {
    public static let shared = TwitchService()

    private let config: TwitchConfig
    private let tokens: TwitchTokenManager
    private let auth: TwitchAuthService
    private let resolver: TwitchStreamResolver

    public init(
        config: TwitchConfig = .resolved(),
        tokens: TwitchTokenManager = .shared
    ) {
        self.config = config
        self.tokens = tokens
        self.auth = TwitchAuthService(config: config)
        self.resolver = TwitchStreamResolver()
    }

    public var isConfigured: Bool { config.isConfigured }
    public var isLinked: Bool { tokens.isLinked }
    public var needsReauthentication: Bool { tokens.needsReauthentication }
    public var linkedDisplayName: String? { tokens.load()?.displayName ?? tokens.load()?.login }

    public func bootstrap() async {
        await tokens.bootstrap()
    }

    public func beginDeviceCode() async throws -> TwitchDeviceCode {
        try await auth.beginDeviceCode()
    }

    public func finishDeviceCode(_ code: TwitchDeviceCode) async throws -> TwitchTokens {
        var tokens = try await auth.awaitToken(for: code)
        let userHelix = TwitchHelixClient(config: config, accessToken: tokens.accessToken)
        if let user = try? await userHelix.getUser() {
            tokens.userID = user.id
            tokens.login = user.login
            tokens.displayName = user.displayName
        }
        try self.tokens.save(tokens)
        return tokens
    }

    public func unlink() throws {
        try tokens.clear()
    }

    public func followingLive(limit: Int = 100) async throws -> [TwitchStreamDTO] {
        let userID = try await requireUserID()
        let helix = makeHelix()
        var results: [TwitchStreamDTO] = []
        var cursor: String?
        while results.count < limit {
            let page = try await helix.getFollowedStreams(
                userId: userID,
                first: min(100, limit - results.count),
                after: cursor
            )
            results.append(contentsOf: page.data.filter(\.isLive))
            guard let next = page.cursor, !page.data.isEmpty else { break }
            cursor = next
        }
        return results
            .sorted { ($0.viewerCount ?? 0) > ($1.viewerCount ?? 0) }
            .prefix(limit)
            .map { $0 }
    }

    public func trending(limit: Int = 40) async throws -> [TwitchStreamDTO] {
        let page = try await makeHelix().getStreams(first: min(100, max(limit, 1)))
        return Array(page.data.filter(\.isLive).prefix(limit))
    }

    public func categories(limit: Int = 40) async throws -> [TwitchGameDTO] {
        let page = try await makeHelix().getTopGames(first: min(100, max(limit, 1)))
        return Array(page.data.prefix(limit))
    }

    public func streams(inGame gameID: String, limit: Int = 40) async throws -> [TwitchStreamDTO] {
        let page = try await makeHelix().getStreams(first: min(100, max(limit, 1)), gameIDs: [gameID])
        return Array(page.data.filter(\.isLive).prefix(limit))
    }

    /// Recherche chaînes Helix, enrichit les lives via `/helix/streams` (viewer count / thumb).
    /// Sans compte lié : tableau vide (Helix user token requis ici).
    public func search(query: String, limit: Int = 20, liveOnly: Bool = false) async throws -> [TwitchStreamDTO] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, isLinked, !needsReauthentication else { return [] }
        let capped = min(max(limit, 1), 40)
        let page = try await makeHelix().searchChannels(
            query: trimmed,
            first: capped,
            liveOnly: liveOnly
        )
        let channels = Array(page.data.prefix(capped))
        guard !channels.isEmpty else { return [] }

        let liveLogins = channels.filter(\.isLive).map(\.broadcasterLogin)
        var byLogin: [String: TwitchStreamDTO] = [:]
        if !liveLogins.isEmpty {
            // Helix accepte plusieurs `user_login` ; on découpe par paquets de 100.
            for chunk in stride(from: 0, to: liveLogins.count, by: 100) {
                let slice = Array(liveLogins[chunk..<min(chunk + 100, liveLogins.count)])
                let streams = try await makeHelix().getStreams(first: slice.count, userLogins: slice)
                for stream in streams.data where stream.isLive {
                    byLogin[stream.userLogin.lowercased()] = stream
                }
            }
        }

        var merged: [TwitchStreamDTO] = []
        var seen = Set<String>()
        for channel in channels {
            let key = channel.broadcasterLogin.lowercased()
            guard seen.insert(key).inserted else { continue }
            if let live = byLogin[key] {
                merged.append(live)
            } else if !liveOnly {
                merged.append(channel.asStreamDTO())
            }
        }
        return merged
    }

    public func recommendedLive(limit: Int = 24) async throws -> [TwitchStreamDTO] {
        let capped = min(max(limit, 1), 40)
        let followedLive = try await followingLive(limit: 100)
        var exclude = Set(followedLive.map(\.userID))
        if let userID = try? await requireUserID() {
            var cursor: String?
            for _ in 0..<2 {
                let page = try await makeHelix().getFollowedChannels(userId: userID, first: 100, after: cursor)
                for follow in page.data { exclude.insert(follow.broadcasterID) }
                guard let next = page.cursor else { break }
                cursor = next
            }
        }
        var seedGames = TwitchRecommendedLive.seedGameIDs(from: followedLive, maxCount: 8)
        if seedGames.count < 4 {
            let top = try await makeHelix().getTopGames(first: 12)
            seedGames = TwitchRecommendedLive.seedGameIDs(
                from: followedLive,
                topGameIDs: top.data.map(\.id),
                maxCount: 8
            )
        }
        guard !seedGames.isEmpty else { return [] }
        let preferred = TwitchRecommendedLive.preferredLanguages(from: followedLive)
        let page = try await makeHelix().getStreams(first: 100, gameIDs: seedGames)
        return TwitchRecommendedLive.rank(
            candidates: page.data,
            excludeUserIDs: exclude,
            preferredLanguages: preferred,
            limit: capped
        )
    }

    public func resolvePlaybackURL(
        login: String,
        adProtection: TwitchAdProtectionMode = .delay
    ) async throws -> URL {
        try await resolver.resolveHLSURL(
            channelLogin: login,
            oauthToken: optionalOAuthToken(),
            adProtection: adProtection
        )
    }

    public func resolvePlayback(
        login: String,
        adProtection: TwitchAdProtectionMode = .delay
    ) async throws -> TwitchPlaybackOffer {
        try await resolver.resolvePlayback(
            channelLogin: login,
            oauthToken: optionalOAuthToken(),
            adProtection: adProtection
        )
    }

    /// Token Helix optionnel pour GQL/Usher (1440p / moins de restrictions si accepté).
    private func optionalOAuthToken() async -> String? {
        guard tokens.isLinked else { return nil }
        return try? await tokens.accessToken(forceRefresh: false)
    }

    private func makeHelix() -> TwitchHelixClient {
        let manager = tokens
        return TwitchHelixClient(config: config) { force in
            try await manager.accessToken(forceRefresh: force)
        }
    }

    private func requireUserID() async throws -> String {
        if let id = tokens.load()?.userID, !id.isEmpty { return id }
        let user = try await makeHelix().getUser()
        if var stored = tokens.load() {
            stored.userID = user.id
            stored.login = user.login
            stored.displayName = user.displayName
            try? tokens.save(stored)
        }
        return user.id
    }
}
