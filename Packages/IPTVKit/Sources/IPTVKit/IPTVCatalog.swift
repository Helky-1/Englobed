import Foundation

public struct IPTVCatalogSnapshot: Sendable {
    public var categories: [IPTVCategory]
    public var channels: [IPTVChannel]
    /// Index O(1) catégorie → ids (pas de filter O(n) à chaque rendu).
    public var channelIdsByCategory: [String: [String]]
    /// Programmes indexés par id de chaîne (déjà jointés, cache borné côté service).
    public var epgByChannel: [String: [IPTVEPGEntry]]
    public var kind: IPTVSourceKind
    /// Plafond Xtream `max_connections` (sinon 1).
    public var maxConnections: Int
    public var providerId: String

    public init(
        categories: [IPTVCategory],
        channels: [IPTVChannel],
        channelIdsByCategory: [String: [String]]? = nil,
        epgByChannel: [String: [IPTVEPGEntry]] = [:],
        kind: IPTVSourceKind,
        maxConnections: Int = 1,
        providerId: String = ""
    ) {
        self.categories = categories
        self.channels = channels
        self.channelIdsByCategory = channelIdsByCategory ?? Self.buildCategoryIndex(channels: channels)
        self.epgByChannel = epgByChannel
        self.kind = kind
        self.maxConnections = max(1, maxConnections)
        self.providerId = providerId
    }

    public static func buildCategoryIndex(channels: [IPTVChannel]) -> [String: [String]] {
        var map: [String: [String]] = [:]
        map.reserveCapacity(64)
        for channel in channels {
            if let cat = channel.categoryId, !cat.isEmpty {
                map[cat, default: []].append(channel.id)
            }
        }
        return map
    }

    public func channelIds(inCategory categoryId: String?) -> [String] {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else {
            return channels.map(\.id)
        }
        return channelIdsByCategory[categoryId] ?? []
    }

    public func channels(inCategory categoryId: String?) -> [IPTVChannel] {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else { return channels }
        let ids = channelIdsByCategory[categoryId] ?? []
        if ids.isEmpty { return [] }
        let byId = Dictionary(channels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0] }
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

    /// Préfixe ids chaînes / catégories pour fusion multi-providers sans collision.
    public func namespaced(
        forProvider providerId: String,
        displayName: String,
        annotateCategories: Bool = true
    ) -> IPTVCatalogSnapshot {
        let channels = self.channels.map { $0.namespaced(forProvider: providerId) }
        let categories = self.categories.map { cat in
            let name = annotateCategories ? "\(cat.name) — \(displayName)" : cat.name
            return IPTVCategory(id: "\(providerId):\(cat.id)", name: name)
        }
        var epg: [String: [IPTVEPGEntry]] = [:]
        epg.reserveCapacity(epgByChannel.count)
        for (localId, list) in epgByChannel {
            let globalId = "\(providerId):\(localId)"
            epg[globalId] = list.map { entry in
                IPTVEPGEntry(
                    id: entry.id,
                    channelId: globalId,
                    title: entry.title,
                    start: entry.start,
                    end: entry.end,
                    summary: entry.summary
                )
            }
        }
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: channels,
            epgByChannel: epg,
            kind: kind,
            maxConnections: maxConnections,
            providerId: providerId
        )
    }
}

/// Charge catégories / chaînes / EPG pour une source unique (Xtream ou M3U).
///
/// Stratégie d’index (par snapshot / store) :
/// - `channelsById` : O(1) id → chaîne (unique copie utile des objets).
/// - `channelIdsByCategory` / `channelsByCategoryId` : O(1) catégorie → [id] (pas de filter O(n) au rendu).
/// EPG : TTL (`IPTVEPGCachePolicy`), à la demande (viewport + récents), jamais le guide complet au démarrage,
/// cache borné (`maxCachedEPGChannels`) avec éviction hors fenêtre utile (programmes passés / hors préférés).
public actor IPTVCatalogService {
    public static let allCategoryId = "__all__"
    public static let recentCategoryId = "__recent__"
    /// Plafond cache EPG (chaînes) — viewport / récents, pas le guide mondial entier.
    public static let maxCachedEPGChannels = 400
    /// Programmes conservés par chaîne (fenêtre guide ~6–12 h + now/next ; pas un jour entier × N chaînes).
    public static let maxProgrammesPerChannel = 16

    private let credentials: IPTVCredentials
    private let session: URLSession
    private let rateLimiter: IPTVHostRateLimiter
    private let breaker: IPTVCircuitBreaker
    private let epgGate: IPTVEPGFetchGate
    private let xtream: XtreamClient?
    private let playlist: PlaylistLoader
    private var epgPolicy = IPTVEPGCachePolicy()
    private var cached: IPTVCatalogSnapshot?
    private var epgTask: Task<Data?, Never>?
    private var playlistText: String?
    /// XMLTV M3U brut (TTL) — re-slice à la demande sans re-télécharger ; pas d’index chaînes complet.
    private var m3uXMLTVData: Data?
    /// Fetch xmltv.php Xtream déjà lancé (évite N téléchargements parallèles).
    private var xtreamXMLTVTask: Task<[String: [IPTVEPGEntry]], Never>?
    /// Tranche EPG XmlTV bornée réutilisable pendant le TTL (pas le guide mondial entier).
    private var xtreamXMLTVIndex: [String: [IPTVEPGEntry]]?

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
        if force {
            xtreamXMLTVIndex = nil
            xtreamXMLTVTask = nil
            m3uXMLTVData = nil
            epgTask = nil
            epgPolicy = IPTVEPGCachePolicy()
        }
        switch credentials.kind {
        case .xtream:
            // Pas d’EPG mondial au démarrage — uniquement catégories / chaînes.
            let snapshot = try await loadXtream()
            cached = snapshot
            return snapshot
        case .m3u:
            // Idem M3U : catalogue seul ; EPG via prefetch / refresh borné.
            let snapshot = try await loadM3U()
            cached = snapshot
            return snapshot
        }
    }

    /// Rafraîchit le guide si le cache est périmé. `preferChannelIds` = visibles + récents (ids locaux).
    /// Sans préférés et sans forçage : no-op (évite de remplir le cache avec un guide arbitraire).
    public func refreshEPGIfNeeded(
        force: Bool = false,
        foregroundResume: Bool = false,
        preferChannelIds: [String] = []
    ) async -> IPTVCatalogSnapshot? {
        guard var snapshot = cached else { return nil }
        let prefer = Array(preferChannelIds.prefix(Self.maxCachedEPGChannels))
        guard !prefer.isEmpty || force else { return snapshot }
        guard epgPolicy.shouldRefresh(force: force, foregroundResume: foregroundResume) else {
            return snapshot
        }
        if force {
            xtreamXMLTVIndex = nil
            epgTask = nil
        }
        let epg = await fetchEPG(for: snapshot, prefer: prefer)
        snapshot.epgByChannel = Self.boundedEPG(
            epg,
            prefer: prefer,
            limit: Self.maxProgrammesPerChannel
        )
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
            return try await xtream.livePlaybackURL(streamId: channel.apiStreamId, hls: hls)
        }
    }

    public func shortEPG(streamId: String, limit: Int = 4) async throws -> [IPTVEPGEntry] {
        if let cachedList = cached?.epgByChannel[streamId], !cachedList.isEmpty {
            return Array(cachedList.prefix(limit))
        }
        if credentials.kind == .m3u {
            return []
        }
        guard let xtream else { throw IPTVError.incompleteCredentials }
        await epgGate.acquire()
        defer { Task { await epgGate.release() } }
        _ = try await xtream.authenticate()
        return try await xtream.shortEPG(streamId: streamId, limit: limit)
    }

    /// EPG à la demande pour les ids visibles (+ appelant ajoute les récents). 
    /// Xtream : `xmltv.php` (TTL) puis repli `get_short_epg` borné. M3U : XMLTV borné aux ids demandés.
    /// Pas de charge au démarrage catalogue.
    public func prefetchShortEPG(for channelIds: [String], limit: Int = 2) async -> [String: [IPTVEPGEntry]] {
        let ids = Array(channelIds.prefix(Self.maxCachedEPGChannels))
        guard !ids.isEmpty else { return [:] }

        if credentials.kind == .m3u {
            let missing = ids.filter { cached?.epgByChannel[$0]?.isEmpty != false }
            if !missing.isEmpty,
               epgPolicy.shouldRefresh(force: false, foregroundResume: false) || (cached?.epgByChannel.isEmpty ?? true) {
                if let channels = cached?.channels {
                    let fetched = await fetchM3UEPG(channels: channels, prefer: ids)
                    if var snapshot = cached {
                        for (id, list) in fetched {
                            snapshot.epgByChannel[id] = list
                        }
                        snapshot.epgByChannel = Self.boundedEPG(
                            snapshot.epgByChannel,
                            prefer: ids,
                            limit: Self.maxProgrammesPerChannel
                        )
                        cached = snapshot
                    }
                }
            }
            return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
                guard let list = cached?.epgByChannel[id], !list.isEmpty else { return nil }
                return (id, Array(list.prefix(limit)))
            }, uniquingKeysWith: { first, _ in first })
        }

        let missingBefore = ids.filter { cached?.epgByChannel[$0]?.isEmpty != false }
        if !missingBefore.isEmpty {
            if epgPolicy.shouldRefresh(force: false, foregroundResume: false) || xtreamXMLTVIndex == nil {
                _ = await ensureXtreamXMLTV(preferring: ids, limit: max(limit, 2))
            } else if let index = xtreamXMLTVIndex {
                _ = mergeXtreamEPG(index, prefer: ids, limit: max(limit, 2))
            }
        }

        var result: [String: [IPTVEPGEntry]] = [:]
        var missing: [String] = []
        for id in ids {
            if let list = cached?.epgByChannel[id], !list.isEmpty {
                result[id] = Array(list.prefix(limit))
            } else {
                missing.append(id)
            }
        }

        // Repli anti-ban borné : seulement les ids encore absents, via le gate.
        for id in missing.prefix(12) {
            if let list = try? await shortEPGPerChannel(streamId: id, limit: limit), !list.isEmpty {
                result[id] = list
            }
        }
        if var snapshot = cached {
            for (id, list) in result {
                snapshot.epgByChannel[id] = list
            }
            snapshot.epgByChannel = Self.boundedEPG(
                snapshot.epgByChannel,
                prefer: ids,
                limit: Self.maxProgrammesPerChannel
            )
            cached = snapshot
        }
        return result
    }

    /// `get_short_epg` direct (sans lire le cache) — repli ciblé.
    private func shortEPGPerChannel(streamId: String, limit: Int) async throws -> [IPTVEPGEntry] {
        guard let xtream else { throw IPTVError.incompleteCredentials }
        await epgGate.acquire()
        defer { Task { await epgGate.release() } }
        _ = try await xtream.authenticate()
        return try await xtream.shortEPG(streamId: streamId, limit: limit)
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

    private func loadM3U() async throws -> IPTVCatalogSnapshot {
        let loaded = try await playlist.loadText(credentials: credentials)
        playlistText = loaded.text
        let categories = M3UParser.groups(from: loaded.channels)
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: loaded.channels,
            epgByChannel: [:],
            kind: .m3u
        )
    }

    private func fetchEPG(
        for snapshot: IPTVCatalogSnapshot,
        prefer: [String]
    ) async -> [String: [IPTVEPGEntry]] {
        switch snapshot.kind {
        case .xtream:
            return await ensureXtreamXMLTV(preferring: prefer, limit: Self.maxProgrammesPerChannel)
        case .m3u:
            return await fetchM3UEPG(channels: snapshot.channels, prefer: prefer)
        }
    }

    /// Charge `xmltv.php` une fois (TTL / task partagée), parse hors MainActor, cache borné.
    private func ensureXtreamXMLTV(preferring preferIds: [String], limit: Int) async -> [String: [IPTVEPGEntry]] {
        if let index = xtreamXMLTVIndex, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            return mergeXtreamEPG(index, prefer: preferIds, limit: limit)
        }
        if let existing = xtreamXMLTVTask {
            let slice = await existing.value
            xtreamXMLTVIndex = slice
            return mergeXtreamEPG(slice, prefer: preferIds, limit: limit)
        }
        guard let xtream, let channels = cached?.channels else {
            return cached?.epgByChannel ?? [:]
        }
        let gate = epgGate
        let preferCapture = preferIds
        let task = Task<[String: [IPTVEPGEntry]], Never> {
            await gate.acquire()
            defer { Task { await gate.release() } }
            do {
                _ = try await xtream.authenticate()
                let data = try await xtream.xmltvData()
                let slice = await Task.detached(priority: .utility) {
                    let entries = XMLTVParser.parse(data)
                    let matched = XMLTVParser.match(entries: entries, to: channels)
                    let pruned = Self.pruneUpcoming(matched, limit: Self.maxProgrammesPerChannel)
                    return Self.boundedEPG(pruned, prefer: preferCapture, limit: Self.maxProgrammesPerChannel)
                }.value
                return slice
            } catch {
                return [:]
            }
        }
        xtreamXMLTVTask = task
        let slice = await task.value
        xtreamXMLTVTask = nil
        if !slice.isEmpty {
            xtreamXMLTVIndex = slice
            epgPolicy.markedFetched()
        }
        return mergeXtreamEPG(slice, prefer: preferIds, limit: limit)
    }

    private func mergeXtreamEPG(
        _ full: [String: [IPTVEPGEntry]],
        prefer preferIds: [String],
        limit: Int
    ) -> [String: [IPTVEPGEntry]] {
        var merged = cached?.epgByChannel ?? [:]
        // Sans préférés : ne pas injecter un sous-ensemble arbitraire du guide mondial.
        let prefer = preferIds
        for id in prefer {
            if let list = full[id], !list.isEmpty {
                merged[id] = Array(list.prefix(limit))
            }
        }
        merged = Self.boundedEPG(merged, prefer: prefer, limit: limit)
        if var snap = cached {
            snap.epgByChannel = merged
            cached = snap
        }
        var result: [String: [IPTVEPGEntry]] = [:]
        for id in prefer {
            if let list = merged[id], !list.isEmpty {
                result[id] = Array(list.prefix(limit))
            }
        }
        return result
    }

    /// Éviction temporelle : drop programmes terminés, garde now/next dans la fenêtre utile.
    private static func pruneUpcoming(
        _ map: [String: [IPTVEPGEntry]],
        limit: Int,
        now: Date = Date()
    ) -> [String: [IPTVEPGEntry]] {
        var out: [String: [IPTVEPGEntry]] = [:]
        for (id, list) in map {
            let upcoming = list.filter { $0.end > now }.sorted { $0.start < $1.start }
            let trimmed = Array(upcoming.prefix(limit))
            if !trimmed.isEmpty {
                out[id] = trimmed
            }
        }
        return out
    }

    /// Mémoire EPG bornée : priorité `preferIds`, puis on-air, puis reste — plafond `maxCachedEPGChannels`.
    /// Programmes hors fenêtre (terminés) exclus via `pruneUpcoming` en amont quand possible.
    public static func boundedEPG(
        _ map: [String: [IPTVEPGEntry]],
        prefer preferIds: [String],
        limit: Int,
        now: Date = Date()
    ) -> [String: [IPTVEPGEntry]] {
        let pruned = pruneUpcoming(map, limit: limit, now: now)
        var result: [String: [IPTVEPGEntry]] = [:]
        result.reserveCapacity(min(maxCachedEPGChannels, pruned.count))
        for id in preferIds {
            guard result.count < maxCachedEPGChannels else { break }
            if let list = pruned[id], !list.isEmpty {
                result[id] = list
            }
        }
        // Ne pas élargir au-delà des préférés si la liste préférée est non vide :
        // éviction stricte hors fenêtre utile (viewport + récents).
        if preferIds.isEmpty {
            for (id, list) in pruned where result[id] == nil {
                guard result.count < maxCachedEPGChannels else { break }
                guard list.contains(where: { $0.isAiring(at: now) }) else { continue }
                result[id] = list
            }
        }
        return result
    }

    private func fetchM3UEPG(
        channels: [IPTVChannel],
        prefer: [String]
    ) async -> [String: [IPTVEPGEntry]] {
        let preferSet = Set(prefer)
        let subset = preferSet.isEmpty
            ? Array(channels.prefix(Self.maxCachedEPGChannels))
            : channels.filter { preferSet.contains($0.id) }
        guard !subset.isEmpty else { return [:] }

        let data = await ensureM3UXMLTVData()
        guard let data, !data.isEmpty else { return [:] }

        let matched = await Task.detached(priority: .utility) {
            let entries = XMLTVParser.parse(data)
            let mapped = XMLTVParser.match(entries: entries, to: subset)
            return Self.pruneUpcoming(mapped, limit: Self.maxProgrammesPerChannel)
        }.value
        return Self.boundedEPG(matched, prefer: prefer, limit: Self.maxProgrammesPerChannel)
    }

    /// Télécharge le XMLTV M3U une fois par TTL (données brutes), sans index chaînes complet.
    private func ensureM3UXMLTVData() async -> Data? {
        if let m3uXMLTVData, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            return m3uXMLTVData
        }
        if let existing = epgTask {
            return await existing.value
        }
        let text = playlistText
        let creds = credentials
        let session = self.session
        let rateLimiter = self.rateLimiter
        let breaker = self.breaker
        let gate = self.epgGate
        let task = Task<Data?, Never> {
            await Self.downloadXMLTVData(
                credentials: creds,
                playlistText: text,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                epgGate: gate
            )
        }
        epgTask = task
        let data = await task.value
        epgTask = nil
        if let data, !data.isEmpty {
            m3uXMLTVData = data
            epgPolicy.markedFetched()
        }
        return data
    }

    private static func downloadXMLTVData(
        credentials: IPTVCredentials,
        playlistText: String?,
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        epgGate: IPTVEPGFetchGate
    ) async -> Data? {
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
        guard let url else { return nil }
        do {
            guard await breaker.allowRequest() else { return nil }
            await rateLimiter.waitIfNeeded(host: url.host ?? url.absoluteString)
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 429 {
                await breaker.recordFailure(statusCode: 429, retryAfter: 60)
                return nil
            }
            guard (200..<300).contains(status) else {
                await breaker.recordFailure(statusCode: status, retryAfter: nil)
                return nil
            }
            await breaker.recordSuccess()
            return data
        } catch {
            return nil
        }
    }
}
