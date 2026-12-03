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
    /// Compte Xtream (expiry / status / cons) — `nil` pour M3U ou cache ancien.
    public var accountStatus: IPTVAccountStatus?

    public init(
        categories: [IPTVCategory],
        channels: [IPTVChannel],
        channelIdsByCategory: [String: [String]]? = nil,
        epgByChannel: [String: [IPTVEPGEntry]] = [:],
        kind: IPTVSourceKind,
        maxConnections: Int = 1,
        providerId: String = "",
        accountStatus: IPTVAccountStatus? = nil
    ) {
        self.categories = categories
        self.channels = channels
        self.channelIdsByCategory = channelIdsByCategory ?? Self.buildCategoryIndex(channels: channels)
        self.epgByChannel = epgByChannel
        self.kind = kind
        self.maxConnections = max(1, maxConnections)
        self.providerId = providerId
        self.accountStatus = accountStatus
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
            providerId: providerId,
            accountStatus: accountStatus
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
    private let diskCache: IPTVEPGDiskCache
    private let catalogDiskCache: IPTVCatalogDiskCache
    private var epgPolicy = IPTVEPGCachePolicy()
    private var cached: IPTVCatalogSnapshot?
    private var epgTask: Task<Data?, Never>?
    private var playlistText: String?
    /// XMLTV M3U brut (TTL) — re-slice à la demande sans re-télécharger.
    private var m3uXMLTVData: Data?
    /// XMLTV Xtream brut (TTL) — même stratégie que M3U : un téléchargement, re-slice local.
    private var xtreamXMLTVData: Data?
    /// Fetch xmltv.php Xtream déjà lancé (évite N téléchargements parallèles).
    private var xtreamXMLTVTask: Task<Data?, Never>?
    /// Index programmes par id XMLTV (après 1 parse) — jointure locale sans re-télécharger.
    private var xtreamXMLTVByEPGId: [String: [IPTVEPGEntry]]?
    /// Index M3U équivalent (parse une fois par TTL).
    private var m3uXMLTVByEPGId: [String: [IPTVEPGEntry]]?

    public init(
        credentials: IPTVCredentials,
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker(),
        epgGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1),
        diskCache: IPTVEPGDiskCache? = nil,
        catalogDiskCache: IPTVCatalogDiskCache? = nil
    ) {
        self.credentials = credentials
        self.session = session
        self.rateLimiter = rateLimiter
        self.breaker = breaker
        self.epgGate = epgGate
        self.diskCache = diskCache ?? IPTVEPGDiskCache(credentials: credentials)
        self.catalogDiskCache = catalogDiskCache ?? IPTVCatalogDiskCache(credentials: credentials)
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

    /// Snapshot disque (sans EPG) pour first paint UI — n’écrit pas `cached` (le réseau peut suivre).
    public func hydrateFromDisk() -> IPTVCatalogSnapshot? {
        if let cached { return cached }
        return catalogDiskCache.loadIfFresh()
    }

    public func load(force: Bool = false) async throws -> IPTVCatalogSnapshot {
        if !force, let cached { return cached }
        if force {
            clearEPGMemoryAndDisk()
            catalogDiskCache.clear()
        }
        do {
            let snapshot: IPTVCatalogSnapshot
            switch credentials.kind {
            case .xtream:
                // Pas d’EPG mondial au démarrage — uniquement catégories / chaînes.
                snapshot = try await loadXtream()
            case .m3u:
                // Idem M3U : catalogue seul ; EPG via prefetch / refresh borné.
                snapshot = try await loadM3U()
            }
            cached = snapshot
            // Persiste sans EPG (tranche EPG ailleurs).
            var forDisk = snapshot
            forDisk.epgByChannel = [:]
            catalogDiskCache.save(forDisk)
            return snapshot
        } catch {
            if let cached { return cached }
            if let disk = catalogDiskCache.loadIfFresh() {
                cached = disk
                return disk
            }
            throw error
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
            clearEPGMemoryAndDisk()
        }
        let epg = await fetchEPG(for: snapshot, prefer: prefer)
        var merged = snapshot.epgByChannel
        for (id, list) in epg where !list.isEmpty {
            merged[id] = list
        }
        snapshot.epgByChannel = Self.boundedEPG(
            merged,
            prefer: prefer,
            limit: Self.maxProgrammesPerChannel,
            retainOthers: true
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
    /// Xtream / M3U : XMLTV téléchargé 1× / TTL, jointure locale sur le sous-ensemble demandé
    /// (changement de catégorie ≠ re-téléchargement). Xtream : repli `get_short_epg` borné.
    public func prefetchShortEPG(for channelIds: [String], limit: Int = 2) async -> [String: [IPTVEPGEntry]] {
        let ids = Array(channelIds.prefix(Self.maxCachedEPGChannels))
        guard !ids.isEmpty else { return [:] }

        if credentials.kind == .m3u {
            let missing = ids.filter { cached?.epgByChannel[$0]?.isEmpty != false }
            if !missing.isEmpty {
                let fetched = await fetchM3UEPG(channels: cached?.channels ?? [], prefer: missing)
                applyEPGSlice(fetched, prefer: ids)
            }
            return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
                guard let list = cached?.epgByChannel[id], !list.isEmpty else { return nil }
                return (id, Array(list.prefix(limit)))
            }, uniquingKeysWith: { first, _ in first })
        }

        let missingBefore = ids.filter { cached?.epgByChannel[$0]?.isEmpty != false }
        if !missingBefore.isEmpty {
            _ = await ensureXtreamXMLTV(preferring: missingBefore, limit: max(limit, 2))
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
        applyEPGSlice(result, prefer: ids)
        return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
            guard let list = result[id] ?? cached?.epgByChannel[id], !list.isEmpty else { return nil }
            return (id, Array(list.prefix(limit)))
        }, uniquingKeysWith: { first, _ in first })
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
        let info = auth.user_info
        let account = IPTVAccountStatus.fromXtreamUserInfo(
            maxConnectionsRaw: info?.max_connections,
            activeConnectionsRaw: info?.active_cons,
            status: info?.status,
            expDateRaw: info?.exp_date
        )
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: channels,
            epgByChannel: [:],
            kind: .xtream,
            maxConnections: account.maxConnections,
            accountStatus: account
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

    /// Charge `xmltv.php` une fois (TTL), parse → index par id XMLTV, jointure locale sur `preferIds`.
    private func ensureXtreamXMLTV(preferring preferIds: [String], limit: Int) async -> [String: [IPTVEPGEntry]] {
        guard let index = await ensureXtreamXMLTVIndex() else {
            return cached?.epgByChannel ?? [:]
        }
        let preferSet = Set(preferIds)
        // `preferIds` peut être `id` local ou `apiStreamId` (store envoie l’id API).
        let subset = (cached?.channels ?? []).filter {
            preferSet.contains($0.id) || preferSet.contains($0.apiStreamId)
        }
        guard !subset.isEmpty else { return [:] }
        let matched = Self.pruneUpcoming(XMLTVParser.mapIndex(index, to: subset), limit: limit)
        applyEPGSlice(matched, prefer: subset.map(\.id))
        return Self.remapEPGKeys(matched, channels: subset, prefer: preferSet)
    }

    /// Ré-expose l’EPG sous les clés demandées (`id` et/ou `apiStreamId`) pour le remap store.
    private static func remapEPGKeys(
        _ matched: [String: [IPTVEPGEntry]],
        channels: [IPTVChannel],
        prefer: Set<String>
    ) -> [String: [IPTVEPGEntry]] {
        var result: [String: [IPTVEPGEntry]] = [:]
        for channel in channels {
            guard let list = matched[channel.id], !list.isEmpty else { continue }
            if prefer.contains(channel.id) {
                result[channel.id] = list
            }
            if prefer.contains(channel.apiStreamId) {
                result[channel.apiStreamId] = list.map { entry in
                    IPTVEPGEntry(
                        id: entry.id,
                        channelId: channel.apiStreamId,
                        title: entry.title,
                        start: entry.start,
                        end: entry.end,
                        summary: entry.summary
                    )
                }
            }
        }
        return result
    }

    private func ensureXtreamXMLTVIndex() async -> [String: [IPTVEPGEntry]]? {
        if let xtreamXMLTVByEPGId, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            return xtreamXMLTVByEPGId
        }
        if let data = xtreamXMLTVData, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            let index = await Self.parseXMLTVIndex(data)
            xtreamXMLTVByEPGId = index
            return index
        }
        if hydrateXMLTVFromDisk(kind: .xtream) {
            if let data = xtreamXMLTVData {
                let index = await Self.parseXMLTVIndex(data)
                xtreamXMLTVByEPGId = index
                return index
            }
        }
        if let existing = xtreamXMLTVTask {
            guard let data = await existing.value else { return xtreamXMLTVByEPGId }
            commitXMLTVData(data, kind: .xtream, persist: true)
            let index = await Self.parseXMLTVIndex(data)
            xtreamXMLTVByEPGId = index
            return index
        }
        guard let xtream else { return xtreamXMLTVByEPGId }
        let gate = epgGate
        let task = Task<Data?, Never> {
            await gate.acquire()
            defer { Task { await gate.release() } }
            do {
                _ = try await xtream.authenticate()
                return try await xtream.xmltvData()
            } catch {
                return nil
            }
        }
        xtreamXMLTVTask = task
        let data = await task.value
        xtreamXMLTVTask = nil
        guard let data, !data.isEmpty else { return xtreamXMLTVByEPGId }
        commitXMLTVData(data, kind: .xtream, persist: true)
        let index = await Self.parseXMLTVIndex(data)
        xtreamXMLTVByEPGId = index
        return index
    }

    private enum XMLTVBlobKind {
        case xtream
        case m3u
    }

    private func clearEPGMemoryAndDisk() {
        xtreamXMLTVData = nil
        xtreamXMLTVByEPGId = nil
        xtreamXMLTVTask = nil
        m3uXMLTVData = nil
        m3uXMLTVByEPGId = nil
        epgTask = nil
        epgPolicy = IPTVEPGCachePolicy()
        diskCache.clear()
    }

    /// Charge le XMLTV disque si encore dans le TTL ; aligne `epgPolicy.lastFetch`.
    @discardableResult
    private func hydrateXMLTVFromDisk(kind: XMLTVBlobKind) -> Bool {
        guard let hit = diskCache.loadIfFresh() else { return false }
        switch kind {
        case .xtream:
            xtreamXMLTVData = hit.data
            xtreamXMLTVByEPGId = nil
        case .m3u:
            m3uXMLTVData = hit.data
            m3uXMLTVByEPGId = nil
        }
        epgPolicy.markedFetched(at: hit.fetchedAt)
        return true
    }

    private func commitXMLTVData(_ data: Data, kind: XMLTVBlobKind, persist: Bool) {
        switch kind {
        case .xtream:
            xtreamXMLTVData = data
            xtreamXMLTVByEPGId = nil
        case .m3u:
            m3uXMLTVData = data
            m3uXMLTVByEPGId = nil
        }
        epgPolicy.markedFetched()
        if persist {
            diskCache.save(data)
        }
    }

    private static func parseXMLTVIndex(_ data: Data) async -> [String: [IPTVEPGEntry]] {
        await Task.detached(priority: .utility) {
            let entries = XMLTVParser.parse(data)
            return XMLTVParser.indexByXMLTVChannel(entries, limit: Self.maxProgrammesPerChannel)
        }.value
    }

    /// Fusionne une tranche dans le snapshot service en conservant le cache existant (LRU via prefer).
    private func applyEPGSlice(_ slice: [String: [IPTVEPGEntry]], prefer: [String]) {
        guard !slice.isEmpty, var snapshot = cached else { return }
        for (id, list) in slice where !list.isEmpty {
            snapshot.epgByChannel[id] = list
        }
        snapshot.epgByChannel = Self.boundedEPG(
            snapshot.epgByChannel,
            prefer: prefer,
            limit: Self.maxProgrammesPerChannel,
            retainOthers: true
        )
        cached = snapshot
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

    /// Mémoire EPG bornée : priorité `preferIds`, puis cache existant (on-air puis reste).
    /// `retainOthers` évite d’évincer l’EPG des autres catégories au simple changement de groupe.
    public static func boundedEPG(
        _ map: [String: [IPTVEPGEntry]],
        prefer preferIds: [String],
        limit: Int,
        now: Date = Date(),
        retainOthers: Bool = true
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
        guard retainOthers || preferIds.isEmpty else { return result }

        var rest = pruned.keys.filter { result[$0] == nil }
        let airing = rest.filter { id in pruned[id]?.contains(where: { $0.isAiring(at: now) }) == true }
        let airingSet = Set(airing)
        rest = airing + rest.filter { !airingSet.contains($0) }
        for id in rest {
            guard result.count < maxCachedEPGChannels else { break }
            if let list = pruned[id], !list.isEmpty {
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
            : channels.filter { preferSet.contains($0.id) || preferSet.contains($0.apiStreamId) }
        guard !subset.isEmpty else { return [:] }

        guard let index = await ensureM3UXMLTVIndex() else { return [:] }
        let matched = Self.pruneUpcoming(XMLTVParser.mapIndex(index, to: subset), limit: Self.maxProgrammesPerChannel)
        return Self.remapEPGKeys(matched, channels: subset, prefer: preferSet.isEmpty ? Set(subset.map(\.id)) : preferSet)
    }

    private func ensureM3UXMLTVIndex() async -> [String: [IPTVEPGEntry]]? {
        if let m3uXMLTVByEPGId, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            return m3uXMLTVByEPGId
        }
        guard let data = await ensureM3UXMLTVData(), !data.isEmpty else { return m3uXMLTVByEPGId }
        let index = await Self.parseXMLTVIndex(data)
        m3uXMLTVByEPGId = index
        return index
    }

    /// Télécharge le XMLTV M3U une fois par TTL (données brutes) — disque d’abord si frais.
    private func ensureM3UXMLTVData() async -> Data? {
        if let m3uXMLTVData, !epgPolicy.shouldRefresh(force: false, foregroundResume: false) {
            return m3uXMLTVData
        }
        if hydrateXMLTVFromDisk(kind: .m3u), let m3uXMLTVData {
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
            commitXMLTVData(data, kind: .m3u, persist: true)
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
            let retryAfter = IPTVStreamBanSignal.retryAfter(from: response)
            if IPTVStreamBanSignal.isImmediateTripStatus(status) {
                await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
                return nil
            }
            guard (200..<300).contains(status) else {
                await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
                return nil
            }
            await breaker.recordSuccess()
            return data
        } catch {
            return nil
        }
    }
}
