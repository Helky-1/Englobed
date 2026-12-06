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
/// XMLTV brut : fichier disque uniquement (pas de `Data` conservé).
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
    /// Téléchargement XMLTV (gros fichier). Le now/next ne passe pas par ce gate.
    private let epgGate: IPTVEPGFetchGate
    /// `get_short_epg` du lecteur : concurrence 1, indépendant d’un XMLTV en cours.
    private let shortEPGGate: IPTVEPGFetchGate
    private let xtream: XtreamClient?
    private let playlist: PlaylistLoader
    private let diskCache: IPTVEPGDiskCache
    private let catalogDiskCache: IPTVCatalogDiskCache
    private var epgPolicy = IPTVEPGCachePolicy()
    private var retryBackoff = IPTVEPGRetryBackoff()
    private var cached: IPTVCatalogSnapshot?
    /// `url-tvg` lu dans l’en-tête M3U. Pas le texte de la playlist.
    private var playlistTvgURL: URL?
    /// Index programmes par id XMLTV (minuscules), après un seul parse filtré.
    private var xmltvByEPGId: [String: [IPTVEPGEntry]]?
    /// Commit d’index. Le repli Xtream s’arrête sur les ids que ce nouvel index couvre.
    private var xmltvIndexEpoch: UInt64 = 0
    /// Annuaire `<channel>` / display-name du dernier guide parsé.
    private var xmltvDirectory: XMLTVChannelDirectory = .empty
    /// Un seul chargement / parse partagé par tous les appelants concurrents.
    private var xmltvIndexTask: Task<[String: [IPTVEPGEntry]]?, Never>?
    /// Repli Xtream déjà lancé : les prefetch suivants attendent cette jointure au lieu d’un second `get_short_epg`.
    private var inflightXMLTVJoin: Task<[String: [IPTVEPGEntry]], Never>?
    /// Incrémenté quand le cache EPG est invalidé, pour ignorer un parse déjà lancé.
    private var xmltvLoadGeneration: UInt64 = 0
    /// `epgChannelId` + ids de chaînes, construit une fois par catalogue.
    private var wantedXMLTVChannelIds: Set<String>?
    /// Noms catalogue normalisés, une fois par catalogue.
    private var wantedXMLTVNames: Set<String>?
    /// Id chaîne → clé XMLTV (minuscules), ou `nil` si non matché — une fois par (catalogue, guide).
    private var matchKeyByChannelId: [String: String?] = [:]
    /// Index O(1) id / apiStreamId → chaîne (catalogue courant).
    private var channelsByLookupId: [String: IPTVChannel] = [:]
    /// Revalidation SWR en cours (périmé → réseau hors chemin critique).
    private var revalidateTask: Task<IPTVCatalogSnapshot?, Never>?

    public init(
        credentials: IPTVCredentials,
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker(),
        epgGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1),
        shortEPGGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1),
        diskCache: IPTVEPGDiskCache? = nil,
        catalogDiskCache: IPTVCatalogDiskCache? = nil
    ) {
        self.credentials = credentials
        self.session = session
        self.rateLimiter = rateLimiter
        self.breaker = breaker
        self.epgGate = epgGate
        self.shortEPGGate = shortEPGGate
        let resolvedDiskCache = diskCache ?? IPTVEPGDiskCache(credentials: credentials)
        self.diskCache = resolvedDiskCache
        self.catalogDiskCache = catalogDiskCache ?? IPTVCatalogDiskCache(credentials: credentials)
        self.xtream = credentials.kind == .xtream
            ? XtreamClient(
                credentials: credentials,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                epgDiskCache: resolvedDiskCache
            )
            : nil
        self.playlist = PlaylistLoader(session: session, rateLimiter: rateLimiter, breaker: breaker)
    }

    /// Snapshot disque (sans EPG) pour first paint UI — n’écrit pas `cached` (le réseau peut suivre).
    /// Accepte aussi un snapshot périmé (SWR) pour peindre tout de suite.
    public func hydrateFromDisk() -> IPTVCatalogSnapshot? {
        if let cached { return cached }
        return catalogDiskCache.loadIfFresh() ?? catalogDiskCache.loadStaleOrAny()
    }

    /// `true` si une revalidation réseau tourne encore après un `load` SWR.
    public var hasPendingRevalidation: Bool {
        revalidateTask != nil
    }

    /// Attend la revalidation SWR (si aucune, `nil` tout de suite).
    public func awaitBackgroundRevalidation() async -> IPTVCatalogSnapshot? {
        guard let revalidateTask else { return nil }
        let value = await revalidateTask.value
        self.revalidateTask = nil
        return value
    }

    /// Stale-while-revalidate :
    /// - disque **frais** (TTL, même empreinte credentials) → **pas** de réseau ;
    /// - disque périmé → sert le disque puis revalide en arrière-plan ;
    /// - `force:true` → inchangé (clear + réseau).
    public func load(force: Bool = false) async throws -> IPTVCatalogSnapshot {
        try await IPTVSignpost.interval("catalog.load") {
            if !force, let cached {
                AppLog.info("iptv", "catalog load path=memory")
                return cached
            }
            if force {
                revalidateTask?.cancel()
                revalidateTask = nil
                clearEPGMemoryAndDisk()
                catalogDiskCache.clear()
            }

            if !force, let fresh = catalogDiskCache.loadIfFresh() {
                storeCatalog(fresh)
                AppLog.info("iptv", "catalog load path=disk")
                return fresh
            }

            if !force, let stale = catalogDiskCache.loadStaleOrAny() {
                storeCatalog(stale)
                AppLog.info("iptv", "catalog load path=disk-stale")
                scheduleBackgroundRevalidation()
                return stale
            }

            do {
                let snapshot = try await fetchCatalogFromNetwork()
                storeCatalog(snapshot)
                persistCatalogWithoutEPG(snapshot)
                AppLog.info("iptv", "catalog load path=network")
                return snapshot
            } catch {
                if let cached {
                    AppLog.info("iptv", "catalog load path=failure-memory")
                    return cached
                }
                if let disk = catalogDiskCache.loadStaleOrAny() {
                    storeCatalog(disk)
                    AppLog.info("iptv", "catalog load path=failure-disk")
                    return disk
                }
                AppLog.info("iptv", "catalog load path=failure")
                throw error
            }
        }
    }

    private func scheduleBackgroundRevalidation() {
        revalidateTask?.cancel()
        revalidateTask = Task {
            do {
                let snapshot = try await self.fetchCatalogFromNetwork()
                guard !Task.isCancelled else { return nil }
                self.commitRevalidatedCatalog(snapshot)
                return snapshot
            } catch {
                AppLog.info("iptv", "catalog load path=revalidate-failure")
                return nil
            }
        }
    }

    private func commitRevalidatedCatalog(_ snapshot: IPTVCatalogSnapshot) {
        storeCatalog(snapshot)
        persistCatalogWithoutEPG(snapshot)
        AppLog.info("iptv", "catalog load path=network-revalidate")
    }

    private func fetchCatalogFromNetwork() async throws -> IPTVCatalogSnapshot {
        switch credentials.kind {
        case .xtream:
            // Pas d’EPG mondial au démarrage — uniquement catégories / chaînes.
            return try await loadXtream()
        case .m3u:
            // Idem M3U : catalogue seul ; EPG via prefetch / refresh borné.
            return try await loadM3U()
        }
    }

    private func persistCatalogWithoutEPG(_ snapshot: IPTVCatalogSnapshot) {
        var forDisk = snapshot
        forDisk.epgByChannel = [:]
        catalogDiskCache.save(forDisk)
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
        let epg = await fetchEPG(for: snapshot, prefer: prefer, force: force)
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

    /// M3U : URL de la playlist, le format est ignoré.
    /// Xtream : construit le chemin sans `authenticate()` — `get()` passerait par le breaker
    /// catalogue/EPG et un guide en échec bloquerait le zap.
    public func playbackURL(for channel: IPTVChannel, format: IPTVStreamFormat = .auto) async throws -> URL {
        switch credentials.kind {
        case .m3u:
            guard let url = channel.streamURL else { throw IPTVError.emptyPlaylist }
            return url
        case .xtream:
            guard let xtream else { throw IPTVError.incompleteCredentials }
            return try await xtream.livePlaybackURL(streamId: channel.apiStreamId, format: format)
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
        return try await withEPGNetworkSlot {
            _ = try await xtream.authenticate()
            return try await xtream.shortEPG(streamId: streamId, limit: limit)
        }
    }

    /// EPG à la demande pour les ids visibles (+ appelant ajoute les récents).
    /// Xtream / M3U : XMLTV téléchargé 1× / TTL, jointure locale sur le sous-ensemble demandé
    /// (changement de catégorie ≠ re-téléchargement). Une chaîne vue en liste (peu de programmes)
    /// est ré-extraite jusqu’à `limit`. Xtream : si l’index XMLTV n’est pas prêt, repli
    /// `get_short_epg` (12 max) en parallèle du chargement ; sinon, seulement les ids absents de l’index.
    public func prefetchShortEPG(for channelIds: [String], limit: Int = 2) async -> [String: [IPTVEPGEntry]] {
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        let ids = Array(channelIds.prefix(Self.maxCachedEPGChannels))
        guard !ids.isEmpty else { return [:] }

        if credentials.kind == .xtream, let pendingJoin = inflightXMLTVJoin {
            _ = await pendingJoin.value
        }
        if credentials.kind == .xtream, xmltvIndexPending() {
            return await prefetchXtreamShortEPGWhileXMLTVLoads(ids: ids, capped: capped)
        }

        let underCovered = ids.filter { (cached?.epgByChannel[$0]?.count ?? 0) < capped }
        if !underCovered.isEmpty {
            let fetched = await joinXMLTV(preferring: underCovered, limit: capped)
            applyEPGSlice(fetched, prefer: ids)
        }

        if credentials.kind == .m3u {
            return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
                guard let list = cached?.epgByChannel[id], !list.isEmpty else { return nil }
                return (id, Array(list.prefix(capped)))
            }, uniquingKeysWith: { first, _ in first })
        }

        var result: [String: [IPTVEPGEntry]] = [:]
        var covered: Set<String> = []
        covered.reserveCapacity(ids.count)
        for id in ids {
            if let list = cached?.epgByChannel[id], !list.isEmpty {
                result[id] = Array(list.prefix(capped))
                covered.insert(id)
            } else if !isAbsentFromXMLTVIndex(id) {
                covered.insert(id)
            }
        }

        let circuitOpen = !(await breaker.allowRequest())
        let fallbackIds = IPTVShortEPGFallback.channelIds(
            kind: .xtream,
            orderedIds: ids,
            coveredIds: covered,
            circuitOpen: circuitOpen
        )
        if !Task.isCancelled {
            let fallback = await fetchShortEPGFallback(
                fallbackIds,
                limit: capped,
                gate: nil,
                indexEpoch: nil
            )
            logShortEPGFallbackUsage(fallback)
            for (id, list) in fallback where !list.isEmpty {
                result[id] = list
            }
        }
        applyEPGSlice(result, prefer: ids)
        return Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
            guard let list = result[id] ?? cached?.epgByChannel[id], !list.isEmpty else { return nil }
            return (id, Array(list.prefix(capped)))
        }, uniquingKeysWith: { first, _ in first })
    }

    /// Index absent ou TTL dépassé : le repli ne doit pas attendre le téléchargement XMLTV.
    private func xmltvIndexPending(now: Date = Date()) -> Bool {
        if xmltvByEPGId == nil { return true }
        return epgPolicy.shouldRefresh(now: now, force: false, foregroundResume: false)
    }

    /// Xtream seulement. `get_short_epg` des sous-couvertes (12 max) pendant `joinXMLTV`.
    /// L’index, une fois commis, complète ou remplace le repli — pas une seconde requête sur un id couvert.
    private func prefetchXtreamShortEPGWhileXMLTVLoads(
        ids: [String],
        capped: Int
    ) async -> [String: [IPTVEPGEntry]] {
        var covered: Set<String> = []
        var underCovered: [String] = []
        covered.reserveCapacity(ids.count)
        underCovered.reserveCapacity(ids.count)
        for id in ids {
            if (cached?.epgByChannel[id]?.count ?? 0) >= capped {
                covered.insert(id)
            } else {
                underCovered.append(id)
            }
        }
        guard !underCovered.isEmpty, !Task.isCancelled else {
            return mergedEPGSlice(ids: ids, capped: capped, overlay: [:])
        }

        // Posé avant tout `await` : un second prefetch attend cette jointure, sans second repli.
        let epoch = xmltvIndexEpoch
        let gate = IPTVXMLTVSliceGate()
        let joinTask = Task { () -> [String: [IPTVEPGEntry]] in
            let slice = await self.publishXMLTVJoin(preferring: underCovered, limit: capped, gate: gate)
            await self.finishXMLTVJoin(slice, prefer: ids)
            return slice
        }
        inflightXMLTVJoin = joinTask

        let circuitOpen = !(await breaker.allowRequest())
        if Task.isCancelled {
            joinTask.cancel()
            _ = await joinTask.value
            return mergedEPGSlice(ids: ids, capped: capped, overlay: [:])
        }
        let fallbackIds = IPTVShortEPGFallback.channelIds(
            kind: .xtream,
            orderedIds: ids,
            coveredIds: covered,
            circuitOpen: circuitOpen
        )
        let fallback = await fetchShortEPGFallback(
            fallbackIds,
            limit: capped,
            gate: gate,
            indexEpoch: epoch
        )
        logShortEPGFallbackUsage(fallback)
        if Task.isCancelled {
            joinTask.cancel()
        }
        let snap = await gate.coverage()
        // Index déjà là, repli vide, ou annulation : un seul résultat fusionné (XMLTV remplace).
        if Task.isCancelled || snap.ready || fallback.isEmpty {
            let xmltv = await joinTask.value
            var merged = fallback
            for (id, list) in xmltv where !list.isEmpty {
                merged[id] = list
            }
            applyEPGSlice(merged, prefer: ids)
            return mergedEPGSlice(ids: ids, capped: capped, overlay: merged)
        }
        // Repli prêt pendant que le XMLTV charge encore : le store peut peindre tout de suite.
        // `finishXMLTVJoin` écrit ensuite le guide s’il est au moins aussi riche.
        applyEPGSliceIfRicher(fallback, prefer: ids, replaceOnTie: false)
        return mergedEPGSlice(ids: ids, capped: capped, overlay: fallback)
    }

    /// Pose la jointure sans écraser un guide déjà plus long. Libère l’attente des prefetch suivants.
    private func finishXMLTVJoin(_ slice: [String: [IPTVEPGEntry]], prefer: [String]) {
        inflightXMLTVJoin = nil
        applyEPGSliceIfRicher(slice, prefer: prefer, replaceOnTie: true)
    }

    /// `replaceOnTie` : le XMLTV remplace le repli de même longueur ; le repli ne remplace pas un XMLTV déjà posé.
    private func applyEPGSliceIfRicher(
        _ slice: [String: [IPTVEPGEntry]],
        prefer: [String],
        replaceOnTie: Bool
    ) {
        guard !slice.isEmpty else { return }
        var richer: [String: [IPTVEPGEntry]] = [:]
        richer.reserveCapacity(slice.count)
        for (id, list) in slice where !list.isEmpty {
            let have = cached?.epgByChannel[id]?.count ?? 0
            if list.count > have || (replaceOnTie && list.count == have) {
                richer[id] = list
            }
        }
        applyEPGSlice(richer, prefer: prefer)
    }

    private func publishXMLTVJoin(
        preferring prefer: [String],
        limit: Int,
        gate: IPTVXMLTVSliceGate
    ) async -> [String: [IPTVEPGEntry]] {
        if Task.isCancelled {
            await gate.publish([:])
            return [:]
        }
        let slice = await joinXMLTV(preferring: prefer, limit: limit)
        await gate.publish(slice)
        return slice
    }

    private func logShortEPGFallbackUsage(_ fallback: [String: [IPTVEPGEntry]]) {
        let count = fallback.values.reduce(0) { partial, list in
            partial + (list.isEmpty ? 0 : 1)
        }
        guard count > 0 else { return }
        AppLog.info("iptv", "epg absent cause=repli Xtream utilisé (\(count) chaînes)")
    }

    /// Repli séquentiel (gate `shortEPG` = 1). S’arrête si la tâche est annulée ou si le coupe-circuit s’ouvre.
    /// Si la jointure XMLTV se termine entre deux ids, les ids qu’elle couvre ne sont pas redemandés.
    private func fetchShortEPGFallback(
        _ ids: [String],
        limit: Int,
        gate: IPTVXMLTVSliceGate?,
        indexEpoch: UInt64?
    ) async -> [String: [IPTVEPGEntry]] {
        guard !ids.isEmpty else { return [:] }
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        var result: [String: [IPTVEPGEntry]] = [:]
        for id in ids {
            if Task.isCancelled { break }
            if !(await breaker.allowRequest()) { break }
            if (cached?.epgByChannel[id]?.count ?? 0) >= capped { continue }
            if let gate {
                let snap = await gate.coverage()
                if snap.ready {
                    if snap.ids.contains(id) || !isAbsentFromXMLTVIndex(id) { continue }
                } else if let indexEpoch, xmltvIndexEpoch != indexEpoch, !isAbsentFromXMLTVIndex(id) {
                    continue
                }
            }
            do {
                let list = try await shortEPGPerChannel(streamId: id, limit: capped)
                if !list.isEmpty { result[id] = list }
                if Task.isCancelled { break }
            } catch is CancellationError {
                break
            } catch {
                if Task.isCancelled { break }
            }
        }
        return result
    }

    private func mergedEPGSlice(
        ids: [String],
        capped: Int,
        overlay: [String: [IPTVEPGEntry]]
    ) -> [String: [IPTVEPGEntry]] {
        Dictionary(ids.compactMap { id -> (String, [IPTVEPGEntry])? in
            let over = overlay[id]
            let stored = cached?.epgByChannel[id]
            let list: [IPTVEPGEntry]?
            switch (over, stored) {
            case let (o?, s?) where s.count >= o.count:
                list = s
            case let (o?, _):
                list = o
            case let (nil, s?):
                list = s
            default:
                list = nil
            }
            guard let list, !list.isEmpty else { return nil }
            return (id, Array(list.prefix(capped)))
        }, uniquingKeysWith: { first, _ in first })
    }

    /// `get_short_epg` direct (sans lire le cache) — repli ciblé.
    private func shortEPGPerChannel(streamId: String, limit: Int) async throws -> [IPTVEPGEntry] {
        guard let xtream else { throw IPTVError.incompleteCredentials }
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        return try await withEPGNetworkSlot {
            try Task.checkCancellation()
            _ = try await xtream.authenticate()
            try Task.checkCancellation()
            return try await xtream.shortEPG(streamId: streamId, limit: capped)
        }
    }

    /// Now/next uniquement. N’attend pas `epgGate` (XMLTV peut le tenir pendant tout le téléchargement).
    /// Rate-limit hôte : déjà appliqué par `XtreamClient`. Timeout HTTP : `XtreamClient.shortEPGTimeout`.
    private func withEPGNetworkSlot<T: Sendable>(
        _ body: () async throws -> T
    ) async rethrows -> T {
        await shortEPGGate.acquire()
        do {
            let value = try await body()
            await shortEPGGate.release()
            return value
        } catch {
            await shortEPGGate.release()
            throw error
        }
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
        let loaded = try await playlist.loadPlaylist(credentials: credentials)
        playlistTvgURL = loaded.tvgURL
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
        prefer: [String],
        force: Bool
    ) async -> [String: [IPTVEPGEntry]] {
        await joinXMLTV(
            channels: snapshot.channels,
            preferring: prefer,
            limit: Self.maxProgrammesPerChannel,
            force: force
        )
    }

    /// Jointure locale. `limit` est plafonné par `maxProgrammesPerChannel` ; l’index en garde déjà autant.
    private func joinXMLTV(
        channels explicitChannels: [IPTVChannel]? = nil,
        preferring preferIds: [String],
        limit: Int,
        force: Bool = false
    ) async -> [String: [IPTVEPGEntry]] {
        let capped = min(max(limit, 1), Self.maxProgrammesPerChannel)
        guard let index = await ensureXMLTVIndex(force: force) else { return [:] }
        let channels = explicitChannels ?? cached?.channels ?? []
        let preferSet = Set(preferIds)
        let subset: [IPTVChannel]
        if preferSet.isEmpty {
            guard credentials.kind == .m3u else { return [:] }
            subset = Array(channels.prefix(Self.maxCachedEPGChannels))
        } else {
            subset = channels.filter { preferSet.contains($0.id) || preferSet.contains($0.apiStreamId) }
        }
        guard !subset.isEmpty else { return [:] }
        let matched = Self.pruneUpcoming(
            XMLTVParser.mapIndex(
                index,
                to: subset,
                directory: xmltvDirectory,
                matchKeyByChannelId: &matchKeyByChannelId
            ),
            limit: capped
        )
        AppLog.info("iptv", "xmltv jointure chaines=\(matched.count)")
        let keys = preferSet.isEmpty ? Set(subset.map(\.id)) : preferSet
        return Self.remapEPGKeys(matched, channels: subset, prefer: keys)
    }

    /// Rapport de jointure EPG (nil si pas de guide / catalogue).
    public func epgMatchReport() async -> IPTVEPGMatchReport? {
        guard let index = xmltvByEPGId, let channels = cached?.channels else { return nil }
        return XMLTVParser.matchReport(
            channels: channels,
            byXMLTV: index,
            directory: xmltvDirectory,
            matchKeyByChannelId: &matchKeyByChannelId
        )
    }

    /// Échéance du backoff XMLTV (`nil` si aucun échec en cours).
    public func xmltvRetryNotBefore() -> Date? {
        retryBackoff.notBefore
    }

    /// Minutes restantes du backoff XMLTV (`nil` si aucun échec en cours).
    public func xmltvRetryMinutesRemaining(now: Date = Date()) -> Int? {
        retryBackoff.retryMinutesRemaining(now: now)
    }

    /// `true` si un index XMLTV est déjà en mémoire (même périmé / en backoff).
    public func hasXMLTVIndex() -> Bool {
        xmltvByEPGId != nil
    }

    /// Tous les appelants concurrents attendent le même `Task`. Seul ce Task commit l’index.
    private func ensureXMLTVIndex(force: Bool = false) async -> [String: [IPTVEPGEntry]]? {
        let now = Date()
        if !force, let xmltvByEPGId, !epgPolicy.shouldRefresh(now: now, force: false, foregroundResume: false) {
            return xmltvByEPGId
        }
        if retryBackoff.shouldSkip(now: now, force: force) {
            return xmltvByEPGId
        }
        if let xmltvIndexTask {
            return await xmltvIndexTask.value
        }
        let generation = xmltvLoadGeneration
        let task = Task<[String: [IPTVEPGEntry]]?, Never> {
            await self.runXMLTVIndexLoad(force: force, generation: generation)
        }
        xmltvIndexTask = task
        defer {
            if xmltvLoadGeneration == generation {
                xmltvIndexTask = nil
            }
        }
        return await task.value
    }

    private func runXMLTVIndexLoad(force: Bool, generation: UInt64) async -> [String: [IPTVEPGEntry]]? {
        if generation != xmltvLoadGeneration { return xmltvByEPGId }
        guard cached != nil else { return nil }
        let now = Date()
        let fileURL: URL
        let fetchedAt: Date
        if !force, let hit = diskCache.loadIfFresh(now: now) {
            fileURL = hit.fileURL
            fetchedAt = hit.fetchedAt
        } else {
            let downloaded = await Self.downloadXMLTVFile(
                kind: credentials.kind,
                credentials: credentials,
                playlistTvgURL: playlistTvgURL,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                epgGate: epgGate,
                xtream: xtream,
                destination: diskCache.xmltvFileURL
            )
            guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
            guard let downloaded, diskCache.noteStoredFile(fetchedAt: now) else {
                retryBackoff.recordFailure(now: Date())
                return xmltvByEPGId
            }
            fileURL = downloaded
            fetchedAt = now
        }

        guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
        let options = XMLTVParseOptions(
            wantedChannelIds: resolvedWantedChannelIds(),
            wantedNames: resolvedWantedNames(),
            now: now,
            pastTolerance: 0,
            horizon: 36 * 3600,
            maxProgrammesPerChannel: Self.maxProgrammesPerChannel
        )
        let started = Date()
        let parsed = await Task.detached(priority: .utility) { () -> XMLTVIndexedParse in
            let parseURL: URL
            do {
                let prepared = try IPTVDecompress.gunzipIfNeeded(fileURL: fileURL)
                if prepared != fileURL {
                    do {
                        try IPTVEPGDiskCache.moveReplacement(from: prepared, to: fileURL)
                        parseURL = fileURL
                    } catch {
                        parseURL = prepared
                    }
                } else {
                    parseURL = fileURL
                }
            } catch {
                return XMLTVIndexedParse(index: [:], directory: .empty, hardFailed: true)
            }
            defer {
                if parseURL != fileURL {
                    try? FileManager.default.removeItem(at: parseURL)
                }
            }
            return XMLTVParser.parseIndexed(contentsOf: parseURL, options: options)
        }.value
        let elapsedMs = max(0, Int(Date().timeIntervalSince(started) * 1_000))
        let programmes = parsed.index.reduce(0) { $0 + $1.value.count }
        AppLog.info(
            "iptv",
            "xmltv parse \(elapsedMs)ms programmes=\(programmes) chaines=\(parsed.index.count)"
        )
        guard generation == xmltvLoadGeneration else { return xmltvByEPGId }
        if parsed.hardFailed {
            diskCache.clear()
            retryBackoff.recordFailure(now: Date())
            return xmltvByEPGId
        }
        let fileSize = Self.fileByteCount(fileURL) ?? 0
        if programmes == 0, fileSize > 0 {
            let head = Self.firstBytesHex(fileURL, count: 4)
            AppLog.warning(
                "iptv",
                "xmltv 0 programme fichier non vide size=\(fileSize) head=\(head)"
            )
            retryBackoff.recordFailure(now: Date())
            return xmltvByEPGId
        }
        xmltvByEPGId = parsed.index
        xmltvDirectory = parsed.directory
        matchKeyByChannelId = [:]
        xmltvIndexEpoch &+= 1
        epgPolicy.markedFetched(at: fetchedAt)
        retryBackoff.recordSuccess()
        return parsed.index
    }

    private func storeCatalog(_ snapshot: IPTVCatalogSnapshot) {
        cached = snapshot
        wantedXMLTVChannelIds = Self.xmltvWantedChannelIds(from: snapshot.channels)
        wantedXMLTVNames = Self.xmltvWantedNames(from: snapshot.channels)
        matchKeyByChannelId = [:]
        var byId: [String: IPTVChannel] = [:]
        byId.reserveCapacity(snapshot.channels.count * 2)
        for channel in snapshot.channels {
            byId[channel.id] = channel
            let api = channel.apiStreamId
            if !api.isEmpty { byId[api] = channel }
        }
        channelsByLookupId = byId
    }

    private func resolvedWantedChannelIds() -> Set<String> {
        if let wantedXMLTVChannelIds { return wantedXMLTVChannelIds }
        let built = Self.xmltvWantedChannelIds(from: cached?.channels ?? [])
        wantedXMLTVChannelIds = built
        return built
    }

    private func resolvedWantedNames() -> Set<String> {
        if let wantedXMLTVNames { return wantedXMLTVNames }
        let built = Self.xmltvWantedNames(from: cached?.channels ?? [])
        wantedXMLTVNames = built
        return built
    }

    /// Ids XMLTV à conserver : `epgChannelId` non vides + ids de chaînes, une fois par catalogue.
    private static func xmltvWantedChannelIds(from channels: [IPTVChannel]) -> Set<String> {
        var ids: Set<String> = []
        ids.reserveCapacity(channels.count * 2)
        for channel in channels {
            if let epg = channel.epgChannelId?.trimmingCharacters(in: .whitespacesAndNewlines), !epg.isEmpty {
                ids.insert(epg.lowercased())
            }
            let local = channel.id.strippingDuplicateSuffixForEPG()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !local.isEmpty { ids.insert(local.lowercased()) }
            let api = channel.apiStreamId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !api.isEmpty { ids.insert(api.lowercased()) }
        }
        return ids
    }

    private static func xmltvWantedNames(from channels: [IPTVChannel]) -> Set<String> {
        var names: Set<String> = []
        names.reserveCapacity(channels.count)
        for channel in channels {
            let norm = IPTVChannelNameNormalizer.normalize(channel.name)
            if !norm.isEmpty { names.insert(norm) }
        }
        return names
    }

    private func isAbsentFromXMLTVIndex(_ id: String) -> Bool {
        guard let index = xmltvByEPGId else { return true }
        if index[id.lowercased()] != nil { return false }
        if let cached = matchKeyByChannelId[id] {
            if let key = cached, index[key] != nil { return false }
            return true
        }
        guard let channel = channelsByLookupId[id] else { return true }
        let resolved = XMLTVParser.resolveMatchKey(for: channel, in: index, directory: xmltvDirectory)
        matchKeyByChannelId[channel.id] = resolved.key
        if channel.apiStreamId != channel.id {
            matchKeyByChannelId[channel.apiStreamId] = resolved.key
        }
        return resolved.key == nil
    }

    private func clearEPGMemoryAndDisk() {
        xmltvLoadGeneration &+= 1
        xmltvByEPGId = nil
        xmltvDirectory = .empty
        matchKeyByChannelId = [:]
        xmltvIndexTask = nil
        epgPolicy = IPTVEPGCachePolicy()
        diskCache.clear()
    }

    private static func fileByteCount(_ url: URL) -> Int? {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize { return size }
        guard let raw = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] else { return nil }
        if let number = raw as? NSNumber { return number.intValue }
        if let int = raw as? Int { return int }
        return nil
    }

    private static func firstBytesHex(_ url: URL, count: Int) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url),
              let data = try? handle.read(upToCount: count) else {
            return ""
        }
        try? handle.close()
        return data.map { String(format: "%02x", $0) }.joined()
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

    /// Réseau seul : le parse n’est pas dans ce créneau. Le gate est relâché avant le retour.
    private static func downloadXMLTVFile(
        kind: IPTVSourceKind,
        credentials: IPTVCredentials,
        playlistTvgURL: URL?,
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        epgGate: IPTVEPGFetchGate,
        xtream: XtreamClient?,
        destination: URL
    ) async -> URL? {
        switch kind {
        case .xtream:
            guard xtream != nil else { return nil }
        case .m3u:
            guard m3uXMLTVURL(credentials: credentials, playlistTvgURL: playlistTvgURL) != nil else { return nil }
        }
        await epgGate.acquire()
        let saved: URL?
        switch kind {
        case .xtream:
            saved = await downloadXtreamXMLTV(xtream: xtream)
        case .m3u:
            saved = await downloadM3UXMLTV(
                credentials: credentials,
                playlistTvgURL: playlistTvgURL,
                session: session,
                rateLimiter: rateLimiter,
                breaker: breaker,
                destination: destination
            )
        }
        await epgGate.release()
        return saved
    }

    private static func downloadXtreamXMLTV(xtream: XtreamClient?) async -> URL? {
        guard let xtream else { return nil }
        do {
            _ = try await xtream.authenticate()
            return try await xtream.xmltvDownload()
        } catch {
            return nil
        }
    }

    private static func downloadM3UXMLTV(
        credentials: IPTVCredentials,
        playlistTvgURL: URL?,
        session: URLSession,
        rateLimiter: IPTVHostRateLimiter,
        breaker: IPTVCircuitBreaker,
        destination: URL
    ) async -> URL? {
        guard let url = m3uXMLTVURL(credentials: credentials, playlistTvgURL: playlistTvgURL) else { return nil }
        do {
            guard await breaker.allowRequest() else { return nil }
            await rateLimiter.waitIfNeeded(host: url.host ?? "iptv")
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            let (tempURL, response) = try await session.download(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let retryAfter = IPTVStreamBanSignal.retryAfter(from: response)
            if IPTVStreamBanSignal.isImmediateTripStatus(status) || !(200..<300).contains(status) {
                try? FileManager.default.removeItem(at: tempURL)
                await breaker.recordFailure(statusCode: status, retryAfter: retryAfter)
                return nil
            }
            do {
                try IPTVEPGDiskCache.moveReplacement(from: tempURL, to: destination)
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                await breaker.recordFailure(statusCode: status, retryAfter: nil)
                return nil
            }
            await breaker.recordSuccess()
            return destination
        } catch {
            return nil
        }
    }

    private static func m3uXMLTVURL(credentials: IPTVCredentials, playlistTvgURL: URL?) -> URL? {
        if let raw = credentials.epgURL?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            return URL(string: raw)
        }
        return playlistTvgURL
    }
}

/// Jointure XMLTV lancée en parallèle du repli : ids déjà remplis = pas un second `get_short_epg`.
private actor IPTVXMLTVSliceGate {
    private var covered: Set<String>?

    func publish(_ slice: [String: [IPTVEPGEntry]]) {
        var ids: Set<String> = []
        ids.reserveCapacity(slice.count)
        for (id, list) in slice where !list.isEmpty {
            ids.insert(id)
        }
        covered = ids
    }

    func coverage() -> (ready: Bool, ids: Set<String>) {
        (covered != nil, covered ?? [])
    }
}

/// Journal IPTVKit (le module ne voit pas l’`AppLog` de l’app). Redacte les secrets ; pas d’URL complète.
enum AppLog {
    static func info(_ tag: String, _ message: String) {
        print("I \(tag): \(redact(message))")
    }

    static func warning(_ tag: String, _ message: String) {
        print("W \(tag): \(redact(message))")
    }

    static func redact(_ message: String) -> String {
        var text = message
        let patterns = [
            (#"(?i)(https?://)([^/\s:@]+):([^/\s@]+)@"#, "$1***:***@"),
            (#"(?i)/(live|movie|series)/[^/\s]+/[^/\s]+/"#, "/$1/***/***/"),
            (#"(?i)(username|password|authKey|auth|token|bearer|api[_-]?key)=([^&\s"']+)"#, "$1=***"),
        ]
        for (pattern, template) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
        }
        return text
    }
}

private extension String {
    func strippingDuplicateSuffixForEPG() -> String {
        guard let hash = lastIndex(of: "#") else { return self }
        let after = self[index(after: hash)...]
        guard !after.isEmpty, after.allSatisfy(\.isNumber) else { return self }
        return String(self[..<hash])
    }
}
