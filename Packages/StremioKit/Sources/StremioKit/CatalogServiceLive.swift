import Foundation

/// Memory cache for catalog JSON pages (Home / Discover). Avoids re-hitting every addon on each Home load.
private final class CatalogPageCache: @unchecked Sendable {
    static let shared = CatalogPageCache()
    private let lock = NSLock()
    private var memory: [String: (metas: [StremioMeta], at: Date)] = [:]
    private let ttl: TimeInterval = 10 * 60

    func get(_ url: URL) -> [StremioMeta]? {
        lock.withLock {
            guard let hit = memory[url.absoluteString], Date().timeIntervalSince(hit.at) < ttl else { return nil }
            return hit.metas
        }
    }

    func set(_ url: URL, metas: [StremioMeta]) {
        lock.withLock { memory[url.absoluteString] = (metas, Date()) }
    }

    func clear() {
        lock.withLock { memory.removeAll() }
    }
}

public struct LiveCatalogService: CatalogService, Sendable {
    private let session: URLSession
    private let timeout: TimeInterval

    public init(session: URLSession = .shared, timeout: TimeInterval = 20) {
        self.session = session
        self.timeout = timeout
    }

    public func clearCache() {
        CatalogPageCache.shared.clear()
    }

    public func homeRows(addons: [InstalledAddon]) async -> [CatalogRow] {
        var results: [(order: Int, row: CatalogRow)] = []
        for await item in homeRowsStream(addons: addons) {
            results.append(item)
        }
        return results.sorted { $0.order < $1.order }.map(\.row)
    }

    public func homeRowsStream(addons: [InstalledAddon]) -> AsyncStream<(order: Int, row: CatalogRow)> {
        AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: (Int, CatalogRow?).self) { group in
                    var order = 0
                    for addon in addons {
                        let catalogs = (addon.manifest.catalogs ?? []).filter { catalog in
                            catalog.isHomeEligible && catalog.type.caseInsensitiveCompare("tv") != .orderedSame
                        }
                        for catalog in catalogs {
                            let captured = order
                            order += 1
                            group.addTask {
                                let metas = await self.fetchCatalog(addon: addon, catalog: catalog, search: nil, skip: nil)
                                guard !metas.isEmpty else { return (captured, nil) }
                                let title = catalog.name ?? catalog.id
                                let row = CatalogRow(
                                    id: "\(addon.id):\(catalog.catalogKey)",
                                    title: title,
                                    addonName: addon.manifest.name,
                                    baseURL: addon.baseURL,
                                    catalogType: catalog.type,
                                    catalogID: catalog.id,
                                    metas: metas
                                )
                                return (captured, row)
                            }
                        }
                    }
                    for await (index, row) in group {
                        if let row {
                            continuation.yield((index, row))
                        }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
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

        var results: [(order: Int, metas: [StremioMeta])] = []
        await withTaskGroup(of: (Int, [StremioMeta]).self) { group in
            var order = 0
            for addon in addons {
                for catalog in addon.manifest.catalogs ?? [] where catalog.supportsSearch {
                    let captured = order
                    order += 1
                    group.addTask {
                        let metas = await self.fetchCatalog(addon: addon, catalog: catalog, search: trimmed, skip: nil)
                        return (captured, metas)
                    }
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

    private func fetchCatalog(addon: InstalledAddon, catalog: AddonCatalog, search: String?, skip: Int?) async -> [StremioMeta] {
        guard let url = AddonURLBuilder.catalog(
            base: addon.baseURL,
            type: catalog.type,
            catalogID: catalog.id,
            search: search,
            skip: skip
        ) else { return [] }
        return await fetch(url: url)
    }

    private func fetch(url: URL) async -> [StremioMeta] {
        if let cached = CatalogPageCache.shared.get(url) { return cached }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else { return [] }
            let metas = try JSONDecoder().decode(CatalogResponse.self, from: data).metas
            CatalogPageCache.shared.set(url, metas: metas)
            return metas
        } catch {
            return []
        }
    }
}

public final class LiveMetaService: MetaService, @unchecked Sendable {
    private let session: URLSession
    private let lock = NSLock()
    private var memory: [String: (meta: StremioMeta, at: Date)] = [:]
    private let ttl: TimeInterval = 3 * 60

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
        var best: StremioMeta?
        var bestScore = -1

        for addon in addons where addon.manifest.supports(resource: "meta", type: type, id: id) {
            guard let url = AddonURLBuilder.meta(base: addon.baseURL, type: type, id: id) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(status) else { continue }
                let meta = try JSONDecoder().decode(MetaResponse.self, from: data).meta
                if !isSeries {
                    lock.withLock { memory[key] = (meta, Date()) }
                    return meta
                }
                let videos = meta.videos ?? []
                let videoCount = videos.count
                let titledCount = videos.reduce(0) { partial, video in
                    partial + ((video.title?.isEmpty == false) ? 1 : 0)
                }
                let cinemetaBonus = addon.baseURL.lowercased().contains("cinemeta") ? 1_000 : 0
                // Titres comptent : évite une meta « riche » en ids vides (affichage tt…).
                let score = videoCount * 10 + titledCount + cinemetaBonus
                if score > bestScore {
                    bestScore = score
                    best = meta
                }
                // Cinemeta avec épisodes titrés : assez bon pour s’arrêter tôt.
                if cinemetaBonus > 0, videoCount > 0, titledCount > 0 { break }
            } catch {
                continue
            }
        }

        guard var best else {
            throw StremioAPIError(message: "Fiche introuvable")
        }

        // Addon TMDB / autre préfixe : re-fetch via imdb_id pour aligner ids vidéo
        // sur la bitfield bibliothèque Stremio (presque toujours `tt…:S:E`).
        if isSeries,
           let imdb = best.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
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

    /// Meta série la mieux scorée pour un id donné (sans re-entrée imdb).
    private func fetchBestSeriesMeta(id: String, addons: [InstalledAddon]) async -> StremioMeta? {
        var best: StremioMeta?
        var bestScore = -1
        for addon in addons where addon.manifest.supports(resource: "meta", type: "series", id: id) {
            guard let url = AddonURLBuilder.meta(base: addon.baseURL, type: "series", id: id) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(status) else { continue }
                let meta = try JSONDecoder().decode(MetaResponse.self, from: data).meta
                let videos = meta.videos ?? []
                let titledCount = videos.reduce(0) { partial, video in
                    partial + ((video.title?.isEmpty == false) ? 1 : 0)
                }
                let cinemetaBonus = addon.baseURL.lowercased().contains("cinemeta") ? 1_000 : 0
                let score = videos.count * 10 + titledCount + cinemetaBonus
                if score > bestScore {
                    bestScore = score
                    best = meta
                }
                if cinemetaBonus > 0, !videos.isEmpty, titledCount > 0 { break }
            } catch {
                continue
            }
        }
        return best
    }
}
