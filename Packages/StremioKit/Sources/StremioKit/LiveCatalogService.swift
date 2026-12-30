import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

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
