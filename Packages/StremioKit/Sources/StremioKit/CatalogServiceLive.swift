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
            case .failed(_, let reason):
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
                    case .failed(_, let retryReason):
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
            addonID: addon.id,
            addonName: addon.manifest.name,
            baseURL: addon.baseURL,
            catalogType: catalog.type,
            catalogID: catalog.id,
            metas: metas
        )
        continuation.yield(HomeCatalogEmission(order: order, row: row, source: source, detail: detail))
    }

    public func catalogPage(
        addonID: String,
        addonName: String,
        baseURL: String,
        type: String,
        catalogID: String,
        skip: Int,
        extras: [String: String] = [:]
    ) async -> CatalogPageOutcome {
        guard let url = AddonURLBuilder.catalog(
            base: baseURL,
            type: type,
            catalogID: catalogID,
            search: nil,
            skip: skip > 0 ? skip : nil,
            extras: extras
        ) else {
            return .failure(AddonFailure(
                addonID: addonID,
                addonName: addonName,
                kind: .invalidURL,
                detail: "URL catalogue invalide"
            ))
        }
        switch cache.get(url) {
        case .fresh(let metas):
            return .success(metas)
        case .stale(let metas):
            // Découvrir / navigation : attendre le réseau, repli sur le périmé si échec (SWR conservé).
            switch await refreshNetworkDetailed(url: url, timeout: nil) {
            case .ok(let refreshed):
                return .success(refreshed)
            case .failed:
                return .success(metas)
            }
        case nil:
            switch await refreshNetworkDetailed(url: url, timeout: nil) {
            case .ok(let metas):
                return .success(metas)
            case .failed(let kind, let detail):
                return .failure(AddonFailure(
                    addonID: addonID,
                    addonName: addonName,
                    kind: kind,
                    detail: detail
                ))
            }
        }
    }

    public func search(query: String, addons: [InstalledAddon]) async -> CatalogSearchOutcome {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CatalogSearchOutcome(metas: [], failures: [], queriedCount: 0, succeededCount: 0)
        }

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
        guard !jobs.isEmpty else {
            return CatalogSearchOutcome(metas: [], failures: [], queriedCount: 0, succeededCount: 0)
        }

        // Comme l'Accueil : le cache répond sans gate, seul le réseau prend un permis
        // (global + par hôte) avec une reprise après échec. Sans ça, les catalogues
        // d'un hôte saturé expirent silencieusement dans la file URLSession.
        let gate = HomeCatalogNetworkGate(policy: homePolicy)
        var successes: [(order: Int, metas: [StremioMeta])] = []
        var failures: [AddonFailure] = []
        var succeededCount = 0
        await withTaskGroup(of: SearchJobResult.self) { group in
            for job in jobs {
                group.addTask {
                    await self.fetchSearchCatalog(
                        order: job.order,
                        addon: job.addon,
                        catalog: job.catalog,
                        search: trimmed,
                        gate: gate
                    )
                }
            }
            for await result in group {
                switch result {
                case .success(let order, let metas):
                    successes.append((order: order, metas: metas))
                    succeededCount += 1
                case .failure(let failure):
                    failures.append(failure)
                }
            }
        }

        var seen = Set<String>()
        var merged: [StremioMeta] = []
        for (_, metas) in successes.sorted(by: { $0.order < $1.order }) {
            for meta in metas where seen.insert(meta.id).inserted {
                merged.append(meta)
            }
        }
        return CatalogSearchOutcome(
            metas: merged,
            failures: failures,
            queriedCount: jobs.count,
            succeededCount: succeededCount
        )
    }

    /// Résultat détaillé d'une page de recherche (un couplage addon/catalogue).
    private enum SearchJobResult: Sendable {
        case success(Int, [StremioMeta])
        case failure(AddonFailure)
    }

    /// Page de recherche d'un catalogue : cache d'abord, réseau sous gate sinon.
    /// Conserve le repli SWR sur le périmé ; sans cache, un échec reste un échec (jamais []).
    private func fetchSearchCatalog(
        order: Int,
        addon: InstalledAddon,
        catalog: AddonCatalog,
        search: String,
        gate: HomeCatalogNetworkGate
    ) async -> SearchJobResult {
        guard let url = AddonURLBuilder.catalog(
            base: addon.baseURL,
            type: catalog.type,
            catalogID: catalog.id,
            search: search,
            skip: nil
        ) else {
            return .failure(AddonFailure(
                addonID: addon.id,
                addonName: addon.manifest.name,
                kind: .invalidURL,
                detail: "URL catalogue invalide"
            ))
        }
        let host = addon.baseURL
        switch cache.get(url) {
        case .fresh(let metas):
            return .success(order, metas)
        case .stale(let metas):
            // Recherche : attendre le réseau, repli sur le périmé si échec (SWR conservé).
            switch await refreshGated(url: url, host: host, gate: gate) {
            case .ok(let refreshed):
                return .success(order, refreshed)
            case .failed:
                return .success(order, metas)
            }
        case nil:
            switch await refreshGated(url: url, host: host, gate: gate) {
            case .ok(let metas):
                return .success(order, metas)
            case .failed(let kind, let detail):
                return .failure(AddonFailure(
                    addonID: addon.id,
                    addonName: addon.manifest.name,
                    kind: kind,
                    detail: detail
                ))
            }
        }
    }

    /// Réseau sous permis (global + par hôte), avec une reprise après échec comme l'Accueil.
    /// Une annulation en file d'attente est rendue comme `.failed(.cancelled, …)`.
    private func refreshGated(url: URL, host: String, gate: HomeCatalogNetworkGate) async -> NetworkCatalogResult {
        let first = await gate.withPermit(host: host) {
            await self.refreshNetworkDetailed(url: url, timeout: self.timeout)
        }
        guard let first else { return .failed(.cancelled, "annulé") }
        switch first {
        case .ok:
            return first
        case .failed:
            guard homePolicy.retryFailedOnce else { return first }
            let retry = await gate.withPermit(host: host) {
                await self.refreshNetworkDetailed(url: url, timeout: self.timeout)
            }
            guard let retry else { return .failed(.cancelled, "annulé") }
            return retry
        }
    }

    private enum NetworkCatalogResult: Sendable {
        case ok([StremioMeta])
        case failed(AddonErrorKind, String)
    }

    /// Fetch réseau avec catégorie d’échec typée pour les contrats (diagnostic Accueil inclus).
    private func refreshNetworkDetailed(url: URL, timeout: TimeInterval? = nil) async -> NetworkCatalogResult {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout ?? self.timeout
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                return .failed(.http, "HTTP \(status)")
            }
            do {
                let metas = try JSONDecoder().decode(CatalogResponse.self, from: data).metas
                cache.set(url, metas: metas)
                return .ok(metas)
            } catch {
                return .failed(.decoding, "JSON invalide")
            }
        } catch is CancellationError {
            return .failed(.cancelled, "annulé")
        } catch let error as URLError {
            if error.code == .cancelled {
                return .failed(.cancelled, "annulé")
            }
            return .failed(.network, stremioURLErrorDetail(error))
        } catch {
            return .failed(.network, "échec réseau")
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
