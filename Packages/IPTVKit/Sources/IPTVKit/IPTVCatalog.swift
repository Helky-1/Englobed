import Foundation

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
    /// Plafond clés dans l’index XMLTV retenu en mémoire actor (après parse filtré).
    public static let maxXMLTVIndexChannels = 10_000

    let credentials: IPTVCredentials
    let session: URLSession
    let rateLimiter: IPTVHostRateLimiter
    let breaker: IPTVCircuitBreaker
    /// Téléchargement XMLTV (gros fichier). Le now/next ne passe pas par ce gate.
    let epgGate: IPTVEPGFetchGate
    /// `get_short_epg` du lecteur : concurrence 1, indépendant d’un XMLTV en cours.
    let shortEPGGate: IPTVEPGFetchGate
    let xtream: XtreamClient?
    let playlist: PlaylistLoader
    let diskCache: IPTVEPGDiskCache
    let catalogDiskCache: IPTVCatalogDiskCache
    /// Catalogue SQLite paginé (écrit en parallèle du plist SWR).
    public let indexedCatalog: IPTVIndexedCatalogStore
    var epgPolicy = IPTVEPGCachePolicy()
    var retryBackoff = IPTVEPGRetryBackoff()
    var cached: IPTVCatalogSnapshot?
    /// `url-tvg` lu dans l’en-tête M3U. Pas le texte de la playlist.
    var playlistTvgURL: URL?
    /// Index programmes par id XMLTV (minuscules), après un seul parse filtré.
    var xmltvByEPGId: [String: [IPTVEPGEntry]]?
    /// Commit d’index. Le repli Xtream s’arrête sur les ids que ce nouvel index couvre.
    var xmltvIndexEpoch: UInt64 = 0
    /// Annuaire `<channel>` / display-name du dernier guide parsé.
    var xmltvDirectory: XMLTVChannelDirectory = .empty
    /// Un seul chargement / parse partagé par tous les appelants concurrents.
    var xmltvIndexTask: Task<[String: [IPTVEPGEntry]]?, Never>?
    /// Repli Xtream déjà lancé : les prefetch suivants attendent cette jointure au lieu d’un second `get_short_epg`.
    var inflightXMLTVJoin: Task<[String: [IPTVEPGEntry]], Never>?
    /// Incrémenté quand le cache EPG est invalidé, pour ignorer un parse déjà lancé.
    var xmltvLoadGeneration: UInt64 = 0
    /// `epgChannelId` + ids de chaînes, construit une fois par catalogue.
    var wantedXMLTVChannelIds: Set<String>?
    /// Noms catalogue normalisés, une fois par catalogue.
    var wantedXMLTVNames: Set<String>?
    /// Id chaîne → clé XMLTV (minuscules), ou `nil` si non matché — une fois par (catalogue, guide).
    var matchKeyByChannelId: [String: String?] = [:]
    /// Index O(1) id / apiStreamId → chaîne (catalogue courant).
    var channelsByLookupId: [String: IPTVChannel] = [:]
    /// Revalidation SWR en cours (périmé → réseau hors chemin critique).
    var revalidateTask: Task<IPTVCatalogSnapshot?, Never>?

    public init(
        credentials: IPTVCredentials,
        session: URLSession = .shared,
        rateLimiter: IPTVHostRateLimiter = IPTVHostRateLimiter(),
        breaker: IPTVCircuitBreaker = IPTVCircuitBreaker(),
        epgGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1),
        shortEPGGate: IPTVEPGFetchGate = IPTVEPGFetchGate(maxConcurrent: 1),
        diskCache: IPTVEPGDiskCache? = nil,
        catalogDiskCache: IPTVCatalogDiskCache? = nil,
        indexedCatalog: IPTVIndexedCatalogStore? = nil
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
        self.indexedCatalog = indexedCatalog ?? IPTVIndexedCatalogStore(credentials: credentials)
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
                await clearIndexedCatalog()
            }

            if !force, let fresh = catalogDiskCache.loadIfFresh() {
                storeCatalog(fresh)
                await ensureIndexedCatalog(fresh)
                AppLog.info("iptv", "catalog load path=disk")
                return fresh
            }

            if !force, let stale = catalogDiskCache.loadStaleOrAny() {
                storeCatalog(stale)
                await ensureIndexedCatalog(stale)
                AppLog.info("iptv", "catalog load path=disk-stale")
                scheduleBackgroundRevalidation()
                return stale
            }

            do {
                let snapshot = try await fetchCatalogFromNetwork()
                storeCatalog(snapshot)
                await persistCatalogWithoutEPG(snapshot)
                AppLog.info("iptv", "catalog load path=network")
                return snapshot
            } catch {
                if let cached {
                    // Ex. après force : index SQLite vidé, réseau KO → resync depuis la mémoire.
                    await ensureIndexedCatalog(cached)
                    AppLog.info("iptv", "catalog load path=failure-memory")
                    return cached
                }
                if let disk = catalogDiskCache.loadStaleOrAny() {
                    storeCatalog(disk)
                    await ensureIndexedCatalog(disk)
                    AppLog.info("iptv", "catalog load path=failure-disk")
                    return disk
                }
                AppLog.info("iptv", "catalog load path=failure")
                throw error
            }
        }
    }

    func scheduleBackgroundRevalidation() {
        revalidateTask?.cancel()
        revalidateTask = Task {
            do {
                let snapshot = try await self.fetchCatalogFromNetwork()
                guard !Task.isCancelled else { return nil }
                await self.commitRevalidatedCatalog(snapshot)
                return snapshot
            } catch {
                AppLog.info("iptv", "catalog load path=revalidate-failure")
                return nil
            }
        }
    }

    func commitRevalidatedCatalog(_ snapshot: IPTVCatalogSnapshot) async {
        storeCatalog(snapshot)
        await persistCatalogWithoutEPG(snapshot)
        AppLog.info("iptv", "catalog load path=network-revalidate")
    }

    func fetchCatalogFromNetwork() async throws -> IPTVCatalogSnapshot {
        switch credentials.kind {
        case .xtream:
            // Pas d’EPG mondial au démarrage — uniquement catégories / chaînes.
            return try await loadXtream()
        case .m3u:
            // Idem M3U : catalogue seul ; EPG via prefetch / refresh borné.
            return try await loadM3U()
        }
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

    // MARK: - Catalogue (Xtream / M3U)

    func loadXtream() async throws -> IPTVCatalogSnapshot {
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

    func loadM3U() async throws -> IPTVCatalogSnapshot {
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

    func storeCatalog(_ snapshot: IPTVCatalogSnapshot) {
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

    func clearEPGMemoryAndDisk() {
        xmltvLoadGeneration &+= 1
        xmltvByEPGId = nil
        xmltvDirectory = .empty
        matchKeyByChannelId = [:]
        xmltvIndexTask = nil
        epgPolicy = IPTVEPGCachePolicy()
        diskCache.clear()
    }
}
