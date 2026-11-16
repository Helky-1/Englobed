import Foundation

public struct IPTVCatalogSnapshot: Sendable {
    public var categories: [IPTVCategory]
    public var channels: [IPTVChannel]
    /// Programmes indexés par id de chaîne (déjà jointés).
    public var epgByChannel: [String: [IPTVEPGEntry]]
    public var kind: IPTVSourceKind
    /// Plafond Xtream `max_connections` (sinon 1).
    public var maxConnections: Int

    public init(
        categories: [IPTVCategory],
        channels: [IPTVChannel],
        epgByChannel: [String: [IPTVEPGEntry]] = [:],
        kind: IPTVSourceKind,
        maxConnections: Int = 1
    ) {
        self.categories = categories
        self.channels = channels
        self.epgByChannel = epgByChannel
        self.kind = kind
        self.maxConnections = max(1, maxConnections)
    }

    public func channels(inCategory categoryId: String?) -> [IPTVChannel] {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else { return channels }
        return channels.filter {
            $0.categoryId == categoryId || $0.groupTitle == categoryId
        }
    }

    public func nowAndNext(for channelId: String, at date: Date = Date()) -> (now: IPTVEPGEntry?, next: IPTVEPGEntry?) {
        let list = epgByChannel[channelId] ?? []
        let now = list.first { $0.isAiring(at: date) }
        let next = list.first { entry in
            guard entry.id != now?.id else { return false }
            return entry.start >= (now?.end ?? date)
        }
        return (now, next)
    }
}

/// Charge catégories / chaînes / EPG pour une source unique (Xtream ou M3U).
public actor IPTVCatalogService {
    public static let allCategoryId = "__all__"
    public static let recentCategoryId = "__recent__"

    private let credentials: IPTVCredentials
    private let session: URLSession
    private let rateLimiter: IPTVHostRateLimiter
    private let breaker: IPTVCircuitBreaker
    private let epgGate: IPTVEPGFetchGate
    private let xtream: XtreamClient?
    private let playlist: PlaylistLoader
    private var epgPolicy = IPTVEPGCachePolicy()
    private var cached: IPTVCatalogSnapshot?
    private var epgTask: Task<[String: [IPTVEPGEntry]], Never>?
    private var playlistText: String?

    public init(
        credentials: IPTVCredentials,
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker(),
        epgGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1)
    ) {
        self.credentials = credentials
        self.session = session
        self.rateLimiter = rateLimiter
        self.breaker = breaker
        self.epgGate = epgGate
        self.xtream = credentials.kind == .xtream
            ? XtreamClient(
                credentials: credentials,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker
            )
            : nil
        self.playlist = PlaylistLoader(session: session, rateLimiter: rateLimiter, breaker: breaker)
    }

    public func load(force: Bool = false) async throws -> IPTVCatalogSnapshot {
        if !force, let cached { return cached }
        switch credentials.kind {
        case .xtream:
            let snapshot = try await loadXtream()
            cached = snapshot
            return snapshot
        case .m3u:
            let snapshot = try await loadM3U(forceEPG: force)
            cached = snapshot
            return snapshot
        }
    }

    /// Rafraîchit le guide si le cache est périmé (sauf forçage manuel).
    public func refreshEPGIfNeeded(force: Bool = false, foregroundResume: Bool = false) async -> IPTVCatalogSnapshot? {
        guard var snapshot = cached else { return nil }
        guard epgPolicy.shouldRefresh(force: force, foregroundResume: foregroundResume) else {
            return snapshot
        }
        let epg = await fetchEPG(for: snapshot)
        snapshot.epgByChannel = epg
        cached = snapshot
        return snapshot
    }

    public func playbackURL(for channel: IPTVChannel, hls: Bool = true) async throws -> URL {
        switch credentials.kind {
        case .m3u:
            guard let url = channel.streamURL else { throw IPTVError.emptyPlaylist }
            return url
        case .xtream:
            guard let xtream else { throw IPTVError.incompleteCredentials }
            _ = try await xtream.authenticate()
            return try await xtream.livePlaybackURL(streamId: channel.id, hls: hls)
        }
    }

    public func shortEPG(streamId: String, limit: Int = 4) async throws -> [IPTVEPGEntry] {
        if credentials.kind == .m3u {
            return Array((cached?.epgByChannel[streamId] ?? []).prefix(limit))
        }
        guard let xtream else { throw IPTVError.incompleteCredentials }
        await epgGate.acquire()
        defer { Task { await epgGate.release() } }
        _ = try await xtream.authenticate()
        return try await xtream.shortEPG(streamId: streamId, limit: limit)
    }

    public func prefetchShortEPG(for channelIds: [String], limit: Int = 2) async -> [String: [IPTVEPGEntry]] {
        guard credentials.kind == .xtream else {
            return Dictionary(uniqueKeysWithValues: channelIds.compactMap { id in
                guard let list = cached?.epgByChannel[id], !list.isEmpty else { return nil }
                return (id, Array(list.prefix(limit)))
            })
        }
        var result: [String: [IPTVEPGEntry]] = [:]
        for id in channelIds {
            if let list = try? await shortEPG(streamId: id, limit: limit), !list.isEmpty {
                result[id] = list
            }
        }
        if var snapshot = cached {
            for (id, list) in result {
                snapshot.epgByChannel[id] = list
            }
            cached = snapshot
        }
        return result
    }

    // MARK: - Private

    private func loadXtream() async throws -> IPTVCatalogSnapshot {
        guard let xtream else { throw IPTVError.incompleteCredentials }
        let auth = try await xtream.authenticate(force: true)
        let categories = try await xtream.liveCategories()
        let channels = try await xtream.liveStreams(categoryId: nil)
        let maxConn = Int(auth.user_info?.max_connections ?? "") ?? 1
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: channels,
            epgByChannel: [:],
            kind: .xtream,
            maxConnections: maxConn
        )
    }

    private func loadM3U(forceEPG: Bool) async throws -> IPTVCatalogSnapshot {
        let loaded = try await playlist.loadText(credentials: credentials)
        playlistText = loaded.text
        let categories = M3UParser.groups(from: loaded.channels)
        var snapshot = IPTVCatalogSnapshot(
            categories: categories,
            channels: loaded.channels,
            epgByChannel: [:],
            kind: .m3u
        )
        cached = snapshot
        if forceEPG || epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            snapshot.epgByChannel = await fetchM3UEPG(channels: loaded.channels)
            cached = snapshot
        }
        return snapshot
    }

    private func fetchEPG(for snapshot: IPTVCatalogSnapshot) async -> [String: [IPTVEPGEntry]] {
        switch snapshot.kind {
        case .xtream:
            return snapshot.epgByChannel
        case .m3u:
            return await fetchM3UEPG(channels: snapshot.channels)
        }
    }

    private func fetchM3UEPG(channels: [IPTVChannel]) async -> [String: [IPTVEPGEntry]] {
        if let existing = epgTask {
            return await existing.value
        }
        let text = playlistText
        let creds = credentials
        let session = self.session
        let rateLimiter = self.rateLimiter
        let breaker = self.breaker
        let gate = self.epgGate
        let task = Task<[String: [IPTVEPGEntry]], Never> {
            await Self.loadXMLTV(
                credentials: creds,
                playlistText: text,
                channels: channels,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                epgGate: gate
            )
        }
        epgTask = task
        let result = await task.value
        epgTask = nil
        epgPolicy.markedFetched()
        return result
    }

    private static func loadXMLTV(
        credentials: IPTVCredentials,
        playlistText: String?,
        channels: [IPTVChannel],
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        epgGate: IPTVEPGFetchGate
    ) async -> [String: [IPTVEPGEntry]] {
        await epgGate.acquire()
        defer { Task { await epgGate.release() } }
        let url: URL?
        if let raw = credentials.epgURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            url = URL(string: raw)
        } else if let playlistText {
            url = M3UParser.tvgURL(from: playlistText)
        } else {
            url = nil
        }
        guard let url else { return [:] }
        do {
            guard await breaker.allowRequest() else { return [:] }
            await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 429 {
                await breaker.recordFailure(statusCode: 429, retryAfter: 60)
                return [:]
            }
            guard (200..<300).contains(status) else {
                await breaker.recordFailure(statusCode: status, retryAfter: nil)
                return [:]
            }
            await breaker.recordSuccess()
            let entries = XMLTVParser.parse(data)
            return XMLTVParser.match(entries: entries, to: channels)
        } catch {
            return [:]
        }
    }
}
