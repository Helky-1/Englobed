import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Memory + optional disk cache for catalog JSON pages (Home / Discover).
/// Soft TTL serves fresh; past soft TTL still serves stale (SWR) while a refresh runs.
final class CatalogPageCache: @unchecked Sendable {
    static let shared = CatalogPageCache()
    private let lock = NSLock()
    private var memory: [String: (metas: [StremioMeta], at: Date)] = [:]
    /// Soft: treat as fresh. Hard: still usable as stale from memory/disk.
    private let softTTL: TimeInterval = 10 * 60
    private let hardTTL: TimeInterval = 24 * 60 * 60
    private let directory: URL?

    enum Hit {
        case fresh([StremioMeta])
        case stale([StremioMeta])
    }

    private struct DiskPayload: Codable {
        var metas: [StremioMeta]
        var at: Date
    }

    init(
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    ) {
        if let root = cachesDirectory {
            let dir = root.appendingPathComponent("EnglobeD/catalogs", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            directory = dir
        } else {
            directory = nil
        }
    }

    func get(_ url: URL) -> Hit? {
        let key = url.absoluteString
        lock.lock()
        defer { lock.unlock() }
        if let hit = memory[key] {
            let age = Date().timeIntervalSince(hit.at)
            if age < softTTL { return .fresh(hit.metas) }
            if age < hardTTL { return .stale(hit.metas) }
        }
        if let disk = loadDiskLocked(key: key) {
            memory[key] = (disk.metas, disk.at)
            let age = Date().timeIntervalSince(disk.at)
            if age < softTTL { return .fresh(disk.metas) }
            if age < hardTTL { return .stale(disk.metas) }
        }
        return nil
    }

    func set(_ url: URL, metas: [StremioMeta]) {
        store(url, metas: metas, at: Date())
    }

    /// Horodatage choisi par l’appelant (tests SWR : frais / périmé / expiré).
    func store(_ url: URL, metas: [StremioMeta], at: Date) {
        let key = url.absoluteString
        lock.lock()
        memory[key] = (metas, at)
        saveDiskLocked(key: key, metas: metas, at: at)
        lock.unlock()
    }

    func clear() {
        lock.lock()
        memory.removeAll()
        if let directory {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        lock.unlock()
    }

    private func diskURL(for key: String) -> URL? {
        guard let directory else { return nil }
        let digest = key.data(using: .utf8).map { data -> String in
            var hash: UInt64 = 5381
            for byte in data { hash = ((hash << 5) &+ hash) &+ UInt64(byte) }
            return String(hash, radix: 16)
        } ?? "unknown"
        return directory.appendingPathComponent("\(digest).json")
    }

    private func loadDiskLocked(key: String) -> DiskPayload? {
        guard let url = diskURL(for: key),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(DiskPayload.self, from: data)
        else { return nil }
        return payload
    }

    private func saveDiskLocked(key: String, metas: [StremioMeta], at: Date) {
        guard let url = diskURL(for: key) else { return }
        let payload = DiskPayload(metas: metas, at: at)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

public struct LiveCatalogService: CatalogService, Sendable {
    /// Aligné sur `HomeCatalogFetchPolicy.home.globalConcurrency` (tests / docs).
    public static let homeFetchConcurrency = HomeCatalogFetchPolicy.home.globalConcurrency

    private let session: URLSession
    private let timeout: TimeInterval
    private let homePolicy: HomeCatalogFetchPolicy
    private let cache: CatalogPageCache

    public init(
        session: URLSession = .shared,
        timeout: TimeInterval = 20,
        homeConcurrency: Int = LiveCatalogService.homeFetchConcurrency
    ) {
        self.init(
            session: session,
            timeout: timeout,
            homePolicy: HomeCatalogFetchPolicy(
                globalConcurrency: homeConcurrency,
                perHostConcurrency: HomeCatalogFetchPolicy.home.perHostConcurrency,
                timeout: HomeCatalogFetchPolicy.home.timeout,
                retryFailedOnce: HomeCatalogFetchPolicy.home.retryFailedOnce
            ),
            cache: .shared
        )
    }

    /// Cache isolé (tests). L’init public reste sur le cache partagé.
    init(
        session: URLSession,
        timeout: TimeInterval,
        homeConcurrency: Int,
        cache: CatalogPageCache
    ) {
        self.init(
            session: session,
            timeout: timeout,
            homePolicy: HomeCatalogFetchPolicy(
                globalConcurrency: homeConcurrency,
                perHostConcurrency: HomeCatalogFetchPolicy.home.perHostConcurrency,
                timeout: min(timeout, HomeCatalogFetchPolicy.home.timeout),
                retryFailedOnce: true
            ),
            cache: cache
        )
    }

    init(
        session: URLSession,
        timeout: TimeInterval,
        homePolicy: HomeCatalogFetchPolicy,
        cache: CatalogPageCache
    ) {
        self.session = session
        self.timeout = timeout
        self.homePolicy = homePolicy
        self.cache = cache
    }

    public func clearCache() {
        cache.clear()
    }

    public func homeRows(addons: [InstalledAddon]) async -> [CatalogRow] {
        var latest: [Int: CatalogRow] = [:]
        for await item in homeRowsStream(addons: addons) where item.hasItems {
            latest[item.order] = item.row
        }
        return latest.keys.sorted().compactMap { latest[$0] }
    }

    public func homeRowsStream(addons: [InstalledAddon]) -> AsyncStream<HomeCatalogEmission> {
        AsyncStream { continuation in
            let task = Task {
                defer { continuation.finish() }
                struct Job: Sendable {
                    let order: Int
                    let addon: InstalledAddon
                    let catalog: AddonCatalog
                }
                var jobs: [Job] = []
                var order = 0
                for addon in addons {
                    let catalogs = (addon.manifest.catalogs ?? []).filter(\.isHomeEligible)
                    for catalog in catalogs {
                        jobs.append(Job(order: order, addon: addon, catalog: catalog))
                        order += 1
                    }
                }

                // Toutes les tâches démarrent : le cache yield sans gate ; seul le réseau
                // prend un permis (global + par hôte). Plus de file FIFO qui bloque les
                // catalogues rapides derrière des addons lents/morts.
                let gate = HomeCatalogNetworkGate(policy: self.homePolicy)
                await withTaskGroup(of: Void.self) { group in
                    for job in jobs {
                        group.addTask {
                            await self.yieldHomeRow(
                                order: job.order,
                                addon: job.addon,
                                catalog: job.catalog,
                                gate: gate,
                                continuation: continuation
                            )
                        }
                    }
                    await group.waitForAll()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Accueil seulement : périmé → émission immédiate, puis rafraîchissement sous gate.
    /// `catalogPage` / la recherche passent par `fetch`, qui attend encore le réseau.
    private func yieldHomeRow(
        order: Int,
        addon: InstalledAddon,
        catalog: AddonCatalog,
        gate: HomeCatalogNetworkGate,
        continuation: AsyncStream<HomeCatalogEmission>.Continuation
    ) async {
        guard !Task.isCancelled else { return }
        guard let url = AddonURLBuilder.catalog(
            base: addon.baseURL,
            type: catalog.type,
            catalogID: catalog.id,
            search: nil,
            skip: nil
        ) else {
            emit(
                order: order,
                addon: addon,
                catalog: catalog,
                metas: [],
                source: .failed,
                detail: "URL catalogue invalide",
                continuation: continuation
            )
            return
        }

        let host = addon.baseURL
        switch cache.get(url) {
        case .fresh(let metas):
            emit(
                order: order,
                addon: addon,
                catalog: catalog,
                metas: metas,
                source: metas.isEmpty ? .empty : .cacheFresh,
                detail: metas.isEmpty ? "cache frais vide" : nil,
                continuation: continuation
            )
        case .stale(let metas):
            emit(
                order: order,
                addon: addon,
                catalog: catalog,
                metas: metas,
                source: metas.isEmpty ? .empty : .cacheStale,
                detail: metas.isEmpty ? "cache périmé vide" : nil,
                continuation: continuation
            )
            guard !Task.isCancelled, !metas.isEmpty else { return }
            // Outer nil = annulé en file ; inner failed = échec HTTP (garde le stale déjà émis).
            let permit = await gate.withPermit(host: host) {
                await self.refreshNetworkDetailed(url: url, timeout: self.homePolicy.timeout)
            }
            guard let permit, case .ok(let body) = permit, body != metas, !body.isEmpty else { return }
            emit(
                order: order,
                addon: addon,
                catalog: catalog,
                metas: body,
                source: .network,
                continuation: continuation
            )
        case nil:
            let first = await gate.withPermit(host: host) {
                await self.refreshNetworkDetailed(url: url, timeout: self.homePolicy.timeout)
            }
            guard !Task.isCancelled, let first else { return }
            switch first {
            case .ok(let metas):
                emit(
                    order: order,
                    addon: addon,
                    catalog: catalog,
                    metas: metas,
                    source: metas.isEmpty ? .empty : .network,
                    detail: metas.isEmpty ? "réponse réseau sans metas" : nil,
                    continuation: continuation
                )
                return
            case .failed(let reason):
                // Échec réseau : reprise une fois en arrière-plan (ne retient plus la file).
                if homePolicy.retryFailedOnce {
                    let retry = await gate.withPermit(host: host) {
                        await self.refreshNetworkDetailed(url: url, timeout: self.homePolicy.timeout)
                    }
                    guard !Task.isCancelled, let retry else { return }
                    switch retry {
                    case .ok(let metas):
                        emit(
                            order: order,
                            addon: addon,
                            catalog: catalog,
                            metas: metas,
                            source: metas.isEmpty ? .empty : .network,
                            detail: metas.isEmpty ? "réponse réseau sans metas (après retry)" : nil,
                            continuation: continuation
                        )
                        return
                    case .failed(let retryReason):
                        emit(
                            order: order,
                            addon: addon,
                            catalog: catalog,
                            metas: [],
                            source: .failed,
                            detail: retryReason,
                            continuation: continuation
                        )
                        return
                    }
                }
                emit(
                    order: order,
                    addon: addon,
                    catalog: catalog,
                    metas: [],
                    source: .failed,
                    detail: reason,
                    continuation: continuation
                )
            }
        }
    }

    private func emit(
        order: Int,
        addon: InstalledAddon,
        catalog: AddonCatalog,
        metas: [StremioMeta],
        source: HomeCatalogSource,
        detail: String? = nil,
        continuation: AsyncStream<HomeCatalogEmission>.Continuation
    ) {
        guard !Task.isCancelled else { return }
        let row = CatalogRow(
            id: "\(addon.id):\(catalog.catalogKey)",
            title: catalog.name ?? catalog.id,
            addonName: addon.manifest.name,
            baseURL: addon.baseURL,
            catalogType: catalog.type,
            catalogID: catalog.id,
            metas: metas
        )
        continuation.yield(HomeCatalogEmission(order: order, row: row, source: source, detail: detail))
    }

    public func catalogPage(
        baseURL: String,
        type: String,
        catalogID: String,
        skip: Int,
        extras: [String: String] = [:]
    ) async -> [StremioMeta] {
        guard let url = AddonURLBuilder.catalog(
            base: baseURL,
            type: type,
            catalogID: catalogID,
            search: nil,
            skip: skip > 0 ? skip : nil,
            extras: extras
        ) else { return [] }
        return await fetch(url: url)
    }

    public func search(query: String, addons: [InstalledAddon]) async -> [StremioMeta] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        struct Job: Sendable {
            let order: Int
            let addon: InstalledAddon
            let catalog: AddonCatalog
        }
        var jobs: [Job] = []
        var order = 0
        for addon in addons {
            for catalog in addon.manifest.catalogs ?? [] where catalog.isSearchEligible {
                jobs.append(Job(order: order, addon: addon, catalog: catalog))
                order += 1
            }
        }

        // Comme l'Accueil : le cache répond sans gate, seul le réseau prend un permis
        // (global + par hôte) avec une reprise après échec. Sans ça, les catalogues
        // d'un hôte saturé expirent silencieusement dans la file URLSession.
        let gate = HomeCatalogNetworkGate(policy: homePolicy)
        var results: [(order: Int, metas: [StremioMeta])] = []
        await withTaskGroup(of: (Int, [StremioMeta]).self) { group in
            for job in jobs {
                group.addTask {
                    let metas = await self.fetchSearchCatalog(
                        addon: job.addon,
                        catalog: job.catalog,
                        search: trimmed,
                        gate: gate
                    )
                    return (job.order, metas)
                }
            }
            for await item in group {
                results.append((item.0, item.1))
            }
        }

        var seen = Set<String>()
        var merged: [StremioMeta] = []
        for (_, metas) in results.sorted(by: { $0.order < $1.order }) {
            for meta in metas where seen.insert(meta.id).inserted {
                merged.append(meta)
            }
        }
        return merged
    }

    /// Page de recherche d'un catalogue : cache d'abord, réseau sous gate sinon.
    private func fetchSearchCatalog(
        addon: InstalledAddon,
        catalog: AddonCatalog,
        search: String,
        gate: HomeCatalogNetworkGate
    ) async -> [StremioMeta] {
        guard let url = AddonURLBuilder.catalog(
            base: addon.baseURL,
            type: catalog.type,
            catalogID: catalog.id,
            search: search,
            skip: nil
        ) else { return [] }
        let host = addon.baseURL
        switch cache.get(url) {
        case .fresh(let metas):
            return metas
        case .stale(let metas):
            // Recherche : attendre le réseau (comme `fetch`), repli sur le périmé si échec.
            return await refreshGated(url: url, host: host, gate: gate) ?? metas
        case nil:
            return await refreshGated(url: url, host: host, gate: gate) ?? []
        }
    }

    /// Réseau sous permis (global + par hôte), avec une reprise après échec comme l'Accueil.
    /// `nil` = échec (ou annulation en file d'attente).
    private func refreshGated(url: URL, host: String, gate: HomeCatalogNetworkGate) async -> [StremioMeta]? {
        let first = await gate.withPermit(host: host) {
            await self.refreshNetworkDetailed(url: url, timeout: self.timeout)
        }
        guard let first else { return nil }
        switch first {
        case .ok(let metas):
            return metas
        case .failed:
            guard homePolicy.retryFailedOnce else { return nil }
            let retry = await gate.withPermit(host: host) {
                await self.refreshNetworkDetailed(url: url, timeout: self.timeout)
            }
            guard let retry else { return nil }
            switch retry {
            case .ok(let metas): return metas
            case .failed: return nil
            }
        }
    }

    private func fetch(url: URL) async -> [StremioMeta] {
        switch cache.get(url) {
        case .fresh(let metas):
            return metas
        case .stale(let metas):
            // Découvrir / recherche : attendre le réseau. L’Accueil émet le périmé
            // tout de suite via `yieldHomeRow`, sans passer par ici.
            if let refreshed = await refreshNetwork(url: url) {
                return refreshed
            }
            return metas
        case nil:
            return await refreshNetwork(url: url) ?? []
        }
    }

    /// `nil` = échec réseau / HTTP ; tableau vide = catalogue valide sans meta.
    private func refreshNetwork(url: URL, timeout: TimeInterval? = nil) async -> [StremioMeta]? {
        switch await refreshNetworkDetailed(url: url, timeout: timeout) {
        case .ok(let metas): return metas
        case .failed: return nil
        }
    }

    private enum NetworkCatalogResult: Sendable {
        case ok([StremioMeta])
        case failed(String)
    }

    /// Même fetch que `refreshNetwork`, avec raison d’échec pour le diagnostic Accueil.
    private func refreshNetworkDetailed(url: URL, timeout: TimeInterval? = nil) async -> NetworkCatalogResult {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout ?? self.timeout
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                return .failed("HTTP \(status)")
            }
            do {
                let metas = try JSONDecoder().decode(CatalogResponse.self, from: data).metas
                cache.set(url, metas: metas)
                return .ok(metas)
            } catch {
                return .failed("JSON invalide")
            }
        } catch let error as URLError {
            return .failed(urlErrorDetail(error))
        } catch {
            return .failed("échec réseau")
        }
    }

    private func urlErrorDetail(_ error: URLError) -> String {
        switch error.code {
        case .timedOut: return "timeout"
        case .notConnectedToInternet: return "hors ligne"
        case .cannotFindHost, .dnsLookupFailed: return "hôte introuvable"
        case .cannotConnectToHost: return "connexion refusée"
        case .networkConnectionLost: return "connexion perdue"
        case .cancelled: return "annulé"
        default: return "URLError \(error.code.rawValue)"
        }
    }
}

public final class LiveMetaService: MetaService, @unchecked Sendable {
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: (meta: StremioMeta, at: Date)] = [:]
    private let ttl: TimeInterval = 3 * 60
    /// Parallel addon probes for series (bounded).
    private let seriesConcurrency = 3

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func clearCache() {
        lock.withLock { memory.removeAll() }
    }

    public func meta(type: String, id: String, addons: [InstalledAddon]) async throws -> StremioMeta {
        let key = "\(type):\(id)"
        if let cached = lock.withLock({ () -> StremioMeta? in
            guard let hit = memory[key], Date().timeIntervalSince(hit.at) < ttl else { return nil }
            return hit.meta
        }) {
            return cached
        }

        // Pour les séries, la bitfield `state.watched` est indexée sur l’ordre Cinemeta :
        // on privilégie la meta avec le plus d’épisodes (Cinemeta en tie-break), pas le 1er addon.
        let isSeries = type.caseInsensitiveCompare("series") == .orderedSame
        if !isSeries {
            for addon in addons where addon.manifest.supports(resource: "meta", type: type, id: id) {
                if let meta = await fetchMeta(type: type, id: id, addon: addon) {
                    lock.withLock { memory[key] = (meta, Date()) }
                    return meta
                }
            }
            throw StremioAPIError(message: "Fiche introuvable")
        }

        guard var best = await fetchBestSeriesMeta(id: id, addons: addons) else {
            throw StremioAPIError(message: "Fiche introuvable")
        }

        // Addon TMDB / autre préfixe : re-fetch via imdb_id pour aligner ids vidéo
        // sur la bitfield bibliothèque Stremio (presque toujours `tt…:S:E`).
        if let imdb = best.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !imdb.isEmpty,
           imdb != best.id {
            let imdbKey = "\(type):\(imdb)"
            if let cachedIMDB = lock.withLock({ () -> StremioMeta? in
                guard let hit = memory[imdbKey], Date().timeIntervalSince(hit.at) < ttl else { return nil }
                return hit.meta
            }) {
                best = cachedIMDB
            } else if let richer = await fetchBestSeriesMeta(id: imdb, addons: addons) {
                lock.withLock { memory[imdbKey] = (richer, Date()) }
                best = richer
            }
        }

        lock.withLock { memory[key] = (best, Date()) }
        return best
    }

    /// Meta série la mieux scorée — probes parallèles bornés, arrêt dès Cinemeta-quality.
    private func fetchBestSeriesMeta(id: String, addons: [InstalledAddon]) async -> StremioMeta? {
        let candidates = addons.filter { $0.manifest.supports(resource: "meta", type: "series", id: id) }
        guard !candidates.isEmpty else { return nil }

        // Cinemeta d’abord dans l’ordre pour un early-stop probable.
        let ordered = candidates.sorted { a, b in
            let ac = a.baseURL.lowercased().contains("cinemeta")
            let bc = b.baseURL.lowercased().contains("cinemeta")
            if ac != bc { return ac && !bc }
            return false
        }

        return await withTaskGroup(of: (Int, StremioMeta, Int)?.self) { group in
            var best: StremioMeta?
            var bestScore = -1
            var nextIndex = 0
            let cap = min(seriesConcurrency, ordered.count)

            func enqueue(_ index: Int) {
                guard index < ordered.count else { return }
                let addon = ordered[index]
                group.addTask {
                    guard let meta = await self.fetchMeta(type: "series", id: id, addon: addon) else { return nil }
                    let videos = meta.videos ?? []
                    let titledCount = videos.reduce(0) { partial, video in
                        partial + ((video.title?.isEmpty == false) ? 1 : 0)
                    }
                    let cinemetaBonus = addon.baseURL.lowercased().contains("cinemeta") ? 1_000 : 0
                    let score = videos.count * 10 + titledCount + cinemetaBonus
                    return (index, meta, score)
                }
            }

            for i in 0..<cap {
                enqueue(i)
                nextIndex = i + 1
            }

            for await result in group {
                guard let (_, meta, score) = result else {
                    if nextIndex < ordered.count {
                        enqueue(nextIndex)
                        nextIndex += 1
                    }
                    continue
                }
                if score > bestScore {
                    bestScore = score
                    best = meta
                }
                // Cinemeta avec épisodes titrés : assez bon — cancel le reste.
                if score >= 1_000, (meta.videos ?? []).contains(where: { $0.title?.isEmpty == false }) {
                    group.cancelAll()
                    break
                }
                if nextIndex < ordered.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
            return best
        }
    }

    private func fetchMeta(type: String, id: String, addon: InstalledAddon) async -> StremioMeta? {
        guard let url = AddonURLBuilder.meta(base: addon.baseURL, type: type, id: id) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return nil }
            return try JSONDecoder().decode(MetaResponse.self, from: data).meta
        } catch {
            return nil
        }
    }
}
